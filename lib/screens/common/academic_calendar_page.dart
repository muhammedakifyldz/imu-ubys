import 'package:material_ui/material_ui.dart';

import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Akademik takvim etkinliği.
class CalendarEvent {
  const CalendarEvent(this.start, this.end, this.title, this.type);

  final DateTime start;
  final DateTime end;
  final String title;

  /// 'kayit', 'ders', 'sinav', 'tatil'
  final String type;
}

/// 2026-2027 akademik takvimi (örnek).
class AcademicCalendar {
  AcademicCalendar._();

  static final List<CalendarEvent> events = [
    CalendarEvent(DateTime(2026, 9, 14), DateTime(2026, 9, 25),
        'Güz yarıyılı ders seçimi ve kayıt yenileme', 'kayit'),
    CalendarEvent(DateTime(2026, 9, 28), DateTime(2026, 9, 28),
        'Güz yarıyılı derslerin başlaması', 'ders'),
    CalendarEvent(DateTime(2026, 10, 29), DateTime(2026, 10, 29),
        'Cumhuriyet Bayramı', 'tatil'),
    CalendarEvent(DateTime(2026, 11, 16), DateTime(2026, 11, 27),
        'Ara sınavlar (vize)', 'sinav'),
    CalendarEvent(DateTime(2026, 12, 7), DateTime(2026, 12, 11),
        'Ekle-bırak haftası (danışman onaylı)', 'kayit'),
    CalendarEvent(DateTime(2027, 1, 1), DateTime(2027, 1, 1), 'Yılbaşı', 'tatil'),
    CalendarEvent(DateTime(2027, 1, 8), DateTime(2027, 1, 8),
        'Güz yarıyılı derslerin sona ermesi', 'ders'),
    CalendarEvent(DateTime(2027, 1, 11), DateTime(2027, 1, 22),
        'Yarıyıl sonu (final) sınavları', 'sinav'),
    CalendarEvent(DateTime(2027, 1, 27), DateTime(2027, 1, 27),
        'Final notlarının ilanı için son gün', 'sinav'),
    CalendarEvent(DateTime(2027, 2, 1), DateTime(2027, 2, 5),
        'Bütünleme sınavları', 'sinav'),
    CalendarEvent(DateTime(2027, 2, 8), DateTime(2027, 2, 12),
        'Bahar yarıyılı ders seçimi', 'kayit'),
    CalendarEvent(DateTime(2027, 2, 15), DateTime(2027, 2, 15),
        'Bahar yarıyılı derslerin başlaması', 'ders'),
    CalendarEvent(DateTime(2027, 4, 5), DateTime(2027, 4, 16),
        'Bahar ara sınavları', 'sinav'),
    CalendarEvent(DateTime(2027, 4, 23), DateTime(2027, 4, 23),
        'Ulusal Egemenlik ve Çocuk Bayramı', 'tatil'),
    CalendarEvent(DateTime(2027, 5, 19), DateTime(2027, 5, 19),
        'Atatürk\'ü Anma, Gençlik ve Spor Bayramı', 'tatil'),
    CalendarEvent(DateTime(2027, 6, 7), DateTime(2027, 6, 18),
        'Bahar yarıyılı final sınavları', 'sinav'),
  ];
}

class AcademicCalendarPage extends StatelessWidget {
  const AcademicCalendarPage({super.key});

  static const _months = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', //
    'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  static Color _color(String type) => switch (type) {
        'kayit' => const Color(0xFF007799),
        'sinav' => const Color(0xFFC62828),
        'tatil' => const Color(0xFF2E7D32),
        _ => const Color(0xFF003B5C),
      };

  static IconData _icon(String type) => switch (type) {
        'kayit' => Icons.how_to_reg,
        'sinav' => Icons.edit_note,
        'tatil' => Icons.celebration_outlined,
        _ => Icons.school_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final byMonth = <String, List<CalendarEvent>>{};
    for (final e in AcademicCalendar.events) {
      byMonth
          .putIfAbsent('${_months[e.start.month - 1]} ${e.start.year}', () => [])
          .add(e);
    }
    return PageBody(
      maxWidth: 820,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final t in const {
              'kayit': 'Kayıt',
              'ders': 'Ders dönemi',
              'sinav': 'Sınav',
              'tatil': 'Tatil',
            }.entries)
              Tag(t.value, color: _color(t.key), icon: _icon(t.key)),
          ],
        ),
        for (final m in byMonth.entries) ...[
          SectionHeader(m.key, icon: Icons.calendar_month),
          for (final e in m.value)
            Builder(builder: (context) {
              final now = !day.isBefore(e.start) && !day.isAfter(e.end);
              final past = day.isAfter(e.end);
              final color = _color(e.type);
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                color: now ? color.withValues(alpha: 0.12) : null,
                child: ListTile(
                  leading: Icon(_icon(e.type), color: past ? Colors.grey : color),
                  title: Text(
                    e.title,
                    style: TextStyle(
                      color: past ? Colors.grey : null,
                      fontWeight: now ? FontWeight.bold : null,
                    ),
                  ),
                  subtitle: Text(e.start == e.end
                      ? Helpers.formatDate(e.start)
                      : '${Helpers.formatDate(e.start)} - ${Helpers.formatDate(e.end)}'),
                  trailing: now ? Tag('Şu an', color: color) : null,
                ),
              );
            }),
        ],
      ],
    );
  }
}
