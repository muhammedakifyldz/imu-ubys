import 'data_service_base.dart';
import '../models/app_models.dart';
import 'data_service.dart';

/// Uygulama ile sunucu arasındaki JSON biçimi (ikisi de bu dosyayı kullanır).
///
/// Modeller veritabanı satırı biçiminde ([toMap]) gönderilir ve türü
/// yanına yazılır: `{"$t": "User", "v": {...}}`. Böylece karşı taraf
/// hangi sınıfı kuracağını bilir. Sayı, metin, bool, null ve listeler
/// olduğu gibi gider; diğer her şey (harita, tarih, enum) etiketlenir.
const String _tag = r'$t';

Object? encodeValue(Object? v) {
  if (v == null || v is String || v is bool || v is num) return v;
  if (v is List) return [for (final e in v) encodeValue(e)];
  if (v is DateTime) return {_tag: 'tarih', 'v': v.toIso8601String()};
  if (v is UserRole) return {_tag: 'UserRole', 'v': v.name};
  if (v is StudentStatus) return {_tag: 'StudentStatus', 'v': v.name};
  if (v is Syllabus) return {_tag: 'Syllabus', 'v': v.encode()};
  if (v is LoginResult) {
    return {
      _tag: 'LoginResult',
      'v': {'user': encodeValue(v.user), 'error': v.error},
    };
  }
  if (v is IssuedCredential) {
    return {
      _tag: 'IssuedCredential',
      'v': {'user': encodeValue(v.user), 'password': v.password},
    };
  }
  if (v is PlacementReport) {
    return {
      _tag: 'PlacementReport',
      'v': {
        'placed': v.placed,
        'rejected': v.rejected,
        'notifiedStudents': v.notifiedStudents,
        'waitingApproval': v.waitingApproval,
      },
    };
  }
  final model = _modelName(v);
  if (v is User) {
    // Güvenlik ağı: şifre özeti (hash) hiçbir yanıtta sunucudan çıkmaz;
    // iş kuralı bir yerde maskelemeyi unutsa bile burada maskelenir.
    final map = v.toMap();
    if ((map['passwordHash'] as String? ?? '').isNotEmpty) {
      map['passwordHash'] = DataServiceBase.passwordMask;
    }
    return {_tag: 'User', 'v': map};
  }
  if (model != null) return {_tag: model, 'v': (v as dynamic).toMap()};
  if (v is Map) {
    return {
      _tag: 'map',
      'v': {for (final e in v.entries) '${e.key}': encodeValue(e.value)},
    };
  }
  throw ArgumentError('Sunucuya gönderilemeyen tür: ${v.runtimeType}');
}

String? _modelName(Object v) => switch (v) {
      User() => 'User',
      Course() => 'Course',
      Classroom() => 'Classroom',
      Enrollment() => 'Enrollment',
      SystemSettings() => 'SystemSettings',
      CardTransaction() => 'CardTransaction',
      GradingScheme() => 'GradingScheme',
      TermRegistration() => 'TermRegistration',
      Petition() => 'Petition',
      AuditEntry() => 'AuditEntry',
      AdvisorNote() => 'AdvisorNote',
      ExamSlot() => 'ExamSlot',
      AttendanceRecord() => 'AttendanceRecord',
      AttendanceSession() => 'AttendanceSession',
      Announcement() => 'Announcement',
      Message() => 'Message',
      AppNotification() => 'AppNotification',
      EmailMessage() => 'EmailMessage',
      OnlineExam() => 'OnlineExam',
      ExamSubmission() => 'ExamSubmission',
      CalendarEvent() => 'CalendarEvent',
      DailyMenu() => 'DailyMenu',
      DemoAccount() => 'DemoAccount',
      StudentRequest() => 'StudentRequest',
      _ => null,
    };

final Map<String, Object Function(Map<String, dynamic>)> _fromMap = {
  'User': User.fromMap,
  'Course': Course.fromMap,
  'Classroom': Classroom.fromMap,
  'Enrollment': Enrollment.fromMap,
  'SystemSettings': SystemSettings.fromMap,
  'CardTransaction': CardTransaction.fromMap,
  'GradingScheme': GradingScheme.fromMap,
  'TermRegistration': TermRegistration.fromMap,
  'Petition': Petition.fromMap,
  'AuditEntry': AuditEntry.fromMap,
  'AdvisorNote': AdvisorNote.fromMap,
  'ExamSlot': ExamSlot.fromMap,
  'AttendanceRecord': AttendanceRecord.fromMap,
  'AttendanceSession': AttendanceSession.fromMap,
  'Announcement': Announcement.fromMap,
  'Message': Message.fromMap,
  'AppNotification': AppNotification.fromMap,
  'EmailMessage': EmailMessage.fromMap,
  'OnlineExam': OnlineExam.fromMap,
  'ExamSubmission': ExamSubmission.fromMap,
  'CalendarEvent': CalendarEvent.fromMap,
  'DailyMenu': DailyMenu.fromMap,
  'DemoAccount': DemoAccount.fromMap,
  'StudentRequest': StudentRequest.fromMap,
};

Object? decodeValue(Object? v) {
  if (v == null || v is String || v is bool || v is num) return v;
  if (v is List) return [for (final e in v) decodeValue(e)];
  if (v is! Map) throw const FormatException('Geçersiz veri.');
  final type = v[_tag];
  final body = v['v'];
  switch (type) {
    case 'map':
      return <String, dynamic>{
        for (final e in (body as Map).entries) e.key as String: decodeValue(e.value),
      };
    case 'tarih':
      return DateTime.parse(body as String);
    case 'UserRole':
      return UserRole.values.byName(body as String);
    case 'StudentStatus':
      return StudentStatus.values.byName(body as String);
    case 'Syllabus':
      return Syllabus.decode(body as String);
    case 'LoginResult':
      final m = body as Map;
      final user = decodeValue(m['user']) as User?;
      return user != null
          ? LoginResult.ok(user)
          : LoginResult.fail((m['error'] as String?) ?? 'Giriş yapılamadı.');
    case 'IssuedCredential':
      final m = body as Map;
      return IssuedCredential(decodeValue(m['user']) as User, m['password'] as String);
    case 'PlacementReport':
      final m = body as Map;
      return PlacementReport(
        placed: m['placed'] as int,
        rejected: m['rejected'] as int,
        notifiedStudents: m['notifiedStudents'] as int,
        waitingApproval: (m['waitingApproval'] as int?) ?? 0,
      );
  }
  final fromMap = _fromMap[type];
  if (fromMap == null) throw FormatException('Bilinmeyen veri türü: $type');
  return fromMap(Map<String, dynamic>.from(body as Map));
}

/// Sunucuda oluşan hatanın JSON hâli. Yalnızca mesaj gönderilir
/// (iç ayrıntı / yığın izi istemciye sızdırılmaz).
Map<String, dynamic> encodeError(Object e) => switch (e) {
      AccessDenied(:final message) => {'type': 'AccessDenied', 'message': message},
      StateError(:final message) => {'type': 'StateError', 'message': message},
      ArgumentError(:final message) => {'type': 'ArgumentError', 'message': '$message'},
      FormatException(:final message) => {'type': 'StateError', 'message': message},
      _ => {'type': 'Other', 'message': 'Sunucuda beklenmeyen bir hata oluştu.'},
    };

/// Hatanın uygulama tarafında aynı türle yeniden fırlatılması: ekranlar
/// (describeError) sunucu kullanılsa da aynı mesajları gösterir.
Object decodeError(Map<String, dynamic> e) {
  final message = (e['message'] as String?) ?? 'Bilinmeyen hata.';
  return switch (e['type']) {
    'AccessDenied' => AccessDenied(message),
    'ArgumentError' => ArgumentError(message),
    _ => StateError(message),
  };
}
