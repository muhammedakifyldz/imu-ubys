import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:imu_obs/utils/app_images.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = Uri.parse('http://10.0.2.2:8642');
  final png = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);

  setUp(() => AppImages.instance.reset());

  test('görsel yoksa hiçbir yerden bulunmaz (ekran görselsiz kalır)', () async {
    AppImages.instance.client = MockClient((_) async => http.Response('', 404));
    expect(await AppImages.instance.resolve(ImageSlot.anaSayfa), isNull);
    expect(await AppImages.instance.resolve(ImageSlot.duyurular, server: server), isNull);
  });

  test('sunucudaki server/gorseller klasörü: adres + bir kez indirme', () async {
    var listCalls = 0, imageCalls = 0;
    AppImages.instance.client = MockClient((req) async {
      if (req.url.path == '/gorseller/liste.json') {
        listCalls++;
        return http.Response(
            jsonEncode({'dosyalar': ['ana_sayfa.png', 'BENI_OKU.txt', 'takvim.webp']}), 200);
      }
      if (req.url.path == '/gorseller/ana_sayfa.png') {
        imageCalls++;
        return http.Response.bytes(png, 200, headers: {'etag': '"1"'});
      }
      return http.Response('', 404);
    });
    final src = await AppImages.instance.resolve(ImageSlot.anaSayfa, server: server);
    expect(src?.url, 'http://10.0.2.2:8642/gorseller/ana_sayfa.png');
    final takvim = await AppImages.instance.resolve(ImageSlot.takvim, server: server);
    expect(takvim?.url, endsWith('/gorseller/takvim.webp'));
    expect(await AppImages.instance.resolve(ImageSlot.yemekhane, server: server), isNull);
    expect(listCalls, 1); // liste bir kez sorulur

    expect(await AppImages.instance.bytes(src!.url!), png);
    expect(await AppImages.instance.bytes(src.url!), png);
    expect(imageCalls, 1); // ikinci kez bellekten
  });

  test('sunucu kapalıysa ve indirme bozuksa uygulama çökmez', () async {
    AppImages.instance.client = MockClient((_) async => throw Exception('ağ yok'));
    expect(await AppImages.instance.resolve(ImageSlot.anaSayfa, server: server), isNull);
    expect(await AppImages.instance.bytes('http://10.0.2.2:8642/gorseller/x.png'), isNull);
  });
}
