/// Hoca ile öğrenci arasındaki mesaj (10. hafta lab föyündeki model).
class Message {
  final String id;
  final String senderId;
  final String senderName;
  final String receiverId;
  final String content;

  /// ISO-8601 biçiminde gönderim zamanı.
  final String timestamp;

  Message({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.receiverId,
    required this.content,
    required this.timestamp,
  });

  factory Message.fromMap(Map<String, dynamic> map) {
    return Message(
      id: map['id'] as String,
      senderId: map['senderId'] as String,
      senderName: map['senderName'] as String,
      receiverId: map['receiverId'] as String,
      content: map['content'] as String,
      timestamp: map['timestamp'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'senderId': senderId,
      'senderName': senderName,
      'receiverId': receiverId,
      'content': content,
      'timestamp': timestamp,
    };
  }
}
