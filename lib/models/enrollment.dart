import 'dart:convert';

/// Ders kaydının durumu (UBYS'deki ders kayıt akışı).
enum EnrollmentStatus {
  /// Ders seçimi aşamasında seçildi; kontenjan yerleştirmesini bekliyor.
  secildi,

  /// Derse kayıt kesinleşti.
  kayitli,

  /// Kontenjan dolu / danışman reddi nedeniyle ders alınamadı.
  reddedildi,

  /// Ekle-bırak haftasında ekleme isteği; danışman onayı bekliyor.
  ekleTalebi,

  /// Ekle-bırak haftasında bırakma isteği; danışman onayı bekliyor.
  birakTalebi,

  /// Ders bırakıldı.
  birakildi,

  /// Geçmiş dönemde alınıp sonuçlanmış ders (transkriptte görünür).
  tamamlandi,
}

extension EnrollmentStatusX on EnrollmentStatus {
  String get label => switch (this) {
        EnrollmentStatus.secildi => 'Seçildi (yerleştirme bekliyor)',
        EnrollmentStatus.kayitli => 'Kayıtlı',
        EnrollmentStatus.reddedildi => 'Alınamadı',
        EnrollmentStatus.ekleTalebi => 'Ekleme - danışman onayı bekliyor',
        EnrollmentStatus.birakTalebi => 'Bırakma - danışman onayı bekliyor',
        EnrollmentStatus.birakildi => 'Bırakıldı',
        EnrollmentStatus.tamamlandi => 'Tamamlandı',
      };

  /// Öğrenci bu derse kayıtlı sayılır mı (programda, yoklamada, not listesinde)?
  bool get isActive =>
      this == EnrollmentStatus.kayitli || this == EnrollmentStatus.birakTalebi;

  /// Onay / yerleştirme bekleyen seçim mi?
  bool get isPending =>
      this == EnrollmentStatus.secildi || this == EnrollmentStatus.ekleTalebi;
}

/// Öğrencinin bir derse kaydı ve o dersteki notları.
///
/// Lab föyünde notlar User içindeydi (tek ders, sadece vize/final). Artık her
/// ders için hocanın tanımladığı değerlendirme bileşenleri (vize, ödevler,
/// proje, final...) olduğundan notlar [scores] haritasında tutulur:
/// bileşenId -> "85" ya da sınava girmediyse "G". Bütünleme notu "but"
/// anahtarıyla tutulur ve finalin yerine geçer.
class Enrollment {
  final String id;
  final String studentId;
  final String courseId;
  final String term;
  EnrollmentStatus status;
  Map<String, String> scores;

  /// Ağırlıklı ortalama ve harf notu: not kaydedildiğinde servis hesaplar.
  double? average;
  String? letterGrade;

  /// Harf notunun gerekçesi (ör. "Final barajı altında").
  String? resultNote;

  /// Kayıt durumunun açıklaması (ör. "Kontenjan dolu").
  String? statusNote;
  String createdAt;

  /// Mazeret başvurusu kabul edilen bileşenler: ilan edilmiş olsa bile hoca
  /// bu öğrenci için mazeret sınavı notunu girebilir.
  List<String> makeups;

  Enrollment({
    required this.id,
    required this.studentId,
    required this.courseId,
    required this.term,
    required this.status,
    Map<String, String>? scores,
    this.average,
    this.letterGrade,
    this.resultNote,
    this.statusNote,
    String? createdAt,
    List<String>? makeups,
  })  : scores = scores ?? {},
        makeups = makeups ?? [],
        createdAt = createdAt ?? DateTime.now().toIso8601String();

  /// Aynı dönem + öğrenci + ders için tek kayıt olsun diye id bu üçlüden
  /// üretilir: "20262027guz_o1_bil301".
  static String makeId(String term, String studentId, String courseId) {
    final t = term.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
    return '${t}_${studentId}_$courseId';
  }

  bool get isActive => status.isActive;

  factory Enrollment.fromMap(Map<String, dynamic> map) {
    final rawScores = map['scores'] as String?;
    return Enrollment(
      id: map['id'] as String,
      studentId: map['studentId'] as String,
      courseId: map['courseId'] as String,
      term: (map['term'] as String?) ?? '',
      status: EnrollmentStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => EnrollmentStatus.kayitli,
      ),
      scores: rawScores == null || rawScores.isEmpty
          ? {}
          : Map<String, String>.from(jsonDecode(rawScores) as Map),
      average: (map['average'] as num?)?.toDouble(),
      letterGrade: map['letterGrade'] as String?,
      resultNote: map['resultNote'] as String?,
      statusNote: map['statusNote'] as String?,
      createdAt: map['createdAt'] as String?,
      makeups: (map['makeups'] as String?)?.isNotEmpty == true
          ? List<String>.from(jsonDecode(map['makeups'] as String) as List)
          : [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'studentId': studentId,
      'courseId': courseId,
      'term': term,
      'status': status.name,
      'scores': jsonEncode(scores),
      'average': average,
      'letterGrade': letterGrade,
      'resultNote': resultNote,
      'statusNote': statusNote,
      'createdAt': createdAt,
      'makeups': jsonEncode(makeups),
    };
  }
}
