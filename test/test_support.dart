import 'package:imu_obs/services/row_store.dart';

import '../database/demo_data.dart';

/// Demo hesaplarının şifresi (veritabanında yalnızca özeti tutulur).
const String demoPassword = DemoData.demoPassword;

/// Testler için: demo verisiyle (database/seed.sql'in kaynağı) doldurulmuş
/// bellek deposu. Uygulamanın kendisinde örnek veri yoktur.
Future<MemoryRowStore> demoStore() async {
  final store = MemoryRowStore();
  for (final entry in DemoData.build().entries) {
    await store.putAll(entry.key, entry.value);
  }
  return store;
}
