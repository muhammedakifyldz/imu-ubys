import 'dart:async';
import 'dart:collection';
import 'dart:math';

import '../models/app_models.dart';
import 'api_codec.dart';
import 'data_service.dart';
import 'row_store.dart';

/// Sunucunun kalbi: istekleri iş kurallarına ([DataServiceBase]) iletir.
///
/// Ağdan (HTTP) bağımsızdır; `server/bin/sunucu.dart` HTTP isteklerini buraya
/// verir, testler ise doğrudan çağırır.
///
/// Güvenlik:
/// * Giriş başarılı olunca rastgele, tahmin edilemez bir oturum anahtarı
///   (token) üretilir. Her istekte bu anahtar gönderilir; kim olduğunu
///   istemci SÖYLEMEZ, sunucu anahtardan BİLİR.
/// * Her oturumun kendi servis nesnesi vardır; rol ve sahiplik kontrolleri
///   ([DataServiceBase]) sunucuda çalışır. Uygulama değiştirilse bile
///   kurallar delinemez.
/// * 30 dakika işlem yapılmayan oturum silinir.
/// * İstekler sırayla işlenir: iki kişi aynı anda son kontenjan yerini
///   alamaz (yarış durumu oluşmaz).
class ApiServerCore {
  ApiServerCore(
    this.store, {
    this.sessionTimeout = const Duration(minutes: 30),
    this.demoLogin = true,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final RowStore store;
  final Duration sessionTimeout;
  final DateTime Function() _clock;

  final Map<String, _Session> _sessions = {};
  final Random _random = Random.secure();
  bool _busy = false;
  final Queue<Completer<void>> _waiting = Queue();

  /// Giriş ekranındaki şifresiz demo girişi açık mı? (`--demo-kapali`)
  final bool demoLogin;

  StoreDataService _newService() =>
      StoreDataService(store)..demoLoginEnabled = demoLogin;

  /// Sunucudaki açık oturum sayısı (bilgi amaçlı).
  int get openSessions => _sessions.length;

  /// Veritabanı bağlantısını açar.
  Future<void> init() => StoreDataService(store).init();

  /// Bir isteği işler. [request]: {"method": ..., "args": [...], "named": {...}}
  /// Cevap: {"result": ...} ya da {"error": {...}}; oturumdaki kullanıcı
  /// "session" alanında döner.
  Future<Map<String, dynamic>> handle(
    Map<String, dynamic> request, {
    String? token,
  }) =>
      _serialized(() => _handle(request, token));

  /// İstekleri tek tek işler: biri bitmeden sıradaki başlamaz.
  Future<T> _serialized<T>(Future<T> Function() action) async {
    if (_busy) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    }
    _busy = true;
    try {
      return await action();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete(); // sıra bir sonrakine geçer
      } else {
        _busy = false;
      }
    }
  }

  String _newToken() {
    final bytes = List<int>.generate(32, (_) => _random.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  void _dropExpired() {
    final now = _clock();
    _sessions.removeWhere((_, s) => now.difference(s.lastUsed) > sessionTimeout);
  }

  Future<Map<String, dynamic>> _handle(
    Map<String, dynamic> request,
    String? token,
  ) async {
    try {
      final method = request['method'];
      if (method is! String) throw const FormatException('İstek hatalı.');
      final args = (decodeValue(request['args'] ?? const []) as List?) ?? const [];
      // "named" düz bir JSON nesnesidir: {"ad": etiketli değer}.
      final rawNamed = request['named'];
      final named = <String, dynamic>{
        if (rawNamed is Map)
          for (final e in rawNamed.entries) e.key as String: decodeValue(e.value),
      };

      _dropExpired();

      if (method == 'ping') {
        return {
          'result': encodeValue({'ad': 'İMÜ ÜBYS sunucusu', 'surum': 1}),
        };
      }

      if (method == 'authenticate' || method == 'demoLogin') {
        final service = _newService();
        final result = method == 'authenticate'
            ? await service.authenticate(args[0] as String, args[1] as String)
            : await service.demoLogin(args[0] as String);
        final response = <String, dynamic>{'result': encodeValue(result)};
        if (result.success) {
          final newToken = _newToken();
          _sessions[newToken] = _Session(service, _clock());
          response['token'] = newToken;
          response['session'] = encodeValue(service.sessionUser);
        }
        return response;
      }

      final _Session? session;
      if (token == null) {
        session = null;
      } else {
        session = _sessions[token];
        if (session == null) {
          if (method == 'endSession') return {'result': null};
          return {
            'error': encodeError(const AccessDenied(
                'Oturumunuz sona erdi. Lütfen yeniden giriş yapın.')),
            'expired': true,
          };
        }
        session.lastUsed = _clock();
      }

      if (method == 'endSession') {
        session?.service.endSession(
          reason: (named['reason'] as String?) ?? 'Çıkış',
        );
        _sessions.remove(token);
        return {'result': null};
      }

      // Oturumsuz istek: boş oturumlu bir servis. Oturum isteyen her işlem
      // iş kurallarında "Oturum açılmamış" hatası verir.
      final service = session?.service ?? _newService();
      final result = await dispatch(service, method, args, named);
      return {
        'result': encodeValue(result),
        'session': encodeValue(service.sessionUser),
      };
    } catch (e) {
      return {'error': encodeError(e)};
    }
  }
}

class _Session {
  _Session(this.service, this.lastUsed);
  final StoreDataService service;
  DateTime lastUsed;
}

List<T> _list<T>(Object? v) => List<T>.from(v as List);

/// Uzaktan çağrılabilen işlemlerin TAM listesi. Burada olmayan bir yöntem
/// (ör. depolama işlemleri) dışarıdan çağrılamaz.
Future<dynamic> dispatch(
  IDataService s,
  String method,
  List<Object?> a,
  Map<String, dynamic> n,
) async {
  String str(int i) => a[i] as String;
  switch (method) {
    case 'changePassword':
      return s.changePassword(str(0), str(1));
    case 'updateOfficeHours':
      return s.updateOfficeHours(str(0));
    case 'unlockUser':
      return s.unlockUser(str(0));
    case 'setStudentStatus':
      return s.setStudentStatus(str(0), a[1] as StudentStatus,
          note: (n['note'] as String?) ?? '');
    case 'getAuditLog':
      return s.getAuditLog();
    case 'getSettings':
      return s.getSettings();
    case 'saveSettings':
      return s.saveSettings(a[0] as SystemSettings);
    case 'getUsers':
      return s.getUsers(role: n['role'] as UserRole?);
    case 'getUser':
      return s.getUser(str(0));
    case 'getUserByUsername':
      return s.getUserByUsername(str(0));
    case 'addUser':
      return s.addUser(a[0] as User);
    case 'updateUser':
      return s.updateUser(a[0] as User);
    case 'deleteUser':
      return s.deleteUser(str(0));
    case 'importUsers':
      return s.importUsers(_list<User>(a[0]));
    case 'issueCredentials':
      return s.issueCredentials(_list<String>(a[0]),
          senderName: n['senderName'] as String);
    case 'getClassrooms':
      return s.getClassrooms();
    case 'saveClassroom':
      return s.saveClassroom(a[0] as Classroom);
    case 'deleteClassroom':
      return s.deleteClassroom(str(0));
    case 'getCourses':
      return s.getCourses(teacherId: n['teacherId'] as String?);
    case 'addCourse':
      return s.addCourse(a[0] as Course);
    case 'deleteCourse':
      return s.deleteCourse(str(0));
    case 'saveSyllabus':
      return s.saveSyllabus(str(0), a[1] as Syllabus);
    case 'getCourseLoad':
      return s.getCourseLoad();
    case 'getEnrollments':
      return s.getEnrollments(
          studentId: n['studentId'] as String?, courseId: n['courseId'] as String?);
    case 'addEnrollment':
      return s.addEnrollment(a[0] as Enrollment);
    case 'selectCourse':
      return s.selectCourse(str(0), str(1));
    case 'dropCourse':
      return s.dropCourse(str(0));
    case 'runPlacement':
      return s.runPlacement();
    case 'getRegistration':
      return s.getRegistration(str(0));
    case 'getRegistrations':
      return s.getRegistrations();
    case 'submitRegistration':
      return s.submitRegistration(str(0));
    case 'decideRegistration':
      return s.decideRegistration(str(0),
          approve: n['approve'] as bool, note: (n['note'] as String?) ?? '');
    case 'decideRequest':
      return s.decideRequest(str(0),
          approve: n['approve'] as bool, advisorName: n['advisorName'] as String);
    case 'getGradingScheme':
      return s.getGradingScheme(str(0));
    case 'saveGradingScheme':
      return s.saveGradingScheme(a[0] as GradingScheme);
    case 'saveScores':
      final raw = a[1] as Map;
      return s.saveScores(str(0), {
        for (final e in raw.entries)
          e.key as String: Map<String, String>.from(e.value as Map),
      });
    case 'publishComponent':
      return s.publishComponent(str(0), str(1));
    case 'finalizeGrades':
      return s.finalizeGrades(str(0));
    case 'getPetitions':
      return s.getPetitions(
          studentId: n['studentId'] as String?, courseId: n['courseId'] as String?);
    case 'submitPetition':
      return s.submitPetition(a[0] as Petition);
    case 'reviewObjection':
      return s.reviewObjection(str(0),
          hasError: n['hasError'] as bool,
          note: n['note'] as String,
          newValue: n['newValue'] as String?);
    case 'decidePetition':
      return s.decidePetition(str(0),
          approve: n['approve'] as bool, note: n['note'] as String);
    case 'getAdvisorNotes':
      return s.getAdvisorNotes(str(0));
    case 'addAdvisorNote':
      return s.addAdvisorNote(str(0), str(1));
    case 'getExamSchedule':
      return s.getExamSchedule();
    case 'saveExamSlot':
      return s.saveExamSlot(a[0] as ExamSlot);
    case 'deleteExamSlot':
      return s.deleteExamSlot(str(0));
    case 'getAttendance':
      return s.getAttendance(
          courseId: n['courseId'] as String?,
          studentId: n['studentId'] as String?,
          date: n['date'] as String?);
    case 'saveAttendance':
      return s.saveAttendance(_list<AttendanceRecord>(a[0]));
    case 'getAttendanceSessions':
      return s.getAttendanceSessions(str(0));
    case 'saveAttendanceSession':
      return s.saveAttendanceSession(
          a[0] as AttendanceSession, _list<AttendanceRecord>(a[1]));
    case 'getAnnouncements':
      return s.getAnnouncements();
    case 'addAnnouncement':
      return s.addAnnouncement(a[0] as Announcement);
    case 'sendMessage':
      return s.sendMessage(a[0] as Message);
    case 'getMessagesForUser':
      return s.getMessagesForUser(str(0));
    case 'getNotifications':
      return s.getNotifications(str(0));
    case 'markNotificationsRead':
      return s.markNotificationsRead(str(0));
    case 'getEmails':
      return s.getEmails(toUserId: n['toUserId'] as String?);
    case 'sendEmails':
      return s.sendEmails(_list<EmailMessage>(a[0]));
    case 'getExams':
      return s.getExams(courseId: n['courseId'] as String?);
    case 'saveExam':
      return s.saveExam(a[0] as OnlineExam);
    case 'deleteExam':
      return s.deleteExam(str(0));
    case 'getSubmissions':
      return s.getSubmissions(
          examId: n['examId'] as String?, studentId: n['studentId'] as String?);
    case 'submitExam':
      return s.submitExam(
          a[0] as OnlineExam, str(1), _list<int>(a[2]), a[3] as DateTime);
    case 'getCardTransactions':
      return s.getCardTransactions(str(0));
    case 'topUpCard':
      return s.topUpCard(str(0), (a[1] as num).toDouble());
    case 'payMeal':
      return s.payMeal(str(0), a[1] as DateTime);
    case 'getMenus':
      return s.getMenus(a[0] as DateTime, a[1] as DateTime);
    case 'getCalendarEvents':
      return s.getCalendarEvents();
    case 'getSurveyQuestions':
      return s.getSurveyQuestions();
    case 'getCompletedSurveys':
      return s.getCompletedSurveys(str(0));
    case 'submitSurvey':
      return s.submitSurvey(str(0), _list<int>(a[1]));
    case 'getDemoAccounts':
      return s.getDemoAccounts();
    case 'updateContactInfo':
      return s.updateContactInfo(str(0),
          phone: n['phone'] as String,
          personalEmail: n['personalEmail'] as String,
          address: n['address'] as String,
          emergencyName: n['emergencyName'] as String,
          emergencyPhone: n['emergencyPhone'] as String);
    case 'setProfilePhoto':
      return s.setProfilePhoto(str(0), a[1] as String?);
    case 'getProfilePhoto':
      return s.getProfilePhoto(str(0));
    case 'saveCalendarEvent':
      return s.saveCalendarEvent(a[0] as CalendarEvent);
    case 'deleteCalendarEvent':
      return s.deleteCalendarEvent(str(0));
    case 'assignCourse':
      return s.assignCourse(str(0), str(1));
    case 'unassignCourse':
      return s.unassignCourse(str(0));
    case 'assignAdvisor':
      return s.assignAdvisor(_list<String>(a[0]), str(1));
    case 'submitStudentRequest':
      return s.submitStudentRequest(a[0] as StudentRequest);
    case 'getStudentRequests':
      return s.getStudentRequests(studentId: n['studentId'] as String?);
    case 'decideStudentRequest':
      return s.decideStudentRequest(str(0),
          approve: n['approve'] as bool, note: (n['note'] as String?) ?? '');
  }
  throw StateError('Bilinmeyen işlem: $method');
}
