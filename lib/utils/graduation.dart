import '../models/app_models.dart';
import 'grade_calculator.dart';
import 'helpers.dart';

/// Mezuniyet kontrolü — İMÜ Lisans Yönetmeliği:
/// * Programın tüm dersleri başarıyla tamamlanmış olmalı,
/// * 4 yıllık programda en az 240 AKTS,
/// * AGNO en az 2,00.
/// Onur: AGNO 3,00-3,49; yüksek onur: 3,50 ve üzeri.
class GraduationCheck {
  static const int requiredEcts = 240;
  static const double requiredGano = 2.0;

  final int completedEcts;
  final double gano;

  /// Başarısız olunup henüz geçilmeyen dersler (FF/GR/DZ).
  final List<String> failedCodes;

  /// Hiç başarıyla tamamlanmamış zorunlu dersler.
  final List<String> missingMandatory;

  const GraduationCheck({
    required this.completedEcts,
    required this.gano,
    required this.failedCodes,
    required this.missingMandatory,
  });

  bool get ectsOk => completedEcts >= requiredEcts;
  bool get ganoOk => gano >= requiredGano;
  bool get eligible =>
      ectsOk && ganoOk && failedCodes.isEmpty && missingMandatory.isEmpty;

  String? get honor => !eligible
      ? null
      : gano >= 3.5
          ? 'Yüksek onur öğrencisi'
          : gano >= 3.0
              ? 'Onur öğrencisi'
              : null;

  /// Eksikleri tek satırda açıklar.
  List<String> get problems => [
        if (!ectsOk) 'AKTS eksik: $completedEcts / $requiredEcts',
        if (!ganoOk) 'AGNO ${gano.toStringAsFixed(2)} (en az 2,00)',
        if (failedCodes.isNotEmpty) 'Başarısız: ${failedCodes.join(', ')}',
        if (missingMandatory.isNotEmpty)
          'Alınmamış zorunlu: ${missingMandatory.join(', ')}',
      ];

  static GraduationCheck of(
    List<Enrollment> history,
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
    final gano = GradeCalculator.ganoFromHistory(history, courses);
    var ects = 0;
    final failed = <String>[];
    for (final e in last.values) {
      final course = courses[e.courseId];
      final letter = e.letterGrade;
      final passed = GradeCalculator.isPassing(letter) &&
          (!GradeCalculator.isConditional(letter) ||
              GradeCalculator.conditionalOk(gano));
      if (passed) {
        ects += course?.ects ?? 0;
      } else {
        failed.add(course?.code ?? e.courseId);
      }
    }
    final missing = courses.values
        .where((c) => c.type == 'Zorunlu' && !last.containsKey(c.id))
        .map((c) => c.code)
        .toList()
      ..sort();
    return GraduationCheck(
      completedEcts: ects,
      gano: gano,
      failedCodes: failed..sort(),
      missingMandatory: missing,
    );
  }
}
