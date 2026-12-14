import 'dart:math';

/// Tarih biçimlendirme, id üretme gibi küçük yardımcılar.
class Helpers {
  Helpers._();

  /// İMÜ yönetmeliği: teorik derslere en az %70 devam. 14 haftalık
  /// dönemde en fazla 4 hafta devamsızlık (4/14 = %28,6).
  static const int maxAbsence = 4;

  /// Uygulamalı (lab/atölye) derslerde en az %80 devam => en fazla 2 hafta.
  static const int maxAbsencePractical = 2;

  static int maxAbsenceFor(bool practical) =>
      practical ? maxAbsencePractical : maxAbsence;

  /// "2025-2026 Güz" -> sıralama anahtarı (Güz önce, Bahar sonra).
  static int termOrder(String term) {
    final year = int.tryParse(term.split('-').first) ?? 0;
    return year * 2 + (term.contains('Bahar') ? 1 : 0);
  }

  /// [from] tarihinden sonraki [days] iş gününün sonu (hafta sonu sayılmaz).
  static DateTime addBusinessDays(DateTime from, int days) {
    var d = DateTime(from.year, from.month, from.day);
    var left = days;
    while (left > 0) {
      d = d.add(const Duration(days: 1));
      if (d.weekday <= 5) left--;
    }
    return DateTime(d.year, d.month, d.day, 23, 59, 59);
  }

  static const List<String> _weekdays = [
    'Pazartesi',
    'Salı',
    'Çarşamba',
    'Perşembe',
    'Cuma',
    'Cumartesi',
    'Pazar',
  ];

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// Veritabanı anahtarı olarak kullanılan tarih: 2026-12-07
  static String dateKey(DateTime d) =>
      '${d.year}-${_two(d.month)}-${_two(d.day)}';

  /// Ekranda gösterilen tarih: 07.12.2026
  static String formatDate(DateTime d) =>
      '${_two(d.day)}.${_two(d.month)}.${d.year}';

  static String weekdayName(DateTime d) => _weekdays[d.weekday - 1];

  /// "2026-12-07" -> "07.12.2026 Pazartesi"
  static String formatDateKey(String key) {
    final d = DateTime.tryParse(key);
    if (d == null) return key;
    return '${formatDate(d)} ${weekdayName(d)}';
  }

  /// ISO zaman damgası -> "07.12.2026 14:05"
  static String formatDateTime(String iso) {
    final d = DateTime.tryParse(iso);
    if (d == null) return iso;
    return '${formatDate(d)} ${_two(d.hour)}:${_two(d.minute)}';
  }

  /// Notu sade gösterir: 80.0 -> "80", 79.2 -> "79.2", null -> "-"
  static String fmtScore(double? v) {
    if (v == null) return '-';
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(1);
  }

  /// "13:05" biçiminde saat.
  static String timeOf(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

  /// "13:30" -> 810 (gece yarısından itibaren dakika). Geçersizse null.
  static int? minutesOf(String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) return null;
    return h * 60 + min;
  }

  /// Para: 1250.5 -> "1.250,50 ₺"
  static String money(double v) {
    final negative = v < 0;
    final fixed = v.abs().toStringAsFixed(2);
    final parts = fixed.split('.');
    final digits = parts[0];
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('.');
      buffer.write(digits[i]);
    }
    return '${negative ? '-' : ''}$buffer,${parts[1]} ₺';
  }

  static int _counter = 0;

  /// Benzersiz id: önek + zaman damgası + sayaç
  static String newId(String prefix) =>
      '$prefix${DateTime.now().microsecondsSinceEpoch}${_counter++}';

  /// Türkçe büyük harf: "Ali" -> "ALİ" (Dart'ın toUpperCase'i "ALI" yapar).
  static String upperTr(String s) =>
      s.replaceAll('i', 'İ').replaceAll('ı', 'I').toUpperCase();

  /// Uzun tarih: "12 Aralık 2026 Cumartesi".
  static String longDate(DateTime d) =>
      '${d.day} ${_months[d.month - 1]} ${d.year} ${weekdayName(d)}';

  static const List<String> _months = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', //
    'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  /// Türkçe karakterlere uygun küçük harfe çevirme (arama için).
  static String normalize(String s) =>
      s.replaceAll('İ', 'i').replaceAll('I', 'ı').toLowerCase().trim();

  /// E-posta adresi için Türkçe karakterleri sadeleştirir: "Çelik" -> "celik"
  static String asciiSlug(String s) {
    const map = {
      'ç': 'c', 'ğ': 'g', 'ı': 'i', 'ö': 'o', 'ş': 's', 'ü': 'u', //
      'â': 'a', 'î': 'i', 'û': 'u',
    };
    final lower = normalize(s);
    final buffer = StringBuffer();
    for (final ch in lower.split('')) {
      final m = map[ch] ?? ch;
      if (RegExp(r'[a-z0-9]').hasMatch(m)) buffer.write(m);
    }
    return buffer.toString();
  }

  /// Öğrenciye e-postayla gönderilecek geçici şifre (8 karakter).
  /// Karışabilecek karakterler (0/O, 1/l/I) kullanılmaz.
  static String generatePassword([int length = 8]) {
    const chars = 'abcdefghjkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final rnd = Random.secure();
    return List.generate(length, (_) => chars[rnd.nextInt(chars.length)])
        .join();
  }
}
