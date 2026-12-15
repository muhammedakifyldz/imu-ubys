import 'user.dart';

/// Kayıt döneminin aşaması (sekreter belirler).
enum RegistrationPhase { kapali, dersSecimi, ekleBirak }

extension RegistrationPhaseX on RegistrationPhase {
  String get label => switch (this) {
        RegistrationPhase.kapali => 'Kayıt kapalı',
        RegistrationPhase.dersSecimi => 'Ders seçimi',
        RegistrationPhase.ekleBirak => 'Ekle-bırak haftası',
      };
}

/// Not giriş dönemi — Öğrenci İşleri akademik takvime göre açar/kapatır.
/// (ÜBYS'de not giriş kutucukları bu tarihler dışında kapalıdır.)
enum GradeEntryPhase { kapali, yilIci, donemSonu, butunleme }

extension GradeEntryPhaseX on GradeEntryPhase {
  String get label => switch (this) {
        GradeEntryPhase.kapali => 'Not girişi kapalı',
        GradeEntryPhase.yilIci => 'Yıl içi (ara sınav, ödev, proje, quiz)',
        GradeEntryPhase.donemSonu => 'Yarıyıl sonu (final)',
        GradeEntryPhase.butunleme => 'Bütünleme',
      };

  String get short => switch (this) {
        GradeEntryPhase.kapali => 'Kapalı',
        GradeEntryPhase.yilIci => 'Yıl içi',
        GradeEntryPhase.donemSonu => 'Final',
        GradeEntryPhase.butunleme => 'Bütünleme',
      };
}

/// Sistem genelindeki ayarlar (tek satır, id = 'system').
class SystemSettings {
  RegistrationPhase phase;

  /// Aktif akademik dönem, ör. "2026-2027 Güz".
  String term;

  /// Üst sınıftan ders alabilmek için gereken en düşük GANO.
  double upperMinGano;

  /// Öğrenci yemek ücreti (TL).
  double mealPrice;

  /// Hangi notların girilebileceği.
  GradeEntryPhase gradePhase;

  /// Dönemin ilk ders günü (yyyy-MM-dd). Kayıt dondurma başvurusu ilk iki
  /// hafta içinde yapılır.
  String termStart;

  /// İMÜ Lisans Yönetmeliği: yarıyıl sonu (final) notu başarı notunun en az
  /// %40, en fazla %60'ı olmalı. Kapatılırsa hoca serbestçe belirler.
  bool enforceFinalWeight;

  SystemSettings({
    this.phase = RegistrationPhase.dersSecimi,
    this.term = '2026-2027 Güz',
    this.upperMinGano = 2.5,
    this.mealPrice = 40,
    this.gradePhase = GradeEntryPhase.yilIci,
    this.termStart = '2026-09-28',
    this.enforceFinalWeight = true,
  });

  factory SystemSettings.fromMap(Map<String, dynamic> map) {
    return SystemSettings(
      phase: RegistrationPhase.values.firstWhere(
        (p) => p.name == map['phase'],
        orElse: () => RegistrationPhase.kapali,
      ),
      term: (map['term'] as String?) ?? '2026-2027 Güz',
      upperMinGano: (map['upperMinGano'] as num?)?.toDouble() ?? 2.5,
      mealPrice: (map['mealPrice'] as num?)?.toDouble() ?? 40,
      gradePhase: GradeEntryPhase.values.firstWhere(
        (p) => p.name == map['gradePhase'],
        orElse: () => GradeEntryPhase.kapali,
      ),
      termStart: (map['termStart'] as String?) ?? '2026-09-28',
      enforceFinalWeight:
          map['enforceFinalWeight'] != 0 && map['enforceFinalWeight'] != false,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': 'system',
      'phase': phase.name,
      'term': term,
      'upperMinGano': upperMinGano,
      'mealPrice': mealPrice,
      'gradePhase': gradePhase.name,
      'termStart': termStart,
      'enforceFinalWeight': enforceFinalWeight ? 1 : 0,
    };
  }
}

/// Öğrenci kartı hareketi: para yükleme (+) veya yemek ödemesi (-).
class CardTransaction {
  final String id;
  final String userId;
  final double amount;

  /// 'yukleme' veya 'yemek'
  final String type;
  final String description;

  /// Yemek ödemesi için ilgili gün (yyyy-MM-dd); yüklemede boş.
  final String date;
  final String createdAt;

  CardTransaction({
    required this.id,
    required this.userId,
    required this.amount,
    required this.type,
    required this.description,
    required this.createdAt,
    this.date = '',
  });

  factory CardTransaction.fromMap(Map<String, dynamic> map) {
    return CardTransaction(
      id: map['id'] as String,
      userId: map['userId'] as String,
      amount: (map['amount'] as num).toDouble(),
      type: map['type'] as String,
      description: (map['description'] as String?) ?? '',
      date: (map['date'] as String?) ?? '',
      createdAt: map['createdAt'] as String,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'userId': userId,
      'amount': amount,
      'type': type,
      'description': description,
      'date': date,
      'createdAt': createdAt,
    };
  }
}

/// Yemekhanenin bir günlük menüsü.
/// Yemekhane günlük menüsü (veritabanında gün başına bir satır).
class DailyMenu {
  final DateTime date;
  final String soup;
  final String main;
  final String side;
  final String dessert;
  final int calories;

  const DailyMenu({
    required this.date,
    required this.soup,
    required this.main,
    required this.side,
    required this.dessert,
    required this.calories,
  });

  List<String> get items => [soup, main, side, dessert];

  /// Satır kimliği: yyyy-MM-dd
  String get id =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}'
      '-${date.day.toString().padLeft(2, '0')}';

  factory DailyMenu.fromMap(Map<String, dynamic> map) => DailyMenu(
        date: DateTime.parse(map['id'] as String),
        soup: map['soup'] as String,
        main: map['main'] as String,
        side: map['side'] as String,
        dessert: map['dessert'] as String,
        calories: (map['calories'] as num).toInt(),
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'soup': soup,
        'main': main,
        'side': side,
        'dessert': dessert,
        'calories': calories,
      };
}

/// Akademik takvim etkinliği (kayıt haftası, sınavlar, tatiller...).
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.start,
    required this.end,
    required this.title,
    required this.type,
    this.term,
  });

  final String id;
  final DateTime start;
  final DateTime end;
  final String title;

  /// 'kayit', 'ders', 'sinav', 'tatil', 'diger'
  final String type;

  /// Ait olduğu dönem (ör. "2026-2027 Güz"); genel etkinlikte null.
  final String? term;

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}'
      '-${d.day.toString().padLeft(2, '0')}';

  factory CalendarEvent.fromMap(Map<String, dynamic> map) => CalendarEvent(
        id: map['id'] as String,
        start: DateTime.parse(map['start'] as String),
        end: DateTime.parse(map['end'] as String),
        title: map['title'] as String,
        type: map['type'] as String,
        term: map['term'] as String?,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'term': term,
        'title': title,
        'type': type,
        'start': _day(start),
        'end': _day(end),
      };
}

/// Giriş ekranındaki hızlı demo girişinin hesabı (veritabanındaki
/// demo_accounts tablosundan; şifre içermez).
class DemoAccount {
  const DemoAccount({
    required this.userId,
    required this.username,
    required this.name,
    required this.role,
    required this.label,
    this.position = 0,
  });

  final String userId;
  final String username;
  final String name;
  final UserRole role;

  /// Düğme yazısı (ör. "Öğrenci").
  final String label;
  final int position;

  factory DemoAccount.fromMap(Map<String, dynamic> map) => DemoAccount(
        userId: map['id'] as String,
        username: map['username'] as String,
        name: map['name'] as String,
        role: UserRole.values.byName(map['role'] as String),
        label: map['label'] as String,
        position: (map['position'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toMap() => {
        'id': userId,
        'username': username,
        'name': name,
        'role': role.name,
        'label': label,
        'position': position,
      };
}
