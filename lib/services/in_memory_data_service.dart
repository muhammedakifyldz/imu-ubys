import 'data_service_base.dart';

/// Bellekte (RAM) çalışan veri servisi — web / Chrome demosu için.
///
/// Her tablo bir Map'tir: { id -> satır }. Uygulama kapanınca veriler
/// sıfırlanır; her açılışta İMÜ örnek verileriyle temiz başlar.
/// İş kuralları [DataServiceBase]'ten gelir; burada sadece depolama vardır.
class InMemoryDataService extends DataServiceBase {
  final Map<String, Map<String, Map<String, dynamic>>> _tables = {};

  Map<String, Map<String, dynamic>> _table(String name) =>
      _tables.putIfAbsent(name, () => {});

  @override
  Future<void> openStore() async {}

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
