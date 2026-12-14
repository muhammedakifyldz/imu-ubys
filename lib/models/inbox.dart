/// Uygulama içi bildirim (zil simgesi).
class AppNotification {
  final String id;
  final String userId;
  final String title;
  final String body;

  /// 'kayit', 'not', 'duyuru', 'mesaj', 'sinav', 'kart', 'danisman', 'genel'
  final String type;
  final String createdAt;
  bool isRead;

  AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.isRead = false,
  });

  factory AppNotification.fromMap(Map<String, dynamic> map) {
    return AppNotification(
      id: map['id'] as String,
      userId: map['userId'] as String,
      title: map['title'] as String,
      body: map['body'] as String,
      type: (map['type'] as String?) ?? 'genel',
      createdAt: map['createdAt'] as String,
      isRead: map['isRead'] == 1 || map['isRead'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'title': title,
      'body': body,
      'type': type,
      'createdAt': createdAt,
      'isRead': isRead ? 1 : 0,
    };
  }
}

/// Sistemin gönderdiği e-posta.
///
/// Harici bir posta sunucusu olmadan çalışabilmek için e-postalar "giden
/// kutusu" tablosuna yazılır; alıcı bunları uygulamadaki E-posta Kutusu'nda
/// görür. İstenirse mailto: ile cihazın e-posta uygulamasında da açılabilir.
class EmailMessage {
  final String id;
  final String? toUserId;
  final String toAddress;
  final String fromName;
  final String subject;
  final String body;

  /// 'giris', 'kayit', 'duyuru', 'istatistik', 'not', 'genel'
  final String category;
  final String createdAt;

  EmailMessage({
    required this.id,
    required this.toUserId,
    required this.toAddress,
    required this.fromName,
    required this.subject,
    required this.body,
    required this.category,
    required this.createdAt,
  });

  factory EmailMessage.fromMap(Map<String, dynamic> map) {
    return EmailMessage(
      id: map['id'] as String,
      toUserId: map['toUserId'] as String?,
      toAddress: map['toAddress'] as String,
      fromName: map['fromName'] as String,
      subject: map['subject'] as String,
      body: map['body'] as String,
      category: (map['category'] as String?) ?? 'genel',
      createdAt: map['createdAt'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'toUserId': toUserId,
      'toAddress': toAddress,
      'fromName': fromName,
      'subject': subject,
      'body': body,
      'category': category,
      'createdAt': createdAt,
    };
  }
}
