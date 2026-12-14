import 'dart:convert';

/// Duyuru modeli.
///
/// * [courseId] null ise "Genel" duyurudur: sekreter yazdıysa herkese,
///   hoca yazdıysa o hocanın derslerini alan tüm öğrencilere gider.
/// * [courseId] dolu ise sadece o dersi alan öğrencilere gider.
/// * [channels]: 'uygulama', 'eposta', 'classroom'.
class Announcement {
  static const Map<String, String> channelLabels = {
    'uygulama': 'Uygulama içi',
    'eposta': 'E-posta',
    'classroom': 'Classroom',
  };

  final String id;
  final String authorId;
  final String authorName;
  final String authorRole;
  final String? courseId;
  final String title;
  final String content;
  final List<String> channels;
  final String timestamp;

  Announcement({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.courseId,
    required this.title,
    required this.content,
    required this.timestamp,
    this.channels = const ['uygulama'],
  });

  factory Announcement.fromMap(Map<String, dynamic> map) {
    final rawChannels = map['channels'] as String?;
    return Announcement(
      id: map['id'] as String,
      authorId: map['authorId'] as String,
      authorName: map['authorName'] as String,
      authorRole: (map['authorRole'] as String?) ?? 'hoca',
      courseId: map['courseId'] as String?,
      title: map['title'] as String,
      content: map['content'] as String,
      timestamp: map['timestamp'] as String,
      channels: rawChannels == null || rawChannels.isEmpty
          ? const ['uygulama']
          : List<String>.from(jsonDecode(rawChannels) as List),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'authorId': authorId,
      'authorName': authorName,
      'authorRole': authorRole,
      'courseId': courseId,
      'title': title,
      'content': content,
      'channels': jsonEncode(channels),
      'timestamp': timestamp,
    };
  }
}
