import '../models/app_models.dart';

/// Öğrenciye gönderilen giriş bilgisi (şifrenin açık hali sadece bu an
/// bilinir; veritabanına özeti yazılır).
class IssuedCredential {
  final User user;
  final String password;
  const IssuedCredential(this.user, this.password);
}

/// Kontenjan yerleştirmesinin özeti.
class PlacementReport {
  final int placed;
  final int rejected;
  final int notifiedStudents;

  /// Danışman onayı tamamlanmadığı için yerleştirmeye alınmayan öğrenci sayısı.
  final int waitingApproval;
  const PlacementReport({
    required this.placed,
    required this.rejected,
    required this.notifiedStudents,
    this.waitingApproval = 0,
  });
}

/// Giriş denemesinin sonucu.
class LoginResult {
  final User? user;
  final String? error;
  const LoginResult.ok(User this.user) : error = null;
  const LoginResult.fail(String this.error) : user = null;
  bool get success => user != null;
}

/// Servis katmanında yetkisiz işlem denemesi (ör. öğrencinin not kaydetmesi).
class AccessDenied implements Exception {
  final String message;
  const AccessDenied(this.message);
  @override
  String toString() => 'Yetkisiz işlem: $message';
}

/// Repository Pattern — uygulamanın veriye eriştiği TEK sözleşme.
///
/// Ekranlar SQLite'ı ya da bellekteki listeleri bilmez; sadece bu arayüzü
/// kullanır (10. hafta: "UI yalnızca soyut arayüzü tanır"). Böylece veri
/// kaynağı değişse bile tek satır ekran kodu değişmez.
///
/// Uygulamalar:
/// * [InMemoryDataService] — web / Chrome demo (bellekte)
/// * [SqliteDataService]   — Android / iOS (kalıcı sqflite)
/// İkisi de iş kurallarını [DataServiceBase]'ten devralır.
///
/// GÜVENLİK: Yazma işlemleri oturumdaki kullanıcının ([sessionUser]) rolüne
/// ve sahipliğine göre servis katmanında da denetlenir (ör. hoca yalnızca
/// KENDİ dersinin notunu girebilir). Arayüzde bir düğme yanlışlıkla açık
/// kalsa bile kural delinemez; her kritik işlem işlem kaydına (log) yazılır.
abstract class IDataService {
  Future<void> init();

  // ---------------------------------------------------- Oturum / güvenlik
  /// Oturum açan kullanıcı (yoksa null).
  User? get sessionUser;

  /// Kullanıcı adı + şifre kontrolü. Hatalı denemeleri sayar; 5 hatalı
  /// denemede hesabı 10 dakika kilitler. Başarılıysa oturumu başlatır.
  Future<LoginResult> authenticate(String username, String password);
  void endSession({String reason = 'Çıkış'});

  /// Eski şifre doğrulanır, yeni şifre politikaya uymalıdır.
  Future<void> changePassword(String oldPassword, String newPassword);

  /// Hoca: ofis (görüşme) saatlerini günceller.
  Future<void> updateOfficeHours(String text);

  /// Sekreter: kilitli hesabın kilidini açar.
  Future<void> unlockUser(String userId);

  /// Sekreter: öğrencinin kayıt durumunu değiştirir (mezun, kaydı silindi...).
  Future<void> setStudentStatus(String studentId, StudentStatus status,
      {String note = ''});

  /// Sekreter: işlem kayıtları (en yeni önce).
  Future<List<AuditEntry>> getAuditLog();

  // ------------------------------------------------------------ Ayarlar
  Future<SystemSettings> getSettings();
  Future<void> saveSettings(SystemSettings settings);

  // ------------------------------------------------------- Kullanıcılar
  Future<List<User>> getUsers({UserRole? role});
  Future<User?> getUser(String id);
  Future<User?> getUserByUsername(String username);
  Future<void> addUser(User user);
  Future<void> updateUser(User user);
  Future<void> deleteUser(String id);

  /// Toplu öğrenci ekleme (CSV / veri seti). Eklenen kayıt sayısını döner.
  Future<int> importUsers(List<User> users);

  /// Seçilen kullanıcılara yeni şifre üretir ve e-posta ile gönderir.
  Future<List<IssuedCredential>> issueCredentials(
    List<String> userIds, {
    required String senderName,
  });

  // --------------------------------------------------------- Derslikler
  Future<List<Classroom>> getClassrooms();
  Future<void> saveClassroom(Classroom classroom);
  Future<void> deleteClassroom(String id);

  // ------------------------------------------------------------ Dersler
  Future<List<Course>> getCourses({String? teacherId});

  /// Derslik/hoca saat çakışması, kapasite ve kontenjan servis tarafında da
  /// kontrol edilir; sorun varsa [StateError] fırlatır.
  Future<void> addCourse(Course course);
  Future<void> deleteCourse(String id);

  /// Hoca: dersin izlencesini (Bologna) günceller.
  Future<void> saveSyllabus(String courseId, Syllabus syllabus);

  // ------------------------------------------------- Ders kaydı (UBYS)
  /// Bu dönem her derse kayıtlı öğrenci sayısı (kontenjan doluluğu).
  /// Kişisel veri içermez; tüm roller görebilir.
  Future<Map<String, int>> getCourseLoad();

  Future<List<Enrollment>> getEnrollments({
    String? studentId,
    String? courseId,
  });
  Future<void> addEnrollment(Enrollment enrollment);

  /// Ders seçimi / ekle-bırak haftasında ders ekleme. Hata varsa mesajı döner.
  Future<String?> selectCourse(String studentId, String courseId);

  /// Seçimi geri alma veya ekle-bırakta bırakma talebi.
  Future<String?> dropCourse(String enrollmentId);

  /// Sekreter: kontenjana göre yerleştirme yapar, öğrencilere bildirim ve
  /// ders programı e-postası gönderir. Yalnızca danışman onayı tamamlanan
  /// öğrenciler yerleştirilir.
  Future<PlacementReport> runPlacement();

  /// Dönemlik kayıtlanma (danışman onayı) durumu.
  Future<TermRegistration> getRegistration(String studentId);
  Future<List<TermRegistration>> getRegistrations();

  /// Öğrenci: seçtiği dersleri danışman onayına gönderir.
  Future<String?> submitRegistration(String studentId);

  /// Danışman: kayıtlanmayı tamamlar ya da düzeltme için öğrenciye döndürür.
  Future<void> decideRegistration(
    String studentId, {
    required bool approve,
    String note = '',
  });

  /// Danışman: ekle-bırak talebini onaylar / reddeder.
  Future<void> decideRequest(
    String enrollmentId, {
    required bool approve,
    required String advisorName,
  });

  // ----------------------------------------------------- Not girişi
  Future<GradingScheme> getGradingScheme(String courseId);

  /// Planı kaydeder ve dersteki tüm öğrencilerin notlarını yeniden hesaplar.
  Future<void> saveGradingScheme(GradingScheme scheme);

  /// Toplu not kaydı: enrollmentId -> (bileşenId -> puan / "G").
  Future<void> saveScores(
    String courseId,
    Map<String, Map<String, String>> scores,
  );

  /// Tek bir sınavın (bileşenin) notlarını ilan eder; hücreler kilitlenir.
  Future<void> publishComponent(String courseId, String componentId);

  /// Dersi sonuçlandırır: harf notları ilan edilir, tablo kilitlenir.
  /// Geri alınamaz; sonrası yalnızca "not düzeltme" başvurusuyla değişir.
  Future<void> finalizeGrades(String courseId);

  // ------------------------------------------------ Dilekçe / başvurular
  Future<List<Petition>> getPetitions({String? studentId, String? courseId});

  /// Başvuruyu kurallara göre denetleyip kaydeder; hata varsa mesaj döner.
  Future<String?> submitPetition(Petition petition);

  /// Hoca: öğrencinin not itirazını inceler. Maddi hata varsa yeni notu
  /// önerir (yönetim kurulu onayına gider), yoksa itirazı reddeder.
  Future<void> reviewObjection(
    String petitionId, {
    required bool hasError,
    required String note,
    String? newValue,
  });

  /// Sekreter (yönetim kurulu kararını işler): kabul / ret.
  Future<void> decidePetition(
    String petitionId, {
    required bool approve,
    required String note,
  });

  // -------------------------------------------------- Danışman notları
  Future<List<AdvisorNote>> getAdvisorNotes(String studentId);
  Future<void> addAdvisorNote(String studentId, String text);

  // ----------------------------------------------------- Sınav programı
  Future<List<ExamSlot>> getExamSchedule();

  /// Salon ve öğrenci çakışması, salon kapasitesi kontrol edilir.
  Future<void> saveExamSlot(ExamSlot slot);
  Future<void> deleteExamSlot(String id);

  // ---------------------------------------------------------- Yoklama
  Future<List<AttendanceRecord>> getAttendance({
    String? courseId,
    String? studentId,
    String? date,
  });
  Future<void> saveAttendance(List<AttendanceRecord> records);
  Future<List<AttendanceSession>> getAttendanceSessions(String courseId);
  Future<void> saveAttendanceSession(
    AttendanceSession session,
    List<AttendanceRecord> records,
  );

  // ---------------------------------------------------------- Duyurular
  Future<List<Announcement>> getAnnouncements();

  /// Duyuruyu kaydeder, hedef öğrencilere kanal(lar)dan iletir.
  /// Ulaşılan kişi sayısını döner.
  Future<int> addAnnouncement(Announcement announcement);

  // ----------------------------------------------------------- Mesajlar
  Future<void> sendMessage(Message message);
  Future<List<Message>> getMessagesForUser(String userId);

  // ------------------------------------------------ Bildirim ve e-posta
  Future<List<AppNotification>> getNotifications(String userId);
  Future<void> markNotificationsRead(String userId);
  Future<List<EmailMessage>> getEmails({String? toUserId});
  Future<void> sendEmails(List<EmailMessage> emails);

  // ------------------------------------------------------ Online sınav
  Future<List<OnlineExam>> getExams({String? courseId});
  Future<void> saveExam(OnlineExam exam);
  Future<void> deleteExam(String id);
  Future<List<ExamSubmission>> getSubmissions({
    String? examId,
    String? studentId,
  });
  /// Sınav kayıtlı sürümüyle puanlanır (istemciden gelen soru/cevap
  /// anahtarına güvenilmez); süre ve kayıt kontrolü yapılır.
  Future<ExamSubmission> submitExam(
    OnlineExam exam,
    String studentId,
    List<int> answers,
    DateTime startedAt,
  );

  // ------------------------------------------- Öğrenci kartı / yemekhane
  Future<List<CardTransaction>> getCardTransactions(String userId);
  Future<User> topUpCard(String userId, double amount);

  /// Yemek ücretini karttan düşer. Bakiye yetersizse hata mesajı döner.
  Future<String?> payMeal(String userId, DateTime day);
}
