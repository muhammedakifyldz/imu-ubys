import 'dart:convert';

// ÜBYS iş akışı modelleri: dönemlik ders kaydı onayı (kayıtlanma aşaması),
// dilekçe/başvurular, işlem kayıtları, danışman notları ve sınav programı.

/// Öğrencinin dönemlik ders kaydının aşaması (İBÜ ÜBYS "kayıtlanma aşaması").
enum RegistrationStage { hazirlaniyor, danismanOnayinda, ogrenciOnayinda, onaylandi }

extension RegistrationStageX on RegistrationStage {
  String get label => switch (this) {
        RegistrationStage.hazirlaniyor => 'Ders seçimi yapılıyor',
        RegistrationStage.danismanOnayinda => 'Danışman onayında',
        RegistrationStage.ogrenciOnayinda => 'Öğrenci onayında (düzeltme istendi)',
        RegistrationStage.onaylandi => 'Kayıtlanma tamamlandı',
      };

  /// Öğrenci ders listesini değiştirebilir mi?
  bool get studentCanEdit =>
      this == RegistrationStage.hazirlaniyor ||
      this == RegistrationStage.ogrenciOnayinda;
}

class TermRegistration {
  final String id;
  final String studentId;
  final String term;
  RegistrationStage stage;

  /// Danışmanın öğrenciye notu (ör. "MAT201 yerine BIL205 al").
  String note;
  String updatedAt;

  TermRegistration({
    required this.studentId,
    required this.term,
    this.stage = RegistrationStage.hazirlaniyor,
    this.note = '',
    String? updatedAt,
  })  : id = makeId(term, studentId),
        updatedAt = updatedAt ?? DateTime.now().toIso8601String();

  static String makeId(String term, String studentId) =>
      '${term.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}_$studentId';

  factory TermRegistration.fromMap(Map<String, dynamic> m) => TermRegistration(
        studentId: m['studentId'] as String,
        term: m['term'] as String,
        stage: RegistrationStage.values.firstWhere(
          (s) => s.name == m['stage'],
          orElse: () => RegistrationStage.hazirlaniyor,
        ),
        note: (m['note'] as String?) ?? '',
        updatedAt: m['updatedAt'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'studentId': studentId,
        'term': term,
        'stage': stage.name,
        'note': note,
        'updatedAt': updatedAt,
      };
}

/// Dilekçe / başvuru türleri.
enum PetitionType { kayitDondurma, mazeret, notItiraz, notDuzeltme }

extension PetitionTypeX on PetitionType {
  String get label => switch (this) {
        PetitionType.kayitDondurma => 'Kayıt dondurma',
        PetitionType.mazeret => 'Mazeret sınavı',
        PetitionType.notItiraz => 'Sınav notuna itiraz',
        PetitionType.notDuzeltme => 'Not düzeltme (maddi hata)',
      };
}

enum PetitionStatus { hocaInceliyor, beklemede, onaylandi, reddedildi }

extension PetitionStatusX on PetitionStatus {
  String get label => switch (this) {
        PetitionStatus.hocaInceliyor => 'Öğretim elemanı inceliyor',
        PetitionStatus.beklemede => 'Yönetim kurulu kararı bekleniyor',
        PetitionStatus.onaylandi => 'Kabul edildi',
        PetitionStatus.reddedildi => 'Reddedildi',
      };

  bool get isOpen =>
      this == PetitionStatus.hocaInceliyor || this == PetitionStatus.beklemede;
}

/// Mazeret sınavı gerekçeleri (İMÜ Lisans Yönetmeliği, mazeret maddesi).
const Map<String, String> mazeretReasons = {
  'saglik': 'Sağlık raporu (tam teşekküllü sağlık kurumu)',
  'vefat': 'Birinci derece yakının vefatı',
  'afet': 'Kaza, yangın, sel, deprem vb. beklenmeyen durum',
  'cakisma': 'Program sınavlarının çakışması',
  'diger': 'Yönetim kurulunca kabul edilecek diğer mazeret',
};

class Petition {
  final String id;
  final PetitionType type;
  PetitionStatus status;

  /// İlgili öğrenci (hocanın düzeltme talebinde de not sahibi öğrenci).
  final String studentId;

  /// Başvuruyu yapan (öğrenci ya da hoca).
  final String requesterId;
  final String requesterName;
  final String? courseId;

  /// Not bileşeni (vize1, final, but ...).
  final String? componentId;
  final String reason;

  /// Mazeret türü (bkz. [mazeretReasons]).
  final String category;

  /// Belge fotoğrafı (base64), ör. sağlık raporu.
  final String? attachment;

  /// Kayıt dondurma süresi (yarıyıl).
  final int semesters;
  final String? oldValue;
  String? newValue;

  /// Hocanın itiraz incelemesi notu.
  String teacherNote;

  /// Karar açıklaması (ör. "FYK 2026/45 sayılı karar").
  String decisionNote;
  String? decidedBy;
  final String createdAt;
  String? decidedAt;

  Petition({
    required this.id,
    required this.type,
    required this.studentId,
    required this.requesterId,
    required this.requesterName,
    this.status = PetitionStatus.beklemede,
    this.courseId,
    this.componentId,
    this.reason = '',
    this.category = '',
    this.attachment,
    this.semesters = 0,
    this.oldValue,
    this.newValue,
    this.teacherNote = '',
    this.decisionNote = '',
    this.decidedBy,
    String? createdAt,
    this.decidedAt,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  factory Petition.fromMap(Map<String, dynamic> m) => Petition(
        id: m['id'] as String,
        type: PetitionType.values.byName(m['type'] as String),
        status: PetitionStatus.values.byName(m['status'] as String),
        studentId: m['studentId'] as String,
        requesterId: m['requesterId'] as String,
        requesterName: (m['requesterName'] as String?) ?? '',
        courseId: m['courseId'] as String?,
        componentId: m['componentId'] as String?,
        reason: (m['reason'] as String?) ?? '',
        category: (m['category'] as String?) ?? '',
        attachment: m['attachment'] as String?,
        semesters: (m['semesters'] as num?)?.toInt() ?? 0,
        oldValue: m['oldValue'] as String?,
        newValue: m['newValue'] as String?,
        teacherNote: (m['teacherNote'] as String?) ?? '',
        decisionNote: (m['decisionNote'] as String?) ?? '',
        decidedBy: m['decidedBy'] as String?,
        createdAt: m['createdAt'] as String?,
        decidedAt: m['decidedAt'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'type': type.name,
        'status': status.name,
        'studentId': studentId,
        'requesterId': requesterId,
        'requesterName': requesterName,
        'courseId': courseId,
        'componentId': componentId,
        'reason': reason,
        'category': category,
        'attachment': attachment,
        'semesters': semesters,
        'oldValue': oldValue,
        'newValue': newValue,
        'teacherNote': teacherNote,
        'decisionNote': decisionNote,
        'decidedBy': decidedBy,
        'createdAt': createdAt,
        'decidedAt': decidedAt,
      };
}

/// İşlem kaydı (audit log): kim, ne zaman, ne yaptı. Silinemez; yalnızca
/// Öğrenci İşleri görüntüler.
class AuditEntry {
  final String id;
  final String at;
  final String? userId;
  final String userName;
  final String role;

  /// ör. 'giris', 'giris_hata', 'not_kaydet', 'not_ilan', 'sifre' ...
  final String action;
  final String detail;

  AuditEntry({
    required this.id,
    required this.at,
    required this.userId,
    required this.userName,
    required this.role,
    required this.action,
    required this.detail,
  });

  factory AuditEntry.fromMap(Map<String, dynamic> m) => AuditEntry(
        id: m['id'] as String,
        at: m['at'] as String,
        userId: m['userId'] as String?,
        userName: (m['userName'] as String?) ?? '',
        role: (m['role'] as String?) ?? '',
        action: m['action'] as String,
        detail: (m['detail'] as String?) ?? '',
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'at': at,
        'userId': userId,
        'userName': userName,
        'role': role,
        'action': action,
        'detail': detail,
      };
}

/// Danışmanın öğrenci hakkındaki özel notu (yalnızca danışmanlar görür).
class AdvisorNote {
  final String id;
  final String studentId;
  final String advisorId;
  final String advisorName;
  final String text;
  final String createdAt;

  AdvisorNote({
    required this.id,
    required this.studentId,
    required this.advisorId,
    required this.advisorName,
    required this.text,
    required this.createdAt,
  });

  factory AdvisorNote.fromMap(Map<String, dynamic> m) => AdvisorNote(
        id: m['id'] as String,
        studentId: m['studentId'] as String,
        advisorId: m['advisorId'] as String,
        advisorName: (m['advisorName'] as String?) ?? '',
        text: m['text'] as String,
        createdAt: m['createdAt'] as String,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'studentId': studentId,
        'advisorId': advisorId,
        'advisorName': advisorName,
        'text': text,
        'createdAt': createdAt,
      };
}

/// Sınav programındaki bir oturum (ders + tür + tarih/saat + salonlar).
class ExamSlot {
  static const Map<String, String> kinds = {
    'vize': 'Ara sınav',
    'final': 'Yarıyıl sonu',
    'butunleme': 'Bütünleme',
    'mazeret': 'Mazeret',
  };

  final String id;
  final String courseId;
  final String kind;

  /// yyyy-MM-dd
  final String date;
  final String startTime;
  final String endTime;
  final List<String> roomIds;
  final String note;

  ExamSlot({
    required this.id,
    required this.courseId,
    required this.kind,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.roomIds,
    this.note = '',
  });

  String get kindLabel => kinds[kind] ?? kind;

  factory ExamSlot.fromMap(Map<String, dynamic> m) => ExamSlot(
        id: m['id'] as String,
        courseId: m['courseId'] as String,
        kind: m['kind'] as String,
        date: m['date'] as String,
        startTime: m['startTime'] as String,
        endTime: m['endTime'] as String,
        roomIds: List<String>.from(jsonDecode(m['roomIds'] as String) as List),
        note: (m['note'] as String?) ?? '',
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'courseId': courseId,
        'kind': kind,
        'date': date,
        'startTime': startTime,
        'endTime': endTime,
        'roomIds': jsonEncode(roomIds),
        'note': note,
      };
}

/// Ders izlencesi (Bologna ders tanımı) — hoca doldurur, öğrenci görür.
class Syllabus {
  String objective;
  String content;
  List<String> outcomes;

  /// 14 haftalık konu listesi.
  List<String> weekly;
  String resources;

  Syllabus({
    this.objective = '',
    this.content = '',
    List<String>? outcomes,
    List<String>? weekly,
    this.resources = '',
  })  : outcomes = outcomes ?? [],
        weekly = weekly ?? [];

  bool get isEmpty =>
      objective.isEmpty && content.isEmpty && outcomes.isEmpty && weekly.isEmpty;

  factory Syllabus.decode(String? raw) {
    if (raw == null || raw.isEmpty) return Syllabus();
    final m = jsonDecode(raw) as Map<String, dynamic>;
    return Syllabus(
      objective: (m['objective'] as String?) ?? '',
      content: (m['content'] as String?) ?? '',
      outcomes: List<String>.from((m['outcomes'] as List?) ?? const []),
      weekly: List<String>.from((m['weekly'] as List?) ?? const []),
      resources: (m['resources'] as String?) ?? '',
    );
  }

  String encode() => jsonEncode({
        'objective': objective,
        'content': content,
        'outcomes': outcomes,
        'weekly': weekly,
        'resources': resources,
      });
}

/// Öğrenci talebi durumu.
enum RequestStatus { beklemede, onaylandi, reddedildi, hazirlandi }

extension RequestStatusX on RequestStatus {
  String get label => switch (this) {
        RequestStatus.beklemede => 'Öğrenci İşleri inceliyor',
        RequestStatus.onaylandi => 'Onaylandı',
        RequestStatus.reddedildi => 'Reddedildi',
        RequestStatus.hazirlandi => 'Belge hazır',
      };

  bool get isOpen => this == RequestStatus.beklemede;
}

/// Öğrencinin Öğrenci İşleri'ne yaptığı talep: staj, ÇAP / yandal, Erasmus
/// başvurusu ya da belge (öğrenci belgesi, onaylı transkript...).
/// Dilekçelerden ([Petition]) farkı: Yönetim Kurulu kararı gerektirmez,
/// Öğrenci İşleri sonuçlandırır.
class StudentRequest {
  static const Map<String, String> kinds = {
    'staj': 'Staj başvurusu',
    'cap': 'ÇAP / Yandal başvurusu',
    'erasmus': 'Erasmus+ başvurusu',
    'belge': 'Belge talebi',
  };

  /// Anında (e-Devlet'teki gibi) üretilen belge; diğerleri Öğrenci İşleri'nce
  /// hazırlanır.
  static const String instantDocument = 'Öğrenci Belgesi';

  final String id;
  final String studentId;

  /// [kinds] anahtarı.
  final String kind;

  /// Seçilen tür: "Yandal", "Transkript (onaylı)", "20 iş günü (Staj I)"...
  final String subject;

  /// Formdaki diğer bilgiler (kurum, program, gerekçe...).
  final String details;
  RequestStatus status;
  String decisionNote;
  String? decidedBy;

  /// Belgenin doğrulama kodu (hazırlanınca).
  String? code;
  final String createdAt;
  String? decidedAt;

  StudentRequest({
    required this.id,
    required this.studentId,
    required this.kind,
    required this.subject,
    this.details = '',
    this.status = RequestStatus.beklemede,
    this.decisionNote = '',
    this.decidedBy,
    this.code,
    String? createdAt,
    this.decidedAt,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  String get kindLabel => kinds[kind] ?? kind;

  factory StudentRequest.fromMap(Map<String, dynamic> m) => StudentRequest(
        id: m['id'] as String,
        studentId: m['studentId'] as String,
        kind: m['kind'] as String,
        subject: (m['subject'] as String?) ?? '',
        details: (m['details'] as String?) ?? '',
        status: RequestStatus.values.firstWhere(
          (s) => s.name == m['status'],
          orElse: () => RequestStatus.beklemede,
        ),
        decisionNote: (m['decisionNote'] as String?) ?? '',
        decidedBy: m['decidedBy'] as String?,
        code: m['code'] as String?,
        createdAt: m['createdAt'] as String?,
        decidedAt: m['decidedAt'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'studentId': studentId,
        'kind': kind,
        'subject': subject,
        'details': details,
        'status': status.name,
        'decisionNote': decisionNote,
        'decidedBy': decidedBy,
        'code': code,
        'createdAt': createdAt,
        'decidedAt': decidedAt,
      };
}
