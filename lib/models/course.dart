/// Ders kataloğundaki bir ders ve bu dönemki açılış bilgileri
/// (öğretim elemanı, derslik, gün/saat, kontenjan).
class Course {
  static const List<String> dayNames = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
  ];

  final String id;
  String code;
  String name;

  /// Yerel kredi.
  int credit;

  /// AKTS (Avrupa Kredi Transfer Sistemi) — GANO ve ders yükü bununla hesaplanır.
  int ects;

  /// Dersin müfredattaki sınıfı (1-4).
  int classYear;

  /// "Zorunlu" veya "Seçmeli".
  String type;

  /// Dersi veren akademisyenin kullanıcı id'si.
  String teacherId;
  String classroomId;

  /// 1 = Pazartesi ... 5 = Cuma
  int day;
  String startTime;
  String endTime;

  /// Kontenjan (en fazla kaç öğrenci kayıt olabilir).
  int quota;

  /// Uygulamalı (laboratuvar/atölye) ders mi? İMÜ yönetmeliği: teorik
  /// derslerde %70, uygulamalı derslerde %80 devam zorunlu.
  bool practical;

  /// Ders izlencesi (Bologna tanımı), JSON metin — bkz. [Syllabus].
  String syllabus;

  Course({
    required this.id,
    required this.code,
    required this.name,
    required this.credit,
    required this.ects,
    required this.classYear,
    required this.teacherId,
    required this.classroomId,
    required this.day,
    required this.startTime,
    required this.endTime,
    required this.quota,
    this.type = 'Zorunlu',
    this.practical = false,
    this.syllabus = '',
  });

  String get dayName =>
      (day >= 1 && day <= dayNames.length) ? dayNames[day - 1] : '-';

  String get timeRange => '$startTime - $endTime';

  String get fullName => '$code - $name';

  factory Course.fromMap(Map<String, dynamic> map) {
    return Course(
      id: map['id'] as String,
      code: map['code'] as String,
      name: map['name'] as String,
      credit: (map['credit'] as num).toInt(),
      ects: (map['ects'] as num?)?.toInt() ?? 0,
      classYear: (map['classYear'] as num?)?.toInt() ?? 1,
      type: (map['type'] as String?) ?? 'Zorunlu',
      teacherId: map['teacherId'] as String,
      classroomId: (map['classroomId'] as String?) ?? '',
      day: (map['day'] as num).toInt(),
      startTime: map['startTime'] as String,
      endTime: map['endTime'] as String,
      quota: (map['quota'] as num?)?.toInt() ?? 0,
      practical: map['practical'] == 1 || map['practical'] == true,
      syllabus: (map['syllabus'] as String?) ?? '',
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'code': code,
      'name': name,
      'credit': credit,
      'ects': ects,
      'classYear': classYear,
      'type': type,
      'teacherId': teacherId,
      'classroomId': classroomId,
      'day': day,
      'startTime': startTime,
      'endTime': endTime,
      'quota': quota,
      'practical': practical ? 1 : 0,
      'syllabus': syllabus,
    };
  }
}
