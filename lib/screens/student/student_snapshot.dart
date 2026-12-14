import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';

/// Öğrenci ekranlarının ortak ihtiyaç duyduğu verilerin tek seferde
/// yüklenmiş hali (dersler, kayıtlar, yoklama, hocalar, derslikler, GANO).
class StudentSnapshot {
  StudentSnapshot._({
    required this.student,
    required this.settings,
    required this.courses,
    required this.users,
    required this.rooms,
    required this.enrollments,
    required this.attendance,
  }) : gano = GradeCalculator.ganoFromHistory(enrollments, courses);

  final User student;
  final SystemSettings settings;
  final Map<String, Course> courses;
  final Map<String, User> users;
  final Map<String, Classroom> rooms;
  final List<Enrollment> enrollments;
  final List<AttendanceRecord> attendance;
  final double gano;

  static Future<StudentSnapshot> load(IDataService service, User user) async {
    return StudentSnapshot._(
      student: await service.getUser(user.id) ?? user,
      settings: await service.getSettings(),
      courses: await service.courseMap(),
      users: await service.userMap(),
      rooms: await service.classroomMap(),
      enrollments: await service.getEnrollments(studentId: user.id),
      attendance: await service.getAttendance(studentId: user.id),
    );
  }

  /// Bu dönemin tüm kayıtları (bekleyen, reddedilen dahil).
  List<Enrollment> get current =>
      enrollments.where((e) => e.term == settings.term).toList();

  /// Bu dönem kayıtlı olunan dersler.
  List<Enrollment> get active =>
      current.where((e) => e.status.isActive).toList();

  List<Course> get activeCourses => active
      .map((e) => courses[e.courseId])
      .whereType<Course>()
      .toList()
    ..sort((a, b) => a.code.compareTo(b.code));

  /// Geçmiş dönemlerde tamamlanan dersler (transkript).
  List<Enrollment> get history => enrollments
      .where((e) => e.status == EnrollmentStatus.tamamlandi)
      .toList();

  bool get hasHistory => history.isNotEmpty;

  int get activeEcts =>
      active.fold(0, (s, e) => s + (courses[e.courseId]?.ects ?? 0));

  int absences(String courseId) => attendance
      .where((a) => a.courseId == courseId && !a.isPresent)
      .length;

  int sessions(String courseId) =>
      attendance.where((a) => a.courseId == courseId).length;

  String teacherName(Course c) => users[c.teacherId]?.displayName ?? '-';
  String roomName(Course c) => rooms[c.classroomId]?.name ?? '-';
  User? get advisor => users[student.advisorId];
}
