import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../utils/app_images.dart';
import '../../widgets/slot_image.dart';

/// Akademik takvim: etkinlikler veritabanından (calendar_events) gelir.
/// Öğrenci İşleri ([canEdit]) etkinlik ekler, düzenler ve siler.
class AcademicCalendarPage extends StatefulWidget {
  const AcademicCalendarPage({super.key, this.canEdit = false});

  final bool canEdit;

  @override
  State<AcademicCalendarPage> createState() => _AcademicCalendarPageState();
}

class _AcademicCalendarPageState extends State<AcademicCalendarPage> {
  late Future<List<CalendarEvent>> _future = context
      .read<IDataService>()
      .getCalendarEvents();

  static const types = {
    'kayit': 'Kayıt',
    'ders': 'Ders dönemi',
    'sinav': 'Sınav',
    'tatil': 'Tatil',
    'diger': 'Diğer',
  };

  void _reload() => setState(
    () => _future = context.read<IDataService>().getCalendarEvents(),
  );

  Future<void> _edit([CalendarEvent? event]) async {
    final result = await showDialog<CalendarEvent>(
      context: context,
      builder: (_) => _EventDialog(event: event),
    );
    if (result == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => context.read<IDataService>().saveCalendarEvent(result),
      success: event == null ? 'Etkinlik eklendi.' : 'Etkinlik güncellendi.',
    );
    if (ok) _reload();
  }

  Future<void> _delete(CalendarEvent e) async {
    final yes = await confirm(
      context,
      title: 'Etkinliği sil',
      message: '"${e.title}" akademik takvimden silinsin mi?',
      okText: 'Sil',
    );
    if (!yes || !mounted) return;
    final ok = await runGuarded(
      context,
      () => context.read<IDataService>().deleteCalendarEvent(e.id),
      success: 'Etkinlik silindi.',
    );
    if (ok) _reload();
  }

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
    final body = FutureBuilder<List<CalendarEvent>>(
      future: _future,
      builder: (context, snapshot) =>
          buildAsyncState(snapshot) ?? _build(context, snapshot.requireData),
    );
    if (!widget.canEdit) return body;
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add),
        label: const Text('Etkinlik ekle'),
      ),
      body: body,
    );
  }

  Widget _build(BuildContext context, List<CalendarEvent> events) {
    final today = DateTime.now();
    final day = DateTime(today.year, today.month, today.day);
    final byMonth = <String, List<CalendarEvent>>{};
    for (final e in events) {
      byMonth
          .putIfAbsent(
            '${_months[e.start.month - 1]} ${e.start.year}',
            () => [],
          )
          .add(e);
    }
    return PageBody(
      maxWidth: 820,
      children: [
        const SlotBanner(ImageSlot.takvim),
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
        if (events.isEmpty)
          const EmptyState(
            icon: Icons.event_busy,
            message: 'Akademik takvim henüz girilmemiş.',
          ),
        for (final m in byMonth.entries) ...[
          SectionHeader(m.key, icon: Icons.calendar_month),
          for (final e in m.value)
            Builder(
              builder: (context) {
                final now = !day.isBefore(e.start) && !day.isAfter(e.end);
                final past = day.isAfter(e.end);
                final color = _color(e.type);
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  color: now ? color.withValues(alpha: 0.12) : null,
                  child: ListTile(
                    leading: Icon(
                      _icon(e.type),
                      color: past ? Colors.grey : color,
                    ),
                    title: Text(
                      e.title,
                      style: TextStyle(
                        color: past ? Colors.grey : null,
                        fontWeight: now ? FontWeight.bold : null,
                      ),
                    ),
                    subtitle: Text(
                      e.start == e.end
                          ? Helpers.formatDate(e.start)
                          : '${Helpers.formatDate(e.start)} - ${Helpers.formatDate(e.end)}',
                    ),
                    trailing: widget.canEdit
                        ? PopupMenuButton<String>(
                            tooltip: 'İşlemler',
                            onSelected: (v) =>
                                v == 'edit' ? _edit(e) : _delete(e),
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'edit',
                                child: Text('Düzenle'),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text('Sil'),
                              ),
                            ],
                          )
                        : (now ? Tag('Şu an', color: color) : null),
                  ),
                );
              },
            ),
        ],
      ],
    );
  }
}

/// Takvim etkinliği ekleme / düzenleme penceresi.
class _EventDialog extends StatefulWidget {
  const _EventDialog({this.event});

  final CalendarEvent? event;

  @override
  State<_EventDialog> createState() => _EventDialogState();
}

class _EventDialogState extends State<_EventDialog> {
  late final _title = TextEditingController(text: widget.event?.title);
  late String _type = widget.event?.type ?? 'diger';
  late DateTimeRange _range = widget.event == null
      ? DateTimeRange(start: _today, end: _today)
      : DateTimeRange(start: widget.event!.start, end: widget.event!.end);
  String? _error;

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(_today.year - 2),
      lastDate: DateTime(_today.year + 3),
      initialDateRange: _range,
      helpText: 'Başlangıç ve bitiş tarihi',
    );
    if (picked != null) setState(() => _range = picked);
  }

  void _save() {
    if (_title.text.trim().length < 3) {
      setState(() => _error = 'Etkinlik adı en az 3 karakter olmalı.');
      return;
    }
    Navigator.pop(
      context,
      CalendarEvent(
        id: widget.event?.id ?? '',
        start: _range.start,
        end: _range.end,
        title: _title.text.trim(),
        type: _type,
        term: widget.event?.term,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.event == null ? 'Etkinlik ekle' : 'Etkinliği düzenle'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                decoration: InputDecoration(
                  labelText: 'Etkinlik',
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 12),
              LabeledDropdown<String>(
                label: 'Tür',
                value: _type,
                items: [
                  for (final t in _AcademicCalendarPageState.types.entries)
                    DropdownMenuItem(value: t.key, child: Text(t.value)),
                ],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _pickRange,
                icon: const Icon(Icons.date_range),
                label: Text(
                  _range.start == _range.end
                      ? Helpers.formatDate(_range.start)
                      : '${Helpers.formatDate(_range.start)} - '
                            '${Helpers.formatDate(_range.end)}',
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _save, child: const Text('Kaydet')),
      ],
    );
  }
}
