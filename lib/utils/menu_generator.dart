import '../models/app_models.dart';

/// Yemekhane aylık menüsünü üretir.
///
/// Gerçek sistemde menü SKS (Sağlık Kültür Spor) birimince girilir; burada
/// sunucusuz çalışabilmek için yemek listeleri döngüsel olarak dağıtılır.
/// Aynı gün için her zaman aynı menü üretilir (deterministik).
class MenuGenerator {
  MenuGenerator._();

  static const _soups = [
    'Mercimek Çorbası',
    'Ezogelin Çorbası',
    'Yayla Çorbası',
    'Domates Çorbası',
    'Tarhana Çorbası',
    'Sebze Çorbası',
    'Şehriye Çorbası',
  ];
  static const _mains = [
    'Tavuk Sote',
    'Etli Kuru Fasulye',
    'İzmir Köfte',
    'Fırın Tavuk Baget',
    'Etli Nohut',
    'Karnıyarık',
    'Orman Kebabı',
    'Sebzeli Tavuk Güveç',
    'Kıymalı Ispanak',
    'Mantı',
    'Hünkâr Beğendi',
  ];
  static const _sides = [
    'Pirinç Pilavı',
    'Bulgur Pilavı',
    'Makarna',
    'Patates Püresi',
    'Şehriyeli Pilav',
    'Cacık',
  ];
  static const _desserts = [
    'Sütlaç',
    'Mevsim Meyvesi',
    'Revani',
    'Ayran',
    'Yoğurt',
    'Supangle',
    'Şekerpare',
    'Salata',
  ];

  /// Ayın hafta içi günleri için menü listesi.
  static List<DailyMenu> monthly(DateTime month) {
    final result = <DailyMenu>[];
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    for (var d = 1; d <= daysInMonth; d++) {
      final date = DateTime(month.year, month.month, d);
      if (date.weekday > 5) continue;
      result.add(forDay(date));
    }
    return result;
  }

  static DailyMenu forDay(DateTime date) {
    final seed = date.year * 372 + date.month * 31 + date.day;
    final soup = _soups[seed % _soups.length];
    final main = _mains[(seed * 7) % _mains.length];
    final side = _sides[(seed * 3) % _sides.length];
    final dessert = _desserts[(seed * 5) % _desserts.length];
    final calories = 850 + (seed * 37) % 400;
    return DailyMenu(
      date: date,
      soup: soup,
      main: main,
      side: side,
      dessert: dessert,
      calories: calories,
    );
  }
}
