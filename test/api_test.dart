import 'package:flutter_test/flutter_test.dart';
import 'package:imu_obs/models/app_models.dart';
import 'package:imu_obs/services/api_data_service.dart';
import 'package:imu_obs/services/data_service_base.dart';
import 'package:imu_obs/services/api_server_core.dart';
import 'package:imu_obs/services/data_service.dart';

import 'test_support.dart';
import 'widget_test.dart' as suite;

/// Uygulama + sunucu: aynı programda, ağ yerine JSON ile konuşurlar.
Future<(ApiServerCore, ApiDataService Function())> startServer({
  DateTime Function()? clock,
}) async {
  final core = ApiServerCore(await demoStore(), clock: clock);
  await core.init();
  return (core, () => ApiDataService(LoopbackTransport(core)));
}

void main() {
  // 1) Bütün mevcut testler (iş kuralları + tüm ekranlar) bu kez her
  //    çağrı sunucudan geçerek çalışır.
  suite.serviceFactory = () async {
    final (_, client) = await startServer();
    return client();
  };
  group('SUNUCU ÜZERİNDEN', suite.main);

  // 2) Sunucuya özgü güvenlik kuralları.
  group('Sunucu oturumları', () {
    const pw = demoPassword;

    test('oturum anahtarı olmadan veri okunamaz', () async {
      final (_, client) = await startServer();
      final s = client();
      await expectLater(s.getUsers(), throwsA(isA<AccessDenied>()));
    });

    test('iki kullanıcı aynı anda bağlı: oturumlar birbirine karışmaz', () async {
      final (core, client) = await startServer();
      final hoca = client();
      final ogrenci = client();
      expect((await hoca.authenticate('hoca', pw)).success, isTrue);
      expect((await ogrenci.authenticate('ogrenci', pw)).success, isTrue);
      expect(core.openSessions, 2);
      expect(hoca.sessionUser?.role, UserRole.hoca);
      expect(ogrenci.sessionUser?.role, UserRole.ogrenci);
      // Öğrencinin girişi hocanın yetkisini değiştirmez (ve tersi).
      expect(await hoca.getCourses(teacherId: hoca.sessionUser!.id), isNotEmpty);
      await expectLater(ogrenci.getAuditLog(), throwsA(isA<AccessDenied>()));
    });

    test('uydurma oturum anahtarı reddedilir', () async {
      final (core, _) = await startServer();
      final r = await core.handle({'method': 'getUsers'}, token: 'uydurma');
      expect(r['expired'], isTrue);
      expect(r['result'], isNull);
    });

    test('30 dakika işlem yapılmayan oturum silinir', () async {
      var now = DateTime(2026, 12, 14, 10);
      final (core, client) = await startServer(clock: () => now);
      final s = client();
      var lost = false;
      s.onSessionLost = () => lost = true;
      expect((await s.authenticate('sekreter', pw)).success, isTrue);
      expect(await s.getUsers(), isNotEmpty);
      now = now.add(const Duration(minutes: 31));
      await expectLater(s.getUsers(), throwsA(isA<AccessDenied>()));
      expect(lost, isTrue);
      expect(s.sessionUser, isNull);
      expect(core.openSessions, 0);
    });

    test('çıkış yapınca sunucudaki oturum kapanır', () async {
      final (core, client) = await startServer();
      final s = client();
      await s.authenticate('hoca', pw);
      expect(core.openSessions, 1);
      s.endSession();
      await pumpEventQueue();
      expect(core.openSessions, 0);
    });

    test('şifre özeti (hash) hiçbir yanıtta sunucudan çıkmaz', () async {
      final (_, client) = await startServer();
      final api = client();
      expect((await api.authenticate('ogrenci', demoPassword)).success, isTrue);
      final me = await api.topUpCard('o1', 10);
      expect(me.passwordHash, DataServiceBase.passwordMask);
      for (final u in await api.getUsers()) {
        expect(u.passwordHash, isNot(startsWith('pbkdf2')), reason: u.username);
      }
    });

    test('listede olmayan işlem (ör. doğrudan tabloya yazma) çağrılamaz',
        () async {
      final (core, _) = await startServer();
      for (final m in ['put', 'rows', 'remove', 'init', 'openStore', '_rawUsers']) {
        final r = await core.handle({'method': m, 'args': []});
        expect(r['error'], isNotNull, reason: m);
      }
    });

  });
}
