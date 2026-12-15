import 'dart:io' show File;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import 'api_data_service.dart';
import 'data_service.dart';

/// Sunucunun (backend API) varsayılan kapısı; server/bin/sunucu.dart ile aynı.
const int defaultServerPort = 8642;

/// Uygulamanın bağlanacağı varsayılan sunucu adresi.
///
/// * Web (masaüstü penceresi): sayfayı veren sunucunun kendisi.
/// * Android EMÜLATÖR: 10.0.2.2 — emülatörün içinden bakınca "bilgisayarın
///   kendisi" (127.0.0.1) bu adrestir. Gerçek telefonda giriş ekranındaki
///   "Sunucu" düğmesinden bilgisayarın Wi-Fi adresi girilir.
/// * Diğerleri (Windows, iOS simülatörü...): 127.0.0.1
Uri defaultServerUri() {
  if (kIsWeb) {
    final origin = Uri.base;
    if (origin.scheme == 'http' || origin.scheme == 'https') {
      return Uri(scheme: origin.scheme, host: origin.host, port: origin.port);
    }
  }
  final host = !kIsWeb && defaultTargetPlatform == TargetPlatform.android
      ? '10.0.2.2'
      : '127.0.0.1';
  return Uri(scheme: 'http', host: host, port: defaultServerPort);
}

/// Ekranda gösterilen kısa açıklama.
String describeDataService(IDataService service) {
  if (service is ApiDataService) return 'Sunucu (${service.label})';
  return 'Test';
}

/// Kullanıcının yazdığı adresi düzenler: "192.168.1.20" ->
/// "http://192.168.1.20:8642". Geçersizse null.
Uri? normalizeServerAddress(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'http://$text';
  final uri = Uri.tryParse(text);
  if (uri == null || uri.host.isEmpty) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  return Uri(
    scheme: uri.scheme,
    host: uri.host,
    port: uri.hasPort ? uri.port : defaultServerPort,
  );
}

/// Uygulamanın bağlı olduğu sunucu.
///
/// Uygulama veritabanına DOĞRUDAN bağlanmaz: tüm veriler sunucudan (backend
/// API) gelir, sunucu da PostgreSQL'i kullanır. Uygulamada sabit ya da
/// örnek veri yoktur. Sunucu adresi giriş ekranından değiştirilebilir;
/// değişince main.dart'taki sağlayıcılar yeni servisle yeniden kurulur.
class DataSourceController extends ChangeNotifier {
  DataSourceController._(this._service, this._serverUri, this.notice);

  /// Hazır bir servisle (testlerde) kurulur.
  DataSourceController.fixed(IDataService service)
      : this._(service, null, null);

  IDataService _service;
  Uri? _serverUri;

  /// Sunucuya ulaşılamadıysa giriş ekranında gösterilen uyarı.
  String? notice;

  IDataService get service => _service;
  Uri? get serverUri => _serverUri;

  /// Açılışta kayıtlı (yoksa varsayılan) sunucuya bağlanır. Sunucuya
  /// ulaşılamasa da uygulama açılır; giriş ekranı uyarı gösterir.
  static Future<DataSourceController> start() async {
    final uri = await _loadSaved() ?? defaultServerUri();
    final service = ApiDataService(HttpApiTransport(uri));
    String? notice;
    try {
      await service.init(); // ping
    } on StateError catch (e) {
      notice = e.message;
    }
    return DataSourceController._(service, uri, notice);
  }

  /// Sunucuya bağlanır; başarılıysa adres kaydedilir. Hata varsa fırlatır.
  Future<void> useServer(Uri uri) async {
    final service = ApiDataService(HttpApiTransport(uri));
    await service.init();
    _service.endSession(reason: 'Sunucu değişti');
    _service = service;
    _serverUri = uri;
    notice = null;
    await _save(uri == defaultServerUri() ? null : uri);
    notifyListeners();
  }

  /// Aynı sunucuya yeniden bağlanmayı dener (ör. sunucu sonradan açıldıysa).
  Future<void> retry() async {
    final uri = _serverUri;
    if (uri == null) return;
    await useServer(uri);
  }

  // Sunucu adresi telefonda küçük bir metin dosyasında saklanır
  // (uygulamanın veri klasöründe). Web'de saklanmaz.
  static Future<File?> _file() async {
    if (kIsWeb) return null;
    try {
      return File(p.join(await getDatabasesPath(), 'ubys_sunucu.txt'));
    } catch (_) {
      return null; // ör. Windows'ta bu klasör yok
    }
  }

  static Future<Uri?> _loadSaved() async {
    try {
      final file = await _file();
      if (file == null || !await file.exists()) return null;
      return normalizeServerAddress(await file.readAsString());
    } catch (_) {
      return null;
    }
  }

  static Future<void> _save(Uri? uri) async {
    try {
      final file = await _file();
      if (file == null) return;
      if (uri == null) {
        if (await file.exists()) await file.delete();
      } else {
        await file.parent.create(recursive: true);
        await file.writeAsString(uri.toString());
      }
    } catch (_) {
      // Kaydedilemese de bu oturumda bağlantı çalışır.
    }
  }
}
