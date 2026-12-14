/// Bir dersin belirli bir tarihteki yoklama oturumu.
/// Hoca yoklama kâğıdının fotoğrafını ekleyebilir ([photoBase64]).
class AttendanceSession {
  final String courseId;

  /// "yyyy-MM-dd"
  final String date;
  String startTime;
  String endTime;

  /// Yoklama kâğıdı fotoğrafı (base64 kodlanmış JPEG/PNG). Yoksa null.
  String? photoBase64;
  String note;
  String createdAt;

  AttendanceSession({
    required this.courseId,
    required this.date,
    required this.startTime,
    required this.endTime,
    this.photoBase64,
    this.note = '',
    String? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  String get id => '${courseId}_$date';

  bool get hasPhoto => photoBase64 != null && photoBase64!.isNotEmpty;

  factory AttendanceSession.fromMap(Map<String, dynamic> map) {
    return AttendanceSession(
      courseId: map['courseId'] as String,
      date: map['date'] as String,
      startTime: (map['startTime'] as String?) ?? '',
      endTime: (map['endTime'] as String?) ?? '',
      photoBase64: map['photo'] as String?,
      note: (map['note'] as String?) ?? '',
      createdAt: map['createdAt'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'courseId': courseId,
      'date': date,
      'startTime': startTime,
      'endTime': endTime,
      'photo': photoBase64,
      'note': note,
      'createdAt': createdAt,
    };
  }
}

/// Bir öğrencinin bir yoklama oturumundaki durumu (Var / Yok).
class AttendanceRecord {
  final String courseId;
  final String studentId;

  /// "yyyy-MM-dd" biçiminde tarih (örn. 2026-12-07).
  final String date;
  bool isPresent;

  AttendanceRecord({
    required this.courseId,
    required this.studentId,
    required this.date,
    required this.isPresent,
  });

  /// Aynı ders + öğrenci + tarih için tek kayıt olsun diye id bu üçlüden
  /// üretilir. Yoklama tekrar kaydedilirse eski kaydın üzerine yazılır.
  String get id => '${courseId}_${studentId}_$date';

  factory AttendanceRecord.fromMap(Map<String, dynamic> map) {
    return AttendanceRecord(
      courseId: map['courseId'] as String,
      studentId: map['studentId'] as String,
      date: map['date'] as String,
      isPresent: map['isPresent'] == 1 || map['isPresent'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'courseId': courseId,
      'studentId': studentId,
      'date': date,
      'isPresent': isPresent ? 1 : 0,
    };
  }
}
