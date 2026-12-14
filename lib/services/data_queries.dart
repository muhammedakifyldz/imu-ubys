import '../models/app_models.dart';
import '../utils/grade_calculator.dart';
import 'data_service.dart';

/// Bir dersin sınıf listesindeki satır: öğrenci + o dersteki kaydı.
class RosterEntry {
  final User student;
  final Enrollment enrollment;
  const RosterEntry(this.student, this.enrollment);
}

/// Ekranların sık ihtiyaç duyduğu birleşik sorgular.
///
/// Dart "extension" özelliği ile IDataService arayüzüne eklenir; yani bu
/// metotlar da sadece soyut arayüzü kullanır, hangi servisin çalıştığını
/// bilmez.
extension DataQueries on IDataService {
  Future<Map<String, User>> userMap() async =>
      {for (final u in await getUsers()) u.id: u};

  Future<Map<String, Course>> courseMap() async =>
      {for (final c in await getCourses()) c.id: c};

  Future<Map<String, Classroom>> classroomMap() async =>
      {for (final r in await getClassrooms()) r.id: r};

  /// Dersin bu dönem kayıtlı öğrencileri (numaraya göre sıralı).
  Future<List<RosterEntry>> roster(String courseId) async {
    final term = (await getSettings()).term;
    final users = await userMap();
    final list = <RosterEntry>[];
    for (final e in await getEnrollments(courseId: courseId)) {
      if (e.term != term || !e.status.isActive) continue;
      final u = users[e.studentId];
      if (u != null) list.add(RosterEntry(u, e));
    }
    list.sort(
      (a, b) => (a.student.studentNo ?? '').compareTo(b.student.studentNo ?? ''),
    );
    return list;
  }

  /// Öğrencinin bu dönem kayıtlı olduğu dersler.
  Future<List<Course>> activeCoursesOf(String studentId) async {
    final term = (await getSettings()).term;
    final courses = await courseMap();
    return (await getEnrollments(studentId: studentId))
        .where((e) => e.term == term && e.status.isActive)
        .map((e) => courses[e.courseId])
        .whereType<Course>()
        .toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  /// Geçmiş dönem notlarından AKTS ağırlıklı GANO.
  Future<double> ganoOf(String studentId) async =>
      GradeCalculator.ganoFromHistory(
        await getEnrollments(studentId: studentId),
        await courseMap(),
      );

  Future<int> unreadNotificationCount(String userId) async =>
      (await getNotifications(userId)).where((n) => !n.isRead).length;

  /// Öğrencinin görebileceği duyurular: sekreterin genel duyuruları,
  /// derslerinin hocalarının genel duyuruları ve aldığı derslerin duyuruları.
  Future<List<Announcement>> announcementsForStudent(String studentId) async {
    final courses = await activeCoursesOf(studentId);
    final courseIds = courses.map((c) => c.id).toSet();
    final teacherIds = courses.map((c) => c.teacherId).toSet();
    return (await getAnnouncements()).where((a) {
      if (a.courseId != null) return courseIds.contains(a.courseId);
      if (a.authorRole == UserRole.sekreter.name) return true;
      return teacherIds.contains(a.authorId);
    }).toList();
  }
}
