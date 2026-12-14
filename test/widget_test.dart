import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:imu_obs/main.dart';
import 'package:imu_obs/models/app_models.dart';
import 'package:imu_obs/providers/auth_provider.dart';
import 'package:imu_obs/providers/theme_provider.dart';
import 'package:imu_obs/services/data_service.dart';
import 'package:imu_obs/services/in_memory_data_service.dart';
import 'package:imu_obs/services/seed_data.dart';
import 'package:imu_obs/utils/grade_calculator.dart';
import 'package:imu_obs/utils/helpers.dart';
import 'package:imu_obs/utils/security.dart';
import 'package:imu_obs/widgets/common_widgets.dart';
import 'package:imu_obs/widgets/role_shell.dart';
import 'package:provider/provider.dart';

const term = '2026-2027 Güz';
const pw = SeedData.demoPassword;

/// Vize %40 + Final %60, İMÜ harf aralıkları.
GradingScheme basicScheme() => GradingScheme.defaults('test');

Future<InMemoryDataService> freshService() async {
  final s = InMemoryDataService();
  await s.init();
  return s;
}

/// Servise [username] ile oturum açar (önceki oturumu kapatır).
Future<void> loginAs(IDataService s, String username, [String password = pw]) async {
  s.endSession();
  final r = await s.authenticate(username, password);
  expect(r.success, isTrue, reason: '$username girişi: ${r.error}');
}

Future<InMemoryDataService> serviceAs(String username) async {
  final s = await freshService();
  await loginAs(s, username);
  return s;
}

Enrollment enrollmentOf(List<Enrollment> list, String studentId, String courseId) =>
    list.firstWhere((e) => e.id == Enrollment.makeId(term, studentId, courseId));

void main() {
  // ------------------------------------------------------- Not hesaplama
  group('GradeCalculator (İMÜ Lisans Yönetmeliği)', () {
    test('ağırlıklı ortalama ve harf', () {
      final r = GradeCalculator.evaluate(basicScheme(), {'vize1': '70', 'final': '90'});
      expect(r.average, 82); // 70*0.4 + 90*0.6
      expect(r.letter, 'BB');
    });

    test('İMÜ harf aralıkları: AA90 BA85 BB80 CB70 CC60 DC55 DD50', () {
      final scale = GradingScheme.defaultScale();
      expect(GradeCalculator.letterFor(90, scale), 'AA');
      expect(GradeCalculator.letterFor(85, scale), 'BA');
      expect(GradeCalculator.letterFor(80, scale), 'BB');
      expect(GradeCalculator.letterFor(70, scale), 'CB');
      expect(GradeCalculator.letterFor(60, scale), 'CC');
      expect(GradeCalculator.letterFor(55, scale), 'DC');
      expect(GradeCalculator.letterFor(50, scale), 'DD');
      expect(GradeCalculator.letterFor(49.9, scale), 'FF');
    });

    test('küçük ağırlıklarda hassasiyet (5 ödev × %6)', () {
      final scheme = GradingScheme(
        courseId: 'x',
        components: [
          GradeComponent(id: 'vize1', type: 'vize', name: 'Vize', weight: 20),
          for (var i = 1; i <= 5; i++)
            GradeComponent(id: 'odev$i', type: 'odev', name: 'Ödev $i', weight: 6),
          GradeComponent(id: 'proje', type: 'proje', name: 'Proje', weight: 10),
          GradeComponent(id: 'final', type: 'final', name: 'Final', weight: 40),
        ],
        scale: GradingScheme.defaultScale(),
      );
      expect(scheme.validate(), isNull);
      final r = GradeCalculator.evaluate(scheme, {
        for (var i = 1; i <= 5; i++) 'odev$i': '96',
        'vize1': '50',
        'proje': '100',
        'final': '60',
      });
      // 28.8 + 10 + 10 + 24 = 72.8
      expect(r.average, closeTo(72.8, 1e-9));
      expect(r.letter, 'CB');
    });

    test('final barajı (50) altında → FF', () {
      final r = GradeCalculator.evaluate(basicScheme(), {'vize1': '100', 'final': '45'});
      expect(r.letter, 'FF');
      expect(r.note, contains('Final'));
    });

    test('finale girmedi (G) → GR', () {
      final r = GradeCalculator.evaluate(basicScheme(), {'vize1': '90', 'final': 'G'});
      expect(r.letter, 'GR');
    });

    test('bütünleme notu finalin yerine geçer', () {
      final r = GradeCalculator.evaluate(
          basicScheme(), {'vize1': '60', 'final': '30', 'but': '70'});
      expect(r.average, 66); // 24 + 42
      expect(r.letter, 'CC');
    });

    test('eksik bileşen varsa harf yok, kısmi puan var', () {
      final r = GradeCalculator.evaluate(basicScheme(), {'vize1': '80'});
      expect(r.letter, isNull);
      expect(r.partial, 32);
      expect(r.missing, ['Final']);
    });

    test('devamsızlık: teorik 4, uygulamalı 2 hafta sınırı → DZ', () {
      final scores = {'vize1': '90', 'final': '90'};
      expect(GradeCalculator.evaluate(basicScheme(), scores, absences: 4).letter, 'AA');
      expect(GradeCalculator.evaluate(basicScheme(), scores, absences: 5).letter, 'DZ');
      expect(
        GradeCalculator.evaluate(basicScheme(), scores,
                absences: 3, maxAbsence: Helpers.maxAbsenceFor(true))
            .letter,
        'DZ',
      );
    });

    test('girdi doğrulama', () {
      expect(GradeCalculator.isValidInput('85'), isTrue);
      expect(GradeCalculator.isValidInput('g'), isTrue);
      expect(GradeCalculator.isValidInput('101'), isFalse);
      expect(GradeCalculator.isValidInput('abc'), isFalse);
    });

    test('GANO: tekrar edilen derste SON not geçerli; DC/DD koşullu', () {
      final courses = {
        'a': Course(
            id: 'a', code: 'A', name: 'A', credit: 3, ects: 6, classYear: 1,
            teacherId: 'h', classroomId: 'r', day: 1, startTime: '09:00',
            endTime: '10:50', quota: 10),
      };
      Enrollment e(String t, String l) => Enrollment(
            id: '$t-a', studentId: 's', courseId: 'a', term: t,
            status: EnrollmentStatus.tamamlandi, letterGrade: l);
      final gano = GradeCalculator.ganoFromHistory(
          [e('2024-2025 Güz', 'AA'), e('2025-2026 Güz', 'CC')], courses);
      expect(gano, 2.0);
      expect(GradeCalculator.isConditional('DD'), isTrue);
      expect(GradeCalculator.conditionalOk(1.80), isFalse);
      expect(GradeCalculator.conditionalOk(1.81), isTrue);
    });

    test('değerlendirme planı: toplam %100, tek final, final %40-%60', () {
      final s = basicScheme();
      expect(s.validate(), isNull);
      s.components.last.weight = 30;
      s.components.first.weight = 70;
      expect(s.validate(), contains('%40-%60'));
      expect(s.validate(enforceFinalWeight: false), isNull);
      s.components.first.weight = 10;
      expect(s.validate(), contains('100'));
    });
  });

  // ------------------------------------------------------------ Güvenlik
  group('Güvenlik', () {
    test('PBKDF2: tuzlu özet, doğru/yanlış şifre', () {
      final a = Security.hashPassword('Kitap2026');
      final b = Security.hashPassword('Kitap2026');
      expect(a, startsWith('pbkdf2_sha256\$'));
      expect(a, isNot(b)); // farklı tuz
      expect(Security.verify('Kitap2026', a), isTrue);
      expect(Security.verify('kitap2026', a), isFalse);
    });

    test('şifre politikası', () {
      expect(Security.policyError('1234'), isNotNull);
      expect(Security.policyError('abcdefgh'), contains('rakam'));
      expect(Security.policyError('ogrenci12', username: 'ogrenci'), isNotNull);
      expect(Security.policyError('12345678'), isNotNull);
      expect(Security.policyError('Kitap2026'), isNull);
    });

    test('oturum yoksa veri okunamaz', () async {
      final s = await freshService();
      await expectLater(s.getEnrollments(), throwsA(isA<AccessDenied>()));
    });

    test('genel hata mesajı (kullanıcı adı ifşa edilmez) ve 5 denemede kilit',
        () async {
      final s = await freshService();
      final unknown = await s.authenticate('yokboyle', 'x');
      final wrong = await s.authenticate('ogrenci', 'yanlis');
      expect(unknown.error, wrong.error);
      for (var i = 0; i < 4; i++) {
        await s.authenticate('ogrenci', 'yanlis');
      }
      final locked = await s.authenticate('ogrenci', pw);
      expect(locked.success, isFalse);
      expect(locked.error, contains('kilit'));

      await loginAs(s, 'sekreter');
      await s.unlockUser('o1');
      await loginAs(s, 'ogrenci');
    });

    test('şifre özeti servisten dışarı çıkmaz; bakiye yalnızca sahibine görünür',
        () async {
      final s = await serviceAs('hoca');
      final users = await s.getUsers();
      expect(users.every((u) => !u.passwordHash.startsWith('pbkdf2')), isTrue);
      expect((await s.getUser('o1'))!.cardBalance, 0);
      await loginAs(s, 'ogrenci');
      expect((await s.getUser('o1'))!.cardBalance, greaterThan(0));
    });

    test('rol yetkileri: öğrenci not giremez, hoca başkasının dersine giremez',
        () async {
      final s = await serviceAs('ogrenci');
      final id = Enrollment.makeId(term, 'o1', 'bil301');
      await expectLater(
        s.saveScores('bil301', {id: {'odev4': '100'}}),
        throwsA(isA<AccessDenied>()),
      );
      await expectLater(s.getAuditLog(), throwsA(isA<AccessDenied>()));
      await loginAs(s, 'hoca'); // h1, BIL303'ün hocası değil
      await expectLater(
        s.saveScores('bil303', {Enrollment.makeId(term, 'o1', 'bil303'): {'vize1': '1'}}),
        throwsA(isA<AccessDenied>()),
      );
    });

    test('öğrenci yalnızca kendi kaydını ve İLAN EDİLMİŞ notlarını görür', () async {
      final s = await serviceAs('ogrenci');
      final mine = await s.getEnrollments(studentId: 'o1');
      final e = enrollmentOf(mine, 'o1', 'bil301');
      expect(e.scores.keys, containsAll(['vize1', 'odev1', 'odev2']));
      expect(e.scores.containsKey('odev3'), isFalse); // kaydedildi, ilan yok
      expect(e.letterGrade, isNull); // ders sonuçlandırılmadı
      expect(await s.getEnrollments(studentId: 'o2'), isEmpty);
    });

    test('e-posta kayıtlarında geçici şifre maskelenir', () async {
      final s = await serviceAs('sekreter');
      final mails = await s.getEmails(toUserId: 'o1');
      final login = mails.firstWhere((m) => m.category == 'giris');
      expect(login.body, isNot(contains(pw)));
      await loginAs(s, 'ogrenci');
      final own = await s.getEmails(toUserId: 'o1');
      expect(own.firstWhere((m) => m.category == 'giris').body, contains(pw));
    });
  });

  // ----------------------------------------------- Not girişi ve ilan
  group('Not girişi (ÜBYS akışı)', () {
    test('yıl içinde final girilemez; ilan edilen not değiştirilemez', () async {
      final s = await serviceAs('hoca');
      final id = Enrollment.makeId(term, 'o1', 'bil301');
      await expectLater(
        s.saveScores('bil301', {id: {'final': '70'}}),
        throwsA(isA<StateError>()),
      );
      await expectLater(
        s.saveScores('bil301', {id: {'vize1': '99'}}),
        throwsA(isA<StateError>()),
      );
      // İlan edilmemiş ödev değiştirilebilir.
      await s.saveScores('bil301', {id: {'odev4': '80'}});
    });

    test('ilandan sonra plan (yüzdeler) değiştirilemez', () async {
      final s = await serviceAs('hoca');
      final scheme = await s.getGradingScheme('bil301');
      scheme.components.first.weight = 25;
      scheme.components.last.weight = 35;
      await expectLater(s.saveGradingScheme(scheme), throwsA(isA<StateError>()));
    });

    test('ilan sonrası öğrenci notu görür', () async {
      final s = await serviceAs('hoca');
      await s.publishComponent('bil301', 'odev3');
      await loginAs(s, 'ogrenci');
      final e = enrollmentOf(await s.getEnrollments(studentId: 'o1'), 'o1', 'bil301');
      expect(e.scores.containsKey('odev3'), isTrue);
      expect(await s.getNotifications('o1'), isNotEmpty);
    });

    test('final → sonuçlandırma → bütünleme (son not geçerli)', () async {
      final s = await serviceAs('sekreter');
      final settings = await s.getSettings();
      await s.saveSettings(settings..gradePhase = GradeEntryPhase.donemSonu);

      await loginAs(s, 'hoca');
      String id(String o) => Enrollment.makeId(term, o, 'mat101');
      await s.saveScores('mat101', {
        id('o1'): {'final': '45'},
        id('o7'): {'final': '90'},
        id('o8'): {'final': '60'},
        id('o9'): {'final': 'G'},
        id('o12'): {'final': '55'},
      });
      await s.publishComponent('mat101', 'final');
      await s.finalizeGrades('mat101');
      final all = await s.getEnrollments(courseId: 'mat101');
      expect(enrollmentOf(all, 'o1', 'mat101').letterGrade, 'FF'); // final < 50
      expect(enrollmentOf(all, 'o9', 'mat101').letterGrade, 'GR'); // girmedi

      await loginAs(s, 'sekreter');
      await s.saveSettings(
          (await s.getSettings())..gradePhase = GradeEntryPhase.butunleme);
      await loginAs(s, 'hoca');
      await s.saveScores('mat101', {id('o1'): {'but': '80'}});

      // İlan edilmeden öğrenci eski notu (FF) görür.
      await loginAs(s, 'ogrenci');
      var mine = enrollmentOf(await s.getEnrollments(studentId: 'o1'), 'o1', 'mat101');
      expect(mine.letterGrade, 'FF');

      await loginAs(s, 'hoca');
      await s.publishComponent('mat101', 'but');
      await loginAs(s, 'ogrenci');
      mine = enrollmentOf(await s.getEnrollments(studentId: 'o1'), 'o1', 'mat101');
      expect(mine.average, 76); // 70*0.4 + 80*0.6
      expect(mine.letterGrade, 'CB');
    });

    test('final %30 olan plan kaydedilmez', () async {
      final s = await serviceAs('hoca');
      final scheme = await s.getGradingScheme('bil305');
      scheme.components.first.weight = 70;
      scheme.components.last.weight = 30;
      await expectLater(s.saveGradingScheme(scheme), throwsA(isA<StateError>()));
    });
  });

  // ------------------------------------------------------ Dilekçeler
  group('Başvurular (Yönetim Kurulu)', () {
    test('not itirazı: öğrenci → hoca incelemesi → karar → not düzeltilir',
        () async {
      final s = await serviceAs('ogrenci');
      final error = await s.submitPetition(Petition(
        id: 'pt1',
        type: PetitionType.notItiraz,
        studentId: 'o1',
        requesterId: 'o1',
        requesterName: 'Ali Çelik',
        courseId: 'bil301',
        componentId: 'vize1',
        reason: 'İkinci sorunun puanı eksik toplanmış olabilir.',
      ));
      expect(error, isNull);

      await loginAs(s, 'hoca');
      await s.reviewObjection('pt1', hasError: true, note: 'Kağıt incelendi', newValue: '88');

      await loginAs(s, 'sekreter');
      await s.decidePetition('pt1', approve: true, note: 'FYK 2026/12');
      await loginAs(s, 'ogrenci');
      final e = enrollmentOf(await s.getEnrollments(studentId: 'o1'), 'o1', 'bil301');
      expect(e.scores['vize1'], '88');
    });

    test('itiraz süresi (3 iş günü) geçince başvuru alınmaz', () async {
      final s = await serviceAs('ogrenci');
      final error = await s.submitPetition(Petition(
        id: 'pt2',
        type: PetitionType.notItiraz,
        studentId: 'o1',
        requesterId: 'o1',
        requesterName: 'Ali Çelik',
        courseId: 'bil301',
        componentId: 'odev1', // 23.10.2026'da ilan edildi
        reason: 'Ödev puanımın yanlış girildiğini düşünüyorum.',
      ));
      expect(error, contains('süresi'));
    });

    test('kabul edilen mazeret: ilan edilmiş sınava mazeret notu girilir',
        () async {
      final s = await serviceAs('sekreter');
      await s.decidePetition('p1', approve: true, note: 'FYK 2026/13');
      await loginAs(s, 'hoca');
      await s.saveScores('mat101', {
        Enrollment.makeId(term, 'o9', 'mat101'): {'vize1': '65'},
      });
      final e = enrollmentOf(await s.getEnrollments(courseId: 'mat101'), 'o9', 'mat101');
      expect(e.scores['vize1'], '65');
      expect(e.makeups, isEmpty);
    });
  });

  // --------------------------------------------- Kayıt ve yerleştirme
  group('Ders kaydı (danışman onayı)', () {
    test('yeni öğrenci: şifre → zorunlu değişim → seçim → onay → yerleştirme',
        () async {
      final s = await serviceAs('sekreter');
      await s.addUser(User(
        id: 'o99',
        name: 'Deneme Öğrenci',
        username: '240101099',
        passwordHash: '',
        role: UserRole.ogrenci,
        email: 'deneme.ogrenci@ogr.imu.edu.tr',
        studentNo: '240101099',
        classYear: 2,
        advisorId: 'h2',
      ));
      final issued = await s.issueCredentials(['o99'], senderName: 'Öğrenci İşleri');
      await s.saveSettings((await s.getSettings())..phase = RegistrationPhase.dersSecimi);

      await loginAs(s, '240101099', issued.first.password);
      expect(s.sessionUser!.mustChangePassword, isTrue);
      await s.changePassword(issued.first.password, 'Yeni2026sifre');
      expect(s.sessionUser!.mustChangePassword, isFalse);

      for (final c in ['bil201', 'bil203', 'mat201']) {
        expect(await s.selectCourse('o99', c), isNull);
      }
      expect(await s.submitRegistration('o99'), isNull);
      expect((await s.getRegistration('o99')).stage, RegistrationStage.danismanOnayinda);
      expect(await s.selectCourse('o99', 'bil101'), isNotNull); // liste kilitli

      await loginAs(s, 'sekreter');
      expect((await s.runPlacement()).waitingApproval, 1);

      await loginAs(s, 'hoca2'); // danışman
      await s.decideRegistration('o99', approve: true);

      await loginAs(s, 'sekreter');
      final report = await s.runPlacement();
      expect(report.placed, 3);
      final mine = await s.getEnrollments(studentId: 'o99');
      expect(mine.every((e) => e.status == EnrollmentStatus.kayitli), isTrue);
    });

    test('danışman ekle talebini onaylar → kayıtlı + bildirim', () async {
      final s = await serviceAs('hoca');
      final id = Enrollment.makeId(term, 'o2', 'bil405');
      await s.decideRequest(id, approve: true, advisorName: 'Danışman');
      await loginAs(s, 'sekreter');
      final e = enrollmentOf(await s.getEnrollments(studentId: 'o2'), 'o2', 'bil405');
      expect(e.status, EnrollmentStatus.kayitli);
      expect(await s.getNotifications('o2'), isNotEmpty);
    });

    test('sınav programı: öğrenci çakışması ve hafta sonu engellenir', () async {
      final s = await serviceAs('sekreter');
      final clash = ExamSlot(
        id: 'xt', courseId: 'bil303', kind: 'final', date: '2027-01-11',
        startTime: '13:30', endTime: '15:00', roomIds: ['r_d101'],
      );
      await expectLater(s.saveExamSlot(clash), throwsA(isA<StateError>()));
      final weekend = ExamSlot(
        id: 'xw', courseId: 'bil303', kind: 'final', date: '2027-01-16',
        startTime: '10:00', endTime: '11:00', roomIds: ['r_d101'],
      );
      await expectLater(s.saveExamSlot(weekend), throwsA(isA<StateError>()));
    });

    test('kart: yükleme; yemek yalnızca bugün için ödenir', () async {
      final s = await serviceAs('ogrenci');
      final before = (await s.getUser('o1'))!.cardBalance;
      final after = await s.topUpCard('o1', 100);
      expect(after.cardBalance, before + 100);
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      expect(await s.payMeal('o1', yesterday), contains('bugün'));
      await expectLater(s.topUpCard('o2', 10), throwsA(isA<AccessDenied>()));
    });
  });

  // ------------------------------------------------------------- Arayüz
  group('Arayüz', () {
    Future<void> pumpApp(WidgetTester tester, IDataService service, {bool dark = false}) async {
      final theme = ThemeProvider();
      if (dark) theme.toggle();
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            Provider<IDataService>.value(value: service),
            ChangeNotifierProvider.value(value: theme),
            ChangeNotifierProvider(create: (_) => AuthProvider(service)),
          ],
          child: const ImuObsApp(),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> visitAll(
      WidgetTester tester, {
      required String demoButton,
      required Size size,
      bool dark = false,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final service = await tester.runAsync(freshService);
      await pumpApp(tester, service!, dark: dark);
      expect(find.text('Giriş Yap'), findsOneWidget);

      await tester.tap(find.text(demoButton));
      await tester.pumpAndSettle();
      expect(find.text('Giriş Yap'), findsNothing);

      final scope = ShellScope.maybeOf(tester.element(find.byType(Scaffold).first))!;
      for (final d in scope.destinations) {
        scope.open(d.id);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Sayfa: ${d.label}');
        expect(find.byType(ErrorView), findsNothing, reason: 'Hata: ${d.label}');
      }
      // Sayfa zamanlayıcılarını kapatmak için ağacı boşalt.
      await tester.pumpWidget(const SizedBox());
    }

    for (final (button, role) in const [
      ('Sekreter', 'sekreter'),
      ('Akademisyen', 'hoca'),
      ('Öğrenci', 'öğrenci'),
    ]) {
      testWidgets('$role — geniş ekran (açık tema) tüm menüler', (tester) async {
        await visitAll(tester, demoButton: button, size: const Size(1400, 900));
      });
      testWidgets('$role — telefon (karanlık tema) tüm menüler', (tester) async {
        await visitAll(tester,
            demoButton: button, size: const Size(390, 844), dark: true);
      });
    }

    testWidgets('telefonda alt gezinme çubuğu ve Menü çalışır', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = await tester.runAsync(freshService);
      await pumpApp(tester, service!);
      await tester.tap(find.text('Öğrenci'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      await tester.tap(find.descendant(
          of: find.byType(NavigationBar), matching: find.text('Derslerim')));
      await tester.pumpAndSettle();
      expect(find.text('Derslerim ve Notlar'), findsOneWidget); // sayfa başlığı
      await tester.tap(find.text('Menü'));
      await tester.pumpAndSettle();
      expect(find.text('Menüde ara'), findsOneWidget); // çekmece açıldı
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('iki hatalı denemeden sonra doğrulama sorusu çıkar', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = await tester.runAsync(freshService);
      await pumpApp(tester, service!);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'ogrenci');
      for (var i = 0; i < 2; i++) {
        await tester.enterText(fields.at(1), 'yanlis$i');
        await tester.tap(find.text('Giriş Yap'));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Güvenlik sorusu'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('geçici şifreyle girişte şifre değiştirme zorunlu', (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final service = await tester.runAsync(() async {
        final s = await freshService();
        await loginAs(s, 'sekreter');
        final issued = await s.issueCredentials(['o12'], senderName: 'ÖİDB');
        s.endSession();
        return (s, issued.first.password);
      });
      await pumpApp(tester, service!.$1);
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), '250101004');
      await tester.enterText(fields.at(1), service.$2);
      await tester.tap(find.text('Giriş Yap'));
      await tester.pumpAndSettle();
      expect(find.text('Geçici şifrenizi değiştirin'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
