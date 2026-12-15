import 'dart:async' show unawaited;
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Uygulamadaki görsel yerleri ("slot"). Her görselin bir adı vardır; dosya
/// bu adla konunca ilgili ekranda kendiliğinden görünür, yoksa ekran eskisi
/// gibi görselsiz çalışır.
enum ImageSlot {
  anaSayfa('ana_sayfa', 'Ana sayfa karşılama kartının arka planı'),
  duyurular('duyurular', 'Duyurular sayfasının üst görseli'),
  yemekhane('yemekhane', 'Kart & Yemekhane sayfasının üst görseli'),
  takvim('takvim', 'Akademik Takvim sayfasının üst görseli'),
  derslerim('derslerim', 'Derslerim ve Notlar sayfasının üst görseli'),
  bosListe('bos_liste', 'Boş liste uyarılarındaki küçük çizim');

  const ImageSlot(this.file, this.where);

  /// Dosya adı (uzantısız): ör. ana_sayfa.jpg
  final String file;
  final String where;
}

/// Görselleri üç kaynaktan arar (ilk bulunan kullanılır):
///
/// 1. **Uygulamanın içi**: `assets/images/gorseller/<ad>.jpg|png|webp`
///    (APK'ya gömülür, internet gerekmez).
/// 2. **Bulut / tam adres**: `assets/images/gorseller.json` dosyasındaki
///    adresler, ör. `"ana_sayfa": "https://.../ana_sayfa.webp"`.
/// 3. **ÜBYS sunucusu**: bilgisayardaki `server/gorseller/` klasörü; sunucu
///    `/gorseller/liste.json` ile hangi dosyaların olduğunu bildirir.
///
/// İnternetten (2, 3) gelen görseller önbelleğe alınır:
/// * bellek: uygulama açık kaldıkça bir kez indirilir;
/// * disk (Android / iOS): uygulamanın kendi veritabanı dosyasında saklanır,
///   uygulama yeniden açılınca internetsiz de görünür; arka planda ETag ile
///   "değişti mi?" diye sorulur (değişmediyse sunucu 304 döner, veri inmez);
/// * web: tarayıcının kendi önbelleği (sunucu Cache-Control + ETag gönderir).
class AppImages {
  AppImages._();
  static final AppImages instance = AppImages._();

  static const _exts = ['webp', 'jpg', 'jpeg', 'png'];
  static const manifestAsset = 'assets/images/gorseller.json';

  /// En büyük görsel (indirilen): 4 MB.
  static const maxBytes = 4 * 1024 * 1024;

  /// Test ve önizleme için değiştirilebilir.
  @visibleForTesting
  http.Client client = http.Client();

  Set<String>? _assets;
  Map<String, String>? _manifest;
  final Map<String, Future<Map<String, String>>> _serverLists = {};
  final Map<String, Future<AppImageSource?>> _resolved = {};
  final Map<String, Uint8List> _memory = {};
  final Set<String> _revalidated = {};
  Future<Database?>? _db;

  /// Bir görselin nereden geleceğini bulur (sonuç saklanır).
  Future<AppImageSource?> resolve(ImageSlot slot, {Uri? server}) => _resolved
      .putIfAbsent('${slot.file}@$server', () => _resolve(slot, server));

  Future<AppImageSource?> _resolve(ImageSlot slot, Uri? server) async {
    // 1) Uygulamanın içindeki dosya.
    final assets = await _assetKeys();
    for (final e in _exts) {
      final key = 'assets/images/gorseller/${slot.file}.$e';
      if (assets.contains(key)) return AppImageSource.asset(key);
    }
    // 2) gorseller.json içindeki adres (tam adres ya da sunucuya göre yol).
    final listed = (await _manifestUrls())[slot.file];
    if (listed != null && listed.isNotEmpty) {
      final uri = Uri.tryParse(listed);
      if (uri != null) {
        final full = uri.hasScheme ? uri : server?.resolveUri(uri);
        if (full != null) return AppImageSource.network(full.toString());
      }
    }
    // 3) ÜBYS sunucusundaki server/gorseller klasörü.
    if (server != null) {
      final files = await _serverList(server);
      final name = files[slot.file];
      if (name != null) {
        return AppImageSource.network(
          server.resolve('/gorseller/${Uri.encodeComponent(name)}').toString(),
        );
      }
    }
    return null;
  }

  Future<Set<String>> _assetKeys() async {
    if (_assets != null) return _assets!;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      _assets = manifest.listAssets().toSet();
    } catch (_) {
      _assets = {};
    }
    return _assets!;
  }

  Future<Map<String, String>> _manifestUrls() async {
    if (_manifest != null) return _manifest!;
    try {
      final assets = await _assetKeys();
      if (!assets.contains(manifestAsset)) return _manifest = {};
      final json = jsonDecode(await rootBundle.loadString(manifestAsset));
      final images = (json is Map ? json['gorseller'] : null);
      _manifest = images is Map
          ? {
              for (final e in images.entries)
                if (e.value is String) '${e.key}': e.value as String,
            }
          : {};
    } catch (_) {
      _manifest = {}; // Bozuk dosya uygulamayı durdurmasın.
    }
    return _manifest!;
  }

  /// Sunucudaki görsellerin listesi: {"ana_sayfa": "ana_sayfa.jpg", ...}
  Future<Map<String, String>> _serverList(
    Uri server,
  ) => _serverLists.putIfAbsent(server.toString(), () async {
    try {
      final res = await client
          .get(server.resolve('/gorseller/liste.json'))
          .timeout(const Duration(seconds: 4));
      if (res.statusCode != 200) return const {};
      final files = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)['dosyalar'];
      final out = <String, String>{};
      for (final f in (files as List).whereType<String>()) {
        final dot = f.lastIndexOf('.');
        if (dot <= 0) continue;
        final ext = f.substring(dot + 1).toLowerCase();
        if (_exts.contains(ext)) out.putIfAbsent(f.substring(0, dot), () => f);
      }
      return out;
    } catch (_) {
      return const {}; // Sunucu kapalıysa görselsiz devam.
    }
  });

  /// İnternetteki görselin baytları: önce bellek, sonra disk, sonra ağ.
  Future<Uint8List?> bytes(String url) async {
    final mem = _memory[url];
    if (mem != null) return mem;
    final db = await _database();
    if (db != null) {
      final rows = await db.query(
        'gorsel',
        where: 'url = ?',
        whereArgs: [url],
        limit: 1,
      );
      if (rows.isNotEmpty) {
        final data = rows.first['veri'] as Uint8List;
        _memory[url] = data;
        // Arka planda yenisi var mı diye bak (uygulama her açılışta bir kez).
        if (_revalidated.add(url)) {
          unawaited(_download(url, etag: rows.first['etag'] as String?));
        }
        return data;
      }
    }
    return _download(url);
  }

  Future<Uint8List?> _download(String url, {String? etag}) async {
    try {
      final res = await client
          .get(
            Uri.parse(url),
            headers: {if (etag != null) 'If-None-Match': etag},
          )
          .timeout(const Duration(seconds: 15));
      if (res.statusCode == 304) return _memory[url];
      if (res.statusCode != 200 ||
          res.bodyBytes.isEmpty ||
          res.bodyBytes.length > maxBytes) {
        return _memory[url];
      }
      final data = res.bodyBytes;
      _memory[url] = data;
      final db = await _database();
      await db?.insert('gorsel', {
        'url': url,
        'etag': res.headers['etag'],
        'veri': data,
        'zaman': DateTime.now().millisecondsSinceEpoch,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
      return data;
    } catch (_) {
      return _memory[url]; // Ağ yoksa eldeki (varsa) kullanılır.
    }
  }

  /// Disk önbelleği yalnızca Android / iOS'ta (web'de tarayıcı önbelleği var).
  Future<Database?> _database() => _db ??= () async {
    if (kIsWeb ||
        (defaultTargetPlatform != TargetPlatform.android &&
            defaultTargetPlatform != TargetPlatform.iOS)) {
      return null;
    }
    try {
      final dir = await getDatabasesPath();
      return await openDatabase(
        p.join(dir, 'gorsel_onbellek.db'),
        version: 1,
        onCreate: (db, _) => db.execute(
          'CREATE TABLE gorsel (url TEXT PRIMARY KEY, etag TEXT, '
          'veri BLOB NOT NULL, zaman INTEGER NOT NULL)',
        ),
      );
    } catch (_) {
      return null;
    }
  }();

  /// Önbelleği boşaltır (ör. sunucu adresi değişince listeyi yeniden sor).
  void forgetServer() {
    _serverLists.clear();
    _resolved.removeWhere((k, _) => !k.endsWith('@null'));
  }

  @visibleForTesting
  void reset() {
    _assets = null;
    _manifest = null;
    _serverLists.clear();
    _resolved.clear();
    _memory.clear();
    _revalidated.clear();
  }
}

/// Bir görselin kaynağı: uygulamanın içindeki dosya ya da internet adresi.
class AppImageSource {
  const AppImageSource.asset(String this.asset) : url = null;
  const AppImageSource.network(String this.url) : asset = null;

  final String? asset;
  final String? url;
}
