import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import 'data_service_base.dart';
import 'db_schema.dart';

/// SQLite (sqflite) tabanlı kalıcı veri servisi — Android / iOS için.
///
/// Veriler cihazdaki "imu_obs.db" dosyasında tutulur; uygulama kapatılıp
/// açılsa da kaybolmaz. İş kuralları [DataServiceBase]'ten gelir; bu sınıf
/// sadece SQL ile okuma/yazma yapar.
class SqliteDataService extends DataServiceBase {
  static const String _dbName = 'imu_obs.db';

  /// Şema değiştiğinde artırılır; eski veritabanı silinip yeniden kurulur.
  static const int _dbVersion = 3;

  /// Veritabanı bağlantısı uygulama boyunca bir kez açılır (lazy singleton).
  static Database? _db;

  Future<Database> get database async => _db ??= await _open();

  Future<Database> _open() async {
    final path = join(await getDatabasesPath(), _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: (db, _) => _createTables(db),
      onUpgrade: (db, oldVersion, newVersion) async {
        // Ders projesi: eski şemayı korumak yerine tablolar yeniden kurulur;
        // örnek veriler init() içinde tekrar yüklenir.
        for (final table in dbTables.keys) {
          await db.execute('DROP TABLE IF EXISTS $table');
        }
        await _createTables(db);
      },
    );
  }

  Future<void> _createTables(Database db) async {
    for (final entry in dbTables.entries) {
      await db.execute('CREATE TABLE ${entry.key} (${entry.value})');
    }
    for (final sql in dbIndexes) {
      await db.execute(sql);
    }
  }

  @override
  Future<void> openStore() async {
    await database;
  }

  /// {'courseId': 'bil301', 'date': '2026-12-07'}
  ///   -> "courseId = ? AND date = ?" + ['bil301', '2026-12-07']
  (String?, List<Object?>?) _whereClause(Map<String, Object?> where) {
    if (where.isEmpty) return (null, null);
    final parts = <String>[];
    final args = <Object?>[];
    for (final w in where.entries) {
      if (w.value == null) {
        parts.add('${w.key} IS NULL');
      } else {
        parts.add('${w.key} = ?');
        args.add(w.value);
      }
    }
    return (parts.join(' AND '), args);
  }

  @override
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  }) async {
    final (clause, args) = _whereClause(where);
    final result = await (await database).query(
      table,
      where: clause,
      whereArgs: args,
    );
    // sqflite salt-okunur map döndürür; değiştirilebilir kopya veriyoruz.
    return result.map((r) => Map<String, dynamic>.of(r)).toList();
  }

  @override
  Future<void> put(String table, Map<String, dynamic> row) async {
    await (await database).insert(
      table,
      row,
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<void> putAll(String table, List<Map<String, dynamic>> rows) async {
    if (rows.isEmpty) return;
    final batch = (await database).batch();
    for (final row in rows) {
      batch.insert(table, row, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
  }

  @override
  Future<void> remove(String table, Map<String, Object?> where) async {
    final (clause, args) = _whereClause(where);
    await (await database).delete(table, where: clause, whereArgs: args);
  }
}
