/// Kullanıcı rolleri (10. hafta lab föyündeki enum ile aynı).
enum UserRole { sekreter, hoca, ogrenci }

extension UserRoleLabel on UserRole {
  /// Arayüzde gösterilecek Türkçe rol adı.
  String get label => switch (this) {
        UserRole.sekreter => 'Sekreter',
        UserRole.hoca => 'Akademisyen',
        UserRole.ogrenci => 'Öğrenci',
      };
}

/// Öğrencinin kayıt durumu (ÜBYS "durum / detay durum").
enum StudentStatus { aktif, kayitDondurdu, mezun, kayitSilindi }

extension StudentStatusX on StudentStatus {
  String get label => switch (this) {
        StudentStatus.aktif => 'Aktif',
        StudentStatus.kayitDondurdu => 'Kayıt dondurdu',
        StudentStatus.mezun => 'Mezun',
        StudentStatus.kayitSilindi => 'Kaydı silindi',
      };
}

/// Sistemdeki tüm kullanıcılar (sekreter, akademisyen, öğrenci) tek modelde
/// tutulur; [role] alanı hangi panelin açılacağını belirler.
class User {
  final String id;
  String name;
  String username;

  /// Şifrenin kendisi değil, kullanıcıya özel tuzlu PBKDF2 özeti saklanır
  /// (bkz. utils/security.dart). Boş ise henüz giriş bilgisi gönderilmedi.
  String passwordHash;
  UserRole role;
  String department;
  String email;

  /// Sadece öğrenciler için okul numarası.
  String? studentNo;

  /// Sadece akademisyenler için unvan (Prof. Dr., Doç. Dr. ...).
  String? title;

  /// Öğrencinin sınıfı (1-4). Personel için 0.
  int classYear;

  /// Öğrencinin danışman hocasının id'si.
  String? advisorId;

  /// Öğrenci kartı (yemekhane) bakiyesi, TL.
  double cardBalance;

  /// Giriş bilgilerinin e-posta ile gönderildiği zaman (ISO). null = gönderilmedi.
  String? credentialsSentAt;

  /// Geçici şifreyle ilk girişte yeni şifre belirlemek zorunlu.
  bool mustChangePassword;

  /// Art arda hatalı giriş sayısı ve hesabın kilitli kalacağı an (ISO).
  int failedLogins;
  String? lockedUntil;
  String? lastLoginAt;

  /// Öğrencinin kayıt durumu.
  StudentStatus status;

  /// Bugüne kadar kullanılan kayıt dondurma süresi (yarıyıl).
  int frozenTerms;

  /// Akademisyenin ofis (görüşme) saatleri — öğrenciler görür.
  String officeHours;

  /// İletişim bilgileri (kişinin kendisi düzenler). Kişisel veridir: yalnızca
  /// kendisi, Öğrenci İşleri ve öğrencinin danışmanı görür.
  String phone;
  String personalEmail;
  String address;
  String emergencyName;
  String emergencyPhone;

  /// Profil fotoğrafının son değiştiği an (ISO); null = fotoğraf yok.
  /// Fotoğrafın kendisi ayrı tutulur (getProfilePhoto), listeler hafif kalır.
  String? photoUpdatedAt;

  User({
    required this.id,
    required this.name,
    required this.username,
    required this.passwordHash,
    required this.role,
    this.department = 'Bilgisayar Mühendisliği',
    this.email = '',
    this.studentNo,
    this.title,
    this.classYear = 0,
    this.advisorId,
    this.cardBalance = 0,
    this.credentialsSentAt,
    this.mustChangePassword = false,
    this.failedLogins = 0,
    this.lockedUntil,
    this.lastLoginAt,
    this.status = StudentStatus.aktif,
    this.frozenTerms = 0,
    this.officeHours = '',
    this.phone = '',
    this.personalEmail = '',
    this.address = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.photoUpdatedAt,
  });

  bool get hasPhoto => photoUpdatedAt != null && photoUpdatedAt!.isNotEmpty;

  /// Hesap şu an kilitli mi?
  bool get isLocked {
    final until = lockedUntil == null ? null : DateTime.tryParse(lockedUntil!);
    return until != null && until.isAfter(DateTime.now());
  }

  bool get isStudent => role == UserRole.ogrenci;

  /// Unvan varsa ismin önüne ekler: "Doç. Dr. Zeynep Kaya".
  String get displayName =>
      (title == null || title!.isEmpty) ? name : '$title $name';

  /// Avatar için baş harfler: "Ali Çelik" -> "AÇ".
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    final first = parts.first[0];
    final last = parts.length > 1 ? parts.last[0] : '';
    return '$first$last'.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();
  }

  factory User.fromMap(Map<String, dynamic> map) {
    return User(
      id: map['id'] as String,
      name: map['name'] as String,
      username: map['username'] as String,
      passwordHash: (map['passwordHash'] as String?) ?? '',
      role: UserRole.values.firstWhere((e) => e.name == map['role']),
      department: (map['department'] as String?) ?? '',
      email: (map['email'] as String?) ?? '',
      studentNo: map['studentNo'] as String?,
      title: map['title'] as String?,
      classYear: (map['classYear'] as num?)?.toInt() ?? 0,
      advisorId: map['advisorId'] as String?,
      cardBalance: (map['cardBalance'] as num?)?.toDouble() ?? 0,
      credentialsSentAt: map['credentialsSentAt'] as String?,
      mustChangePassword:
          map['mustChangePassword'] == 1 || map['mustChangePassword'] == true,
      failedLogins: (map['failedLogins'] as num?)?.toInt() ?? 0,
      lockedUntil: map['lockedUntil'] as String?,
      lastLoginAt: map['lastLoginAt'] as String?,
      status: StudentStatus.values.firstWhere(
        (s) => s.name == map['status'],
        orElse: () => StudentStatus.aktif,
      ),
      frozenTerms: (map['frozenTerms'] as num?)?.toInt() ?? 0,
      officeHours: (map['officeHours'] as String?) ?? '',
      phone: (map['phone'] as String?) ?? '',
      personalEmail: (map['personalEmail'] as String?) ?? '',
      address: (map['address'] as String?) ?? '',
      emergencyName: (map['emergencyName'] as String?) ?? '',
      emergencyPhone: (map['emergencyPhone'] as String?) ?? '',
      photoUpdatedAt: map['photoUpdatedAt'] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'username': username,
      'passwordHash': passwordHash,
      'role': role.name,
      'department': department,
      'email': email,
      'studentNo': studentNo,
      'title': title,
      'classYear': classYear,
      'advisorId': advisorId,
      'cardBalance': cardBalance,
      'credentialsSentAt': credentialsSentAt,
      'mustChangePassword': mustChangePassword ? 1 : 0,
      'failedLogins': failedLogins,
      'lockedUntil': lockedUntil,
      'lastLoginAt': lastLoginAt,
      'status': status.name,
      'frozenTerms': frozenTerms,
      'officeHours': officeHours,
      'phone': phone,
      'personalEmail': personalEmail,
      'address': address,
      'emergencyName': emergencyName,
      'emergencyPhone': emergencyPhone,
      'photoUpdatedAt': photoUpdatedAt,
    };
  }
}
