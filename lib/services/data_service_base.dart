import 'dart:convert';
import 'dart:math' show Random;

import 'package:meta/meta.dart';

import '../models/app_models.dart';
import '../utils/grade_calculator.dart';
import '../utils/graduation.dart';
import '../utils/helpers.dart';
import '../utils/registration_rules.dart';
import '../utils/security.dart';
import 'data_service.dart';

/// İş kurallarının TEK yeri (Template Method deseni).
///
/// Kontenjan yerleştirme, not hesaplama, bildirim ve e-posta gönderme gibi
/// kurallar burada bir kez yazılır. Alt sınıflar yalnızca verinin NEREDE
/// saklandığını bilen 5 temel işlemi uygular:
/// [openStore], [rows], [put], [putAll], [remove].
///
/// Güvenlik: her yazma işlemi oturumdaki kullanıcının rolünü ve sahipliğini
/// denetler ([_me], [_secretary], [_ownCourse] ...). Bir ekran hatası ya da
/// kötü niyetli bir istemci, servis katmanındaki bu kontrolleri aşamaz.
abstract class DataServiceBase implements IDataService {
  // ===================================================================
  // Depolama işlemleri — alt sınıflar uygular
  // ===================================================================

  @protected
  Future<void> openStore();

  /// [where] içindeki tüm alanların eşit olduğu satırlar (AND).
  @protected
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  });

  /// id'ye göre ekle ya da güncelle (upsert).
  @protected
  Future<void> put(String table, Map<String, dynamic> row);

  /// Toplu upsert (SQLite'ta tek batch / transaction).
  @protected
  Future<void> putAll(String table, List<Map<String, dynamic>> rows);

  @protected
  Future<void> remove(String table, Map<String, Object?> where);

  // ===================================================================
  // Başlatma
  // ===================================================================

  /// Depoyu açar. Uygulamada sabit/örnek veri YOKTUR: tüm veriler
  /// veritabanından gelir (demo verisi database/seed.sql ile yüklenir).
  @override
  Future<void> init() => openStore();

  String get _now => DateTime.now().toIso8601String();

  // ===================================================================
  // Oturum, yetki ve işlem kaydı
  // ===================================================================

  static const int maxLoginAttempts = 5;
  static const Duration lockDuration = Duration(minutes: 10);
  static const String _genericLoginError = 'Kullanıcı adı veya şifre hatalı.';

  User? _session;

  @override
  User? get sessionUser => _session == null ? null : _redact(_session!);

  User _me() {
    final u = _session;
    if (u == null) throw const AccessDenied('Oturum açılmamış.');
    return u;
  }

  User _secretary() {
    final me = _me();
    if (me.role != UserRole.sekreter) {
      throw const AccessDenied('Bu işlem yalnızca Öğrenci İşleri içindir.');
    }
    return me;
  }

  void _selfOrSecretary(String userId) {
    final me = _me();
    if (me.id != userId && me.role != UserRole.sekreter) {
      throw const AccessDenied('Başka bir kullanıcı adına işlem yapılamaz.');
    }
  }

  /// Hoca yalnızca kendi dersinde işlem yapabilir (sekreter tüm derslerde).
  Future<Course> _ownCourse(String courseId) async {
    final course = (await _courseMap())[courseId];
    if (course == null) throw StateError('Ders bulunamadı.');
    final me = _me();
    if (me.role == UserRole.sekreter) return course;
    if (me.role == UserRole.hoca && course.teacherId == me.id) return course;
    throw AccessDenied('${course.code} dersi size ait değil.');
  }

  /// Öğrencinin danışmanı (ya da sekreter) mı?
  Future<User> _advisorOf(String studentId) async {
    final student = await _rawUser(studentId);
    if (student == null) throw StateError('Öğrenci bulunamadı.');
    final me = _me();
    if (me.role == UserRole.sekreter ||
        (me.role == UserRole.hoca && student.advisorId == me.id)) {
      return student;
    }
    throw const AccessDenied('Bu öğrencinin danışmanı değilsiniz.');
  }

  Future<void> _audit(String action, String detail, {User? actor}) {
    final u = actor ?? _session;
    return put(
      'audit_log',
      AuditEntry(
        id: Helpers.newId('log'),
        at: _now,
        userId: u?.id,
        userName: u?.displayName ?? '-',
        role: u?.role.label ?? '-',
        action: action,
        detail: detail,
      ).toMap(),
    );
  }

  @override
  Future<LoginResult> authenticate(String username, String password) async {
    final uname = username.trim().toLowerCase();
    if (uname.isEmpty || password.isEmpty) {
      return const LoginResult.fail(_genericLoginError);
    }
    final user = await _rawUserByUsername(uname);
    if (user == null) {
      await _audit('giris_hata', 'Bilinmeyen kullanıcı adı: $uname');
      return const LoginResult.fail(_genericLoginError);
    }
    if (user.isLocked) {
      await _audit('giris_hata', 'Kilitli hesaba giriş denemesi', actor: user);
      return LoginResult.fail(
        'Hesabınız art arda hatalı denemeler nedeniyle '
        '${Helpers.timeOf(DateTime.parse(user.lockedUntil!))} saatine kadar '
        'kilitlendi. Öğrenci İşleri kilidi açabilir.',
      );
    }
    // Şifresi henüz gönderilmemiş hesap da aynı genel mesajı alır: dışarıdan
    // bakan biri hangi kullanıcı adlarının var olduğunu öğrenemez.
    if (user.passwordHash.isEmpty || !Security.verify(password, user.passwordHash)) {
      if (user.passwordHash.isNotEmpty) {
        user.failedLogins++;
        if (user.failedLogins >= maxLoginAttempts) {
          user
            ..failedLogins = 0
            ..lockedUntil = DateTime.now().add(lockDuration).toIso8601String();
          await put('users', user.toMap());
          await _audit('hesap_kilit',
              '$maxLoginAttempts hatalı deneme: hesap ${lockDuration.inMinutes} dk kilitlendi',
              actor: user);
          return LoginResult.fail(
            '$maxLoginAttempts kez hatalı şifre girildi. Hesabınız '
            '${lockDuration.inMinutes} dakika kilitlendi.',
          );
        }
        await put('users', user.toMap());
      }
      await _audit('giris_hata', 'Hatalı şifre', actor: user);
      return const LoginResult.fail(_genericLoginError);
    }
    if (user.isStudent && user.status == StudentStatus.kayitSilindi) {
      await _audit('giris_hata', 'Kaydı silinmiş öğrenci', actor: user);
      return const LoginResult.fail(
          'Kaydınız silindiği için sisteme giriş yapamazsınız.');
    }
    return _startSession(user, 'Başarılı giriş');
  }

  Future<LoginResult> _startSession(User user, String detail) async {
    user
      ..failedLogins = 0
      ..lockedUntil = null
      ..lastLoginAt = _now;
    await put('users', user.toMap());
    _session = user;
    await _audit('giris', detail);
    return LoginResult.ok(_redact(user));
  }

  // ===================================================================
  // Demo girişi (sunum için)
  // ===================================================================

  /// Şifresiz demo girişine izin var mı? Sunucu `--demo-kapali` ile
  /// başlatılırsa false olur ve giriş ekranındaki demo düğmeleri çalışmaz.
  bool demoLoginEnabled = true;

  @override
  Future<List<DemoAccount>> getDemoAccounts() async {
    if (!demoLoginEnabled) return const [];
    final result = <DemoAccount>[];
    for (final row in await rows('demo_accounts')) {
      final user = await _rawUser(row['id'] as String);
      if (user == null) continue;
      // Oturum açılmadan görülebilir: yalnızca ad, kullanıcı adı ve rol.
      result.add(DemoAccount(
        userId: user.id,
        username: user.username,
        name: user.displayName,
        role: user.role,
        label: row['label'] as String,
        position: (row['position'] as num?)?.toInt() ?? 0,
      ));
    }
    return result..sort((a, b) => a.position.compareTo(b.position));
  }

  @override
  Future<LoginResult> demoLogin(String userId) async {
    if (!demoLoginEnabled) {
      return const LoginResult.fail('Demo girişi bu sunucuda kapalı.');
    }
    // Yalnızca veritabanında demo olarak işaretlenmiş hesaplar.
    if ((await rows('demo_accounts', where: {'id': userId})).isEmpty) {
      return const LoginResult.fail('Bu hesap demo hesabı değil.');
    }
    final user = await _rawUser(userId);
    if (user == null) return const LoginResult.fail('Demo hesabı bulunamadı.');
    if (user.isStudent && user.status == StudentStatus.kayitSilindi) {
      return const LoginResult.fail(
          'Kaydınız silindiği için sisteme giriş yapamazsınız.');
    }
    return _startSession(user, 'Demo girişi');
  }

  @override
  void endSession({String reason = 'Çıkış'}) {
    final u = _session;
    if (u == null) return;
    _audit('cikis', reason, actor: u);
    _session = null;
  }

  @override
  Future<void> changePassword(String oldPassword, String newPassword) async {
    final me = await _rawUser(_me().id);
    if (me == null) throw StateError('Kullanıcı bulunamadı.');
    if (!Security.verify(oldPassword, me.passwordHash)) {
      await _audit('sifre_hata', 'Şifre değiştirme: mevcut şifre hatalı');
      throw StateError('Mevcut şifre hatalı.');
    }
    final policy = Security.policyError(newPassword, username: me.username);
    if (policy != null) throw StateError(policy);
    if (oldPassword == newPassword) {
      throw StateError('Yeni şifre eskisiyle aynı olamaz.');
    }
    me
      ..passwordHash = Security.hashPassword(newPassword)
      ..mustChangePassword = false;
    await put('users', me.toMap());
    _session = me;
    await _audit('sifre', 'Şifre değiştirildi');
  }

  @override
  Future<void> updateOfficeHours(String text) async {
    final me = await _rawUser(_me().id);
    if (me == null || me.role != UserRole.hoca) {
      throw const AccessDenied('Ofis saatleri yalnızca akademisyenler içindir.');
    }
    if (text.length > 200) throw StateError('En fazla 200 karakter.');
    me.officeHours = text.trim();
    await put('users', me.toMap());
    _session = me;
  }

  /// Türkiye telefon numarası: "0532 123 45 67" biçimine çevirir; boş ise
  /// boş döner, geçersizse StateError.
  static String normalizePhone(String raw, {String label = 'Telefon'}) {
    final t = raw.trim();
    if (t.isEmpty) return '';
    var d = t.replaceAll(RegExp(r'[\s().-]'), '');
    if (d.startsWith('+')) d = d.substring(1);
    if (!RegExp(r'^\d+$').hasMatch(d)) {
      throw StateError('$label yalnızca rakam içermeli.');
    }
    if (d.length == 12 && d.startsWith('90')) d = d.substring(2);
    if (d.length == 10 && !d.startsWith('0')) d = '0$d';
    if (!RegExp(r'^0[2-5]\d{9}$').hasMatch(d)) {
      throw StateError('$label geçersiz (ör. 0532 123 45 67).');
    }
    return '${d.substring(0, 4)} ${d.substring(4, 7)} ${d.substring(7, 9)} ${d.substring(9)}';
  }

  @override
  Future<User> updateContactInfo(
    String userId, {
    required String phone,
    required String personalEmail,
    required String address,
    required String emergencyName,
    required String emergencyPhone,
  }) async {
    _selfOrSecretary(userId);
    final user = await _rawUser(userId);
    if (user == null) throw StateError('Kullanıcı bulunamadı.');
    final mail = personalEmail.trim();
    if (mail.isNotEmpty &&
        (mail.length > 160 || !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(mail))) {
      throw StateError('Kişisel e-posta adresi geçersiz.');
    }
    final addr = address.trim();
    if (addr.length > 300) throw StateError('Adres en fazla 300 karakter olabilir.');
    final eName = emergencyName.trim();
    if (eName.length > 120) throw StateError('Yakın adı en fazla 120 karakter olabilir.');
    final p = normalizePhone(phone);
    final ep = normalizePhone(emergencyPhone, label: 'Acil durum telefonu');
    if ((eName.isEmpty) != (ep.isEmpty)) {
      throw StateError('Acil durumda aranacak kişinin adını ve telefonunu birlikte girin.');
    }
    final changed = <String>[
      if (user.phone != p) 'telefon',
      if (user.personalEmail != mail) 'kişisel e-posta',
      if (user.address != addr) 'adres',
      if (user.emergencyName != eName || user.emergencyPhone != ep) 'acil durum kişisi',
    ];
    user
      ..phone = p
      ..personalEmail = mail
      ..address = addr
      ..emergencyName = eName
      ..emergencyPhone = ep;
    if (changed.isNotEmpty) {
      await put('users', user.toMap());
      // Değerler kişisel veri olduğu için kayda yalnızca alan adları yazılır.
      await _audit('iletisim_guncelle', '${user.displayName}: ${changed.join(', ')}');
    }
    if (_session?.id == user.id) _session = user;
    return _redact(user);
  }

  static const int maxPhotoBytes = 512 * 1024;

  @override
  Future<User> setProfilePhoto(String userId, String? imageBase64) async {
    _selfOrSecretary(userId);
    final user = await _rawUser(userId);
    if (user == null) throw StateError('Kullanıcı bulunamadı.');
    if (imageBase64 == null || imageBase64.isEmpty) {
      await remove('user_photos', {'id': userId});
      user.photoUpdatedAt = null;
    } else {
      final List<int> bytes;
      try {
        bytes = base64Decode(imageBase64);
      } on FormatException {
        throw StateError('Fotoğraf okunamadı.');
      }
      if (bytes.length > maxPhotoBytes) {
        throw StateError('Fotoğraf en fazla 512 KB olabilir.');
      }
      final jpeg = bytes.length > 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF;
      final png = bytes.length > 8 &&
          bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4E && bytes[3] == 0x47;
      if (!jpeg && !png) throw StateError('Yalnızca JPEG veya PNG fotoğraf yüklenebilir.');
      user.photoUpdatedAt = _now;
      await put('user_photos', {
        'id': userId,
        'image': imageBase64,
        'updatedAt': user.photoUpdatedAt,
      });
    }
    await put('users', user.toMap());
    await _audit(user.hasPhoto ? 'foto_yukle' : 'foto_kaldir', user.displayName);
    if (_session?.id == user.id) _session = user;
    return _redact(user);
  }

  @override
  Future<String?> getProfilePhoto(String userId) async {
    final me = _me();
    final user = await _rawUser(userId);
    if (user == null || !user.hasPhoto) return null;
    if (user.role == UserRole.ogrenci && me.role == UserRole.ogrenci && me.id != userId) {
      throw const AccessDenied('Başka bir öğrencinin fotoğrafı görüntülenemez.');
    }
    final r = await rows('user_photos', where: {'id': userId});
    return r.isEmpty ? null : r.first['image'] as String?;
  }

  @override
  Future<void> unlockUser(String userId) async {
    _secretary();
    final u = await _rawUser(userId);
    if (u == null) return;
    u
      ..failedLogins = 0
      ..lockedUntil = null;
    await put('users', u.toMap());
    await _audit('kilit_ac', '${u.displayName} hesabının kilidi açıldı');
  }

  @override
  Future<void> setStudentStatus(
    String studentId,
    StudentStatus status, {
    String note = '',
  }) async {
    _secretary();
    final s = await _rawUser(studentId);
    if (s == null || !s.isStudent) throw StateError('Öğrenci bulunamadı.');
    if (status == StudentStatus.mezun) {
      final check = GraduationCheck.of(
        await _rawEnrollments(studentId: studentId),
        await _courseMap(),
      );
      if (!check.eligible) {
        throw StateError('Mezuniyet şartları sağlanmıyor: '
            '${check.problems.join('; ')}');
      }
    }
    final settings = await getSettings();
    if (status == StudentStatus.kayitSilindi ||
        status == StudentStatus.kayitDondurdu) {
      await _closeCurrentEnrollments(studentId, settings.term, status.label);
    }
    final old = s.status;
    s.status = status;
    await put('users', s.toMap());
    await _audit('ogrenci_durum',
        '${s.name} (${s.studentNo}): ${old.label} » ${status.label}'
        '${note.isEmpty ? '' : ' — $note'}');
    await _notify(s.id, 'Öğrenci durumunuz güncellendi',
        'Yeni durum: ${status.label}. $note', 'kayit');
  }

  Future<void> _closeCurrentEnrollments(
    String studentId,
    String term,
    String reason,
  ) async {
    final changed = <Map<String, dynamic>>[];
    for (final e in await _rawEnrollments(studentId: studentId)) {
      if (e.term == term && (e.status.isActive || e.status.isPending)) {
        e
          ..status = EnrollmentStatus.birakildi
          ..statusNote = reason;
        changed.add(e.toMap());
      }
    }
    await putAll('enrollments', changed);
  }

  @override
  Future<List<AuditEntry>> getAuditLog() async {
    _secretary();
    final r = await rows('audit_log');
    return r.map(AuditEntry.fromMap).toList()
      ..sort((a, b) => b.at.compareTo(a.at));
  }

  // ===================================================================
  // Ayarlar
  // ===================================================================

  @override
  Future<SystemSettings> getSettings() async {
    _me();
    final r = await rows('settings', where: {'id': 'system'});
    return r.isEmpty ? SystemSettings() : SystemSettings.fromMap(r.first);
  }

  @override
  Future<void> saveSettings(SystemSettings settings) async {
    _secretary();
    if (settings.mealPrice < 0 || settings.mealPrice > 1000) {
      throw StateError('Yemek ücreti 0 - 1000 ₺ arasında olmalı.');
    }
    if (settings.upperMinGano < 0 || settings.upperMinGano > 4) {
      throw StateError('GANO şartı 0 - 4 arasında olmalı.');
    }
    if (DateTime.tryParse(settings.termStart) == null) {
      throw StateError('Dönem başlangıç tarihi geçersiz.');
    }
    final old = await getSettings();
    await put('settings', settings.toMap());
    final changes = <String>[
      if (old.phase != settings.phase)
        'Kayıt: ${old.phase.label} » ${settings.phase.label}',
      if (old.gradePhase != settings.gradePhase)
        'Not girişi: ${old.gradePhase.short} » ${settings.gradePhase.short}',
      if (old.upperMinGano != settings.upperMinGano)
        'Üstten GANO: ${settings.upperMinGano}',
      if (old.mealPrice != settings.mealPrice)
        'Yemek: ${Helpers.money(settings.mealPrice)}',
      if (old.enforceFinalWeight != settings.enforceFinalWeight)
        'Final %40-60 kuralı: ${settings.enforceFinalWeight ? 'açık' : 'kapalı'}',
      if (old.termStart != settings.termStart)
        'Dönem başı: ${settings.termStart}',
    ];
    if (changes.isNotEmpty) await _audit('ayar', changes.join(' • '));
    if (old.gradePhase != settings.gradePhase) {
      for (final t in await _rawUsers(role: UserRole.hoca)) {
        await _notify(t.id, 'Not giriş dönemi değişti',
            'Öğrenci İşleri not girişini "${settings.gradePhase.label}" '
                'olarak ayarladı.',
            'not');
      }
    }
  }

  // ===================================================================
  // Kullanıcılar
  // ===================================================================

  static final RegExp _usernamePattern = RegExp(r'^[a-z0-9._-]{3,32}$');
  static final RegExp _emailPattern =
      RegExp(r'^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$');

  // --- Ham okuma: yalnızca servis içinde (şifre özeti dahil) ---
  Future<List<User>> _rawUsers({UserRole? role}) async {
    final r = await rows(
      'users',
      where: role == null ? const {} : {'role': role.name},
    );
    return r.map(User.fromMap).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  Future<User?> _rawUser(String id) async {
    final r = await rows('users', where: {'id': id});
    return r.isEmpty ? null : User.fromMap(r.first);
  }

  Future<User?> _rawUserByUsername(String username) async {
    final r = await rows('users', where: {'username': username});
    return r.isEmpty ? null : User.fromMap(r.first);
  }

  /// Dışarıya verilen kullanıcı kopyası: şifre özeti ASLA servisten çıkmaz
  /// (yalnızca "tanımlı mı" bilgisi kalır). Kart bakiyesi, giriş ve kilit
  /// bilgisi yalnızca kişinin kendisine ve Öğrenci İşleri'ne görünür.
  User _redact(User u) {
    final copy = User.fromMap(u.toMap())
      ..passwordHash = u.passwordHash.isEmpty ? '' : passwordMask;
    final me = _session;
    final privileged =
        me != null && (me.id == u.id || me.role == UserRole.sekreter);
    if (!privileged) {
      copy
        ..cardBalance = 0
        ..failedLogins = 0
        ..lockedUntil = null
        ..lastLoginAt = null;
      // İletişim bilgisi kişisel veridir; öğrencinin danışmanı da görür.
      final isAdvisor = me != null && u.advisorId != null && u.advisorId == me.id;
      if (!isAdvisor) {
        copy
          ..phone = ''
          ..personalEmail = ''
          ..address = ''
          ..emergencyName = ''
          ..emergencyPhone = '';
      }
    }
    return copy;
  }

  /// Şifresi tanımlı hesaplarda passwordHash yerine görünen değer.
  static const String passwordMask = '••••••';

  @override
  Future<List<User>> getUsers({UserRole? role}) async {
    // Sunucuda bu liste ağa açıktır: oturumsuz kimse kişi listesini çekemez.
    _me();
    return (await _rawUsers(role: role)).map(_redact).toList();
  }

  @override
  Future<User?> getUser(String id) async {
    _me();
    final u = await _rawUser(id);
    return u == null ? null : _redact(u);
  }

  @override
  Future<User?> getUserByUsername(String username) async {
    _me();
    final u = await _rawUserByUsername(username);
    return u == null ? null : _redact(u);
  }

  void _validateUser(User user) {
    if (user.name.trim().length < 3) throw StateError('Ad soyad giriniz.');
    if (!_usernamePattern.hasMatch(user.username)) {
      throw StateError('Kullanıcı adı 3-32 karakter olmalı; yalnızca küçük '
          'harf, rakam, nokta, alt çizgi ve tire içerebilir.');
    }
    if (user.email.isNotEmpty && !_emailPattern.hasMatch(user.email)) {
      throw StateError('E-posta adresi geçersiz: ${user.email}');
    }
  }

  @override
  Future<void> addUser(User user) async {
    final me = _secretary();
    _validateUser(user);
    final sameName = await _rawUserByUsername(user.username);
    if (sameName != null && sameName.id != user.id) {
      throw StateError('"${user.username}" kullanıcı adı zaten kayıtlı.');
    }
    final stored = await _rawUser(user.id);
    if (stored != null) {
      // Şifre ve kilit bilgisi bu yoldan DEĞİŞTİRİLEMEZ (yalnızca şifre
      // gönderme / şifre değiştirme / kilit açma işlemleriyle).
      user
        ..passwordHash = stored.passwordHash
        ..mustChangePassword = stored.mustChangePassword
        ..failedLogins = stored.failedLogins
        ..lockedUntil = stored.lockedUntil
        ..lastLoginAt = stored.lastLoginAt
        ..credentialsSentAt = stored.credentialsSentAt
        ..cardBalance = stored.cardBalance
        ..photoUpdatedAt = stored.photoUpdatedAt;
      if (stored.id == me.id && user.role != stored.role) {
        throw const AccessDenied('Kendi rolünüzü değiştiremezsiniz.');
      }
    } else {
      user.passwordHash = '';
    }
    await put('users', user.toMap());
    await _audit(stored == null ? 'kullanici_ekle' : 'kullanici_guncelle',
        '${user.role.label}: ${user.displayName} (${user.username})');
  }

  @override
  Future<void> updateUser(User user) => addUser(user);

  @override
  Future<void> deleteUser(String id) async {
    final me = _secretary();
    if (id == me.id) throw StateError('Kendi hesabınızı silemezsiniz.');
    final user = await _rawUser(id);
    if (user == null) return;
    if (user.role == UserRole.hoca) {
      final courses = await getCourses(teacherId: id);
      if (courses.isNotEmpty) {
        throw StateError('Bu akademisyene atanmış dersler var: '
            '${courses.map((c) => c.code).join(', ')}. Önce dersleri '
            'başka öğretim elemanına atayın.');
      }
    }
    if (user.isStudent &&
        (await _rawEnrollments(studentId: id))
            .any((e) => e.status == EnrollmentStatus.tamamlandi)) {
      throw StateError('Not geçmişi olan öğrenci silinemez; durumunu '
          '"Kaydı silindi" yapın (transkript korunur).');
    }
    await remove('users', {'id': id});
    await remove('enrollments', {'studentId': id});
    await _audit('kullanici_sil', '${user.displayName} (${user.username})');
  }

  @override
  Future<int> importUsers(List<User> users) async {
    _secretary();
    final existing = await _rawUsers();
    final ids = existing.map((u) => u.id).toSet();
    final usernames = existing.map((u) => u.username).toSet();
    final numbers = existing.map((u) => u.studentNo).whereType<String>().toSet();
    final fresh = <Map<String, dynamic>>[];
    for (final u in users) {
      // Veri setinden yalnızca ÖĞRENCİ eklenebilir; şifre sonradan gönderilir.
      u
        ..role = UserRole.ogrenci
        ..passwordHash = ''
        ..mustChangePassword = false;
      try {
        _validateUser(u);
      } on StateError {
        continue;
      }
      // Var olan bir hesabın üzerine yazılamaz (ör. id = sekreter).
      if (ids.contains(u.id) || usernames.contains(u.username)) continue;
      if (u.studentNo != null && numbers.contains(u.studentNo)) continue;
      ids.add(u.id);
      usernames.add(u.username);
      if (u.studentNo != null) numbers.add(u.studentNo!);
      fresh.add(u.toMap());
    }
    await putAll('users', fresh);
    await _audit('ice_aktar', '${fresh.length} öğrenci içe aktarıldı');
    return fresh.length;
  }

  @override
  Future<List<IssuedCredential>> issueCredentials(
    List<String> userIds, {
    required String senderName,
  }) async {
    final me = _secretary();
    final issued = <IssuedCredential>[];
    final emails = <EmailMessage>[];
    for (final id in userIds) {
      final user = await _rawUser(id);
      if (user == null) continue;
      final password = Helpers.generatePassword();
      user
        ..passwordHash = Security.hashPassword(password)
        ..mustChangePassword = true
        ..failedLogins = 0
        ..lockedUntil = null
        ..credentialsSentAt = _now;
      await put('users', user.toMap());
      issued.add(IssuedCredential(user, password));
      emails.add(EmailMessage(
        id: Helpers.newId('mail'),
        toUserId: user.id,
        toAddress: user.email,
        fromName: me.displayName,
        subject: 'İMÜ ÜBYS giriş bilgileriniz',
        body: 'Sayın ${user.name},\n\n'
            'Üniversite Bilgi Yönetim Sistemi hesabınız oluşturulmuştur.\n\n'
            'Kullanıcı adı: ${user.username}\n'
            'Geçici şifre: $password\n\n'
            'İlk girişte yeni bir şifre belirlemeniz istenecektir. '
            'Şifrenizi kimseyle paylaşmayınız; Öğrenci İşleri sizden asla '
            'şifrenizi istemez.\n\n'
            'Öğrenci İşleri — ${me.displayName}',
        category: 'giris',
        createdAt: _now,
      ));
    }
    await putAll('emails', emails.map((e) => e.toMap()).toList());
    // Log'a şifre YAZILMAZ, yalnızca kime gönderildiği.
    await _audit('sifre_gonder',
        '${issued.length} kullanıcıya geçici şifre gönderildi: '
        '${issued.map((c) => c.user.username).join(', ')}');
    return issued;
  }

  // ===================================================================
  // Derslikler
  // ===================================================================

  @override
  Future<List<Classroom>> getClassrooms() async {
    _me();
    final r = await rows('classrooms');
    return r.map(Classroom.fromMap).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
  }

  @override
  Future<void> saveClassroom(Classroom classroom) async {
    _secretary();
    if (classroom.name.trim().isEmpty) throw StateError('Derslik adı giriniz.');
    if (classroom.capacity < 1 || classroom.capacity > 1000) {
      throw StateError('Kapasite 1 - 1000 arasında olmalı.');
    }
    final tooBig = (await rows('courses', where: {'classroomId': classroom.id}))
        .map(Course.fromMap)
        .where((c) => c.quota > classroom.capacity)
        .toList();
    if (tooBig.isNotEmpty) {
      throw StateError('Kapasite, bu derslikteki derslerin kontenjanından '
          'küçük olamaz: ${tooBig.map((c) => '${c.code} (${c.quota})').join(', ')}');
    }
    await put('classrooms', classroom.toMap());
    await _audit('derslik', '${classroom.name} kaydedildi (${classroom.capacity} kişi)');
  }

  @override
  Future<void> deleteClassroom(String id) async {
    _secretary();
    final used = await rows('courses', where: {'classroomId': id});
    if (used.isNotEmpty) {
      throw StateError('Bu derslikte ders planlanmış; önce dersleri taşıyın.');
    }
    await remove('classrooms', {'id': id});
    await _audit('derslik_sil', id);
  }

  // ===================================================================
  // Dersler
  // ===================================================================

  @override
  Future<List<Course>> getCourses({String? teacherId}) async {
    _me();
    final r = await rows(
      'courses',
      where: teacherId == null ? const {} : {'teacherId': teacherId},
    );
    return r.map(Course.fromMap).toList()
      ..sort((a, b) => a.code.compareTo(b.code));
  }

  @override
  Future<void> addCourse(Course course) async {
    _secretary();
    if (course.code.trim().isEmpty || course.name.trim().isEmpty) {
      throw StateError('Ders kodu ve adı giriniz.');
    }
    if (course.day < 1 || course.day > 5) throw StateError('Gün geçersiz.');
    final start = Helpers.minutesOf(course.startTime);
    final end = Helpers.minutesOf(course.endTime);
    if (start == null || end == null || start >= end) {
      throw StateError('Başlangıç saati bitişten önce olmalı.');
    }
    final teacher = await _rawUser(course.teacherId);
    if (teacher == null || teacher.role != UserRole.hoca) {
      throw StateError('Öğretim elemanı bulunamadı.');
    }
    final rooms = {for (final r in await getClassrooms()) r.id: r};
    final room = rooms[course.classroomId];
    if (room == null) throw StateError('Derslik bulunamadı.');
    if (course.quota < 1 || course.quota > room.capacity) {
      throw StateError('Kontenjan 1 ile derslik kapasitesi (${room.capacity}) '
          'arasında olmalı.');
    }
    final all = await getCourses();
    if (all.any((c) =>
        c.id != course.id && c.code.toUpperCase() == course.code.toUpperCase())) {
      throw StateError('${course.code} kodlu ders zaten var.');
    }
    for (final other in all) {
      if (other.id == course.id || !RegistrationRules.overlaps(course, other)) {
        continue;
      }
      if (other.classroomId == course.classroomId) {
        throw StateError('Derslik çakışması: ${room.name} bu saatte '
            '${other.code} dersinde dolu.');
      }
      if (other.teacherId == course.teacherId) {
        throw StateError('Öğretim elemanı çakışması: ${teacher.displayName} '
            'bu saatte ${other.code} dersini veriyor.');
      }
    }
    final stored = all.where((c) => c.id == course.id).firstOrNull;
    if (stored != null && course.syllabus.isEmpty) {
      course.syllabus = stored.syllabus;
    }
    await put('courses', course.toMap());
    await _audit(stored == null ? 'ders_ekle' : 'ders_guncelle',
        '${course.fullName} • ${course.dayName} ${course.timeRange} • '
        '${room.name} • ${teacher.displayName} • kontenjan ${course.quota}');
  }

  @override
  Future<void> deleteCourse(String id) async {
    _secretary();
    final history = await _rawEnrollments(courseId: id);
    if (history.isNotEmpty) {
      throw StateError('Bu derse ait kayıt/not geçmişi (${history.length} '
          'kayıt) var; silinemez. Kontenjanı düşürebilir veya hocayı '
          'değiştirebilirsiniz.');
    }
    await remove('courses', {'id': id});
    await remove('grading', {'id': id});
    await remove('attendance', {'courseId': id});
    await remove('attendance_sessions', {'courseId': id});
    await _audit('ders_sil', id);
  }

  @override
  Future<void> saveSyllabus(String courseId, Syllabus syllabus) async {
    final course = await _ownCourse(courseId);
    if (syllabus.weekly.length > 16 || syllabus.outcomes.length > 20) {
      throw StateError('İzlence çok uzun.');
    }
    course.syllabus = syllabus.encode();
    await put('courses', course.toMap());
    await _audit('izlence', '${course.code} ders izlencesi güncellendi');
  }

  // ===================================================================
  // Ders kaydı: seçim, danışman onayı, yerleştirme, ekle-bırak
  // ===================================================================

  Future<List<Enrollment>> _rawEnrollments({
    String? studentId,
    String? courseId,
  }) async {
    final r = await rows('enrollments', where: {
      if (studentId != null) 'studentId': studentId,
      if (courseId != null) 'courseId': courseId,
    });
    return r.map(Enrollment.fromMap).toList();
  }

  /// Rol bazlı görünürlük:
  /// * Öğrenci İşleri: tüm kayıtlar.
  /// * Akademisyen: kendi derslerinin kayıtları + danışmanı olduğu
  ///   öğrencilerin kayıtları.
  /// * Öğrenci: yalnızca kendi kayıtları.
  /// Dersin hocası ve Öğrenci İşleri dışındakiler İLAN EDİLMEMİŞ notları
  /// göremez; harf notu da ders sonuçlandırılana kadar gizlidir.
  @override
  Future<List<Enrollment>> getEnrollments({
    String? studentId,
    String? courseId,
  }) async {
    final me = _me();
    final list = await _rawEnrollments(studentId: studentId, courseId: courseId);
    if (me.role == UserRole.sekreter) return list;
    final courses = await _courseMap();
    final advisees = me.role == UserRole.hoca
        ? (await _rawUsers(role: UserRole.ogrenci))
            .where((u) => u.advisorId == me.id)
            .map((u) => u.id)
            .toSet()
        : const <String>{};
    final schemes = <String, GradingScheme>{};
    final out = <Enrollment>[];
    for (final e in list) {
      final ownCourse =
          me.role == UserRole.hoca && courses[e.courseId]?.teacherId == me.id;
      final visible = me.role == UserRole.ogrenci
          ? e.studentId == me.id
          : ownCourse || advisees.contains(e.studentId);
      if (!visible) continue;
      if (ownCourse || e.status == EnrollmentStatus.tamamlandi) {
        out.add(e);
        continue;
      }
      final scheme = schemes[e.courseId] ??= await getGradingScheme(e.courseId);
      out.add(await _publishedView(e, scheme, courses[e.courseId]));
    }
    return out;
  }

  /// Kaydın, öğrencinin görmesine izin verilen hali: yalnızca ilan edilmiş
  /// sınav notları; harf notu ancak sonuçlandırmadan sonra.
  Future<Enrollment> _publishedView(
    Enrollment e,
    GradingScheme scheme,
    Course? course,
  ) async {
    bool shown(String id) => id == GradingScheme.butunlemeId
        ? scheme.publishedComponents.containsKey(id)
        : scheme.isPublished(id);
    final visible = {
      for (final s in e.scores.entries)
        if (shown(s.key)) s.key: s.value,
    };
    final hidden = visible.length != e.scores.length;
    e.scores = visible;
    if (!scheme.published) {
      e
        ..average = null
        ..letterGrade = null
        ..resultNote = null;
    } else if (hidden) {
      // Ör. bütünleme notu girildi ama henüz ilan edilmedi: harf notu
      // ilan edilmiş notlarla yeniden hesaplanır.
      final absences = (await _rawAttendance(courseId: e.courseId, studentId: e.studentId))
          .where((a) => !a.isPresent)
          .length;
      final r = GradeCalculator.evaluate(
        scheme,
        visible,
        absences: absences,
        maxAbsence: Helpers.maxAbsenceFor(course?.practical ?? false),
      );
      e
        ..average = r.average
        ..letterGrade = r.letter
        ..resultNote = r.note;
    }
    return e;
  }

  @override
  Future<Map<String, int>> getCourseLoad() async {
    _me();
    final term = (await getSettings()).term;
    final counts = <String, int>{};
    for (final e in await _rawEnrollments()) {
      if (e.term == term && e.status.isActive) {
        counts[e.courseId] = (counts[e.courseId] ?? 0) + 1;
      }
    }
    return counts;
  }

  @override
  Future<void> addEnrollment(Enrollment enrollment) async {
    _secretary();
    await put('enrollments', enrollment.toMap());
    await _audit('kayit_ekle',
        '${enrollment.studentId} » ${enrollment.courseId} (${enrollment.status.label})');
  }

  Future<Map<String, Course>> _courseMap() async =>
      {for (final c in await getCourses()) c.id: c};

  double _ganoOf(List<Enrollment> history, Map<String, Course> courses) =>
      GradeCalculator.ganoFromHistory(history, courses);

  @override
  Future<TermRegistration> getRegistration(String studentId) async {
    final me = _me();
    if (me.role == UserRole.ogrenci && me.id != studentId) {
      throw const AccessDenied('Başka bir öğrencinin kaydı görüntülenemez.');
    }
    final settings = await getSettings();
    final r = await rows('registrations',
        where: {'id': TermRegistration.makeId(settings.term, studentId)});
    return r.isEmpty
        ? TermRegistration(studentId: studentId, term: settings.term)
        : TermRegistration.fromMap(r.first);
  }

  @override
  Future<List<TermRegistration>> getRegistrations() async {
    if (_me().role == UserRole.ogrenci) {
      throw const AccessDenied('Bu liste yalnızca personel içindir.');
    }
    final settings = await getSettings();
    final r = await rows('registrations', where: {'term': settings.term});
    return r.map(TermRegistration.fromMap).toList();
  }

  @override
  Future<String?> selectCourse(String studentId, String courseId) async {
    _selfOrSecretary(studentId);
    final settings = await getSettings();
    if (settings.phase == RegistrationPhase.kapali) {
      return 'Kayıt dönemi kapalı.';
    }
    final student = await _rawUser(studentId);
    final courses = await _courseMap();
    final course = courses[courseId];
    if (student == null || course == null) return 'Ders bulunamadı.';
    if (student.status != StudentStatus.aktif) {
      return 'Öğrenci durumunuz (${student.status.label}) ders kaydına uygun değil.';
    }
    if (settings.phase == RegistrationPhase.dersSecimi) {
      final reg = await getRegistration(studentId);
      if (!reg.stage.studentCanEdit) {
        return 'Ders kaydınız "${reg.stage.label}" aşamasında; değişiklik için '
            'danışmanınızla görüşün.';
      }
    }

    final all = await _rawEnrollments(studentId: studentId);
    final current = all
        .where((e) =>
            e.term == settings.term &&
            (e.status.isActive || e.status.isPending))
        .toList();
    if (current.any((e) => e.courseId == courseId)) {
      return 'Bu ders zaten listenizde.';
    }

    final category = RegistrationRules.categorize(course, student, all);
    if (category == CourseCategory.gecildi) {
      return 'Bu dersi daha önce başarıyla tamamladınız.';
    }
    final gano = _ganoOf(all, courses);
    if (category == CourseCategory.ustten) {
      // İMÜ Lisans Yönetmeliği, ders yükü maddesi.
      if (student.classYear <= 1) {
        return 'Birinci ve ikinci yarıyılda üst yarıyıllardan ders alınamaz.';
      }
      if (gano < settings.upperMinGano) {
        return 'Üstten ders için AGNO en az '
            '${settings.upperMinGano.toStringAsFixed(2)} olmalı '
            '(sizin: ${gano.toStringAsFixed(2)}).';
      }
      final failed =
          RegistrationRules.failedCourseIds(all).where(courses.containsKey);
      if (failed.isNotEmpty) {
        return 'FF/GR/DZ ile başarısız olduğunuz ders varken üstten ders '
            'alınamaz (${failed.map((id) => courses[id]!.code).join(', ')}).';
      }
      final upper = current
          .map((e) => courses[e.courseId])
          .whereType<Course>()
          .where((c) => c.classYear > student.classYear)
          .toList();
      final (maxEcts, maxCount) = RegistrationRules.upperLimit(gano);
      final upperEcts = upper.fold<int>(0, (s, c) => s + c.ects) + course.ects;
      if (upperEcts > maxEcts || upper.length + 1 > maxCount) {
        return 'Üstten en fazla $maxEcts AKTS ($maxCount ders) alınabilir '
            '(AGNO ${gano.toStringAsFixed(2)}).';
      }
    }

    final ects = current.fold<int>(
      0,
      (s, e) => s + (courses[e.courseId]?.ects ?? 0),
    );
    if (ects + course.ects > RegistrationRules.maxEctsPerTerm) {
      return 'AKTS sınırı aşılıyor: ${ects + course.ects} / '
          '${RegistrationRules.maxEctsPerTerm}.';
    }

    final clash = RegistrationRules.conflictWith(
      course,
      current.map((e) => courses[e.courseId]).whereType<Course>(),
    );
    if (clash != null) {
      return 'Saat çakışması: ${clash.code} '
          '(${clash.dayName} ${clash.timeRange}).';
    }

    final isAddDrop = settings.phase == RegistrationPhase.ekleBirak;
    if (isAddDrop) {
      final registered = (await _rawEnrollments(courseId: courseId))
          .where((e) => e.term == settings.term && e.status.isActive)
          .length;
      if (registered >= course.quota) {
        return 'Kontenjan dolu (${course.quota}/${course.quota}).';
      }
    }

    await put(
      'enrollments',
      Enrollment(
        id: Enrollment.makeId(settings.term, studentId, courseId),
        studentId: studentId,
        courseId: courseId,
        term: settings.term,
        status:
            isAddDrop ? EnrollmentStatus.ekleTalebi : EnrollmentStatus.secildi,
        statusNote: category.label,
      ).toMap(),
    );
    if (isAddDrop && student.advisorId != null) {
      await _notify(
        student.advisorId!,
        'Ekle-bırak talebi',
        '${student.name}, ${course.fullName} dersini eklemek istiyor.',
        'danisman',
      );
    }
    return null;
  }

  @override
  Future<String?> dropCourse(String enrollmentId) async {
    final settings = await getSettings();
    if (settings.phase == RegistrationPhase.kapali) {
      return 'Kayıt dönemi kapalı.';
    }
    final r = await rows('enrollments', where: {'id': enrollmentId});
    if (r.isEmpty) return 'Kayıt bulunamadı.';
    final e = Enrollment.fromMap(r.first);
    _selfOrSecretary(e.studentId);
    if (settings.phase == RegistrationPhase.dersSecimi) {
      final reg = await getRegistration(e.studentId);
      if (!reg.stage.studentCanEdit) {
        return 'Ders kaydınız "${reg.stage.label}" aşamasında; değişiklik '
            'yapılamaz.';
      }
    }
    final history = await _rawEnrollments(studentId: e.studentId);
    final failed = RegistrationRules.failedCourseIds(history);
    final course = (await _courseMap())[e.courseId];

    switch (e.status) {
      case EnrollmentStatus.secildi:
      case EnrollmentStatus.ekleTalebi:
        if (failed.contains(e.courseId)) {
          return 'Alttan zorunlu ders listeden çıkarılamaz.';
        }
        await remove('enrollments', {'id': enrollmentId});
        return null;
      case EnrollmentStatus.birakTalebi:
        // Bırakma talebini geri al.
        e
          ..status = EnrollmentStatus.kayitli
          ..statusNote = 'Bırakma talebi geri alındı';
        await put('enrollments', e.toMap());
        return null;
      case EnrollmentStatus.kayitli:
        if (failed.contains(e.courseId)) {
          return 'Alttan zorunlu ders bırakılamaz.';
        }
        if (settings.phase == RegistrationPhase.dersSecimi) {
          await remove('enrollments', {'id': enrollmentId});
          return null;
        }
        // İMÜ: eğitim-öğretimin ilk iki yarıyılındaki derslerden çekilme
        // yapılamaz.
        if ((course?.classYear ?? 0) == 1) {
          return 'İlk iki yarıyılın derslerinden çekilme yapılamaz.';
        }
        e
          ..status = EnrollmentStatus.birakTalebi
          ..statusNote = 'Danışman onayı bekleniyor';
        await put('enrollments', e.toMap());
        final student = await _rawUser(e.studentId);
        if (student?.advisorId != null) {
          await _notify(
            student!.advisorId!,
            'Ekle-bırak talebi',
            '${student.name}, ${course?.fullName ?? ''} dersini bırakmak istiyor.',
            'danisman',
          );
        }
        return null;
      case EnrollmentStatus.reddedildi:
      case EnrollmentStatus.birakildi:
      case EnrollmentStatus.tamamlandi:
        return 'Bu kayıt üzerinde işlem yapılamaz.';
    }
  }

  @override
  Future<String?> submitRegistration(String studentId) async {
    _selfOrSecretary(studentId);
    final settings = await getSettings();
    if (settings.phase != RegistrationPhase.dersSecimi) {
      return 'Danışman onayına gönderme yalnızca ders seçimi döneminde yapılır.';
    }
    final student = await _rawUser(studentId);
    if (student == null) return 'Öğrenci bulunamadı.';
    final reg = await getRegistration(studentId);
    if (!reg.stage.studentCanEdit) return 'Ders kaydınız zaten ${reg.stage.label}.';
    final courses = await _courseMap();
    final mine = (await _rawEnrollments(studentId: studentId))
        .where((e) => e.term == settings.term && e.status == EnrollmentStatus.secildi)
        .map((e) => courses[e.courseId])
        .whereType<Course>()
        .toList();
    if (mine.isEmpty) return 'Önce ders seçmelisiniz.';
    // İMÜ: 1. ve 2. yarıyılda bölüm programındaki bütün dersler alınır.
    if (student.classYear == 1) {
      final required = courses.values
          .where((c) => c.classYear == 1 && c.type == 'Zorunlu')
          .map((c) => c.id)
          .toSet()
        ..removeAll(mine.map((c) => c.id));
      final passed = (await _rawEnrollments(studentId: studentId))
          .where((e) =>
              e.status == EnrollmentStatus.tamamlandi &&
              GradeCalculator.isPassing(e.letterGrade))
          .map((e) => e.courseId);
      required.removeAll(passed);
      if (required.isNotEmpty) {
        return '1. sınıfta programdaki tüm dersler alınmalı. Eksik: '
            '${required.map((id) => courses[id]!.code).join(', ')}';
      }
    }
    final credited = mine.where((c) => c.credit > 0).length;
    reg
      ..stage = RegistrationStage.danismanOnayinda
      ..note = credited < RegistrationRules.minCoursesPerTerm
          ? 'Asgari ders yükünün (kredili ${RegistrationRules.minCoursesPerTerm} '
              'ders) altında; danışman ve bölüm başkanlığı onayı gerekir.'
          : ''
      ..updatedAt = _now;
    await put('registrations', reg.toMap());
    if (student.advisorId != null) {
      await _notify(student.advisorId!, 'Ders kaydı onayınızı bekliyor',
          '${student.name} ${mine.length} ders (${mine.fold<int>(0, (s, c) => s + c.ects)} AKTS) '
              'seçti ve onayınıza gönderdi.',
          'danisman');
    }
    await _audit('kayit_gonder',
        '${student.name}: ${mine.map((c) => c.code).join(', ')} danışman onayına gönderildi');
    return null;
  }

  @override
  Future<void> decideRegistration(
    String studentId, {
    required bool approve,
    String note = '',
  }) async {
    final student = await _advisorOf(studentId);
    final reg = await getRegistration(studentId);
    if (approve && reg.stage != RegistrationStage.danismanOnayinda) {
      throw StateError('Onay bekleyen bir ders kaydı yok.');
    }
    if (!approve && reg.stage == RegistrationStage.ogrenciOnayinda) return;
    if (!approve && reg.stage == RegistrationStage.onaylandi) {
      final settings = await getSettings();
      if (settings.phase != RegistrationPhase.dersSecimi) {
        throw StateError('Kayıtlanma yalnızca ders seçimi döneminde geri alınabilir.');
      }
    }
    reg
      ..stage = approve ? RegistrationStage.onaylandi : RegistrationStage.ogrenciOnayinda
      ..note = note
      ..updatedAt = _now;
    await put('registrations', reg.toMap());
    await _notify(
      studentId,
      approve ? 'Ders kaydınız onaylandı' : 'Ders kaydınızda düzeltme istendi',
      approve
          ? 'Danışmanınız kayıtlanmanızı tamamladı. Kontenjan yerleştirmesi '
              'sonrası ders programınız e-postayla gönderilecek.'
          : 'Danışman notu: ${note.isEmpty ? '-' : note}',
      'kayit',
    );
    await _audit(approve ? 'kayit_onay' : 'kayit_iade',
        '${student.name}${note.isEmpty ? '' : ': $note'}');
  }

  @override
  Future<PlacementReport> runPlacement() async {
    _secretary();
    final settings = await getSettings();
    final courses = await _courseMap();
    final users = {for (final u in await _rawUsers()) u.id: u};
    final all = await _rawEnrollments();
    final approved = (await getRegistrations())
        .where((r) => r.stage == RegistrationStage.onaylandi)
        .map((r) => r.studentId)
        .toSet();

    final historyOf = <String, List<Enrollment>>{};
    for (final e in all) {
      historyOf.putIfAbsent(e.studentId, () => []).add(e);
    }
    final ganoCache = <String, double>{};
    double ganoOf(String id) =>
        ganoCache[id] ??= _ganoOf(historyOf[id] ?? const [], courses);

    var placed = 0;
    var rejected = 0;
    final affected = <String>{};
    final waiting = <String>{};
    final rejectedNotes = <String, List<String>>{};
    final changed = <Map<String, dynamic>>[];

    for (final course in courses.values) {
      final current = all.where((e) => e.term == settings.term &&
          e.courseId == course.id);
      var filled = current.where((e) => e.status.isActive).length;
      final candidates = <Enrollment>[];
      for (final e in current.where((e) => e.status == EnrollmentStatus.secildi)) {
        if (approved.contains(e.studentId)) {
          candidates.add(e);
        } else {
          waiting.add(e.studentId);
        }
      }
      candidates.sort((a, b) {
        final sa = users[a.studentId];
        final sb = users[b.studentId];
        if (sa == null || sb == null) return 0;
        final pa = RegistrationRules.priority(RegistrationRules.categorize(
            course, sa, historyOf[sa.id] ?? const []));
        final pb = RegistrationRules.priority(RegistrationRules.categorize(
            course, sb, historyOf[sb.id] ?? const []));
        if (pa != pb) return pa.compareTo(pb);
        final g = ganoOf(sb.id).compareTo(ganoOf(sa.id));
        if (g != 0) return g;
        return a.createdAt.compareTo(b.createdAt);
      });

      for (final e in candidates) {
        affected.add(e.studentId);
        if (filled < course.quota) {
          filled++;
          placed++;
          e
            ..status = EnrollmentStatus.kayitli
            ..statusNote = 'Kontenjana yerleşti';
        } else {
          rejected++;
          e
            ..status = EnrollmentStatus.reddedildi
            ..statusNote = 'Kontenjan dolu';
          rejectedNotes
              .putIfAbsent(e.studentId, () => [])
              .add(course.fullName);
        }
        changed.add(e.toMap());
      }
    }
    await putAll('enrollments', changed);

    for (final studentId in affected) {
      final failedCourses = rejectedNotes[studentId];
      if (failedCourses != null) {
        await _notify(
          studentId,
          'Ders alınamadı',
          'Kontenjan dolduğu için şu derslere kaydınız yapılamadı: '
              '${failedCourses.join(', ')}. Ekle-bırak haftasında '
              'danışmanınızla başka ders seçebilirsiniz.',
          'kayit',
        );
      }
      await _sendSchedule(studentId, settings.term, 'Öğrenci İşleri');
    }
    await _audit('yerlestirme',
        '$placed yerleşti, $rejected alınamadı, ${waiting.length} öğrenci '
        'danışman onayı beklediği için yerleştirilmedi');
    return PlacementReport(
      placed: placed,
      rejected: rejected,
      notifiedStudents: affected.length,
      waitingApproval: waiting.length,
    );
  }

  @override
  Future<void> decideRequest(
    String enrollmentId, {
    required bool approve,
    required String advisorName,
  }) async {
    final r = await rows('enrollments', where: {'id': enrollmentId});
    if (r.isEmpty) return;
    final e = Enrollment.fromMap(r.first);
    await _advisorOf(e.studentId);
    final name0 = _me().displayName;
    final course = (await _courseMap())[e.courseId];
    final name = course?.fullName ?? e.courseId;
    String message;

    if (e.status == EnrollmentStatus.ekleTalebi) {
      if (!approve) {
        e
          ..status = EnrollmentStatus.reddedildi
          ..statusNote = 'Danışman onaylamadı';
        message = '$name ekleme talebiniz danışmanınız tarafından reddedildi.';
      } else {
        final registered = (await _rawEnrollments(courseId: e.courseId))
            .where((x) => x.term == e.term && x.status.isActive)
            .length;
        if (course != null && registered >= course.quota) {
          e
            ..status = EnrollmentStatus.reddedildi
            ..statusNote = 'Kontenjan dolu';
          message = '$name dersinin kontenjanı dolduğu için eklenemedi.';
        } else {
          e
            ..status = EnrollmentStatus.kayitli
            ..statusNote = 'Danışman onayladı ($name0)';
          message = '$name dersi programınıza eklendi.';
        }
      }
    } else if (e.status == EnrollmentStatus.birakTalebi) {
      if (approve) {
        e
          ..status = EnrollmentStatus.birakildi
          ..statusNote = 'Danışman onayladı ($name0)';
        message = '$name dersini bırakma talebiniz onaylandı.';
      } else {
        e
          ..status = EnrollmentStatus.kayitli
          ..statusNote = 'Bırakma talebi reddedildi';
        message = '$name dersini bırakma talebiniz reddedildi.';
      }
    } else {
      return;
    }
    await put('enrollments', e.toMap());
    await _notify(e.studentId, 'Danışman kararı', message, 'danisman');
    await _audit('ekle_birak', '${e.studentId}: $message');
    if (approve) await _sendSchedule(e.studentId, e.term, name0);
  }

  /// Öğrenciye güncel ders programını e-posta ile gönderir.
  Future<void> _sendSchedule(
    String studentId,
    String term,
    String fromName,
  ) async {
    final student = await _rawUser(studentId);
    if (student == null) return;
    final courses = await _courseMap();
    final rooms = {for (final r in await getClassrooms()) r.id: r};
    final teachers = {
      for (final t in await _rawUsers(role: UserRole.hoca)) t.id: t,
    };
    final mine = (await _rawEnrollments(studentId: studentId))
        .where((e) => e.term == term && e.status.isActive)
        .map((e) => courses[e.courseId])
        .whereType<Course>()
        .toList()
      ..sort((a, b) => a.day != b.day
          ? a.day.compareTo(b.day)
          : a.startTime.compareTo(b.startTime));
    final lines = mine.map((c) =>
        '• ${c.dayName} ${c.timeRange}  ${c.fullName}  '
        '(${rooms[c.classroomId]?.name ?? '-'}, '
        '${teachers[c.teacherId]?.displayName ?? '-'})');
    final ects = mine.fold<int>(0, (s, c) => s + c.ects);
    await _notify(
      studentId,
      'Ders programınız hazır',
      '$term dönemi için ${mine.length} derse kayıtlısınız ($ects AKTS).',
      'kayit',
    );
    await put(
      'emails',
      EmailMessage(
        id: Helpers.newId('mail'),
        toUserId: studentId,
        toAddress: student.email,
        fromName: fromName,
        subject: '$term ders kaydı sonucu ve ders programınız',
        body: 'Sayın ${student.name},\n\n'
            '$term dönemi ders programınız:\n\n'
            '${lines.isEmpty ? '(Kayıtlı ders yok)' : lines.join('\n')}\n\n'
            'Toplam: ${mine.length} ders, $ects AKTS\n\n'
            'İyi bir dönem dileriz.',
        category: 'kayit',
        createdAt: _now,
      ).toMap(),
    );
  }

  // ===================================================================
  // Not girişi
  // ===================================================================

  @override
  Future<GradingScheme> getGradingScheme(String courseId) async {
    _me();
    final r = await rows('grading', where: {'id': courseId});
    return r.isEmpty
        ? GradingScheme.defaults(courseId)
        : GradingScheme.fromMap(r.first);
  }

  static String _componentsKey(GradingScheme s) => s.components
      .map((c) => '${c.id}:${c.type}:${c.weight}')
      .join('|');

  @override
  Future<void> saveGradingScheme(GradingScheme scheme) async {
    final course = await _ownCourse(scheme.courseId);
    final settings = await getSettings();
    final stored = await getGradingScheme(scheme.courseId);
    if (stored.published) {
      throw StateError('Ders sonuçlandırıldı; değerlendirme planı değiştirilemez.');
    }
    if (stored.anyPublished && _componentsKey(stored) != _componentsKey(scheme)) {
      throw StateError('İlan edilmiş sınav varken bileşenler ve yüzdeler '
          'değiştirilemez (öğrencinin gördüğü notun ağırlığı değişirdi).');
    }
    final problem =
        scheme.validate(enforceFinalWeight: settings.enforceFinalWeight);
    if (problem != null) throw StateError(problem);
    // İlan bilgisi yalnızca ilan işlemleriyle değişir; istemciden gelmez.
    scheme
      ..published = stored.published
      ..publishedAt = stored.publishedAt
      ..publishedComponents = Map.of(stored.publishedComponents);
    await put('grading', scheme.toMap());
    await _recompute(scheme.courseId);
    if (_componentsKey(stored) != _componentsKey(scheme) ||
        stored.finalMin != scheme.finalMin ||
        stored.averageMin != scheme.averageMin) {
      await _audit('not_plani',
          '${course.code}: ${scheme.components.map((c) => '${c.name} %${Helpers.fmtScore(c.weight)}').join(', ')}');
    }
  }

  /// Bu bileşene şu an not girilebilir mi? (null = evet, değilse nedeni)
  String? _entryBlock(
    GradingScheme scheme,
    GradeEntryPhase phase,
    String componentId, {
    required bool makeup,
  }) {
    if (phase == GradeEntryPhase.kapali) {
      return 'Not girişi Öğrenci İşleri tarafından kapatıldı.';
    }
    if (componentId == GradingScheme.butunlemeId) {
      if (phase != GradeEntryPhase.butunleme) {
        return 'Bütünleme notu yalnızca bütünleme döneminde girilir.';
      }
      if (!scheme.published) return 'Önce dersin final sonuçları ilan edilmeli.';
      if (scheme.isPublished(componentId) && scheme.publishedComponents.containsKey(componentId)) {
        return 'Bütünleme notları ilan edildi.';
      }
      return null;
    }
    if (makeup) return null; // Kabul edilmiş mazeret: ilan sonrası da girilir.
    if (scheme.published) return 'Ders sonuçlandırıldı (notlar kilitli).';
    if (scheme.isPublished(componentId)) return 'Bu sınavın notları ilan edildi.';
    final comp = scheme.components.where((c) => c.id == componentId).firstOrNull;
    if (comp == null) return 'Bileşen bulunamadı.';
    final isFinal = comp.type == 'final';
    if (phase == GradeEntryPhase.butunleme) {
      return 'Bütünleme döneminde yalnızca bütünleme notu girilir.';
    }
    if (isFinal && phase != GradeEntryPhase.donemSonu) {
      return 'Final notu yalnızca yarıyıl sonu not giriş döneminde girilir.';
    }
    if (isFinal) {
      final unpublished = scheme.components
          .where((c) => c.type != 'final' && !scheme.isPublished(c.id))
          .map((c) => c.name)
          .toList();
      if (unpublished.isNotEmpty) {
        return 'Final girişi için önce yıl içi notlar ilan edilmeli: '
            '${unpublished.join(', ')}';
      }
    }
    return null;
  }

  Future<Map<String, int>> _absenceCounts(String courseId) async {
    final counts = <String, int>{};
    for (final a in await _rawAttendance(courseId: courseId)) {
      if (!a.isPresent) counts[a.studentId] = (counts[a.studentId] ?? 0) + 1;
    }
    return counts;
  }

  @override
  Future<void> saveScores(
    String courseId,
    Map<String, Map<String, String>> scores,
  ) async {
    final course = await _ownCourse(courseId);
    final settings = await getSettings();
    final scheme = await getGradingScheme(courseId);
    final absences = await _absenceCounts(courseId);
    final maxAbsence = Helpers.maxAbsenceFor(course.practical);
    final validIds = {
      ...scheme.components.map((c) => c.id),
      GradingScheme.butunlemeId,
    };
    final enrollments = {
      for (final e in await _rawEnrollments(courseId: courseId))
        if (e.term == settings.term && e.status.isActive) e.id: e,
    };
    final changed = <Enrollment>[];
    var cells = 0;
    for (final entry in scores.entries) {
      final e = enrollments[entry.key];
      if (e == null) {
        throw StateError('Bu derse kayıtlı olmayan öğrenciye not girilemez.');
      }
      var touched = false;
      for (final s in entry.value.entries) {
        if (!validIds.contains(s.key)) continue;
        final value = s.value.trim().toUpperCase();
        if (!GradeCalculator.isValidInput(value)) {
          throw StateError('Geçersiz not: "${s.value}" (0-100 veya G girin).');
        }
        final old = e.scores[s.key] ?? '';
        if (old == value) continue;
        final block = _entryBlock(scheme, settings.gradePhase, s.key,
            makeup: e.makeups.contains(s.key));
        if (block != null) throw StateError(block);
        final comp = scheme.components.where((c) => c.id == s.key).firstOrNull;
        final isExamEnd = s.key == GradingScheme.butunlemeId || comp?.type == 'final';
        if (isExamEnd && value.isNotEmpty && (absences[e.studentId] ?? 0) > maxAbsence) {
          throw StateError('Devamsız (DZ) öğrenci yarıyıl sonu ve bütünleme '
              'sınavına giremez; not girilemez.');
        }
        if (value.isEmpty) {
          e.scores.remove(s.key);
        } else {
          e.scores[s.key] = value;
        }
        if (e.makeups.contains(s.key) && value.isNotEmpty) {
          e.makeups.remove(s.key); // mazeret notu girildi
        }
        touched = true;
        cells++;
      }
      if (touched) changed.add(e);
    }
    if (changed.isEmpty) return;
    await putAll('enrollments', changed.map((e) => e.toMap()).toList());
    await _recompute(courseId);
    await _audit('not_kaydet', '${course.code}: ${changed.length} öğrenci, $cells hücre');
  }

  /// Dersteki tüm öğrencilerin ortalama ve harf notlarını yeniden hesaplar
  /// (not girişi, yüzde/çan değişimi ve yoklama sonrası çağrılır).
  Future<void> _recompute(String courseId) async {
    final scheme = await getGradingScheme(courseId);
    final settings = await getSettings();
    final course = (await _courseMap())[courseId];
    final absences = await _absenceCounts(courseId);
    final updated = <Map<String, dynamic>>[];
    for (final e in await _rawEnrollments(courseId: courseId)) {
      if (e.term != settings.term || !e.status.isActive) continue;
      final result = GradeCalculator.evaluate(
        scheme,
        e.scores,
        absences: absences[e.studentId] ?? 0,
        maxAbsence: Helpers.maxAbsenceFor(course?.practical ?? false),
      );
      e
        ..average = result.average
        ..letterGrade = result.letter
        ..resultNote = result.note;
      updated.add(e.toMap());
    }
    await putAll('enrollments', updated);
  }

  @override
  Future<void> publishComponent(String courseId, String componentId) async {
    final course = await _ownCourse(courseId);
    final settings = await getSettings();
    final scheme = await getGradingScheme(courseId);
    final isBut = componentId == GradingScheme.butunlemeId;
    final comp =
        scheme.components.where((c) => c.id == componentId).firstOrNull;
    if (!isBut && comp == null) throw StateError('Bileşen bulunamadı.');
    if (settings.gradePhase == GradeEntryPhase.kapali) {
      throw StateError('Not girişi kapalıyken ilan yapılamaz.');
    }
    if (scheme.publishedComponents.containsKey(componentId)) return;
    if (!isBut && scheme.published) return;
    if (isBut && !scheme.published) {
      throw StateError('Bütünleme için önce dersin sonuçlandırılması gerekir.');
    }
    final absences = await _absenceCounts(courseId);
    final maxAbsence = Helpers.maxAbsenceFor(course.practical);
    final roster = (await _rawEnrollments(courseId: courseId))
        .where((e) => e.term == settings.term && e.status.isActive)
        .toList();
    if (!isBut) {
      final missing = roster.where((e) {
        final dz = (absences[e.studentId] ?? 0) > maxAbsence;
        if (dz && comp!.type == 'final') return false;
        return (e.scores[componentId] ?? '').isEmpty;
      }).length;
      if (missing > 0) {
        throw StateError('$missing öğrencinin ${comp!.name} notu boş. Sınava '
            'girmeyenler için "G" yazın.');
      }
      if (comp!.type == 'final') {
        final block = _entryBlock(scheme, GradeEntryPhase.donemSonu, comp.id,
            makeup: false);
        if (block != null && block.startsWith('Final girişi')) {
          throw StateError(block);
        }
      }
    }
    scheme.publishedComponents[componentId] = _now;
    await put('grading', scheme.toMap());
    if (isBut) await _recompute(courseId);
    final label = isBut ? 'Bütünleme' : comp!.name;
    for (final e in roster) {
      if (isBut && (e.scores[componentId] ?? '').isEmpty) continue;
      await _notify(e.studentId, 'Sınav sonucu ilan edildi',
          '${course.code} — $label notunuz açıklandı. İtiraz süresi: ilanı '
              'izleyen 3 iş günü.',
          'not');
    }
    await _audit('not_ilan', '${course.code}: $label ilan edildi');
  }

  @override
  Future<void> finalizeGrades(String courseId) async {
    final course = await _ownCourse(courseId);
    final settings = await getSettings();
    if (settings.gradePhase != GradeEntryPhase.donemSonu) {
      throw StateError('Sonuçlandırma yarıyıl sonu not giriş döneminde yapılır.');
    }
    final scheme = await getGradingScheme(courseId);
    if (scheme.published) return;
    await _recompute(courseId);
    final roster = (await _rawEnrollments(courseId: courseId))
        .where((e) => e.term == settings.term && e.status.isActive)
        .toList();
    final missing = roster.where((e) => e.letterGrade == null).length;
    if (missing > 0) {
      throw StateError('$missing öğrencinin notu eksik; tüm notlar girilmeden '
          'ders sonuçlandırılamaz.');
    }
    final now = _now;
    for (final c in scheme.components) {
      scheme.publishedComponents.putIfAbsent(c.id, () => now);
    }
    scheme
      ..published = true
      ..publishedAt = now;
    await put('grading', scheme.toMap());
    for (final e in roster) {
      await _notify(e.studentId, 'Başarı notu ilan edildi',
          '${course.fullName}: ${e.letterGrade}', 'not');
    }
    await _audit('sonuclandir',
        '${course.code} sonuçlandırıldı (${roster.length} öğrenci)');
  }

  // ===================================================================
  // Dilekçe / başvurular
  // ===================================================================

  @override
  Future<List<Petition>> getPetitions({String? studentId, String? courseId}) async {
    final me = _me();
    var list = (await rows('petitions')).map(Petition.fromMap);
    if (me.role == UserRole.ogrenci) {
      list = list.where((p) => p.studentId == me.id);
    } else if (me.role == UserRole.hoca) {
      final mine = (await getCourses(teacherId: me.id)).map((c) => c.id).toSet();
      list = list.where((p) =>
          p.requesterId == me.id ||
          (p.courseId != null && mine.contains(p.courseId)));
    }
    if (studentId != null) list = list.where((p) => p.studentId == studentId);
    if (courseId != null) list = list.where((p) => p.courseId == courseId);
    return list.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  Future<void> _notifyRole(UserRole role, String title, String body, String type) async {
    for (final u in await _rawUsers(role: role)) {
      await _notify(u.id, title, body, type);
    }
  }

  @override
  Future<String?> submitPetition(Petition p) async {
    final me = _me();
    final settings = await getSettings();
    final courses = await _courseMap();
    final course = p.courseId == null ? null : courses[p.courseId];
    final existing = (await rows('petitions'))
        .map(Petition.fromMap)
        .where((x) => x.studentId == p.studentId && x.type == p.type)
        .toList();
    if (p.reason.trim().length < 10) {
      return 'Gerekçenizi en az 10 karakterle açıklayın.';
    }
    if (p.attachment != null && p.attachment!.length > 3 * 1024 * 1024) {
      return 'Belge çok büyük (en fazla ~2 MB).';
    }

    Future<Enrollment?> enrollment() async {
      final r = await rows('enrollments', where: {
        'id': Enrollment.makeId(settings.term, p.studentId, p.courseId ?? ''),
      });
      if (r.isEmpty) return null;
      final e = Enrollment.fromMap(r.first);
      return e.status.isActive ? e : null;
    }

    switch (p.type) {
      case PetitionType.kayitDondurma:
        if (me.id != p.studentId) return 'Başvuruyu öğrencinin kendisi yapar.';
        final student = await _rawUser(p.studentId);
        if (student == null || student.status != StudentStatus.aktif) {
          return 'Yalnızca aktif öğrenciler kayıt dondurabilir.';
        }
        if (p.semesters < 1 || p.semesters > 2) {
          return 'Bir başvuruda 1 veya 2 yarıyıl seçilebilir.';
        }
        if (student.frozenTerms + p.semesters > 4) {
          return 'Öğrenim süresince en fazla 4 yarıyıl kayıt dondurulabilir '
              '(kullanılan: ${student.frozenTerms}).';
        }
        final start = DateTime.parse(settings.termStart);
        final deadline = start.add(const Duration(days: 14));
        if (DateTime.now().isAfter(deadline) && p.category != 'sonradan') {
          return 'Başvuru süresi (yarıyılın ilk iki haftası, '
              '${Helpers.formatDate(deadline)}) doldu. Gerekçe bu tarihten '
              'sonra ortaya çıktıysa ilgili kutuyu işaretleyin.';
        }
        if (existing.any((x) => x.status.isOpen)) {
          return 'Sonuçlanmamış bir kayıt dondurma başvurunuz var.';
        }
        p.status = PetitionStatus.beklemede;
      case PetitionType.mazeret:
        if (me.id != p.studentId) return 'Başvuruyu öğrencinin kendisi yapar.';
        if (course == null) return 'Ders seçiniz.';
        final e = await enrollment();
        if (e == null) return 'Bu derse kayıtlı değilsiniz.';
        final scheme = await getGradingScheme(course.id);
        final comp = scheme.components
            .where((c) => c.id == p.componentId)
            .firstOrNull;
        if (comp == null) return 'Sınav seçiniz.';
        if (comp.type == 'final') {
          return 'Mazeret sınavı yarıyıl içi sınav ve çalışmalar içindir; '
              'final için bütünleme hakkınız vardır.';
        }
        if (!mazeretReasons.containsKey(p.category)) return 'Mazeret türü seçiniz.';
        if ((p.category == 'saglik' || p.category == 'vefat') &&
            (p.attachment == null || p.attachment!.isEmpty)) {
          return 'Bu mazeret türü için belge (rapor) yüklemelisiniz.';
        }
        final score = e.scores[comp.id] ?? '';
        if (score.isNotEmpty && score != GradeCalculator.absentMark) {
          return 'Bu sınava girmişsiniz (notunuz: $score); mazeret '
              'başvurusu yapılamaz.';
        }
        if (existing.any((x) =>
            x.componentId == comp.id &&
            x.courseId == course.id &&
            x.status != PetitionStatus.reddedildi)) {
          return 'Bu sınav için zaten bir mazeret başvurunuz var.';
        }
        // Sınav programında tarihi varsa: sınav haftasını izleyen bir hafta.
        final slot = (await getExamSchedule())
            .where((s) => s.courseId == course.id && s.kind == 'vize')
            .firstOrNull;
        if (slot != null) {
          final limit = DateTime.parse(slot.date).add(const Duration(days: 14));
          if (DateTime.now().isAfter(limit)) {
            return 'Mazeret başvuru süresi (${Helpers.formatDate(limit)}) doldu.';
          }
        }
        p.status = PetitionStatus.beklemede;
      case PetitionType.notItiraz:
        if (me.id != p.studentId) return 'İtirazı öğrencinin kendisi yapar.';
        if (course == null) return 'Ders seçiniz.';
        final e = await enrollment();
        if (e == null) return 'Bu derse kayıtlı değilsiniz.';
        final scheme = await getGradingScheme(course.id);
        final id = p.componentId ?? '';
        final at = scheme.publishedComponents[id] ??
            (scheme.published ? scheme.publishedAt : null);
        if (at == null) return 'Yalnızca ilan edilmiş sınav notlarına itiraz edilir.';
        final limit = Helpers.addBusinessDays(DateTime.parse(at), 3);
        if (DateTime.now().isAfter(limit)) {
          return 'İtiraz süresi (ilanı izleyen 3 iş günü: '
              '${Helpers.formatDate(limit)}) doldu.';
        }
        if (existing.any((x) =>
            x.courseId == course.id && x.componentId == id && x.status.isOpen)) {
          return 'Bu sınav için incelenen bir itirazınız var.';
        }
        p.status = PetitionStatus.hocaInceliyor;
        await _notify(course.teacherId, 'Not itirazı',
            '${course.code} dersinde bir öğrenci not itirazında bulundu.', 'not');
      case PetitionType.notDuzeltme:
        if (course == null) return 'Ders seçiniz.';
        await _ownCourse(course.id);
        if (me.role != UserRole.hoca) return 'Düzeltme talebini dersin hocası yapar.';
        final e = await enrollment();
        if (e == null) return 'Öğrenci bu derse kayıtlı değil.';
        final scheme = await getGradingScheme(course.id);
        final id = p.componentId ?? '';
        final at = scheme.publishedComponents[id] ??
            (scheme.published ? scheme.publishedAt : null);
        if (at == null) {
          return 'İlan edilmemiş notu doğrudan tablodan düzeltebilirsiniz.';
        }
        // İMÜ: öğretim elemanı maddi hatayı ilandan itibaren 10 gün içinde
        // bildirir.
        final limit = DateTime.parse(at).add(const Duration(days: 10));
        if (DateTime.now().isAfter(limit)) {
          return 'Maddi hata düzeltme süresi (ilandan itibaren 10 gün: '
              '${Helpers.formatDate(limit)}) doldu.';
        }
        final v = (p.newValue ?? '').trim().toUpperCase();
        if (v.isEmpty || !GradeCalculator.isValidInput(v)) {
          return 'Yeni not 0-100 arası ya da G olmalı.';
        }
        if (v == (e.scores[id] ?? '')) return 'Yeni not eskisiyle aynı.';
        p
          ..newValue = v
          ..status = PetitionStatus.beklemede;
    }
    await put('petitions', p.toMap());
    if (p.status == PetitionStatus.beklemede) {
      await _notifyRole(UserRole.sekreter, 'Yeni başvuru: ${p.type.label}',
          '${p.requesterName}${course == null ? '' : ' • ${course.code}'}', 'basvuru');
    }
    await _audit('basvuru',
        '${p.type.label} — ${p.requesterName}${course == null ? '' : ' • ${course.code}'}');
    return null;
  }

  @override
  Future<void> reviewObjection(
    String petitionId, {
    required bool hasError,
    required String note,
    String? newValue,
  }) async {
    final r = await rows('petitions', where: {'id': petitionId});
    if (r.isEmpty) throw StateError('Başvuru bulunamadı.');
    final p = Petition.fromMap(r.first);
    if (p.type != PetitionType.notItiraz || p.status != PetitionStatus.hocaInceliyor) {
      throw StateError('Bu itiraz incelemeye açık değil.');
    }
    final course = await _ownCourse(p.courseId!);
    if (note.trim().isEmpty) throw StateError('İnceleme notu yazınız.');
    if (hasError) {
      final v = (newValue ?? '').trim().toUpperCase();
      if (v.isEmpty || !GradeCalculator.isValidInput(v)) {
        throw StateError('Doğru not 0-100 arası ya da G olmalı.');
      }
      p.newValue = v;
    } else {
      p.newValue = null;
    }
    p
      ..teacherNote = '${hasError ? 'Maddi hata VAR' : 'Maddi hata yok'}: $note'
      ..status = PetitionStatus.beklemede;
    await put('petitions', p.toMap());
    await _notifyRole(UserRole.sekreter, 'İtiraz incelendi',
        '${course.code}: ${p.teacherNote}', 'basvuru');
    await _audit('itiraz_inceleme', '${course.code}: ${p.teacherNote}');
  }

  @override
  Future<void> decidePetition(
    String petitionId, {
    required bool approve,
    required String note,
  }) async {
    final me = _secretary();
    final r = await rows('petitions', where: {'id': petitionId});
    if (r.isEmpty) throw StateError('Başvuru bulunamadı.');
    final p = Petition.fromMap(r.first);
    if (p.status != PetitionStatus.beklemede) {
      throw StateError('Bu başvuru karar aşamasında değil.');
    }
    if (note.trim().isEmpty) {
      throw StateError('Karar açıklaması / karar numarası yazınız.');
    }
    final settings = await getSettings();
    final course = p.courseId == null ? null : (await _courseMap())[p.courseId];
    var message = '';

    if (approve) {
      switch (p.type) {
        case PetitionType.kayitDondurma:
          final s = await _rawUser(p.studentId);
          if (s != null) {
            s
              ..status = StudentStatus.kayitDondurdu
              ..frozenTerms = s.frozenTerms + p.semesters;
            await put('users', s.toMap());
            await _closeCurrentEnrollments(s.id, settings.term, 'Kayıt donduruldu');
          }
          message = '${p.semesters} yarıyıl kayıt dondurma talebiniz kabul edildi.';
        case PetitionType.mazeret:
          final e = await _enrollmentOf(settings.term, p.studentId, p.courseId!);
          if (e != null && !e.makeups.contains(p.componentId)) {
            e.makeups.add(p.componentId!);
            await put('enrollments', e.toMap());
          }
          message = '${course?.code} mazeret sınavı başvurunuz kabul edildi.';
          if (course != null) {
            await _notify(course.teacherId, 'Mazeret kabul edildi',
                '${course.code}: bir öğrenci için mazeret sınavı notu girebilirsiniz.',
                'not');
          }
        case PetitionType.notItiraz:
        case PetitionType.notDuzeltme:
          if (p.newValue != null) {
            final e = await _enrollmentOf(settings.term, p.studentId, p.courseId!);
            if (e == null) throw StateError('Öğrencinin ders kaydı bulunamadı.');
            final old = e.scores[p.componentId] ?? '-';
            e.scores[p.componentId!] = p.newValue!;
            await put('enrollments', e.toMap());
            await _recompute(p.courseId!);
            await _audit('not_duzeltme',
                '${course?.code} • ${p.studentId} • ${p.componentId}: $old » ${p.newValue} ($note)');
            message = '${course?.code} notunuz düzeltildi: $old » ${p.newValue}.';
            if (course != null) {
              await _notify(course.teacherId, 'Not düzeltildi',
                  '${course.code}: $old » ${p.newValue}', 'not');
            }
          } else {
            message = '${course?.code} itirazınız incelendi; maddi hata bulunmadı.';
          }
      }
    } else {
      message = '${p.type.label} başvurunuz reddedildi.';
    }
    p
      ..status = approve && !(p.type == PetitionType.notItiraz && p.newValue == null)
          ? PetitionStatus.onaylandi
          : PetitionStatus.reddedildi
      ..decisionNote = note
      ..decidedBy = me.displayName
      ..decidedAt = _now;
    await put('petitions', p.toMap());
    await _notify(p.studentId, 'Başvuru sonucu', '$message Karar: $note', 'basvuru');
    if (p.requesterId != p.studentId) {
      await _notify(p.requesterId, 'Başvuru sonucu', '$message Karar: $note', 'basvuru');
    }
    await _audit('basvuru_karar',
        '${p.type.label} • ${p.requesterName}: ${p.status.label} — $note');
  }

  Future<Enrollment?> _enrollmentOf(String term, String studentId, String courseId) async {
    final r = await rows('enrollments',
        where: {'id': Enrollment.makeId(term, studentId, courseId)});
    return r.isEmpty ? null : Enrollment.fromMap(r.first);
  }

  // ===================================================================
  // Danışman notları
  // ===================================================================

  @override
  Future<List<AdvisorNote>> getAdvisorNotes(String studentId) async {
    await _advisorOf(studentId);
    final r = await rows('advisor_notes', where: {'studentId': studentId});
    return r.map(AdvisorNote.fromMap).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> addAdvisorNote(String studentId, String text) async {
    await _advisorOf(studentId);
    final me = _me();
    final t = text.trim();
    if (t.isEmpty || t.length > 1000) throw StateError('Not 1-1000 karakter olmalı.');
    await put(
      'advisor_notes',
      AdvisorNote(
        id: Helpers.newId('an'),
        studentId: studentId,
        advisorId: me.id,
        advisorName: me.displayName,
        text: t,
        createdAt: _now,
      ).toMap(),
    );
  }

  // ===================================================================
  // Sınav programı
  // ===================================================================

  @override
  Future<List<ExamSlot>> getExamSchedule() async {
    _me();
    final r = await rows('exam_schedule');
    return r.map(ExamSlot.fromMap).toList()
      ..sort((a, b) => '${a.date} ${a.startTime}'.compareTo('${b.date} ${b.startTime}'));
  }

  @override
  Future<void> saveExamSlot(ExamSlot slot) async {
    _secretary();
    final courses = await _courseMap();
    final course = courses[slot.courseId];
    if (course == null) throw StateError('Ders bulunamadı.');
    final date = DateTime.tryParse(slot.date);
    if (date == null) throw StateError('Tarih geçersiz.');
    if (date.weekday > 5) throw StateError('Sınav hafta sonuna konamaz.');
    final s = Helpers.minutesOf(slot.startTime);
    final e = Helpers.minutesOf(slot.endTime);
    if (s == null || e == null || s >= e) {
      throw StateError('Başlangıç saati bitişten önce olmalı.');
    }
    if (slot.roomIds.isEmpty) throw StateError('En az bir salon seçiniz.');
    final rooms = {for (final r in await getClassrooms()) r.id: r};
    final settings = await getSettings();
    final roster = (await _rawEnrollments(courseId: course.id))
        .where((x) => x.term == settings.term && x.status.isActive)
        .map((x) => x.studentId)
        .toSet();
    final capacity = slot.roomIds.fold<int>(0, (t, id) => t + (rooms[id]?.capacity ?? 0));
    if (capacity < roster.length) {
      throw StateError('Salon kapasitesi ($capacity) kayıtlı öğrenci sayısından '
          '(${roster.length}) az; salon ekleyin.');
    }
    final others = (await getExamSchedule()).where((o) =>
        o.id != slot.id &&
        o.date == slot.date &&
        Helpers.minutesOf(o.startTime)! < e &&
        s < Helpers.minutesOf(o.endTime)!);
    for (final o in others) {
      final shared = o.roomIds.toSet().intersection(slot.roomIds.toSet());
      if (shared.isNotEmpty) {
        throw StateError('Salon çakışması: ${shared.map((id) => rooms[id]?.name ?? id).join(', ')} '
            'bu saatte ${courses[o.courseId]?.code} sınavında dolu.');
      }
      final theirs = (await _rawEnrollments(courseId: o.courseId))
          .where((x) => x.term == settings.term && x.status.isActive)
          .map((x) => x.studentId)
          .toSet();
      final common = theirs.intersection(roster).length;
      if (common > 0) {
        throw StateError('Öğrenci çakışması: $common öğrenci aynı saatte '
            '${courses[o.courseId]?.code} sınavına giriyor.');
      }
      if (courses[o.courseId]?.teacherId == course.teacherId) {
        throw StateError('Dersin hocası aynı saatte ${courses[o.courseId]?.code} '
            'sınavında.');
      }
    }
    final isNew = (await rows('exam_schedule', where: {'id': slot.id})).isEmpty;
    await put('exam_schedule', slot.toMap());
    final when = '${Helpers.formatDateKey(slot.date)} ${slot.startTime}-${slot.endTime}';
    for (final id in roster) {
      await _notify(id, isNew ? 'Sınav programı' : 'Sınav programı değişti',
          '${course.code} ${slot.kindLabel}: $when • '
              '${slot.roomIds.map((r) => rooms[r]?.name ?? r).join(', ')}',
          'sinav');
    }
    await _notify(course.teacherId, 'Sınav programı',
        '${course.code} ${slot.kindLabel}: $when', 'sinav');
    await _audit('sinav_programi', '${course.code} ${slot.kindLabel}: $when');
  }

  @override
  Future<void> deleteExamSlot(String id) async {
    _secretary();
    await remove('exam_schedule', {'id': id});
    await _audit('sinav_programi_sil', id);
  }

  // ===================================================================
  // Yoklama
  // ===================================================================

  Future<List<AttendanceRecord>> _rawAttendance({
    String? courseId,
    String? studentId,
    String? date,
  }) async {
    final r = await rows('attendance', where: {
      if (courseId != null) 'courseId': courseId,
      if (studentId != null) 'studentId': studentId,
      if (date != null) 'date': date,
    });
    return r.map(AttendanceRecord.fromMap).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  /// Öğrenci yalnızca kendi devamsızlığını; hoca kendi dersleri ve
  /// danışmanı olduğu öğrencilerinkini görür.
  @override
  Future<List<AttendanceRecord>> getAttendance({
    String? courseId,
    String? studentId,
    String? date,
  }) async {
    final me = _me();
    final list =
        await _rawAttendance(courseId: courseId, studentId: studentId, date: date);
    switch (me.role) {
      case UserRole.sekreter:
        return list;
      case UserRole.ogrenci:
        return list.where((a) => a.studentId == me.id).toList();
      case UserRole.hoca:
        final courses = await _courseMap();
        final advisees = (await _rawUsers(role: UserRole.ogrenci))
            .where((u) => u.advisorId == me.id)
            .map((u) => u.id)
            .toSet();
        return list
            .where((a) =>
                courses[a.courseId]?.teacherId == me.id ||
                advisees.contains(a.studentId))
            .toList();
    }
  }

  @override
  Future<void> saveAttendance(List<AttendanceRecord> records) async {
    final courseIds = records.map((r) => r.courseId).toSet();
    for (final id in courseIds) {
      await _ownCourse(id);
    }
    await putAll('attendance', records.map((r) => r.toMap()).toList());
    for (final id in courseIds) {
      await _recompute(id);
    }
  }

  /// Ders oturumları; sınıf fotoğrafı yalnızca dersin hocası ve Öğrenci
  /// İşleri tarafından görülür.
  @override
  Future<List<AttendanceSession>> getAttendanceSessions(String courseId) async {
    final me = _me();
    final r = await rows('attendance_sessions', where: {'courseId': courseId});
    final list = r.map(AttendanceSession.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final course = (await _courseMap())[courseId];
    final canSeePhoto = me.role == UserRole.sekreter || course?.teacherId == me.id;
    if (!canSeePhoto) {
      for (final s in list) {
        s.photoBase64 = null;
      }
    }
    return list;
  }

  @override
  Future<void> saveAttendanceSession(
    AttendanceSession session,
    List<AttendanceRecord> records,
  ) async {
    final course = await _ownCourse(session.courseId);
    final settings = await getSettings();
    final day = DateTime.tryParse(session.date);
    if (day == null) throw StateError('Tarih geçersiz.');
    final today = DateTime.now();
    if (day.isAfter(DateTime(today.year, today.month, today.day))) {
      throw StateError('İleri tarihli yoklama alınamaz.');
    }
    if (day.isBefore(DateTime.parse(settings.termStart))) {
      throw StateError('Dönem başlangıcından önceki tarihe yoklama girilemez.');
    }
    if ((session.photoBase64?.length ?? 0) > 3 * 1024 * 1024) {
      throw StateError('Fotoğraf çok büyük.');
    }
    final enrolled = (await _rawEnrollments(courseId: course.id))
        .where((e) => e.term == settings.term && e.status.isActive)
        .map((e) => e.studentId)
        .toSet();
    if (records.any((r) =>
        r.courseId != course.id ||
        r.date != session.date ||
        !enrolled.contains(r.studentId))) {
      throw StateError('Yoklama listesinde derse kayıtlı olmayan öğrenci var.');
    }
    await put('attendance_sessions', session.toMap());
    await putAll('attendance', records.map((r) => r.toMap()).toList());

    // Devamsızlık sınırına gelen öğrencileri uyar.
    final limit = Helpers.maxAbsenceFor(course.practical);
    final all = await _rawAttendance(courseId: session.courseId);
    for (final r in records.where((r) => !r.isPresent)) {
      final count =
          all.where((a) => a.studentId == r.studentId && !a.isPresent).length;
      if (count >= limit) {
        await _notify(
          r.studentId,
          'Devamsızlık uyarısı',
          '${course.fullName} dersinde $count hafta devamsızlığınız var '
              '(sınır: $limit).',
          'yoklama',
        );
      }
    }
    await _recompute(session.courseId);
    await _audit('yoklama',
        '${course.code} ${Helpers.formatDateKey(session.date)}: '
        '${records.where((r) => !r.isPresent).length} yok / ${records.length}');
  }

  // ===================================================================
  // Duyurular
  // ===================================================================

  @override
  Future<List<Announcement>> getAnnouncements() async {
    _me();
    final r = await rows('announcements');
    return r.map(Announcement.fromMap).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  @override
  Future<int> addAnnouncement(Announcement input) async {
    final me = _me();
    if (me.role == UserRole.ogrenci) {
      throw const AccessDenied('Öğrenciler duyuru yayımlayamaz.');
    }
    if (input.courseId != null) await _ownCourse(input.courseId!);
    if (input.title.trim().isEmpty || input.content.trim().isEmpty) {
      throw StateError('Başlık ve içerik giriniz.');
    }
    // Yazar bilgisi istemciden değil oturumdan alınır (kimlik taklidi olmaz).
    final announcement = Announcement(
      id: input.id,
      authorId: me.id,
      authorName: me.displayName,
      authorRole: me.role.name,
      courseId: input.courseId,
      title: input.title.trim(),
      content: input.content.trim(),
      timestamp: input.timestamp,
      channels: input.channels,
    );
    await put('announcements', announcement.toMap());
    final settings = await getSettings();
    final students = {
      for (final s in await _rawUsers(role: UserRole.ogrenci)) s.id: s,
    };

    // Hedef kitle:
    // * Ders duyurusu -> sadece o dersin öğrencileri
    // * Hocanın genel duyurusu -> hocanın herhangi bir dersini alan herkes
    // * Sekreterin genel duyurusu -> tüm öğrenciler
    final Set<String> targets;
    if (announcement.courseId != null) {
      targets = (await _rawEnrollments(courseId: announcement.courseId))
          .where((e) => e.term == settings.term && e.status.isActive)
          .map((e) => e.studentId)
          .toSet();
    } else if (me.role == UserRole.hoca) {
      final myCourses =
          (await getCourses(teacherId: me.id)).map((c) => c.id).toSet();
      targets = (await _rawEnrollments())
          .where((e) =>
              e.term == settings.term &&
              e.status.isActive &&
              myCourses.contains(e.courseId))
          .map((e) => e.studentId)
          .toSet();
    } else {
      targets = students.keys.toSet();
    }

    final notifications = <Map<String, dynamic>>[];
    final emails = <Map<String, dynamic>>[];
    for (final id in targets) {
      final s = students[id];
      if (s == null) continue;
      if (announcement.channels.contains('uygulama')) {
        notifications.add(AppNotification(
          id: Helpers.newId('n'),
          userId: id,
          title: 'Duyuru: ${announcement.title}',
          body: announcement.content,
          type: 'duyuru',
          createdAt: _now,
        ).toMap());
      }
      if (announcement.channels.contains('eposta')) {
        emails.add(EmailMessage(
          id: Helpers.newId('mail'),
          toUserId: id,
          toAddress: s.email,
          fromName: announcement.authorName,
          subject: 'Duyuru: ${announcement.title}',
          body: announcement.content,
          category: 'duyuru',
          createdAt: _now,
        ).toMap());
      }
    }
    await putAll('notifications', notifications);
    await putAll('emails', emails);
    await _audit('duyuru', '"${announcement.title}" » ${targets.length} öğrenci');
    return targets.length;
  }

  // ===================================================================
  // Mesajlar
  // ===================================================================

  /// Kim kime yazabilir? Öğrenci: dersinin hocası, danışmanı, Öğrenci
  /// İşleri. Hoca: kendi dersinin öğrencisi, danışmanlığındaki öğrenci,
  /// personel. Sekreter: herkes.
  Future<bool> _canMessage(User me, User to) async {
    if (me.role == UserRole.sekreter || to.role == UserRole.sekreter) return true;
    if (me.role == UserRole.hoca && to.role == UserRole.hoca) return true;
    final student = me.isStudent ? me : to;
    final teacher = me.isStudent ? to : me;
    if (student.role == teacher.role) return false;
    if (student.advisorId == teacher.id) return true;
    final courses = {
      for (final c in await getCourses(teacherId: teacher.id)) c.id,
    };
    return (await _rawEnrollments(studentId: student.id))
        .any((e) => courses.contains(e.courseId));
  }

  @override
  Future<void> sendMessage(Message message) async {
    final me = _me();
    if (message.senderId != me.id) {
      throw const AccessDenied('Başkası adına mesaj gönderilemez.');
    }
    final to = await _rawUser(message.receiverId);
    if (to == null) throw StateError('Alıcı bulunamadı.');
    if (!await _canMessage(me, to)) {
      throw const AccessDenied('Bu kişiye mesaj gönderme yetkiniz yok.');
    }
    if (message.content.trim().isEmpty || message.content.length > 2000) {
      throw StateError('Mesaj 1-2000 karakter olmalı.');
    }
    await put('messages', message.toMap());
    await _notify(
      message.receiverId,
      'Yeni mesaj: ${me.displayName}',
      message.content,
      'mesaj',
    );
  }

  @override
  Future<List<Message>> getMessagesForUser(String userId) async {
    if (_me().id != userId) {
      throw const AccessDenied('Başkasının mesajları okunamaz.');
    }
    final sent = await rows('messages', where: {'senderId': userId});
    final received = await rows('messages', where: {'receiverId': userId});
    final byId = {
      for (final m in [...sent, ...received]) m['id'] as String: m,
    };
    return byId.values.map(Message.fromMap).toList()
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
  }

  // ===================================================================
  // Bildirim ve e-posta
  // ===================================================================

  Future<void> _notify(
    String userId,
    String title,
    String body,
    String type,
  ) =>
      put(
        'notifications',
        AppNotification(
          id: Helpers.newId('n'),
          userId: userId,
          title: title,
          body: body,
          type: type,
          createdAt: _now,
        ).toMap(),
      );

  @override
  Future<List<AppNotification>> getNotifications(String userId) async {
    _selfOrSecretary(userId);
    final r = await rows('notifications', where: {'userId': userId});
    return r.map(AppNotification.fromMap).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> markNotificationsRead(String userId) async {
    _selfOrSecretary(userId);
    final unread = (await getNotifications(userId)).where((n) => !n.isRead);
    await putAll(
      'notifications',
      [for (final n in unread) (n..isRead = true).toMap()],
    );
  }

  /// Personel görünümünde geçici şifreler maskelenir: e-posta kaydını
  /// gören Öğrenci İşleri çalışanı bile öğrencinin şifresini göremez.
  static final RegExp _passwordLine = RegExp(r'(Geçici şifre:\s*)\S+');

  @override
  Future<List<EmailMessage>> getEmails({String? toUserId}) async {
    final me = _me();
    if (toUserId == null) {
      _secretary();
    } else {
      _selfOrSecretary(toUserId);
    }
    final r = await rows(
      'emails',
      where: toUserId == null ? const {} : {'toUserId': toUserId},
    );
    return r.map((m) {
      final mail = EmailMessage.fromMap(m);
      if (mail.toUserId == me.id) return mail;
      return EmailMessage(
        id: mail.id,
        toUserId: mail.toUserId,
        toAddress: mail.toAddress,
        fromName: mail.fromName,
        subject: mail.subject,
        body: mail.body.replaceAllMapped(
            _passwordLine, (x) => '${x.group(1)}•••••••• (gizlendi)'),
        category: mail.category,
        createdAt: mail.createdAt,
      );
    }).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> sendEmails(List<EmailMessage> emails) async {
    final me = _me();
    if (me.role == UserRole.ogrenci &&
        emails.any((e) => e.toUserId != me.id)) {
      throw const AccessDenied('Öğrenci yalnızca kendine onay e-postası alabilir.');
    }
    if (me.role == UserRole.hoca) {
      final mine = (await getCourses(teacherId: me.id)).map((c) => c.id).toSet();
      final allowed = (await _rawEnrollments())
          .where((e) => mine.contains(e.courseId))
          .map((e) => e.studentId)
          .toSet();
      if (emails.any((e) => e.toUserId != null && !allowed.contains(e.toUserId))) {
        throw const AccessDenied('Yalnızca kendi dersinizin öğrencilerine '
            'e-posta gönderebilirsiniz.');
      }
    }
    await putAll('emails', emails.map((e) => e.toMap()).toList());
    if (me.role != UserRole.ogrenci && emails.isNotEmpty) {
      await _audit('eposta', '${emails.length} e-posta: ${emails.first.subject}');
    }
  }

  // ===================================================================
  // Online sınav
  // ===================================================================

  @override
  Future<List<OnlineExam>> getExams({String? courseId}) async {
    final r = await rows(
      'exams',
      where: courseId == null ? const {} : {'courseId': courseId},
    );
    final exams = r.map(OnlineExam.fromMap).toList()
      ..sort((a, b) => b.startAt.compareTo(a.startAt));
    // Öğrenciye cevap anahtarı gönderilmez (sınav bitip sonuçlar açık
    // değilse doğru şık -1 yapılır).
    if (_session?.role == UserRole.ogrenci) {
      final now = DateTime.now();
      for (final e in exams) {
        if (!(e.showResults && now.isAfter(e.end))) {
          for (final q in e.questions) {
            q.correctIndex = -1;
          }
        }
      }
    }
    return exams;
  }

  @override
  Future<void> saveExam(OnlineExam exam) async {
    final course = await _ownCourse(exam.courseId);
    if (exam.title.trim().isEmpty) throw StateError('Sınav adı giriniz.');
    if (!exam.end.isAfter(exam.start)) {
      throw StateError('Bitiş zamanı başlangıçtan sonra olmalı.');
    }
    final window = exam.end.difference(exam.start).inMinutes;
    if (exam.durationMinutes < 1 || exam.durationMinutes > window) {
      throw StateError('Süre 1 dk ile sınav penceresi ($window dk) arasında olmalı.');
    }
    if (exam.questions.isEmpty) throw StateError('En az bir soru ekleyin.');
    for (final q in exam.questions) {
      if (q.text.trim().isEmpty ||
          q.options.length < 2 ||
          q.correctIndex < 0 ||
          q.correctIndex >= q.options.length ||
          q.points <= 0) {
        throw StateError('Her soruda metin, en az 2 şık, doğru cevap ve puan olmalı.');
      }
    }
    if (exam.componentId != null) {
      final scheme = await getGradingScheme(exam.courseId);
      if (!scheme.components.any((c) => c.id == exam.componentId)) {
        throw StateError('Bağlanan not bileşeni bulunamadı.');
      }
      if (scheme.isPublished(exam.componentId!)) {
        throw StateError('İlan edilmiş bir bileşene sınav bağlanamaz.');
      }
    }
    final isNew = (await rows('exams', where: {'id': exam.id})).isEmpty;
    if (!isNew && (await _rawSubmissions(examId: exam.id)).isNotEmpty) {
      throw StateError('Cevap gönderilmiş sınav değiştirilemez.');
    }
    await put('exams', exam.toMap());
    await _audit(isNew ? 'sinav_ekle' : 'sinav_guncelle', '${course.code}: ${exam.title}');
    if (!isNew) return;
    final settings = await getSettings();
    for (final e in await _rawEnrollments(courseId: exam.courseId)) {
      if (e.term != settings.term || !e.status.isActive) continue;
      await _notify(
        e.studentId,
        'Yeni online sınav',
        '${course.code} — ${exam.title} '
            '(${Helpers.formatDateTime(exam.startAt)} başlıyor)',
        'sinav',
      );
    }
  }

  @override
  Future<void> deleteExam(String id) async {
    final r = await rows('exams', where: {'id': id});
    if (r.isEmpty) return;
    final exam = OnlineExam.fromMap(r.first);
    final course = await _ownCourse(exam.courseId);
    if ((await _rawSubmissions(examId: id)).isNotEmpty) {
      throw StateError('Cevap gönderilmiş sınav silinemez (sınav kanıtı korunur).');
    }
    await remove('exams', {'id': id});
    await _audit('sinav_sil', '${course.code}: ${exam.title}');
  }

  Future<List<ExamSubmission>> _rawSubmissions({
    String? examId,
    String? studentId,
  }) async {
    final r = await rows('submissions', where: {
      if (examId != null) 'examId': examId,
      if (studentId != null) 'studentId': studentId,
    });
    return r.map(ExamSubmission.fromMap).toList();
  }

  /// Öğrenci yalnızca kendi cevap kağıdını görür.
  @override
  Future<List<ExamSubmission>> getSubmissions({
    String? examId,
    String? studentId,
  }) async {
    final me = _me();
    final list = await _rawSubmissions(examId: examId, studentId: studentId);
    if (me.role == UserRole.ogrenci) {
      return list.where((s) => s.studentId == me.id).toList();
    }
    return list;
  }

  @override
  Future<ExamSubmission> submitExam(
    OnlineExam clientExam,
    String studentId,
    List<int> answers,
    DateTime startedAt,
  ) async {
    final me = _me();
    if (me.id != studentId || me.role != UserRole.ogrenci) {
      throw const AccessDenied('Sınavı yalnızca öğrencinin kendisi gönderebilir.');
    }
    final previous =
        await _rawSubmissions(examId: clientExam.id, studentId: studentId);
    if (previous.isNotEmpty) return previous.first;

    // İstemciden gelen sınav nesnesine (soru, doğru şık, puan) güvenilmez.
    final r = await rows('exams', where: {'id': clientExam.id});
    if (r.isEmpty) throw StateError('Sınav bulunamadı.');
    final exam = OnlineExam.fromMap(r.first);
    final settings = await getSettings();
    final enrollment =
        await _enrollmentOf(settings.term, studentId, exam.courseId);
    if (enrollment == null || !enrollment.status.isActive) {
      throw const AccessDenied('Bu derse kayıtlı değilsiniz.');
    }
    final now = DateTime.now();
    const grace = Duration(minutes: 1);
    if (now.isBefore(exam.start) || now.isAfter(exam.end.add(grace))) {
      throw StateError('Sınav şu an açık değil.');
    }
    if (now.difference(startedAt) >
        Duration(minutes: exam.durationMinutes) + grace) {
      throw StateError('Sınav süresi aşıldı.');
    }

    var score = 0.0;
    for (var i = 0; i < exam.questions.length; i++) {
      if (i < answers.length && answers[i] == exam.questions[i].correctIndex) {
        score += exam.questions[i].points;
      }
    }
    final submission = ExamSubmission(
      examId: exam.id,
      studentId: studentId,
      answers: List.generate(
          exam.questions.length, (i) => i < answers.length ? answers[i] : -1),
      score: score,
      maxScore: exam.maxScore,
      startedAt: startedAt.toIso8601String(),
      submittedAt: _now,
    );
    await put('submissions', submission.toMap());

    // Sınav bir not bileşenine bağlıysa puan otomatik not çizelgesine yazılır
    // (bileşen henüz ilan edilmediyse).
    if (exam.componentId != null) {
      final scheme = await getGradingScheme(exam.courseId);
      if (!scheme.isPublished(exam.componentId!)) {
        enrollment.scores[exam.componentId!] =
            Helpers.fmtScore(GradeCalculator.round2(submission.percent));
        await put('enrollments', enrollment.toMap());
        await _recompute(exam.courseId);
      }
    }
    return submission;
  }

  // ===================================================================
  // Öğrenci kartı / yemekhane
  // ===================================================================

  @override
  Future<List<CardTransaction>> getCardTransactions(String userId) async {
    _selfOrSecretary(userId);
    final r = await rows('card_tx', where: {'userId': userId});
    return r.map(CardTransaction.fromMap).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<User> topUpCard(String userId, double amount) async {
    if (_me().id != userId) {
      throw const AccessDenied('Yalnızca kendi kartınıza yükleme yapabilirsiniz.');
    }
    if (amount.isNaN || amount < 1 || amount > 2000) {
      throw StateError('Yükleme tutarı 1 - 2.000 ₺ arasında olmalı.');
    }
    final user = await _rawUser(userId);
    if (user == null) throw StateError('Kullanıcı bulunamadı.');
    final value = GradeCalculator.round2(amount);
    user.cardBalance = GradeCalculator.round2(user.cardBalance + value);
    await put('users', user.toMap());
    await put(
      'card_tx',
      CardTransaction(
        id: Helpers.newId('tx'),
        userId: userId,
        amount: value,
        type: 'yukleme',
        description: 'Kart bakiye yükleme',
        createdAt: _now,
      ).toMap(),
    );
    await _notify(
      userId,
      'Bakiye yüklendi',
      'Kartınıza ${Helpers.money(value)} yüklendi. '
          'Güncel bakiye: ${Helpers.money(user.cardBalance)}',
      'kart',
    );
    return _redact(user);
  }

  @override
  Future<String?> payMeal(String userId, DateTime day) async {
    if (_me().id != userId) {
      throw const AccessDenied('Yalnızca kendi kartınızdan ödeme yapılır.');
    }
    final today = DateTime.now();
    if (Helpers.dateKey(day) != Helpers.dateKey(today)) {
      return 'Yalnızca bugünün yemeği için ödeme yapılabilir.';
    }
    if (day.weekday > 5) return 'Yemekhane hafta sonu kapalıdır.';
    final settings = await getSettings();
    final user = await _rawUser(userId);
    if (user == null) return 'Kullanıcı bulunamadı.';
    final key = Helpers.dateKey(day);
    final paid = await rows(
      'card_tx',
      where: {'userId': userId, 'date': key, 'type': 'yemek'},
    );
    if (paid.isNotEmpty) return 'Bu gün için yemek ücreti zaten ödendi.';
    if (user.cardBalance < settings.mealPrice) {
      return 'Yetersiz bakiye. Yemek ücreti: '
          '${Helpers.money(settings.mealPrice)}';
    }
    user.cardBalance = GradeCalculator.round2(user.cardBalance - settings.mealPrice);
    await put('users', user.toMap());
    await put(
      'card_tx',
      CardTransaction(
        id: Helpers.newId('tx'),
        userId: userId,
        amount: -settings.mealPrice,
        type: 'yemek',
        description: 'Yemekhane — ${Helpers.formatDate(day)}',
        date: key,
        createdAt: _now,
      ).toMap(),
    );
    return null;
  }

  // ===================================================================
  // Akademik takvim, yemekhane menüsü, ders değerlendirme anketi
  // ===================================================================

  @override
  Future<List<CalendarEvent>> getCalendarEvents() async {
    _me();
    return (await rows('calendar_events')).map(CalendarEvent.fromMap).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  @override
  Future<List<DailyMenu>> getMenus(DateTime from, DateTime to) async {
    _me();
    final start = Helpers.dateKey(from);
    final end = Helpers.dateKey(to);
    return (await rows('meal_menus'))
        .where((r) {
          final id = r['id'] as String;
          return id.compareTo(start) >= 0 && id.compareTo(end) <= 0;
        })
        .map(DailyMenu.fromMap)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));
  }

  @override
  Future<List<String>> getSurveyQuestions() async {
    _me();
    final r = await rows('survey_questions');
    r.sort((a, b) => (a['position'] as num).compareTo(b['position'] as num));
    return [for (final q in r) q['text'] as String];
  }

  static String _surveyKey(String studentId, String courseId, String term) =>
      '$studentId|$courseId|$term';

  @override
  Future<List<String>> getCompletedSurveys(String studentId) async {
    _selfOrSecretary(studentId);
    final term = (await getSettings()).term;
    return [
      for (final r in await rows('survey_completions', where: {'studentId': studentId}))
        if (r['term'] == term) r['courseId'] as String,
    ];
  }

  @override
  Future<void> submitSurvey(String courseId, List<int> answers) async {
    final me = _me();
    if (!me.isStudent) {
      throw const AccessDenied('Anketi yalnızca öğrenciler doldurur.');
    }
    final term = (await getSettings()).term;
    final enrolled = (await rows('enrollments', where: {
      'studentId': me.id,
      'courseId': courseId,
    }))
        .map(Enrollment.fromMap)
        .any((e) => e.term == term && e.status.isActive);
    if (!enrolled) throw StateError('Bu derse bu dönem kayıtlı değilsiniz.');
    final key = _surveyKey(me.id, courseId, term);
    if ((await rows('survey_completions', where: {'id': key})).isNotEmpty) {
      throw StateError('Bu dersin anketini zaten doldurdunuz.');
    }
    final questions = await getSurveyQuestions();
    if (answers.length != questions.length || answers.any((a) => a < 1 || a > 5)) {
      throw StateError('Tüm soruları 1-5 arasında cevaplayın.');
    }
    // Cevap ANONİM kaydedilir; ayrıca yalnızca "doldurdu" bilgisi tutulur.
    await put('survey_responses', {
      'id': Helpers.newId('anket'),
      'courseId': courseId,
      'term': term,
      'answers': jsonEncode(answers),
      'createdOn': Helpers.dateKey(DateTime.now()),
    });
    await put('survey_completions', {
      'id': key,
      'studentId': me.id,
      'courseId': courseId,
      'term': term,
    });
  }

  // ===================================================================
  // Öğrenci İşleri: akademik takvim, re'sen ders kaydı, danışman atama,
  // öğrenci talepleri
  // ===================================================================

  static const Set<String> calendarTypes = {'kayit', 'ders', 'sinav', 'tatil', 'diger'};

  @override
  Future<void> saveCalendarEvent(CalendarEvent event) async {
    _secretary();
    final title = event.title.trim();
    if (title.length < 3) throw StateError('Etkinlik adı en az 3 karakter olmalı.');
    if (!calendarTypes.contains(event.type)) {
      throw StateError('Geçersiz etkinlik türü.');
    }
    if (event.end.isBefore(event.start)) {
      throw StateError('Bitiş tarihi başlangıçtan önce olamaz.');
    }
    final isNew = event.id.isEmpty ||
        (await rows('calendar_events', where: {'id': event.id})).isEmpty;
    final saved = CalendarEvent(
      id: event.id.isEmpty ? Helpers.newId('takvim') : event.id,
      start: event.start,
      end: event.end,
      title: title,
      type: event.type,
      term: event.term ?? (await getSettings()).term,
    );
    await put('calendar_events', saved.toMap());
    await _audit(isNew ? 'takvim_ekle' : 'takvim_guncelle',
        '$title (${Helpers.formatDate(saved.start)} - ${Helpers.formatDate(saved.end)})');
  }

  @override
  Future<void> deleteCalendarEvent(String id) async {
    _secretary();
    final r = await rows('calendar_events', where: {'id': id});
    if (r.isEmpty) return;
    await remove('calendar_events', {'id': id});
    await _audit('takvim_sil', r.first['title'] as String);
  }

  @override
  Future<void> assignCourse(String studentId, String courseId) async {
    _secretary();
    final student = await _rawUser(studentId);
    if (student == null || student.role != UserRole.ogrenci) {
      throw StateError('Öğrenci bulunamadı.');
    }
    if (student.status != StudentStatus.aktif) {
      throw StateError('${student.name} aktif öğrenci değil '
          '(${student.status.label}); ders kaydı yapılamaz.');
    }
    final courses = await _courseMap();
    final course = courses[courseId];
    if (course == null) throw StateError('Ders bulunamadı.');
    final term = (await getSettings()).term;
    final id = Enrollment.makeId(term, studentId, courseId);
    final mine = (await _rawEnrollments(studentId: studentId))
        .where((e) => e.term == term)
        .toList();
    final existing = mine.where((e) => e.id == id).firstOrNull;
    if (existing != null && (existing.isActive || existing.status.isPending)) {
      throw StateError('${student.name} bu derse zaten kayıtlı '
          '(${existing.status.label}).');
    }
    final taken = (await _rawEnrollments(courseId: courseId))
        .where((e) => e.term == term && e.isActive)
        .length;
    if (taken >= course.quota) {
      throw StateError('${course.code} kontenjanı dolu ($taken/${course.quota}).');
    }
    final clash = RegistrationRules.conflictWith(course, [
      for (final e in mine)
        if (e.isActive && courses[e.courseId] != null) courses[e.courseId]!,
    ]);
    if (clash != null) {
      throw StateError('Ders saati çakışıyor: ${clash.code} '
          '(${clash.dayName} ${clash.timeRange}).');
    }
    final enrollment = Enrollment(
      id: id,
      studentId: studentId,
      courseId: courseId,
      term: term,
      status: EnrollmentStatus.kayitli,
      statusNote: 'Öğrenci İşleri tarafından kaydedildi',
      scores: existing?.scores,
      makeups: existing?.makeups,
    );
    await put('enrollments', enrollment.toMap());
    await _notify(studentId, 'Ders kaydı',
        '${course.code} ${course.name} dersine Öğrenci İşleri tarafından kaydınız yapıldı.',
        'kayit');
    await _audit('resen_kayit', '${student.name} » ${course.code}');
  }

  @override
  Future<void> unassignCourse(String enrollmentId) async {
    _secretary();
    final r = await rows('enrollments', where: {'id': enrollmentId});
    if (r.isEmpty) throw StateError('Kayıt bulunamadı.');
    final e = Enrollment.fromMap(r.first);
    if (e.term != (await getSettings()).term) {
      throw StateError('Geçmiş dönem kaydı silinemez.');
    }
    if (e.scores.isNotEmpty) {
      throw StateError('Notu girilmiş kayıt silinemez; öğrenci dersi '
          'ekle-bırak ile bırakmalıdır.');
    }
    final course = (await _courseMap())[e.courseId];
    final student = await _rawUser(e.studentId);
    await remove('enrollments', {'id': enrollmentId});
    await _notify(e.studentId, 'Ders kaydı silindi',
        '${course?.code ?? e.courseId} dersindeki kaydınız Öğrenci İşleri tarafından silindi.',
        'kayit');
    await _audit('resen_kayit_sil',
        '${student?.name ?? e.studentId} » ${course?.code ?? e.courseId}');
  }

  @override
  Future<int> assignAdvisor(List<String> studentIds, String advisorId) async {
    _secretary();
    final advisor = await _rawUser(advisorId);
    if (advisor == null || advisor.role != UserRole.hoca) {
      throw StateError('Danışman olarak bir akademisyen seçin.');
    }
    var changed = 0;
    final names = <String>[];
    for (final id in studentIds.toSet()) {
      final s = await _rawUser(id);
      if (s == null || s.role != UserRole.ogrenci) {
        throw StateError('Öğrenci bulunamadı: $id');
      }
      if (s.advisorId == advisorId) continue;
      s.advisorId = advisorId;
      await put('users', s.toMap());
      await _notify(s.id, 'Danışmanınız değişti',
          'Yeni danışmanınız: ${advisor.displayName}.', 'danisman');
      names.add(s.name);
      changed++;
    }
    if (changed > 0) {
      await _notify(advisorId, 'Yeni danışman öğrencileri',
          '$changed öğrenci danışmanlığınıza atandı: ${names.join(', ')}.',
          'danisman');
      await _audit('danisman_ata', '${advisor.displayName}: ${names.join(', ')}');
    }
    return changed;
  }

  /// ÇAP için GANO en az 3,00; yandal için 2,50; Erasmus için 2,20.
  static double? requestMinGano(String kind, String subject) => switch (kind) {
        'cap' => subject.contains('ÇAP') ? 3.0 : 2.5,
        'erasmus' => 2.2,
        _ => null,
      };

  static String _documentCode() {
    final r = Random.secure();
    return List.generate(4, (_) => '${r.nextInt(9000) + 1000}').join('-');
  }

  @override
  Future<StudentRequest> submitStudentRequest(StudentRequest input) async {
    final me = _me();
    if (me.role != UserRole.ogrenci) {
      throw const AccessDenied('Talepleri yalnızca öğrenciler oluşturur.');
    }
    final student = (await _rawUser(me.id))!;
    if (!StudentRequest.kinds.containsKey(input.kind)) {
      throw StateError('Geçersiz talep türü.');
    }
    final subject = input.subject.trim();
    if (subject.isEmpty) throw StateError('Talep türünü seçin.');
    final details = input.details.trim();
    if (input.kind != 'belge' && details.isEmpty) {
      throw StateError('Lütfen formu doldurun.');
    }
    if (details.length > 1000) throw StateError('Açıklama en fazla 1000 karakter olabilir.');
    if (input.kind != 'belge' && student.status != StudentStatus.aktif) {
      throw StateError('Kaydı aktif olmayan öğrenci başvuru yapamaz '
          '(${student.status.label}).');
    }
    final mine = await getStudentRequests(studentId: me.id);
    if (mine.any((r) => r.status.isOpen && r.kind == input.kind && r.subject == subject)) {
      throw StateError('Bu konuda incelenen bir talebiniz zaten var.');
    }
    final minGano = requestMinGano(input.kind, subject);
    if (minGano != null) {
      final gano = _ganoOf(await _rawEnrollments(studentId: me.id), await _courseMap());
      if (gano < minGano) {
        throw StateError('$subject için GANO en az '
            '${minGano.toStringAsFixed(2)} olmalı (sizin: ${gano.toStringAsFixed(2)}).');
      }
    }
    final instant = input.kind == 'belge' && subject == StudentRequest.instantDocument;
    final request = StudentRequest(
      id: Helpers.newId('talep'),
      studentId: me.id,
      kind: input.kind,
      subject: subject,
      details: details,
      status: instant ? RequestStatus.hazirlandi : RequestStatus.beklemede,
      code: instant ? _documentCode() : null,
      decidedBy: instant ? 'Otomatik (e-belge)' : null,
      decidedAt: instant ? _now : null,
    );
    await put('student_requests', request.toMap());
    if (!instant) {
      await _notifyRole(UserRole.sekreter, 'Yeni öğrenci talebi',
          '${student.name} (${student.studentNo}): ${request.kindLabel} - $subject',
          'talep');
    }
    await _audit('talep_olustur', '${request.kindLabel}: $subject');
    return request;
  }

  @override
  Future<List<StudentRequest>> getStudentRequests({String? studentId}) async {
    final me = _me();
    if (me.role == UserRole.hoca) {
      throw const AccessDenied('Öğrenci talepleri Öğrenci İşleri tarafından görülür.');
    }
    final id = me.role == UserRole.ogrenci ? me.id : studentId;
    if (me.role == UserRole.ogrenci && studentId != null && studentId != me.id) {
      throw const AccessDenied('Başka bir öğrencinin talepleri görüntülenemez.');
    }
    final r = await rows('student_requests', where: {if (id != null) 'studentId': id});
    return r.map(StudentRequest.fromMap).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<void> decideStudentRequest(
    String id, {
    required bool approve,
    String note = '',
  }) async {
    final me = _secretary();
    final r = await rows('student_requests', where: {'id': id});
    if (r.isEmpty) throw StateError('Talep bulunamadı.');
    final req = StudentRequest.fromMap(r.first);
    if (!req.status.isOpen) throw StateError('Bu talep zaten sonuçlandırıldı.');
    if (!approve && note.trim().isEmpty) {
      throw StateError('Ret gerekçesini yazın.');
    }
    req
      ..status = !approve
          ? RequestStatus.reddedildi
          : (req.kind == 'belge' ? RequestStatus.hazirlandi : RequestStatus.onaylandi)
      ..decisionNote = note.trim()
      ..decidedBy = me.name
      ..decidedAt = _now
      ..code = approve && req.kind == 'belge' ? _documentCode() : req.code;
    await put('student_requests', req.toMap());
    final result = switch (req.status) {
      RequestStatus.hazirlandi => 'belgeniz hazırlandı (doğrulama kodu: ${req.code})',
      RequestStatus.onaylandi => 'onaylandı',
      _ => 'reddedildi',
    };
    await _notify(req.studentId, 'Talebiniz sonuçlandı',
        '${req.kindLabel} (${req.subject}) $result.'
            '${req.decisionNote.isEmpty ? '' : ' Açıklama: ${req.decisionNote}'}',
        'talep');
    final student = await _rawUser(req.studentId);
    await _audit('talep_karar',
        '${student?.name ?? req.studentId}: ${req.kindLabel} - ${req.subject}: ${req.status.label}');
  }
}
