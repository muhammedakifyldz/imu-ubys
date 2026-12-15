import 'data_service_base.dart';

/// Verinin NEREDE saklandığını bilen 5 temel işlem.
///
/// [DataServiceBase] iş kurallarını, bir [RowStore] ise depolamayı üstlenir.
/// Böylece aynı depoyu birden çok servis nesnesi paylaşabilir: sunucuda
/// oturum açan her kullanıcının kendi servis nesnesi (kendi oturumu) olur,
/// ama hepsi aynı veritabanını okur ve yazar.
abstract class RowStore {
  Future<void> open();

  /// [where] içindeki tüm alanların eşit olduğu satırlar (AND).
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  });

  /// id'ye göre ekle ya da güncelle (upsert).
  Future<void> put(String table, Map<String, dynamic> row);

  /// Toplu upsert.
  Future<void> putAll(String table, List<Map<String, dynamic>> rows);

  Future<void> remove(String table, Map<String, Object?> where);
}

/// Bellekte (RAM) duran depo: her tablo { id -> satır } haritasıdır.
class MemoryRowStore implements RowStore {
  final Map<String, Map<String, Map<String, dynamic>>> _tables = {};

  Map<String, Map<String, dynamic>> _table(String name) =>
      _tables.putIfAbsent(name, () => {});

  @override
  Future<void> open() async {}

  @override
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  }) async {
    return _table(table)
        .values
        .where((row) => where.entries.every((w) => row[w.key] == w.value))
        // Kopya döndürülür: ekran nesneyi değiştirse bile "veritabanı"
        // ancak put() çağrılınca değişir (SQLite ile aynı davranış).
        .map((row) => Map<String, dynamic>.of(row))
        .toList();
  }

  @override
  Future<void> put(String table, Map<String, dynamic> row) async {
    _table(table)[row['id'] as String] = Map<String, dynamic>.of(row);
  }

  @override
  Future<void> putAll(String table, List<Map<String, dynamic>> rows) async {
    final t = _table(table);
    for (final row in rows) {
      t[row['id'] as String] = Map<String, dynamic>.of(row);
    }
  }

  @override
  Future<void> remove(String table, Map<String, Object?> where) async {
    _table(table).removeWhere(
      (_, row) => where.entries.every((w) => row[w.key] == w.value),
    );
  }
}

/// Depolamayı bir [RowStore]'a devreden servis.
///
/// İş kuralları ve oturum bu nesnede, veriler [store] içindedir.
class StoreDataService extends DataServiceBase {
  StoreDataService(this.store);

  final RowStore store;

  @override
  Future<void> openStore() => store.open();

  @override
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    Map<String, Object?> where = const {},
  }) =>
      store.rows(table, where: where);

  @override
  Future<void> put(String table, Map<String, dynamic> row) =>
      store.put(table, row);

  @override
  Future<void> putAll(String table, List<Map<String, dynamic>> rows) =>
      store.putAll(table, rows);

  @override
  Future<void> remove(String table, Map<String, Object?> where) =>
      store.remove(table, where);
}
