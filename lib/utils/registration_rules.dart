import '../models/app_models.dart';
import 'grade_calculator.dart';

/// Ders seçim ekranındaki renk grupları.
enum CourseCategory {
  /// Daha önce alınıp FF/DZ ile kalınan veya alt sınıfta alınmamış ders.
  alttan,

  /// Öğrencinin kendi sınıfının dersi.
  donem,

  /// Üst sınıfın dersi.
  ustten,

  /// Daha önce başarıyla tamamlanmış ders (seçilemez).
  gecildi,
}

extension CourseCategoryX on CourseCategory {
  String get label => switch (this) {
        CourseCategory.alttan => 'Alttan',
        CourseCategory.donem => 'Bu yılın dersi',
        CourseCategory.ustten => 'Üstten',
        CourseCategory.gecildi => 'Geçildi',
      };
}

/// Ders kayıt kuralları — İMÜ Lisans Eğitim-Öğretim ve Sınav Yönetmeliği
/// (RG 13.08.2025, 32985):
/// * Bir yarıyılda alınan derslerin AKTS toplamı 45'i geçemez.
/// * Asgari ders yükü kredili dört derstir (danışman onayıyla azaltılabilir).
/// * Kayıt önceliği: tekrarlanması gereken (FF/GR/DZ) dersler, önceki
///   yarıyıllarda alınmamış dersler, sonra dönem dersleri.
/// * Üstten ders: AGNO >= 2,50 ve başarısız dersi olmayan öğrenci en fazla
///   10 AKTS; AGNO >= 3,00 ise en fazla 15 AKTS / üç ders. 1. ve 2.
///   yarıyılda üstten ders alınamaz.
/// * Aynı saatte iki derse kayıt olunamaz.
class RegistrationRules {
  RegistrationRules._();

  static const int maxEctsPerTerm = 45;
  static const int minCoursesPerTerm = 4;

  /// Üstten alınabilecek (AKTS, ders sayısı) sınırı.
  static (int, int) upperLimit(double gano) => gano >= 3.0 ? (15, 3) : (10, 3);

  /// Geriye dönük uyumluluk: dönemlik azami AKTS.
  static int maxEcts(double gano, {required bool hasHistory}) => maxEctsPerTerm;

  /// Öğrencinin geçmişine göre dersin kategorisi.
  static CourseCategory categorize(
    Course course,
    User student,
    List<Enrollment> history,
  ) {
    final past = history.where(
      (e) =>
          e.courseId == course.id && e.status == EnrollmentStatus.tamamlandi,
    );
    if (past.any((e) => GradeCalculator.isPassing(e.letterGrade))) {
      return CourseCategory.gecildi;
    }
    if (past.isNotEmpty) return CourseCategory.alttan; // FF / DZ
    if (course.classYear < student.classYear) return CourseCategory.alttan;
    if (course.classYear > student.classYear) return CourseCategory.ustten;
    return CourseCategory.donem;
  }

  /// Daha önce kalınan (FF/GR/DZ) dersler: bu dönem açıksa seçilmesi zorunlu.
  static Set<String> failedCourseIds(List<Enrollment> history) {
    final passed = history
        .where((e) =>
            e.status == EnrollmentStatus.tamamlandi &&
            GradeCalculator.isPassing(e.letterGrade))
        .map((e) => e.courseId)
        .toSet();
    return history
        .where((e) =>
            e.status == EnrollmentStatus.tamamlandi &&
            !GradeCalculator.isPassing(e.letterGrade))
        .map((e) => e.courseId)
        .where((id) => !passed.contains(id))
        .toSet();
  }

  static int _minutes(String hhmm) {
    final parts = hhmm.split(':');
    return int.parse(parts[0]) * 60 + int.parse(parts[1]);
  }

  /// İki ders aynı gün ve kesişen saatlerde mi?
  static bool overlaps(Course a, Course b) {
    if (a.day != b.day) return false;
    return _minutes(a.startTime) < _minutes(b.endTime) &&
        _minutes(b.startTime) < _minutes(a.endTime);
  }

  /// Saatleri kesişen ilk dersi döndürür (yoksa null).
  static Course? conflictWith(Course course, Iterable<Course> others) {
    for (final o in others) {
      if (o.id != course.id && overlaps(course, o)) return o;
    }
    return null;
  }

  /// Yerleştirme önceliği: alttan > kendi sınıfı > üstten; eşitlikte
  /// GANO yüksek olan, sonra erken seçen öne geçer.
  static int priority(CourseCategory c) => switch (c) {
        CourseCategory.alttan => 0,
        CourseCategory.donem => 1,
        CourseCategory.ustten => 2,
        CourseCategory.gecildi => 3,
      };
}
