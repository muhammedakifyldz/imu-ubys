// ignore_for_file: avoid_relative_lib_imports
// Bu dosya UYGULAMANIN PARÇASI DEĞİLDİR: demo verisinin kaynağıdır.
// * server/bin/seed_uret.dart bu verilerden database/seed.sql üretir.
// * Testler bu verilerle iş kurallarını dener.
// Uygulama verileri yalnızca sunucudan (PostgreSQL) okur.
//
// Göreli import: hem Flutter testleri hem sunucu (saf Dart) kullanabilsin.
// Dışarıya yalnızca düz Map'ler verilir (model nesnesi değil).
import '../lib/models/app_models.dart';
import '../lib/utils/grade_calculator.dart';
import '../lib/utils/helpers.dart';
import '../lib/utils/security.dart';

/// İMÜ Bilgisayar Mühendisliği örnek verileri (kurgusal).
///
/// Demo hesapları (şifre hepsi için Demo1234 — şifre politikasına uygun):
/// * sekreter  — Öğrenci İşleri
/// * hoca      — Dr. Öğr. Üyesi Mehmet Demir (MAT101, BIL301 ... danışman)
/// * hoca2     — Doç. Dr. Zeynep Kaya
/// * hoca3     — Prof. Dr. Ahmet Şahin
/// * ogrenci   — Ali Çelik (3. sınıf, MAT101'den alttan)
/// * diğer öğrenciler: kullanıcı adı = öğrenci numarası
class DemoData {
  DemoData._();

  static const String demoPassword = 'Demo1234';
  static const String term = '2026-2027 Güz';
  static const String _domain = 'imu.edu.tr';

  /// Dönemin ilk günü (Pazartesi). 10 haftalık yoklama üretilir.
  static final DateTime termStart = DateTime(2026, 9, 28);
  static const int weeksDone = 10;

  static Map<String, List<Map<String, dynamic>>> build() {
    final users = _users();
    final courses = _courses();
    final enrollments = _enrollments();
    final schemes = _schemes();
    final (sessions, attendance) = _attendance(courses, enrollments);
    _scoreCurrentTerm(enrollments, schemes, attendance);

    return {
      'settings': [
        SystemSettings(
          phase: RegistrationPhase.ekleBirak,
          term: term,
          upperMinGano: 2.5,
          mealPrice: 40,
          gradePhase: GradeEntryPhase.yilIci,
          termStart: Helpers.dateKey(termStart),
        ).toMap(),
      ],
      'users': users.map((u) => u.toMap()).toList(),
      'classrooms': _classrooms().map((c) => c.toMap()).toList(),
      'courses': courses.map((c) => c.toMap()).toList(),
      'enrollments': enrollments.map((e) => e.toMap()).toList(),
      'grading': schemes.values.map((s) => s.toMap()).toList(),
      'attendance_sessions': sessions.map((s) => s.toMap()).toList(),
      'attendance': attendance.map((a) => a.toMap()).toList(),
      'announcements': _announcements().map((a) => a.toMap()).toList(),
      'messages': _messages().map((m) => m.toMap()).toList(),
      'notifications': _notifications().map((n) => n.toMap()).toList(),
      'emails': _emails().map((e) => e.toMap()).toList(),
      'exams': _exams().map((e) => e.toMap()).toList(),
      'submissions': _submissions().map((s) => s.toMap()).toList(),
      'card_tx': _cardTransactions().map((t) => t.toMap()).toList(),
      'registrations': _registrations(enrollments).map((r) => r.toMap()).toList(),
      'petitions': _petitions().map((p) => p.toMap()).toList(),
      'student_requests': _requests().map((r) => r.toMap()).toList(),
      'advisor_notes': _advisorNotes().map((n) => n.toMap()).toList(),
      'exam_schedule': _examSchedule().map((x) => x.toMap()).toList(),
      'calendar_events': _calendar().map((e) => e.toMap()).toList(),
      'meal_menus': _menus().map((m) => m.toMap()).toList(),
      'survey_questions': [
        for (var i = 0; i < _surveyQuestions.length; i++)
          {'id': 'q${i + 1}', 'position': i + 1, 'text': _surveyQuestions[i]},
      ],
      // Giriş ekranındaki hızlı demo düğmeleri (şifre tutulmaz; sunucu
      // yalnızca bu tablodaki hesaplara şifresiz demo girişine izin verir).
      'demo_accounts': [
        {'id': 's1', 'label': 'Sekreter', 'position': 1},
        {'id': 'h1', 'label': 'Akademisyen', 'position': 2},
        {'id': 'o1', 'label': 'Öğrenci', 'position': 3},
      ],
      'audit_log': [
        AuditEntry(
          id: 'log0',
          at: '2026-09-14T09:55:00.000',
          userId: 's1',
          userName: 'Ayşe Yılmaz',
          role: 'sekreter',
          action: 'kurulum',
          detail: 'Örnek veriler yüklendi ($term)',
        ).toMap(),
      ],
    };
  }

  // ------------------------------------------------------------ Kişiler
  static String _mail(String name, {bool student = false}) {
    final parts = name.split(' ').map(Helpers.asciiSlug).toList();
    return '${parts.join('.')}@${student ? 'ogr.' : ''}$_domain';
  }

  static List<User> _users() {
    final hash = Security.hashPassword(demoPassword);
    const sent = '2026-09-14T10:00:00.000';

    // Not: Gerçek sistemde her kullanıcının tuzu farklıdır; açılışı
    // hızlandırmak için örnek hesaplar aynı özeti paylaşır. Kullanıcı
    // şifresini değiştirdiğinde kendine özel tuzla yeniden özetlenir.
    User staff(String id, String name, String username, UserRole role,
            {String? title, String office = ''}) =>
        User(
          id: id,
          name: name,
          username: username,
          passwordHash: hash,
          role: role,
          email: _mail(name),
          title: title,
          credentialsSentAt: sent,
          officeHours: office,
        );

    User student(
      String id,
      String name,
      String no,
      int year,
      String advisor, {
      String? username,
      double balance = 100,
      bool credentials = true,
    }) =>
        User(
          id: id,
          name: name,
          username: username ?? no,
          passwordHash: credentials ? hash : '',
          role: UserRole.ogrenci,
          email: _mail(name, student: true),
          studentNo: no,
          classYear: year,
          advisorId: advisor,
          cardBalance: balance,
          credentialsSentAt: credentials ? sent : null,
        );

    return [
      staff('s1', 'Ayşe Yılmaz', 'sekreter', UserRole.sekreter),
      staff('h1', 'Mehmet Demir', 'hoca', UserRole.hoca,
          title: 'Dr. Öğr. Üyesi',
          office: 'Salı 14:00-16:00 • Mühendislik B-204'),
      staff('h2', 'Zeynep Kaya', 'hoca2', UserRole.hoca,
          title: 'Doç. Dr.', office: 'Çarşamba 10:00-12:00 • B-210'),
      staff('h3', 'Ahmet Şahin', 'hoca3', UserRole.hoca,
          title: 'Prof. Dr.', office: 'Pazartesi 15:00-16:30 • B-301'),
      // 3. sınıf
      // İletişim bilgileri uydurmadır (0500 hattı ve example.com örnek amaçlıdır).
      student('o1', 'Ali Çelik', '220101001', 3, 'h1',
          username: 'ogrenci', balance: 180)
        ..phone = '0500 000 00 01'
        ..personalEmail = 'ali.celik@example.com'
        ..address = 'Örnek Mah. Deneme Sok. No: 1, Üsküdar / İstanbul'
        ..emergencyName = 'Ayten Çelik (annesi)'
        ..emergencyPhone = '0500 000 00 02',
      student('o2', 'Elif Arslan', '220101002', 3, 'h1', balance: 260),
      student('o3', 'Burak Öztürk', '220101003', 3, 'h1', balance: 35),
      student('o4', 'Zehra Koç', '220101004', 3, 'h2'),
      student('o5', 'Emre Aydın', '220101005', 3, 'h2', balance: 80),
      student('o6', 'Selin Yıldız', '220101006', 3, 'h2', balance: 140),
      // 1. sınıf
      student('o7', 'Mert Kılıç', '250101001', 1, 'h3'),
      student('o8', 'Deniz Aksoy', '250101002', 1, 'h3'),
      student('o9', 'Ece Polat', '250101003', 1, 'h3'),
      student('o12', 'Kerem Tunç', '250101004', 1, 'h3',
          balance: 0, credentials: false),
      // 2. ve 4. sınıf
      student('o10', 'Can Erdem', '240101001', 2, 'h2'),
      student('o11', 'Hande Şen', '210101001', 4, 'h3'),
    ];
  }

  // ------------------------------------------------- Derslik ve dersler
  static List<Classroom> _classrooms() => [
        Classroom(
            id: 'r_a1', name: 'A-101 Amfi', building: 'A Blok',
            capacity: 120, type: 'Amfi'),
        Classroom(
            id: 'r_d101', name: 'D-101', building: 'D Blok', capacity: 60),
        Classroom(
            id: 'r_d102', name: 'D-102', building: 'D Blok', capacity: 45),
        Classroom(
            id: 'r_lab1', name: 'LAB-1', building: 'Mühendislik',
            capacity: 30, type: 'Laboratuvar'),
        Classroom(
            id: 'r_s1', name: 'S-201 Seminer', building: 'Mühendislik',
            capacity: 12, type: 'Seminer'),
      ];

  static List<Course> _courses() {
    Course c(
      String id,
      String code,
      String name,
      int credit,
      int ects,
      int year,
      String teacher,
      String room,
      int day,
      String start,
      String end,
      int quota, {
      String type = 'Zorunlu',
      bool practical = false,
      String syllabus = '',
    }) =>
        Course(
          id: id,
          code: code,
          name: name,
          credit: credit,
          ects: ects,
          classYear: year,
          teacherId: teacher,
          classroomId: room,
          day: day,
          startTime: start,
          endTime: end,
          quota: quota,
          type: type,
          practical: practical,
          syllabus: syllabus,
        );

    return [
      // 1. sınıf
      c('mat101', 'MAT101', 'Matematik I', 4, 6, 1, 'h1', 'r_a1', 2,
          '09:00', '11:50', 100),
      c('fiz101', 'FIZ101', 'Fizik I', 4, 5, 1, 'h3', 'r_a1', 1, '09:00',
          '11:50', 100),
      c('bil101', 'BIL101', 'Programlamaya Giriş', 4, 6, 1, 'h1', 'r_lab1',
          4, '09:00', '11:50', 30, practical: true),
      // 2. sınıf
      c('bil201', 'BIL201', 'Nesne Yönelimli Programlama', 3, 5, 2, 'h1',
          'r_lab1', 5, '13:00', '15:50', 30),
      c('bil203', 'BIL203', 'Ayrık Matematik', 3, 5, 2, 'h2', 'r_d102', 1,
          '13:00', '15:50', 45),
      c('mat201', 'MAT201', 'Diferansiyel Denklemler', 3, 5, 2, 'h3',
          'r_d102', 4, '09:00', '11:50', 45),
      // 3. sınıf
      c('bil301', 'BIL301', 'Mobil Programlama', 3, 5, 3, 'h1', 'r_lab1', 1,
          '13:00', '15:50', 30, syllabus: _bil301Syllabus.encode()),
      c('bil303', 'BIL303', 'Veritabanı Yönetim Sistemleri', 3, 6, 3, 'h2',
          'r_d101', 2, '13:00', '15:50', 60),
      c('bil305', 'BIL305', 'İşletim Sistemleri', 3, 5, 3, 'h1', 'r_d102', 3,
          '09:00', '11:50', 45),
      c('bil307', 'BIL307', 'Yazılım Mühendisliği', 3, 5, 3, 'h2', 'r_d101',
          4, '13:00', '15:50', 60),
      c('mat301', 'MAT301', 'Olasılık ve İstatistik', 3, 5, 3, 'h2',
          'r_d102', 5, '09:00', '11:50', 45),
      c('bil309', 'BIL309', 'Yapay Zekâya Giriş', 3, 4, 3, 'h3', 'r_s1', 3,
          '13:00', '14:50', 3, type: 'Seçmeli'),
      // 4. sınıf
      c('bil401', 'BIL401', 'Bitirme Projesi I', 2, 6, 4, 'h3', 'r_s1', 5,
          '09:00', '10:50', 12),
      c('bil403', 'BIL403', 'Bilgisayar Ağları', 3, 5, 4, 'h3', 'r_d101', 3,
          '15:00', '17:50', 60),
      c('bil405', 'BIL405', 'Siber Güvenlik', 3, 4, 4, 'h3', 'r_s1', 5,
          '13:00', '15:50', 10, type: 'Seçmeli'),
    ];
  }

  static final Syllabus _bil301Syllabus = Syllabus(
    objective: 'Flutter ile Android, iOS ve web için tek kod tabanından '
        'mobil uygulama geliştirmeyi öğretmek.',
    content: 'Dart dili, widget ağacı, durum yönetimi (setState, Provider), '
        'gezinme, asenkron programlama, yerel veritabanı (SQLite), '
        'Material 3 tasarım ve yayınlama.',
    outcomes: [
      'Dart dilinde nesne yönelimli ve asenkron kod yazar.',
      'Stateless/Stateful widget ayrımını kullanarak arayüz tasarlar.',
      'Provider ile uygulama durumunu yönetir.',
      'SQLite ile kalıcı veri saklayan bir uygulama geliştirir.',
    ],
    weekly: [
      'Dart temelleri', 'Fonksiyonlar ve sınıflar', 'Widget ağacı',
      'Layout: Row/Column/Stack', 'StatefulWidget ve setState',
      'Gezinme (Navigator)', 'Formlar ve doğrulama', 'Ara sınav',
      'Asenkron programlama, Future', 'Provider ile durum yönetimi',
      'SQLite (sqflite)', 'Material 3 ve tema', 'Test ve analiz',
      'Proje sunumları',
    ],
    resources: 'flutter.dev/docs • Ders notları (10. ve 11. hafta) • '
        'Dart & Flutter ek konular',
  );

  // ---------------------------------------------------------- Kayıtlar
  static const _classOne = ['mat101', 'fiz101', 'bil101'];
  static const _classTwo = ['bil201', 'bil203', 'mat201'];
  static const _classThree = ['bil301', 'bil303', 'bil305', 'bil307', 'mat301'];

  /// Harf -> transkriptte gösterilecek temsili ortalama.
  static const Map<String, double> _letterAvg = {
    'AA': 93, 'BA': 87, 'BB': 82, 'CB': 75, 'CC': 65, //
    'DC': 57, 'DD': 52, 'FF': 35, 'GR': 0,
  };

  static List<Enrollment> _enrollments() {
    final list = <Enrollment>[];

    void past(String student, String termName, Map<String, String> letters) {
      letters.forEach((course, letter) {
        list.add(Enrollment(
          id: Enrollment.makeId(termName, student, course),
          studentId: student,
          courseId: course,
          term: termName,
          status: EnrollmentStatus.tamamlandi,
          average: _letterAvg[letter],
          letterGrade: letter,
          createdAt: '2025-01-20T10:00:00.000',
        ));
      });
    }

    void now(String student, String course,
        {EnrollmentStatus status = EnrollmentStatus.kayitli, String? note}) {
      list.add(Enrollment(
        id: Enrollment.makeId(term, student, course),
        studentId: student,
        courseId: course,
        term: term,
        status: status,
        statusNote: note ?? 'Kontenjana yerleşti',
        createdAt: '2026-09-15T10:00:00.000',
      ));
    }

    // --- Geçmiş dönemler (transkript, GANO, alttan dersler) ---
    const y1 = '2024-2025 Güz';
    const y2 = '2025-2026 Güz';
    const third = {
      'o1': ['FF', 'CC', 'BB', 'CB', 'DC', 'CC'],
      'o2': ['AA', 'BA', 'AA', 'BA', 'AA', 'BB'],
      'o3': ['CC', 'DD', 'CB', 'CC', 'DC', 'DD'],
      'o4': ['BB', 'CB', 'BA', 'BB', 'CC', 'CB'],
      'o5': ['DC', 'CC', 'CC', 'DD', 'CC', 'DC'],
      'o6': ['BA', 'BB', 'AA', 'BB', 'BA', 'CB'],
    };
    third.forEach((s, l) {
      past(s, y1, {for (var i = 0; i < 3; i++) _classOne[i]: l[i]});
      past(s, y2, {for (var i = 0; i < 3; i++) _classTwo[i]: l[i + 3]});
    });
    past('o10', '2025-2026 Güz', {'mat101': 'CB', 'fiz101': 'GR', 'bil101': 'BB'});
    past('o11', '2023-2024 Güz', {'mat101': 'BB', 'fiz101': 'CC', 'bil101': 'BA'});
    past('o11', '2024-2025 Güz', {'bil201': 'BB', 'bil203': 'CB', 'mat201': 'CC'});
    past('o11', '2025-2026 Güz', {
      'bil301': 'BA', 'bil303': 'BB', 'bil305': 'CB', 'bil307': 'BB', //
      'mat301': 'CC', 'bil309': 'AA',
    });

    // --- Bu dönem ---
    for (final s in ['o1', 'o2', 'o3', 'o4', 'o5', 'o6']) {
      for (final c in _classThree) {
        now(s, c);
      }
    }
    now('o1', 'mat101', note: 'Alttan (zorunlu)');
    now('o2', 'bil403', note: 'Üstten');
    for (final s in ['o2', 'o4', 'o6']) {
      now(s, 'bil309');
    }
    now('o1', 'bil309',
        status: EnrollmentStatus.reddedildi, note: 'Kontenjan dolu');
    for (final s in ['o7', 'o8', 'o9', 'o12']) {
      for (final c in _classOne) {
        now(s, c);
      }
    }
    for (final c in _classTwo) {
      now('o10', c);
    }
    now('o10', 'fiz101', note: 'Alttan (zorunlu)');
    for (final c in ['bil401', 'bil403', 'bil405']) {
      now('o11', c);
    }

    // --- Ekle-bırak talepleri (danışman h1 onayı bekliyor) ---
    now('o2', 'bil405',
        status: EnrollmentStatus.ekleTalebi, note: 'Üstten');
    list.removeWhere(
        (e) => e.id == Enrollment.makeId(term, 'o3', 'bil307'));
    now('o3', 'bil307',
        status: EnrollmentStatus.birakTalebi,
        note: 'Danışman onayı bekleniyor');
    return list;
  }

  // ------------------------------------------------- Değerlendirme planı
  static Map<String, GradingScheme> _schemes() {
    GradingScheme scheme(String course, List<GradeComponent> comps) =>
        GradingScheme(
          courseId: course,
          components: comps,
          scale: GradingScheme.defaultScale(),
        );
    GradeComponent comp(String id, String type, String name, double w) =>
        GradeComponent(id: id, type: type, name: name, weight: w);

    final map = <String, GradingScheme>{};
    for (final c in _courses()) {
      map[c.id] = GradingScheme.defaults(c.id);
    }
    // Vize %20 + 5 ödev x %6 (=%30) + Proje %10 + Final %40
    // (İMÜ: yarıyıl sonu sınavının katkısı %40-%60 arasında olmalı.)
    map['bil301'] = scheme('bil301', [
      comp('vize1', 'vize', 'Vize', 20),
      for (var i = 1; i <= 5; i++) comp('odev$i', 'odev', 'Ödev $i', 6),
      comp('proje', 'proje', 'Proje', 10),
      comp('final', 'final', 'Final', 40),
    ]);
    map['bil307'] = scheme('bil307', [
      comp('vize1', 'vize', 'Vize', 30),
      comp('proje', 'proje', 'Proje', 30),
      comp('final', 'final', 'Final', 40),
    ]);
    map['mat301'] = scheme('mat301', [
      comp('vize1', 'vize', 'Vize', 35),
      comp('quiz1', 'quiz', 'Quiz', 15),
      comp('final', 'final', 'Final', 50),
    ]);
    map['bil303'] = scheme('bil303', [
      comp('vize1', 'vize', 'Vize', 40),
      comp('final', 'final', 'Final', 60),
    ]);

    // İlan edilen (öğrencinin görebildiği) yıl içi notlar. BIL301 vizesi
    // dün ilan edildi: 3 iş günlük itiraz süresi demoda açık kalır.
    final yesterday =
        DateTime.now().subtract(const Duration(days: 1)).toIso8601String();
    const vizeIlan = '2026-12-04T16:00:00.000';
    map['bil301']!.publishedComponents.addAll({
      'odev1': '2026-10-23T17:00:00.000',
      'odev2': '2026-11-13T17:00:00.000',
      'vize1': yesterday,
    });
    for (final id in ['bil303', 'bil305', 'mat301', 'bil201', 'bil203',
        'fiz101', 'bil101', 'mat101']) {
      map[id]!.publishedComponents['vize1'] = vizeIlan;
    }
    // BIL307 vizesi kaydedildi ama henüz ilan edilmedi (öğrenci göremez).
    return map;
  }

  /// Öğrencilerin "seviyesi": örnek notları gerçekçi dağıtmak için.
  static const Map<String, int> _ability = {
    'o1': 64, 'o2': 91, 'o3': 47, 'o4': 76, 'o5': 56, 'o6': 83, //
    'o7': 85, 'o8': 58, 'o9': 45, 'o10': 70, 'o11': 73, 'o12': 60,
  };

  static String _score(String student, String course, int k) {
    final base = _ability[student] ?? 60;
    final noise = (student.codeUnits.last * 13 + course.length * 7 +
            course.codeUnits.last * 3 + k * 11) %
        21;
    return (base + noise - 10).clamp(0, 100).toString();
  }

  static void _scoreCurrentTerm(
    List<Enrollment> enrollments,
    Map<String, GradingScheme> schemes,
    List<AttendanceRecord> attendance,
  ) {
    // Hangi bileşenlerin notu girildi (yıl içi: 10. hafta).
    // Final notları "Dönem sonu" not giriş aşamasında girilir.
    const entered = {
      'bil301': ['vize1', 'odev1', 'odev2', 'odev3'],
      'bil303': ['vize1'],
      'bil305': ['vize1'],
      'bil307': ['vize1'],
      'mat301': ['vize1'], // quiz1 online sınavla girilecek
      'bil201': ['vize1'],
      'bil203': ['vize1'],
      'fiz101': ['vize1'],
      'bil101': ['vize1'],
    };
    // MAT101 vize notları: o9 sınava girmedi (G) ve mazeret başvurusu yaptı.
    const mat101 = {
      'o1': {'vize1': '70'},
      'o7': {'vize1': '85'},
      'o8': {'vize1': '30'},
      'o9': {'vize1': 'G'},
      'o12': {'vize1': '55'},
    };

    final absences = <String, int>{};
    for (final a in attendance) {
      if (!a.isPresent) {
        final key = '${a.courseId}_${a.studentId}';
        absences[key] = (absences[key] ?? 0) + 1;
      }
    }

    for (final e in enrollments) {
      if (e.term != term || !e.status.isActive) continue;
      if (e.courseId == 'mat101') {
        e.scores = Map.of(mat101[e.studentId] ?? const {});
      } else {
        final ids = entered[e.courseId] ?? const <String>[];
        e.scores = {
          for (var k = 0; k < ids.length; k++)
            ids[k]: _score(e.studentId, e.courseId, k),
        };
        if (e.courseId == 'bil301' && e.studentId == 'o3') {
          e.scores['odev2'] = 'G';
        }
        // Onaylanmış mazeret: o6 BIL305 vizesine raporla giremedi; hoca
        // mazeret sınavı notunu girecek.
        if (e.courseId == 'bil305' && e.studentId == 'o6') {
          e.scores.remove('vize1');
          e.makeups = ['vize1'];
        }
      }
      final result = GradeCalculator.evaluate(
        schemes[e.courseId]!,
        e.scores,
        absences: absences['${e.courseId}_${e.studentId}'] ?? 0,
      );
      e
        ..average = result.average
        ..letterGrade = result.letter
        ..resultNote = result.note;
    }
  }

  // ------------------------------------------------------------ Yoklama
  static (List<AttendanceSession>, List<AttendanceRecord>) _attendance(
    List<Course> courses,
    List<Enrollment> enrollments,
  ) {
    final sessions = <AttendanceSession>[];
    final records = <AttendanceRecord>[];
    // Özel durumlar: o3 BIL301'den devamsızlıktan kalır (5 hafta),
    // o5 sınırda (4 hafta).
    const special = {
      'bil301_o3': {1, 3, 4, 6, 8},
      'bil301_o5': {2, 5, 7, 9},
      'mat101_o1': {2, 6},
    };

    for (final c in courses) {
      final students = enrollments
          .where((e) => e.term == term && e.courseId == c.id && e.isActive)
          .map((e) => e.studentId)
          .toList();
      if (students.isEmpty) continue;
      for (var w = 0; w < weeksDone; w++) {
        final day = termStart.add(Duration(days: w * 7 + c.day - 1));
        final key = Helpers.dateKey(day);
        sessions.add(AttendanceSession(
          courseId: c.id,
          date: key,
          startTime: c.startTime,
          endTime: c.endTime,
          createdAt: day.toIso8601String(),
        ));
        for (var i = 0; i < students.length; i++) {
          final s = students[i];
          final override = special['${c.id}_$s'];
          final absent = override != null
              ? override.contains(w)
              : (i * 7 + c.code.codeUnits.last * 3 + w * 5) % 13 == 0;
          records.add(AttendanceRecord(
            courseId: c.id,
            studentId: s,
            date: key,
            isPresent: !absent,
          ));
        }
      }
    }
    return (sessions, records);
  }

  // ------------------------------------------- Duyuru, mesaj, bildirim
  static List<Announcement> _announcements() => [
        Announcement(
          id: 'a1',
          authorId: 's1',
          authorName: 'Ayşe Yılmaz (Öğrenci İşleri)',
          authorRole: 'sekreter',
          courseId: null,
          title: 'Ekle-bırak haftası başladı',
          content: 'Ekle-bırak işlemleri 11 Aralık 17:00\'ye kadar OBS '
              'üzerinden yapılabilir. Talepleriniz danışman onayından '
              'sonra kesinleşir.',
          channels: const ['uygulama', 'eposta'],
          timestamp: '2026-12-07T09:00:00.000',
        ),
        Announcement(
          id: 'a2',
          authorId: 'h1',
          authorName: 'Dr. Öğr. Üyesi Mehmet Demir',
          authorRole: 'hoca',
          courseId: 'bil301',
          title: 'Proje teslim tarihi',
          content: 'Flutter dönem projeleri 25 Aralık\'a kadar teslim '
              'edilecektir. Sunumlar son hafta yapılacaktır.',
          channels: const ['uygulama', 'eposta', 'classroom'],
          timestamp: '2026-12-02T14:30:00.000',
        ),
        Announcement(
          id: 'a3',
          authorId: 'h2',
          authorName: 'Doç. Dr. Zeynep Kaya',
          authorRole: 'hoca',
          courseId: null,
          title: 'Ofis saatleri',
          content: 'Bu dönem ofis saatlerim Çarşamba 10:00-12:00 arasıdır '
              '(B-210).',
          channels: const ['uygulama'],
          timestamp: '2026-11-20T11:00:00.000',
        ),
        Announcement(
          id: 'a4',
          authorId: 'h1',
          authorName: 'Dr. Öğr. Üyesi Mehmet Demir',
          authorRole: 'hoca',
          courseId: 'mat101',
          title: 'Ara sınav sonuçları ilan edildi',
          content: 'MAT101 ara sınav notları ilan edilmiştir. Maddi hata '
              'iddiası için ilanı izleyen 3 iş günü içinde OBS üzerinden '
              'itiraz edebilirsiniz.',
          channels: const ['uygulama', 'classroom'],
          timestamp: '2026-12-05T16:00:00.000',
        ),
      ];

  static List<Message> _messages() => [
        Message(
          id: 'm1',
          senderId: 'o1',
          senderName: 'Ali Çelik',
          receiverId: 'h1',
          content: 'Hocam merhaba, 3. ödevin teslim tarihini '
              'öğrenebilir miyim?',
          timestamp: '2026-12-03T10:15:00.000',
        ),
        Message(
          id: 'm2',
          senderId: 'h1',
          senderName: 'Dr. Öğr. Üyesi Mehmet Demir',
          receiverId: 'o1',
          content: 'Merhaba Ali, 3. ödev cuma 23:59\'a kadar teslim edilebilir.',
          timestamp: '2026-12-03T11:02:00.000',
        ),
      ];

  static List<AppNotification> _notifications() => [
        AppNotification(
          id: 'n1',
          userId: 'o1',
          title: 'Ders alınamadı',
          body: 'Kontenjan dolduğu için BIL309 - Yapay Zekâya Giriş dersine '
              'kaydınız yapılamadı. Ekle-bırak haftasında danışmanınızla '
              'başka ders seçebilirsiniz.',
          type: 'kayit',
          createdAt: '2026-09-20T09:00:00.000',
        ),
        AppNotification(
          id: 'n2',
          userId: 'o1',
          title: 'Ders programınız hazır',
          body: '$term dönemi için 6 derse kayıtlısınız (32 AKTS).',
          type: 'kayit',
          createdAt: '2026-09-20T09:00:01.000',
        ),
        AppNotification(
          id: 'n3',
          userId: 'h1',
          title: 'Ekle-bırak talebi',
          body: 'Elif Arslan, BIL405 - Siber Güvenlik dersini eklemek istiyor.',
          type: 'danisman',
          createdAt: '2026-12-07T13:00:00.000',
        ),
      ];

  static List<EmailMessage> _emails() => [
        EmailMessage(
          id: 'mail1',
          toUserId: 'o1',
          toAddress: _mail('Ali Çelik', student: true),
          fromName: 'Ayşe Yılmaz',
          subject: 'İMÜ OBS giriş bilgileriniz',
          body: 'Sayın Ali Çelik,\n\nÖğrenci Bilgi Sistemi hesabınız '
              'oluşturulmuştur.\n\nKullanıcı adı: ogrenci\nGeçici şifre: '
              '$demoPassword\n\nÖğrenci İşleri — Ayşe Yılmaz',
          category: 'giris',
          createdAt: '2026-09-14T10:00:00.000',
        ),
        EmailMessage(
          id: 'mail2',
          toUserId: 'o1',
          toAddress: _mail('Ali Çelik', student: true),
          fromName: 'Öğrenci İşleri',
          subject: '$term ders kaydı sonucu ve ders programınız',
          body: 'Sayın Ali Çelik,\n\n$term dönemi ders programınız:\n\n'
              '• Pazartesi 13:00 - 15:50  BIL301 - Mobil Programlama\n'
              '• Salı 09:00 - 11:50  MAT101 - Matematik I\n'
              '• Salı 13:00 - 15:50  BIL303 - Veritabanı Yönetim Sistemleri\n'
              '• Çarşamba 09:00 - 11:50  BIL305 - İşletim Sistemleri\n'
              '• Perşembe 13:00 - 15:50  BIL307 - Yazılım Mühendisliği\n'
              '• Cuma 09:00 - 11:50  MAT301 - Olasılık ve İstatistik\n\n'
              'Kontenjan dolduğu için alınamayan: BIL309 - Yapay Zekâya Giriş',
          category: 'kayit',
          createdAt: '2026-09-20T09:00:00.000',
        ),
      ];

  // ------------------------------------------------------- Online sınav
  static List<OnlineExam> _exams() {
    final now = DateTime.now();
    return [
      OnlineExam(
        id: 'ex1',
        courseId: 'bil301',
        title: 'Flutter Widget Kısa Sınavı',
        description: '5 soru, 15 dakika. Tek giriş hakkınız vardır.',
        startAt: now.subtract(const Duration(days: 1)).toIso8601String(),
        endAt: now.add(const Duration(days: 6)).toIso8601String(),
        durationMinutes: 15,
        questions: [
          ExamQuestion(
            text: 'Durumu (state) değişebilen widget hangisidir?',
            options: ['StatelessWidget', 'StatefulWidget', 'InheritedWidget',
                'RenderObject'],
            correctIndex: 1,
            points: 20,
          ),
          ExamQuestion(
            text: 'Provider ile dinlemeden (listen: false) erişim için '
                'hangisi kullanılır?',
            options: ['context.watch', 'context.read', 'setState', 'build'],
            correctIndex: 1,
            points: 20,
          ),
          ExamQuestion(
            text: 'Asenkron veriyi ekranda göstermek için kullanılan widget?',
            options: ['FutureBuilder', 'Container', 'Expanded', 'Padding'],
            correctIndex: 0,
            points: 20,
          ),
          ExamQuestion(
            text: 'ChangeNotifier dinleyicilerini hangi metot uyarır?',
            options: ['dispose()', 'initState()', 'notifyListeners()',
                'didUpdateWidget()'],
            correctIndex: 2,
            points: 20,
          ),
          ExamQuestion(
            text: 'sqflite paketi hangi platformda doğrudan çalışmaz?',
            options: ['Android', 'iOS', 'Web', 'macOS'],
            correctIndex: 2,
            points: 20,
          ),
        ],
      ),
      OnlineExam(
        id: 'ex2',
        courseId: 'mat301',
        title: 'Olasılık Quiz',
        description: 'Sonuç not çizelgesinde "Quiz" bileşenine işlenir.',
        startAt: now.add(const Duration(days: 2)).toIso8601String(),
        endAt: now.add(const Duration(days: 2, hours: 2)).toIso8601String(),
        durationMinutes: 20,
        componentId: 'quiz1',
        questions: [
          ExamQuestion(
            text: 'Hilesiz bir zar atıldığında 6 gelme olasılığı?',
            options: ['1/2', '1/3', '1/6', '1/12'],
            correctIndex: 2,
            points: 50,
          ),
          ExamQuestion(
            text: 'İki bağımsız olay için P(A ve B) = ?',
            options: ['P(A)+P(B)', 'P(A)·P(B)', 'P(A)-P(B)', '1'],
            correctIndex: 1,
            points: 50,
          ),
        ],
      ),
      OnlineExam(
        id: 'ex3',
        courseId: 'bil303',
        title: 'SQL Kısa Sınavı',
        startAt: now.subtract(const Duration(days: 10)).toIso8601String(),
        endAt: now.subtract(const Duration(days: 9)).toIso8601String(),
        durationMinutes: 10,
        questions: [
          ExamQuestion(
            text: 'Tablodan veri okuyan SQL komutu?',
            options: ['INSERT', 'SELECT', 'UPDATE', 'DROP'],
            correctIndex: 1,
          ),
          ExamQuestion(
            text: 'Birincil anahtarın kısaltması?',
            options: ['FK', 'PK', 'UK', 'IX'],
            correctIndex: 1,
          ),
        ],
      ),
    ];
  }

  static List<ExamSubmission> _submissions() {
    final when = DateTime.now().subtract(const Duration(days: 10));
    return [
      ExamSubmission(
        examId: 'ex3',
        studentId: 'o1',
        answers: [1, 0],
        score: 10,
        maxScore: 20,
        startedAt: when.toIso8601String(),
        submittedAt: when.add(const Duration(minutes: 6)).toIso8601String(),
      ),
      ExamSubmission(
        examId: 'ex3',
        studentId: 'o2',
        answers: [1, 1],
        score: 20,
        maxScore: 20,
        startedAt: when.toIso8601String(),
        submittedAt: when.add(const Duration(minutes: 4)).toIso8601String(),
      ),
    ];
  }

  // ------------------------------------------- Kayıtlanma ve dilekçeler
  /// Bu dönem dersi olan herkesin kaydı danışmanca onaylanmıştır
  /// (kayıtlanma tamamlandı -> ekle-bırak haftasındayız).
  static List<TermRegistration> _registrations(List<Enrollment> enrollments) {
    final students = enrollments
        .where((e) => e.term == term)
        .map((e) => e.studentId)
        .toSet();
    return [
      for (final s in students)
        TermRegistration(
          studentId: s,
          term: term,
          stage: RegistrationStage.onaylandi,
          updatedAt: '2026-09-18T15:00:00.000',
        ),
    ];
  }

  /// Öğrenci İşleri'ne gelen talepler (staj, Erasmus, belge).
  static List<StudentRequest> _requests() => [
        StudentRequest(
          id: 'talep1',
          studentId: 'o2',
          kind: 'staj',
          subject: '20 iş günü (Staj I)',
          details: 'Kurum / şirket adı: Örnek Yazılım A.Ş.\n'
              'Şehir ve başlangıç tarihi: İstanbul, 30.06.2027',
          createdAt: '2026-12-10T10:15:00.000',
        ),
        StudentRequest(
          id: 'talep2',
          studentId: 'o4',
          kind: 'belge',
          subject: 'Transkript (onaylı)',
          details: 'Burs başvurusu için',
          createdAt: '2026-12-11T09:40:00.000',
        ),
        StudentRequest(
          id: 'talep3',
          studentId: 'o1',
          kind: 'belge',
          subject: StudentRequest.instantDocument,
          status: RequestStatus.hazirlandi,
          code: '4821-1937-5520-6014',
          decidedBy: 'Otomatik (e-belge)',
          createdAt: '2026-11-20T14:05:00.000',
          decidedAt: '2026-11-20T14:05:00.000',
        ),
        StudentRequest(
          id: 'talep4',
          studentId: 'o6',
          kind: 'erasmus',
          subject: 'Bahar dönemi',
          details: 'Tercih edilen üniversite: (örnek) Avrupa Teknik Üniversitesi\n'
              'Yabancı dil puanı: 78',
          status: RequestStatus.onaylandi,
          decisionNote: 'Erasmus Koordinatörlüğü listesine eklendi.',
          decidedBy: 'Ayşe Yılmaz',
          createdAt: '2026-11-02T11:00:00.000',
          decidedAt: '2026-11-05T15:30:00.000',
        ),
      ];

  static List<Petition> _petitions() => [
        Petition(
          id: 'p1',
          type: PetitionType.mazeret,
          status: PetitionStatus.beklemede,
          studentId: 'o9',
          requesterId: 'o9',
          requesterName: 'Ece Polat',
          courseId: 'mat101',
          componentId: 'vize1',
          category: 'diger',
          reason: 'Sınav günü yaşadığım ulaşım kazası nedeniyle sınava '
              'yetişemedim; tutanak ektedir.',
          createdAt: '2026-12-04T10:20:00.000',
        ),
        Petition(
          id: 'p2',
          type: PetitionType.notItiraz,
          status: PetitionStatus.hocaInceliyor,
          studentId: 'o4',
          requesterId: 'o4',
          requesterName: 'Zehra Koç',
          courseId: 'bil301',
          componentId: 'vize1',
          reason: '3. sorunun puanının toplama eklenmediğini düşünüyorum, '
              'kağıdımın yeniden incelenmesini rica ederim.',
        ),
        Petition(
          id: 'p3',
          type: PetitionType.mazeret,
          status: PetitionStatus.onaylandi,
          studentId: 'o6',
          requesterId: 'o6',
          requesterName: 'Selin Yıldız',
          courseId: 'bil305',
          componentId: 'vize1',
          category: 'saglik',
          reason: 'Sınav günü hastaneye kaldırıldım, sağlık raporum ektedir.',
          decisionNote: 'Fakülte Yönetim Kurulu kararı ile mazeret sınavı '
              'hakkı verilmiştir.',
          decidedBy: 'Ayşe Yılmaz',
          createdAt: '2026-12-03T09:00:00.000',
          decidedAt: '2026-12-07T14:00:00.000',
        ),
        Petition(
          id: 'p4',
          type: PetitionType.kayitDondurma,
          status: PetitionStatus.beklemede,
          studentId: 'o5',
          requesterId: 'o5',
          requesterName: 'Emre Aydın',
          category: 'sonradan',
          semesters: 1,
          reason: 'Dönem içinde ortaya çıkan ailevi zorunluluk nedeniyle '
              'bu yarıyıl kaydımı dondurmak istiyorum.',
          createdAt: '2026-12-08T11:30:00.000',
        ),
      ];

  static List<AdvisorNote> _advisorNotes() => [
        AdvisorNote(
          id: 'an1',
          studentId: 'o1',
          advisorId: 'h1',
          advisorName: 'Dr. Öğr. Üyesi Mehmet Demir',
          text: 'MAT101 alttan alınıyor; final öncesi ofis saatine davet edildi.',
          createdAt: '2026-10-06T14:20:00.000',
        ),
        AdvisorNote(
          id: 'an2',
          studentId: 'o3',
          advisorId: 'h1',
          advisorName: 'Dr. Öğr. Üyesi Mehmet Demir',
          text: 'BIL301 devamsızlığı sınırı aştı (DZ). BIL307 bırakma '
              'talebi görüşüldü.',
          createdAt: '2026-12-07T15:10:00.000',
        ),
      ];

  /// Sınav programı: ara sınavlar 10. haftada yapıldı, finaller Ocak'ta.
  static List<ExamSlot> _examSchedule() {
    ExamSlot slot(String course, String kind, String date, String start,
            String end, List<String> rooms) =>
        ExamSlot(
          id: 'x_${course}_$kind',
          courseId: course,
          kind: kind,
          date: date,
          startTime: start,
          endTime: end,
          roomIds: rooms,
        );
    return [
      slot('bil301', 'vize', '2026-11-30', '13:00', '14:30', ['r_lab1']),
      slot('mat101', 'vize', '2026-12-01', '09:30', '11:00', ['r_a1']),
      slot('bil303', 'vize', '2026-12-01', '13:30', '15:00', ['r_d101']),
      slot('bil305', 'vize', '2026-12-02', '09:30', '11:00', ['r_d102']),
      slot('bil307', 'vize', '2026-12-03', '13:30', '15:00', ['r_d101']),
      slot('mat301', 'vize', '2026-12-04', '09:30', '11:00', ['r_d102']),
      slot('bil301', 'final', '2027-01-11', '13:00', '15:00', ['r_lab1']),
      slot('mat101', 'final', '2027-01-12', '09:30', '11:30', ['r_a1']),
      slot('bil303', 'final', '2027-01-12', '13:30', '15:30', ['r_d101']),
      slot('bil305', 'final', '2027-01-13', '09:30', '11:30', ['r_d102']),
      slot('bil307', 'final', '2027-01-14', '13:30', '15:30', ['r_d101']),
      slot('mat301', 'final', '2027-01-15', '09:30', '11:30', ['r_d102']),
    ];
  }

  // ------------------------------------------------------ Kart hareketi
  static List<CardTransaction> _cardTransactions() => [
        CardTransaction(
          id: 'tx1',
          userId: 'o1',
          amount: 300,
          type: 'yukleme',
          description: 'Kart bakiye yükleme',
          createdAt: '2026-11-30T08:40:00.000',
        ),
        for (var i = 0; i < 3; i++)
          CardTransaction(
            id: 'tx_meal$i',
            userId: 'o1',
            amount: -40,
            type: 'yemek',
            description: 'Yemekhane — 0${i + 1}.12.2026',
            date: '2026-12-0${i + 1}',
            createdAt: '2026-12-0${i + 1}T12:10:00.000',
          ),
      ];

  // ------------------------------------------------------------------
  // Akademik takvim, yemekhane menüsü, anket soruları
  // ------------------------------------------------------------------

  /// 2026-2027 akademik takvimi (örnek).
  static List<CalendarEvent> _calendar() => [
      CalendarEvent(
        id: 'takvim1',
        start: DateTime(2026, 9, 14),
        end: DateTime(2026, 9, 25),
        title: 'Güz yarıyılı ders seçimi ve kayıt yenileme',
        type: 'kayit',
      ),
      CalendarEvent(
        id: 'takvim2',
        start: DateTime(2026, 9, 28),
        end: DateTime(2026, 9, 28),
        title: 'Güz yarıyılı derslerin başlaması',
        type: 'ders',
      ),
      CalendarEvent(
        id: 'takvim3',
        start: DateTime(2026, 10, 29),
        end: DateTime(2026, 10, 29),
        title: 'Cumhuriyet Bayramı',
        type: 'tatil',
      ),
      CalendarEvent(
        id: 'takvim4',
        start: DateTime(2026, 11, 16),
        end: DateTime(2026, 11, 27),
        title: 'Ara sınavlar (vize)',
        type: 'sinav',
      ),
      CalendarEvent(
        id: 'takvim5',
        start: DateTime(2026, 12, 7),
        end: DateTime(2026, 12, 11),
        title: 'Ekle-bırak haftası (danışman onaylı)',
        type: 'kayit',
      ),
      CalendarEvent(
        id: 'takvim6',
        start: DateTime(2027, 1, 1),
        end: DateTime(2027, 1, 1),
        title: 'Yılbaşı',
        type: 'tatil',
      ),
      CalendarEvent(
        id: 'takvim7',
        start: DateTime(2027, 1, 8),
        end: DateTime(2027, 1, 8),
        title: 'Güz yarıyılı derslerin sona ermesi',
        type: 'ders',
      ),
      CalendarEvent(
        id: 'takvim8',
        start: DateTime(2027, 1, 11),
        end: DateTime(2027, 1, 22),
        title: 'Yarıyıl sonu (final) sınavları',
        type: 'sinav',
      ),
      CalendarEvent(
        id: 'takvim9',
        start: DateTime(2027, 1, 27),
        end: DateTime(2027, 1, 27),
        title: 'Final notlarının ilanı için son gün',
        type: 'sinav',
      ),
      CalendarEvent(
        id: 'takvim10',
        start: DateTime(2027, 2, 1),
        end: DateTime(2027, 2, 5),
        title: 'Bütünleme sınavları',
        type: 'sinav',
      ),
      CalendarEvent(
        id: 'takvim11',
        start: DateTime(2027, 2, 8),
        end: DateTime(2027, 2, 12),
        title: 'Bahar yarıyılı ders seçimi',
        type: 'kayit',
      ),
      CalendarEvent(
        id: 'takvim12',
        start: DateTime(2027, 2, 15),
        end: DateTime(2027, 2, 15),
        title: 'Bahar yarıyılı derslerin başlaması',
        type: 'ders',
      ),
      CalendarEvent(
        id: 'takvim13',
        start: DateTime(2027, 4, 5),
        end: DateTime(2027, 4, 16),
        title: 'Bahar ara sınavları',
        type: 'sinav',
      ),
      CalendarEvent(
        id: 'takvim14',
        start: DateTime(2027, 4, 23),
        end: DateTime(2027, 4, 23),
        title: 'Ulusal Egemenlik ve Çocuk Bayramı',
        type: 'tatil',
      ),
      CalendarEvent(
        id: 'takvim15',
        start: DateTime(2027, 5, 19),
        end: DateTime(2027, 5, 19),
        title: 'Atatürk\'ü Anma, Gençlik ve Spor Bayramı',
        type: 'tatil',
      ),
      CalendarEvent(
        id: 'takvim16',
        start: DateTime(2027, 6, 7),
        end: DateTime(2027, 6, 18),
        title: 'Bahar yarıyılı final sınavları',
        type: 'sinav',
      ),
    ];

  static const List<String> _surveyQuestions = [
    'Dersin amacı ve içeriği dönem başında açıkça anlatıldı.',
    'Öğretim elemanı derse hazırlıklı geldi.',
    'Ders materyalleri öğrenmeme yardımcı oldu.',
    'Sınavlar ders içeriğiyle uyumluydu.',
    'Bu dersi diğer öğrencilere tavsiye ederim.',
  ];

  // Yemekhane menüsü: yemek listeleri günlere döngüsel dağıtılır (aynı gün
  // için hep aynı menü). Gerçek sistemde SKS birimi girer.
  static const _soups = [
    'Mercimek Çorbası',
    'Ezogelin Çorbası',
    'Yayla Çorbası',
    'Domates Çorbası',
    'Tarhana Çorbası',
    'Sebze Çorbası',
    'Şehriye Çorbası',
  ];
  static const _mains = [
    'Tavuk Sote',
    'Etli Kuru Fasulye',
    'İzmir Köfte',
    'Fırın Tavuk Baget',
    'Etli Nohut',
    'Karnıyarık',
    'Orman Kebabı',
    'Sebzeli Tavuk Güveç',
    'Kıymalı Ispanak',
    'Mantı',
    'Hünkâr Beğendi',
  ];
  static const _sides = [
    'Pirinç Pilavı',
    'Bulgur Pilavı',
    'Makarna',
    'Patates Püresi',
    'Şehriyeli Pilav',
    'Cacık',
  ];
  static const _desserts = [
    'Sütlaç',
    'Mevsim Meyvesi',
    'Revani',
    'Ayran',
    'Yoğurt',
    'Supangle',
    'Şekerpare',
    'Salata',
  ];


  /// Eylül 2026 - Haziran 2027 arası hafta içi günlerin menüsü.
  static List<DailyMenu> _menus() {
    final result = <DailyMenu>[];
    for (var d = DateTime(2026, 9, 1);
        d.isBefore(DateTime(2027, 7, 1));
        d = DateTime(d.year, d.month, d.day + 1)) {
      if (d.weekday > 5) continue;
      final seed = d.year * 372 + d.month * 31 + d.day;
      result.add(DailyMenu(
        date: d,
        soup: _soups[seed % _soups.length],
        main: _mains[(seed * 7) % _mains.length],
        side: _sides[(seed * 3) % _sides.length],
        dessert: _desserts[(seed * 5) % _desserts.length],
        calories: 850 + (seed * 37) % 400,
      ));
    }
    return result;
  }
}
