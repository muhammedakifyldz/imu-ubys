// İMÜ ÜBYS ders projesi — yerel sunucu.
//
// Çalıştırma (proje klasöründen):  UBYS_Sunucu.bat
//   ya da:  cd server  &&  dart run bin/sunucu.dart [--port 8642] [--sifirla]
//
// Ne yapar?
// * POST /api        Uygulamanın isteklerini iş kurallarına iletir (JSON).
// * GET  /api/durum  Sunucu çalışıyor mu? (bağlantı testi)
// * Diğer adresler   build/web klasöründeki uygulamayı sunar (masaüstü penceresi).
//
// Veriler PostgreSQL'de (ubys veritabanı, ubys şeması) tutulur. Bağlantı
// bilgisi server/veri/veritabani.json dosyasından (UBYS_Veritabani_Kur.bat
// oluşturur) ya da UBYS_DB_HOST / UBYS_DB_PORT / UBYS_DB_NAME / UBYS_DB_USER /
// UBYS_DB_PASSWORD ortam değişkenlerinden okunur.
//
// Seçenekler:
//   --sifirla      Şemayı database/schema.sql ile sıfırdan kurar ve
//                  database/seed.sql örnek verilerini yükler (veriler silinir!)
//   --demo-kapali  Giriş ekranındaki demo düğmelerini kapatır
//   --yerel        Yalnızca bu bilgisayardan erişilir (127.0.0.1)
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

// İş kuralları ve sunucu protokolü uygulamanın lib/ klasöründen aynen
// alınır (tek kaynak, kopya yok). Bu dosyalar Flutter'a bağlı değildir.
import '../../lib/services/api_server_core.dart';
import 'src/postgres_row_store.dart';

const int _maxBody = 2 * 1024 * 1024; // 2 MB

Future<void> main(List<String> args) async {
  final options = _Options.parse(args);
  final serverDir = File.fromUri(Platform.script).parent.parent;
  final dataDir = Directory(options.dataDir ?? '${serverDir.path}${Platform.pathSeparator}veri');
  final webDir = Directory(options.webDir ??
      '${serverDir.parent.path}${Platform.pathSeparator}build${Platform.pathSeparator}web');

  await dataDir.create(recursive: true);
  final config = _loadDbConfig(dataDir);
  if (config == null) {
    stderr
      ..writeln('Veritabanı bağlantı bilgisi bulunamadı.')
      ..writeln('Önce proje klasöründeki UBYS_Veritabani_Kur.bat dosyasını çalıştırın.');
    exit(1);
  }
  final imageDir = Directory('${serverDir.path}${Platform.pathSeparator}gorseller');
  final databaseDir = Directory('${serverDir.parent.path}${Platform.pathSeparator}database');
  final store = PostgresRowStore(config);
  int? users;
  try {
    await store.open();
    users = await store.userCount();
  } catch (e) {
    stderr
      ..writeln('PostgreSQL\'e bağlanılamadı (${config.label}).')
      ..writeln('PostgreSQL çalışıyor mu? UBYS_Baslat.bat / UBYS_Sunucu.bat onu kendisi başlatır.')
      ..writeln('Ayrıntı: $e');
    exit(1);
  }
  if (options.reset || users == null) {
    stdout.writeln(users == null
        ? 'Veritabanında tablolar yok; şema ve örnek veriler yükleniyor...'
        : 'Veritabanı sıfırlanıyor (schema.sql + seed.sql)...');
    for (final name in ['schema.sql', 'seed.sql']) {
      final f = File('${databaseDir.path}${Platform.pathSeparator}$name');
      if (!f.existsSync()) {
        stderr.writeln('${f.path} bulunamadı.');
        exit(1);
      }
      await store.runScript(await f.readAsString());
    }
    users = await store.userCount();
  }
  if (users == 0) {
    stdout.writeln('UYARI: Veritabanında hiç kullanıcı yok; kimse giriş yapamaz. '
        'Örnek verileri yüklemek için: UBYS_Sunucu.bat sifirla');
  }

  final core = ApiServerCore(store, demoLogin: !options.demoOff);
  await core.init();

  final HttpServer http;
  try {
    http = await HttpServer.bind(
      options.localOnly ? InternetAddress.loopbackIPv4 : InternetAddress.anyIPv4,
      options.port,
    );
  } on SocketException {
    stderr.writeln('${options.port} numaralı kapı (port) kullanımda. ÜBYS sunucusu '
        'zaten açık olabilir; açık pencereyi kapatıp yeniden deneyin.');
    exit(1);
  }

  stdout
    ..writeln('')
    ..writeln('  İMÜ ÜBYS sunucusu çalışıyor (ders projesi)')
    ..writeln('  ----------------------------------------')
    ..writeln('  Bu bilgisayardan : http://127.0.0.1:${options.port}')
    ..writeln('  Veritabanı       : PostgreSQL ${config.label} ($users kullanıcı)')
    ..writeln('  Demo düğmeleri   : ${options.demoOff ? 'kapalı' : 'açık'}')
    ..writeln(webDir.existsSync()
        ? '  Web uygulaması   : ${webDir.path}'
        : '  Web uygulaması   : (derlenmemiş; yalnızca API çalışır)');
  stdout.writeln('  Görseller        : ${imageDir.path}'
      '${imageDir.existsSync() ? '' : ' (klasör yok)'}');
  if (!options.localOnly) {
    final ips = await _lanAddresses();
    if (ips.isNotEmpty) {
      stdout.writeln('  Telefondan       : uygulamada "Sunucu adresi" kısmına yazın:');
      for (final ip in ips) {
        stdout.writeln('                     http://$ip:${options.port}');
      }
      stdout.writeln('  (Telefon ve bilgisayar aynı Wi-Fi ağında olmalı.)');
    }
  }
  stdout
    ..writeln('  Kapatmak için bu pencerede Ctrl+C\'ye basın.')
    ..writeln('');

  ProcessSignal.sigint.watch().listen((_) async {
    stdout.writeln('Sunucu kapatılıyor...');
    await http.close(force: true);
    await store.close();
    exit(0);
  });

  await for (final request in http) {
    unawaited(_handle(request, core, webDir, imageDir).catchError((Object e) {
      stderr.writeln('İstek işlenemedi: $e');
    }));
  }
}

Future<void> _handle(
  HttpRequest request,
  ApiServerCore core,
  Directory webDir,
  Directory imageDir,
) async {
  final res = request.response;
  // Uygulama başka bir adresten (ör. geliştirme sırasında `flutter run`)
  // açılmışsa da bağlanabilsin. Kimlik çerez değil "Authorization" başlığıyla
  // taşındığı için bu, başka sitelerin oturum çalmasına yol açmaz.
  res.headers
    ..set('Access-Control-Allow-Origin', '*')
    ..set('Access-Control-Allow-Headers', 'Content-Type, Authorization')
    ..set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
    ..set('X-Content-Type-Options', 'nosniff');

  final path = request.uri.path;
  if (request.method == 'OPTIONS') {
    res.statusCode = HttpStatus.noContent;
    return res.close();
  }

  if (path == '/api/durum') {
    return _json(res, {'ok': true, 'ad': 'İMÜ ÜBYS sunucusu', 'oturum': core.openSessions});
  }

  if (path == '/api') {
    if (request.method != 'POST') {
      res.statusCode = HttpStatus.methodNotAllowed;
      return res.close();
    }
    final Map<String, dynamic> body;
    try {
      body = await _readJson(request);
    } on FormatException catch (e) {
      res.statusCode = HttpStatus.badRequest;
      return _json(res, {'error': {'type': 'StateError', 'message': e.message}});
    }
    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    final token = auth != null && auth.startsWith('Bearer ') ? auth.substring(7).trim() : null;
    final result = await core.handle(body, token: token);
    _log(request, body['method'], result.containsKey('error'));
    return _json(res, result);
  }

  if (request.method != 'GET' && request.method != 'HEAD') {
    res.statusCode = HttpStatus.methodNotAllowed;
    return res.close();
  }
  if (path == '/gorseller' || path.startsWith('/gorseller/')) {
    return _serveImage(request, imageDir);
  }
  return _serveStatic(request, webDir);
}

Future<Map<String, dynamic>> _readJson(HttpRequest request) async {
  final bytes = BytesBuilder(copy: false);
  await for (final chunk in request) {
    bytes.add(chunk);
    if (bytes.length > _maxBody) throw const FormatException('İstek çok büyük.');
  }
  final decoded = jsonDecode(utf8.decode(bytes.takeBytes()));
  if (decoded is! Map) throw const FormatException('İstek hatalı.');
  return decoded.cast<String, dynamic>();
}

Future<void> _json(HttpResponse res, Object body) {
  res.headers
    ..contentType = ContentType('application', 'json', charset: 'utf-8')
    ..set('Cache-Control', 'no-store');
  res.write(jsonEncode(body));
  return res.close();
}

void _log(HttpRequest request, Object? method, bool failed) {
  final t = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  // Şifre ve veri yazılmaz; yalnızca kim (IP), ne zaman, hangi işlem.
  stdout.writeln('${two(t.hour)}:${two(t.minute)}:${two(t.second)}  '
      '${request.connectionInfo?.remoteAddress.address ?? '-'}  '
      '$method${failed ? '  (hata)' : ''}');
}

const Map<String, String> _types = {
  'html': 'text/html; charset=utf-8',
  'js': 'text/javascript; charset=utf-8',
  'mjs': 'text/javascript; charset=utf-8',
  'json': 'application/json; charset=utf-8',
  'css': 'text/css; charset=utf-8',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'webp': 'image/webp',
  'ico': 'image/x-icon',
  'svg': 'image/svg+xml',
  'wasm': 'application/wasm',
  'ttf': 'font/ttf',
  'otf': 'font/otf',
  'woff2': 'font/woff2',
  'txt': 'text/plain; charset=utf-8',
  'map': 'application/json; charset=utf-8',
  'bin': 'application/octet-stream',
  'frag': 'application/octet-stream',
};

const _imageExts = {'jpg', 'jpeg', 'png', 'webp'};

/// Uygulama görselleri (server/gorseller klasörü). Herkese açıktır (giriş
/// gerektirmez); yalnızca resim dosyaları verilir.
/// * /gorseller/liste.json → {"dosyalar": ["ana_sayfa.jpg", ...]}
/// * /gorseller/<dosya>     → ETag + 1 gün önbellek; değişmediyse 304.
Future<void> _serveImage(HttpRequest request, Directory dir) async {
  final res = request.response;
  final name = Uri.decodeComponent(request.uri.path.substring('/gorseller'.length))
      .replaceFirst(RegExp(r'^/+'), '');
  if (name == 'liste.json' || name.isEmpty) {
    final files = !dir.existsSync()
        ? <String>[]
        : [
            for (final f in dir.listSync().whereType<File>())
              if (_imageExts.contains(f.uri.pathSegments.last.split('.').last.toLowerCase()))
                f.uri.pathSegments.last,
          ];
    files.sort();
    res.headers
      ..contentType = ContentType('application', 'json', charset: 'utf-8')
      ..set('Cache-Control', 'no-cache');
    res.write(jsonEncode({'dosyalar': files}));
    return res.close();
  }
  // Yalnızca klasördeki düz dosya adları (alt klasör, ../ yok).
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  if (name.contains('/') || name.contains(r'\') || name.startsWith('.') ||
      !_imageExts.contains(ext)) {
    res.statusCode = HttpStatus.notFound;
    return res.close();
  }
  final file = File('${dir.path}${Platform.pathSeparator}$name');
  if (!await file.exists()) {
    res.statusCode = HttpStatus.notFound;
    return res.close();
  }
  final stat = await file.stat();
  final etag = '"${stat.size.toRadixString(16)}-'
      '${stat.modified.millisecondsSinceEpoch.toRadixString(16)}"';
  res.headers
    ..set(HttpHeaders.contentTypeHeader, _types[ext]!)
    ..set(HttpHeaders.etagHeader, etag)
    ..set('Cache-Control', 'public, max-age=86400');
  if (request.headers.value(HttpHeaders.ifNoneMatchHeader) == etag) {
    res.statusCode = HttpStatus.notModified;
    return res.close();
  }
  res.headers.contentLength = stat.size;
  if (request.method == 'HEAD') return res.close();
  await res.addStream(file.openRead());
  return res.close();
}

Future<void> _serveStatic(HttpRequest request, Directory webDir) async {
  final res = request.response;
  if (!webDir.existsSync()) {
    res
      ..statusCode = HttpStatus.notFound
      ..headers.contentType = ContentType.text
      ..write('Web uygulaması derlenmemiş. Proje klasöründe tools\\web_derle.bat '
          'dosyasını çalıştırın.');
    return res.close();
  }
  final root = webDir.absolute.uri;
  var relative = Uri.decodeComponent(request.uri.path).replaceFirst(RegExp(r'^/+'), '');
  if (relative.isEmpty) relative = 'index.html';
  final target = root.resolve(relative);
  // Klasör dışına çıkma (../) girişimleri engellenir.
  if (!target.path.startsWith(root.path)) {
    res.statusCode = HttpStatus.forbidden;
    return res.close();
  }
  var file = File.fromUri(target);
  if (!await file.exists()) {
    // Uygulama içi adresler (tek sayfa uygulaması) index.html'e düşer.
    file = File.fromUri(root.resolve('index.html'));
    relative = 'index.html';
  }
  final ext = relative.contains('.') ? relative.split('.').last.toLowerCase() : '';
  // Uygulama yeniden derlenince tarayıcı eski dosyaları göstermesin: her
  // açılışta sunucuya sorar; dosya değişmediyse 304 ile önbellekteki kullanılır.
  final modified = (await file.lastModified()).toUtc();
  final stamp = HttpDate.format(modified);
  res.headers
    ..set(HttpHeaders.contentTypeHeader, _types[ext] ?? 'application/octet-stream')
    ..set('Cache-Control', 'no-cache')
    ..set(HttpHeaders.lastModifiedHeader, stamp);
  if (request.headers.value(HttpHeaders.ifModifiedSinceHeader) == stamp) {
    res.statusCode = HttpStatus.notModified;
    return res.close();
  }
  if (request.method == 'HEAD') return res.close();
  await res.addStream(file.openRead());
  return res.close();
}

Future<List<String>> _lanAddresses() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    return [
      for (final i in interfaces)
        for (final a in i.addresses)
          if (!a.isLoopback && !a.address.startsWith('169.254.')) a.address,
    ];
  } catch (_) {
    return const [];
  }
}

class _Options {
  _Options(this.port, this.reset, this.localOnly, this.dataDir, this.webDir, this.demoOff);

  final int port;
  final bool reset;
  final bool demoOff;
  final bool localOnly;
  final String? dataDir;
  final String? webDir;

  static _Options parse(List<String> args) {
    var port = 8642;
    var reset = false;
    var localOnly = false;
    String? dataDir;
    String? webDir;
    var demoOff = false;
    for (var i = 0; i < args.length; i++) {
      switch (args[i]) {
        case '--port':
          port = int.parse(args[++i]);
        case '--sifirla':
          reset = true;
        case '--yerel':
          localOnly = true;
        case '--veri':
          dataDir = args[++i];
        case '--web':
          webDir = args[++i];
        case '--demo-kapali':
          demoOff = true;
      }
    }
    return _Options(port, reset, localOnly, dataDir, webDir, demoOff);
  }
}

/// Bağlantı bilgisi: önce ortam değişkenleri, sonra veri/veritabani.json.
DbConfig? _loadDbConfig(Directory dataDir) {
  final env = Platform.environment;
  if (env['UBYS_DB_PASSWORD'] != null) {
    return DbConfig(
      host: env['UBYS_DB_HOST'] ?? '127.0.0.1',
      port: int.tryParse(env['UBYS_DB_PORT'] ?? '') ?? 5432,
      database: env['UBYS_DB_NAME'] ?? 'ubys',
      username: env['UBYS_DB_USER'] ?? 'ubys_app',
      password: env['UBYS_DB_PASSWORD']!,
    );
  }
  final f = File('${dataDir.path}${Platform.pathSeparator}veritabani.json');
  if (!f.existsSync()) return null;
  return DbConfig.fromJson(jsonDecode(f.readAsStringSync()) as Map<String, dynamic>);
}
