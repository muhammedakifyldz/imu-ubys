import '../models/app_models.dart';
import 'helpers.dart';

/// Bir öğrencinin bir dersteki not hesabının sonucu.
class GradeResult {
  /// Tüm bileşenler girildiyse ağırlıklı ortalama; değilse null.
  final double? average;

  /// Girilen bileşenlerden şimdiye kadar toplanan ağırlıklı puan.
  final double partial;

  /// Harf notu (AA ... FF, GR, DZ). Eksik not varsa null.
  final String? letter;

  /// Gerekçe: "Final barajı (50) altında", "Eksik: Proje, Final" ...
  final String? note;
  final List<String> missing;

  const GradeResult({
    required this.average,
    required this.partial,
    required this.letter,
    required this.note,
    required this.missing,
  });
}

/// Not hesaplama kuralları. Ekranlardan ve servislerden bağımsız, saf
/// fonksiyonlardan oluşur; bu sayede birim testi kolayca yazılabilir.
class GradeCalculator {
  GradeCalculator._();

  /// Sınava girmedi işareti.
  static const String absentMark = 'G';

  /// İMÜ yönetmeliğindeki harf notları. GR: yarıyıl sonu sınavına girmedi,
  /// DZ: devamsız. İkisi de 0,00 katsayılıdır ve ders tekrarlanır.
  static const List<String> letters = [
    'AA', 'BA', 'BB', 'CB', 'CC', 'DC', 'DD', 'FF', 'GR', 'DZ', //
  ];

  /// Başarısız sayılan harf notları (dersin tekrarı gerekir).
  static const Set<String> failingLetters = {'FF', 'GR', 'DZ', 'YZ'};

  /// Koşullu geçme için gereken en düşük AGNO (İMÜ: 1,80'in üzeri).
  static const double conditionalMinGano = 1.80;

  /// 4'lük sistemde harf notu katsayıları.
  static const Map<String, double> coefficients = {
    'AA': 4.0,
    'BA': 3.5,
    'BB': 3.0,
    'CB': 2.5,
    'CC': 2.0,
    'DC': 1.5,
    'DD': 1.0,
    'FF': 0.0,
    'GR': 0.0,
    'DZ': 0.0,
  };

  /// Dersten geçti mi? (FF, GR, DZ dışındaki notlar)
  static bool isPassing(String? letter) =>
      letter != null && !failingLetters.contains(letter);

  /// DC ve DD koşullu geçer notlardır (AGNO 1,80'in üzerindeyse başarılı).
  static bool isConditional(String? letter) =>
      letter == 'DC' || letter == 'DD';

  /// "85" -> 85, "G" -> 0 (girmedi), "" -> null (girilmedi).
  static double? parseScore(String? raw) {
    if (raw == null) return null;
    final t = raw.trim().toUpperCase();
    if (t.isEmpty) return null;
    if (t == absentMark) return 0;
    return double.tryParse(t.replaceAll(',', '.'));
  }

  /// Hücreye yazılan değer geçerli mi? (boş, G veya 0-100 arası sayı)
  static bool isValidInput(String raw) {
    if (raw.length > 6) return false;
    final t = raw.trim().toUpperCase();
    if (t.isEmpty || t == absentMark) return true;
    final v = double.tryParse(t.replaceAll(',', '.'));
    return v != null && v >= 0 && v <= 100;
  }

  /// Ortalamaya göre harf: ölçek yüksekten düşüğe taranır.
  static String letterFor(double average, List<LetterRange> scale) {
    final sorted = [...scale]..sort((a, b) => b.min.compareTo(a.min));
    for (final r in sorted) {
      if (average >= r.min) return r.letter;
    }
    return 'FF';
  }

  /// Kayan nokta hatasını önlemek için 2 basamağa yuvarlar
  /// (6*0.4 + 96*0.6 = 59.99999999999999 yerine 60).
  static double round2(double v) => (v * 100).round() / 100;

  /// Bir öğrencinin notlarını değerlendirme planına göre hesaplar.
  ///
  /// Kurallar (sırasıyla):
  /// 1. Devamsızlık sınırı aşıldıysa DZ (final ve bütünlemeye giremez).
  /// 2. Eksik bileşen varsa harf verilmez ("Girilmedi").
  ///    Bütünleme notu ("but") girildiyse finalin yerine geçer.
  /// 3. Finale girmediyse (G) FF.
  /// 4. Final < finalMin ise ortalamaya bakılmaksızın FF.
  /// 5. Ortalama < averageMin ise FF.
  /// 6. Aksi halde harf ölçeğine (çan) göre harf.
  static GradeResult evaluate(
    GradingScheme scheme,
    Map<String, String> scores, {
    int absences = 0,
    int maxAbsence = Helpers.maxAbsence,
  }) {
    // Bütünleme notu varsa final sütununun yerine geçer.
    final fin0 = scheme.finalComponent;
    final but = scores[GradingScheme.butunlemeId]?.trim() ?? '';
    // Bütünlemeye girmeyen (G) öğrencinin final notu geçerli kalır.
    final usingBut =
        fin0 != null && but.isNotEmpty && but.toUpperCase() != absentMark;
    if (usingBut) {
      scores = {...scores, fin0.id: but};
    }
    var weighted = 0.0;
    final missing = <String>[];
    for (final c in scheme.components) {
      final v = parseScore(scores[c.id]);
      if (v == null) {
        missing.add(c.name);
      } else {
        weighted += v * c.weight;
      }
    }
    final partial = round2(weighted / 100);

    if (absences > maxAbsence) {
      return GradeResult(
        average: missing.isEmpty ? partial : null,
        partial: partial,
        letter: 'DZ',
        note: 'Devamsızlık sınırı aşıldı ($absences hafta)',
        missing: missing,
      );
    }
    if (missing.isNotEmpty) {
      return GradeResult(
        average: null,
        partial: partial,
        letter: null,
        note: 'Eksik: ${missing.join(', ')}',
        missing: missing,
      );
    }

    final average = partial;
    final fin = scheme.finalComponent;
    if (fin != null) {
      final raw = scores[fin.id]?.trim().toUpperCase();
      if (raw == absentMark) {
        return GradeResult(
          average: average,
          partial: partial,
          letter: 'GR',
          note: usingBut
              ? 'Bütünleme sınavına girmedi'
              : 'Yarıyıl sonu sınavına girmedi',
          missing: missing,
        );
      }
      final finalScore = parseScore(raw) ?? 0;
      if (finalScore < scheme.finalMin) {
        return GradeResult(
          average: average,
          partial: partial,
          letter: 'FF',
          note: '${usingBut ? 'Bütünleme' : 'Final'} barajı '
              '(${Helpers.fmtScore(scheme.finalMin)}) altında',
          missing: missing,
        );
      }
    }
    if (average < scheme.averageMin) {
      return GradeResult(
        average: average,
        partial: partial,
        letter: 'FF',
        note:
            'Ortalama barajı (${Helpers.fmtScore(scheme.averageMin)}) altında',
        missing: missing,
      );
    }
    return GradeResult(
      average: average,
      partial: partial,
      letter: letterFor(average, scheme.scale),
      note: usingBut ? 'Bütünleme notuyla hesaplandı' : null,
      missing: missing,
    );
  }

  /// Genel Not Ortalaması: AKTS ağırlıklı ortalama.
  /// Harf notu olmayan (devam eden) dersler hesaba katılmaz.
  static double gano(Iterable<({int ects, String? letter})> grades) {
    var totalEcts = 0;
    var totalPoints = 0.0;
    for (final g in grades) {
      final coef = coefficients[g.letter];
      if (coef == null) continue;
      totalEcts += g.ects;
      totalPoints += coef * g.ects;
    }
    if (totalEcts == 0) return 0;
    return totalPoints / totalEcts;
  }

  /// Tamamlanmış dönemlerden GANO (AGNO). İMÜ yönetmeliği: tekrarlanan
  /// derste önceki not ne olursa olsun alınan SON not geçerlidir.
  static double ganoFromHistory(
    Iterable<Enrollment> history,
    Map<String, Course> courses,
  ) {
    final last = <String, Enrollment>{};
    for (final e in history) {
      if (e.status != EnrollmentStatus.tamamlandi || e.letterGrade == null) {
        continue;
      }
      final prev = last[e.courseId];
      if (prev == null ||
          Helpers.termOrder(e.term) > Helpers.termOrder(prev.term)) {
        last[e.courseId] = e;
      }
    }
    return gano(last.entries.map(
      (b) => (ects: courses[b.key]?.ects ?? 0, letter: b.value.letterGrade),
    ));
  }

  /// Koşullu geçilen ders (DC/DD) bu AGNO ile başarılı sayılır mı?
  static bool conditionalOk(double gano) => gano > conditionalMinGano;
}
