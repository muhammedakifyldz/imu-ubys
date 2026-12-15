import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/app_models.dart';
import 'api_codec.dart';
import 'api_server_core.dart';
import 'data_service.dart';

/// İsteği sunucuya taşıyan katman.
abstract class ApiTransport {
  /// Ekranda gösterilecek kısa ad (ör. "192.168.1.20:8642").
  String get label;

  Future<Map<String, dynamic>> send(Map<String, dynamic> body, {String? token});
}

/// HTTP ile gerçek sunucuya bağlanır (`server/bin/sunucu.dart`).
class HttpApiTransport implements ApiTransport {
  HttpApiTransport(this.baseUri, {http.Client? client})
      : _client = client ?? http.Client();

  /// Ör. http://192.168.1.20:8642
  final Uri baseUri;
  final http.Client _client;

  static const Duration timeout = Duration(seconds: 15);

  @override
  String get label => baseUri.hasPort ? '${baseUri.host}:${baseUri.port}' : baseUri.host;

  @override
  Future<Map<String, dynamic>> send(
    Map<String, dynamic> body, {
    String? token,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            baseUri.resolve('/api'),
            headers: {
              'Content-Type': 'application/json; charset=utf-8',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(timeout);
    } on TimeoutException {
      throw StateError('Sunucu yanıt vermedi ($label).');
    } catch (_) {
      throw StateError(
        'Sunucuya ulaşılamadı ($label). Sunucunun açık olduğundan ve '
        'aynı ağda olduğunuzdan emin olun.',
      );
    }
    try {
      return (jsonDecode(utf8.decode(response.bodyBytes)) as Map)
          .cast<String, dynamic>();
    } on FormatException {
      throw StateError('Sunucudan beklenmeyen cevap (HTTP ${response.statusCode}).');
    }
  }
}

/// Ağ kullanmadan, aynı programdaki [ApiServerCore]'a bağlanır (testler).
/// İstek ve cevap yine JSON'a çevrilir: HTTP ile aynı yoldan geçer.
class LoopbackTransport implements ApiTransport {
  LoopbackTransport(this.core);
  final ApiServerCore core;

  @override
  String get label => 'yerel test';

  @override
  Future<Map<String, dynamic>> send(
    Map<String, dynamic> body, {
    String? token,
  }) async {
    final request = (jsonDecode(jsonEncode(body)) as Map).cast<String, dynamic>();
    final response = await core.handle(request, token: token);
    return (jsonDecode(jsonEncode(response)) as Map).cast<String, dynamic>();
  }
}

/// Sunucu üzerinden çalışan veri servisi.
///
/// Ekranlar yine yalnızca [IDataService]'i tanır; bu sınıf her çağrıyı
/// sunucuya iletir. İş kuralları, yetki kontrolleri ve veritabanı
/// sunucudadır (Repository Pattern sayesinde tek ekran kodu değişmedi).
class ApiDataService implements IDataService {
  ApiDataService(this.transport);

  final ApiTransport transport;

  String? _token;
  User? _session;

  /// Sunucudaki oturum düştüğünde (süre doldu / sunucu yeniden başladı)
  /// çağrılır; uygulama kullanıcıyı giriş ekranına döndürür.
  void Function()? onSessionLost;

  String get label => transport.label;

  Future<Object?> _call(
    String method, [
    List<Object?> args = const [],
    Map<String, Object?> named = const {},
  ]) async {
    final response = await transport.send({
      'method': method,
      'args': encodeValue(args),
      'named': {for (final e in named.entries) e.key: encodeValue(e.value)},
    }, token: _token);
    final error = response['error'];
    if (error is Map) {
      if (response['expired'] == true && _token != null) {
        _token = null;
        _session = null;
        onSessionLost?.call();
      }
      throw decodeError(error.cast<String, dynamic>());
    }
    final token = response['token'];
    if (token is String) _token = token;
    if (response.containsKey('session')) {
      _session = decodeValue(response['session']) as User?;
    }
    return decodeValue(response['result']);
  }

  Future<List<T>> _list<T>(
    String method, [
    List<Object?> args = const [],
    Map<String, Object?> named = const {},
  ]) async =>
      List<T>.from((await _call(method, args, named)) as List);

  /// Sunucuya ulaşılabiliyor mu? (Ulaşılamazsa hata fırlatır.)
  @override
  Future<void> init() async {
    await _call('ping');
  }

  // ---------------------------------------------------- Oturum / güvenlik
  @override
  User? get sessionUser => _session;

  @override
  Future<LoginResult> authenticate(String username, String password) async {
    if (_token != null) endSession(reason: 'Yeni giriş');
    return (await _call('authenticate', [username, password])) as LoginResult;
  }

  @override
  void endSession({String reason = 'Çıkış'}) {
    final token = _token;
    _token = null;
    _session = null;
    if (token == null) return;
    // Cevap beklenmez; ağ hatası olsa bile oturum yerelde kapanmıştır ve
    // sunucu kullanılmayan oturumu zaten süre dolunca siler.
    transport.send({
      'method': 'endSession',
      'args': const [],
      'named': {'reason': reason},
    }, token: token).then((_) {}, onError: (_) {});
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) async =>
      _call('changePassword', [oldPassword, newPassword]);

  @override
  Future<void> updateOfficeHours(String text) async =>
      _call('updateOfficeHours', [text]);

  @override
  Future<void> unlockUser(String userId) async => _call('unlockUser', [userId]);

  @override
  Future<void> setStudentStatus(String studentId, StudentStatus status,
          {String note = ''}) async =>
      _call('setStudentStatus', [studentId, status], {'note': note});

  @override
  Future<List<AuditEntry>> getAuditLog() => _list('getAuditLog');

  // ------------------------------------------------------------ Ayarlar
  @override
  Future<SystemSettings> getSettings() async =>
      (await _call('getSettings')) as SystemSettings;

  @override
  Future<void> saveSettings(SystemSettings settings) async =>
      _call('saveSettings', [settings]);

  // ------------------------------------------------------- Kullanıcılar
  @override
  Future<List<User>> getUsers({UserRole? role}) =>
      _list('getUsers', const [], {'role': role});

  @override
  Future<User?> getUser(String id) async => (await _call('getUser', [id])) as User?;

  @override
  Future<User?> getUserByUsername(String username) async =>
      (await _call('getUserByUsername', [username])) as User?;

  @override
  Future<void> addUser(User user) async => _call('addUser', [user]);

  @override
  Future<void> updateUser(User user) async => _call('updateUser', [user]);

  @override
  Future<void> deleteUser(String id) async => _call('deleteUser', [id]);

  @override
  Future<int> importUsers(List<User> users) async =>
      (await _call('importUsers', [users])) as int;

  @override
  Future<List<IssuedCredential>> issueCredentials(
    List<String> userIds, {
    required String senderName,
  }) =>
      _list('issueCredentials', [userIds], {'senderName': senderName});

  // --------------------------------------------------------- Derslikler
  @override
  Future<List<Classroom>> getClassrooms() => _list('getClassrooms');

  @override
  Future<void> saveClassroom(Classroom classroom) async =>
      _call('saveClassroom', [classroom]);

  @override
  Future<void> deleteClassroom(String id) async => _call('deleteClassroom', [id]);

  // ------------------------------------------------------------ Dersler
  @override
  Future<List<Course>> getCourses({String? teacherId}) =>
      _list('getCourses', const [], {'teacherId': teacherId});

  @override
  Future<void> addCourse(Course course) async => _call('addCourse', [course]);

  @override
  Future<void> deleteCourse(String id) async => _call('deleteCourse', [id]);

  @override
  Future<void> saveSyllabus(String courseId, Syllabus syllabus) async =>
      _call('saveSyllabus', [courseId, syllabus]);

  // ------------------------------------------------- Ders kaydı (UBYS)
  @override
  Future<Map<String, int>> getCourseLoad() async =>
      Map<String, int>.from((await _call('getCourseLoad')) as Map);

  @override
  Future<List<Enrollment>> getEnrollments({String? studentId, String? courseId}) =>
      _list('getEnrollments', const [], {'studentId': studentId, 'courseId': courseId});

  @override
  Future<void> addEnrollment(Enrollment enrollment) async =>
      _call('addEnrollment', [enrollment]);

  @override
  Future<String?> selectCourse(String studentId, String courseId) async =>
      (await _call('selectCourse', [studentId, courseId])) as String?;

  @override
  Future<String?> dropCourse(String enrollmentId) async =>
      (await _call('dropCourse', [enrollmentId])) as String?;

  @override
  Future<PlacementReport> runPlacement() async =>
      (await _call('runPlacement')) as PlacementReport;

  @override
  Future<TermRegistration> getRegistration(String studentId) async =>
      (await _call('getRegistration', [studentId])) as TermRegistration;

  @override
  Future<List<TermRegistration>> getRegistrations() => _list('getRegistrations');

  @override
  Future<String?> submitRegistration(String studentId) async =>
      (await _call('submitRegistration', [studentId])) as String?;

  @override
  Future<void> decideRegistration(
    String studentId, {
    required bool approve,
    String note = '',
  }) async =>
      _call('decideRegistration', [studentId], {'approve': approve, 'note': note});

  @override
  Future<void> decideRequest(
    String enrollmentId, {
    required bool approve,
    required String advisorName,
  }) async =>
      _call('decideRequest', [enrollmentId],
          {'approve': approve, 'advisorName': advisorName});

  // ----------------------------------------------------- Not girişi
  @override
  Future<GradingScheme> getGradingScheme(String courseId) async =>
      (await _call('getGradingScheme', [courseId])) as GradingScheme;

  @override
  Future<void> saveGradingScheme(GradingScheme scheme) async =>
      _call('saveGradingScheme', [scheme]);

  @override
  Future<void> saveScores(
    String courseId,
    Map<String, Map<String, String>> scores,
  ) async =>
      _call('saveScores', [courseId, scores]);

  @override
  Future<void> publishComponent(String courseId, String componentId) async =>
      _call('publishComponent', [courseId, componentId]);

  @override
  Future<void> finalizeGrades(String courseId) async =>
      _call('finalizeGrades', [courseId]);

  // ------------------------------------------------ Dilekçe / başvurular
  @override
  Future<List<Petition>> getPetitions({String? studentId, String? courseId}) =>
      _list('getPetitions', const [], {'studentId': studentId, 'courseId': courseId});

  @override
  Future<String?> submitPetition(Petition petition) async =>
      (await _call('submitPetition', [petition])) as String?;

  @override
  Future<void> reviewObjection(
    String petitionId, {
    required bool hasError,
    required String note,
    String? newValue,
  }) async =>
      _call('reviewObjection', [petitionId],
          {'hasError': hasError, 'note': note, 'newValue': newValue});

  @override
  Future<void> decidePetition(
    String petitionId, {
    required bool approve,
    required String note,
  }) async =>
      _call('decidePetition', [petitionId], {'approve': approve, 'note': note});

  // -------------------------------------------------- Danışman notları
  @override
  Future<List<AdvisorNote>> getAdvisorNotes(String studentId) =>
      _list('getAdvisorNotes', [studentId]);

  @override
  Future<void> addAdvisorNote(String studentId, String text) async =>
      _call('addAdvisorNote', [studentId, text]);

  // ----------------------------------------------------- Sınav programı
  @override
  Future<List<ExamSlot>> getExamSchedule() => _list('getExamSchedule');

  @override
  Future<void> saveExamSlot(ExamSlot slot) async => _call('saveExamSlot', [slot]);

  @override
  Future<void> deleteExamSlot(String id) async => _call('deleteExamSlot', [id]);

  // ---------------------------------------------------------- Yoklama
  @override
  Future<List<AttendanceRecord>> getAttendance({
    String? courseId,
    String? studentId,
    String? date,
  }) =>
      _list('getAttendance', const [],
          {'courseId': courseId, 'studentId': studentId, 'date': date});

  @override
  Future<void> saveAttendance(List<AttendanceRecord> records) async =>
      _call('saveAttendance', [records]);

  @override
  Future<List<AttendanceSession>> getAttendanceSessions(String courseId) =>
      _list('getAttendanceSessions', [courseId]);

  @override
  Future<void> saveAttendanceSession(
    AttendanceSession session,
    List<AttendanceRecord> records,
  ) async =>
      _call('saveAttendanceSession', [session, records]);

  // ---------------------------------------------------------- Duyurular
  @override
  Future<List<Announcement>> getAnnouncements() => _list('getAnnouncements');

  @override
  Future<int> addAnnouncement(Announcement announcement) async =>
      (await _call('addAnnouncement', [announcement])) as int;

  // ----------------------------------------------------------- Mesajlar
  @override
  Future<void> sendMessage(Message message) async => _call('sendMessage', [message]);

  @override
  Future<List<Message>> getMessagesForUser(String userId) =>
      _list('getMessagesForUser', [userId]);

  // ------------------------------------------------ Bildirim ve e-posta
  @override
  Future<List<AppNotification>> getNotifications(String userId) =>
      _list('getNotifications', [userId]);

  @override
  Future<void> markNotificationsRead(String userId) async =>
      _call('markNotificationsRead', [userId]);

  @override
  Future<List<EmailMessage>> getEmails({String? toUserId}) =>
      _list('getEmails', const [], {'toUserId': toUserId});

  @override
  Future<void> sendEmails(List<EmailMessage> emails) async =>
      _call('sendEmails', [emails]);

  // ------------------------------------------------------ Online sınav
  @override
  Future<List<OnlineExam>> getExams({String? courseId}) =>
      _list('getExams', const [], {'courseId': courseId});

  @override
  Future<void> saveExam(OnlineExam exam) async => _call('saveExam', [exam]);

  @override
  Future<void> deleteExam(String id) async => _call('deleteExam', [id]);

  @override
  Future<List<ExamSubmission>> getSubmissions({String? examId, String? studentId}) =>
      _list('getSubmissions', const [], {'examId': examId, 'studentId': studentId});

  @override
  Future<ExamSubmission> submitExam(
    OnlineExam exam,
    String studentId,
    List<int> answers,
    DateTime startedAt,
  ) async =>
      (await _call('submitExam', [exam, studentId, answers, startedAt]))
          as ExamSubmission;

  // ------------------------------------------- Öğrenci kartı / yemekhane
  @override
  Future<List<CardTransaction>> getCardTransactions(String userId) =>
      _list('getCardTransactions', [userId]);

  @override
  Future<User> topUpCard(String userId, double amount) async =>
      (await _call('topUpCard', [userId, amount])) as User;

  @override
  Future<String?> payMeal(String userId, DateTime day) async =>
      (await _call('payMeal', [userId, day])) as String?;

  @override
  Future<List<DailyMenu>> getMenus(DateTime from, DateTime to) =>
      _list('getMenus', [from, to]);

  // ---------------------------------------------------- Akademik takvim
  @override
  Future<List<CalendarEvent>> getCalendarEvents() => _list('getCalendarEvents');

  // ------------------------------------------- Ders değerlendirme anketi
  @override
  Future<List<String>> getSurveyQuestions() => _list('getSurveyQuestions');

  @override
  Future<List<String>> getCompletedSurveys(String studentId) =>
      _list('getCompletedSurveys', [studentId]);

  @override
  Future<void> submitSurvey(String courseId, List<int> answers) async =>
      _call('submitSurvey', [courseId, answers]);

  // ------------------------------------------------------ Demo girişi
  @override
  Future<List<DemoAccount>> getDemoAccounts() => _list('getDemoAccounts');

  @override
  Future<LoginResult> demoLogin(String userId) async {
    if (_token != null) endSession(reason: 'Yeni giriş');
    return (await _call('demoLogin', [userId])) as LoginResult;
  }

  // ------------------------------------------- Öğrenci İşleri (sekreter)
  @override
  Future<void> saveCalendarEvent(CalendarEvent event) async =>
      _call('saveCalendarEvent', [event]);

  @override
  Future<void> deleteCalendarEvent(String id) async =>
      _call('deleteCalendarEvent', [id]);

  @override
  Future<void> assignCourse(String studentId, String courseId) async =>
      _call('assignCourse', [studentId, courseId]);

  @override
  Future<void> unassignCourse(String enrollmentId) async =>
      _call('unassignCourse', [enrollmentId]);

  @override
  Future<int> assignAdvisor(List<String> studentIds, String advisorId) async =>
      (await _call('assignAdvisor', [studentIds, advisorId])) as int;

  @override
  Future<StudentRequest> submitStudentRequest(StudentRequest request) async =>
      (await _call('submitStudentRequest', [request])) as StudentRequest;

  @override
  Future<List<StudentRequest>> getStudentRequests({String? studentId}) =>
      _list('getStudentRequests', const [], {'studentId': studentId});

  @override
  Future<void> decideStudentRequest(
    String id, {
    required bool approve,
    String note = '',
  }) async =>
      _call('decideStudentRequest', [id], {'approve': approve, 'note': note});

  // ------------------------------------------------------------ Profil
  @override
  Future<User> updateContactInfo(
    String userId, {
    required String phone,
    required String personalEmail,
    required String address,
    required String emergencyName,
    required String emergencyPhone,
  }) async =>
      (await _call('updateContactInfo', [userId], {
        'phone': phone,
        'personalEmail': personalEmail,
        'address': address,
        'emergencyName': emergencyName,
        'emergencyPhone': emergencyPhone,
      })) as User;

  @override
  Future<User> setProfilePhoto(String userId, String? imageBase64) async =>
      (await _call('setProfilePhoto', [userId, imageBase64])) as User;

  @override
  Future<String?> getProfilePhoto(String userId) async =>
      (await _call('getProfilePhoto', [userId])) as String?;
}
