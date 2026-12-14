import 'package:flutter/foundation.dart';

import 'data_service.dart';
import 'in_memory_data_service.dart';
import 'sqlite_data_service.dart';

/// true yapılırsa mobilde de SQLite yerine bellek servisi kullanılır
/// (ör. sunumda her açılışta temiz veriyle başlamak için).
const bool forceInMemory = false;

/// Çalışılan platforma göre uygun IDataService uygulamasını seçer.
///
/// * Web (Chrome) -> InMemoryDataService (sqflite web'i desteklemez)
/// * Android / iOS / macOS -> SqliteDataService (kalıcı veritabanı)
/// * Windows / Linux -> InMemoryDataService (sqflite ek kurulum ister)
IDataService createDataService() {
  if (forceInMemory || kIsWeb) return InMemoryDataService();
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
    case TargetPlatform.iOS:
    case TargetPlatform.macOS:
      return SqliteDataService();
    case TargetPlatform.windows:
    case TargetPlatform.linux:
    case TargetPlatform.fuchsia:
      return InMemoryDataService();
  }
}

/// Ekranda hangi servisin aktif olduğunu göstermek için kısa açıklama.
String describeDataService(IDataService service) {
  if (service is SqliteDataService) return 'SQLite (kalıcı)';
  return 'In-Memory (demo)';
}
