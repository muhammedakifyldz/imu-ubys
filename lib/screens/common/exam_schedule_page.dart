import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Sınav programı (ara sınav, yarıyıl sonu, bütünleme, mazeret).
///
/// Öğrenci İşleri sınav oturumu ekler; servis salon çakışmasını, aynı
/// öğrencinin aynı saatte iki sınavı olmasını, hocanın çakışmasını ve
/// salon kapasitesini kontrol eder. Öğrenci yalnızca kendi derslerinin,
/// akademisyen kendi derslerinin sınavlarını görür.
class ExamSchedulePage extends StatefulWidget {
  const ExamSchedulePage({super.key, required this.user});

  final User user;

  @override
  State<ExamSchedulePage> createState() => _ExamSchedulePageState();
}

class _Data {
  final List<ExamSlot> slots;
  final Map<String, Course> courses;
  final Map<String, Classroom> rooms;
  final Map<String, int> load;
  _Data(this.slots, this.courses, this.rooms, this.load);
}

class _ExamSchedulePageState extends State<ExamSchedulePage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();
  String _kind = 'tumu';
  bool _upcoming = false;

  bool get _isSecretary => widget.user.role == UserRole.sekreter;

  Future<_Data> _load() async {
    final courses = await _service.courseMap();
    final rooms = await _service.classroomMap();
    final load = await _service.getCourseLoad();
    var slots = await _service.getExamSchedule();
    if (widget.user.role == UserRole.hoca) {
      slots = slots.where((s) => courses[s.courseId]?.teacherId == widget.user.id).toList();
    } else if (widget.user.role == UserRole.ogrenci) {
      final settings = await _service.getSettings();
      final mine = (await _service.getEnrollments(studentId: widget.user.id))
          .where((e) => e.term == settings.term && e.status.isActive)
          .map((e) => e.courseId)
          .toSet();
      slots = slots.where((s) => mine.contains(s.courseId)).toList();
    }
    slots.sort((a, b) => '${a.date}${a.startTime}'.compareTo('${b.date}${b.startTime}'));
    return _Data(slots, courses, rooms, load);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(_Data data, [ExamSlot? slot]) async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SlotDialog(data: data, slot: slot),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(ExamSlot slot, _Data data) async {
    final ok = await confirm(
      context,
      title: 'Sınavı sil',
      message: '${data.courses[slot.courseId]?.code} ${slot.kindLabel} oturumu silinsin mi?',
      okText: 'Sil',
    );
    if (!ok || !mounted) return;
    await runGuarded(context, () => _service.deleteExamSlot(slot.id), success: 'Silindi.');
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final today = Helpers.dateKey(DateTime.now());
        final slots = data.slots
            .where((s) => _kind == 'tumu' || s.kind == _kind)
            .where((s) => !_upcoming || s.date.compareTo(today) >= 0)
            .toList();
        final byDate = <String, List<ExamSlot>>{};
        for (final s in slots) {
          byDate.putIfAbsent(s.date, () => []).add(s);
        }
        return PageBody(
          maxWidth: 900,
          children: [
            NoticeBanner(
              icon: Icons.info_outline,
              text: _isSecretary
                  ? 'Sınav tarihleri en az iki hafta önceden ilan edilir. Kaydederken '
                      'salon kapasitesi, salon / öğrenci / öğretim elemanı '
                      'çakışmaları kontrol edilir; ilgili öğrenci ve hocaya bildirim gider.'
                  : 'Sınav yerinizi ve saatinizi sınavdan önce mutlaka kontrol '
                      'ediniz. Mazeret başvurusu sınav haftasını izleyen bir hafta '
                      'içinde yapılır.',
            ),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Tümü'),
                  selected: _kind == 'tumu',
                  onSelected: (_) => setState(() => _kind = 'tumu'),
                ),
                for (final k in ExamSlot.kinds.entries)
                  ChoiceChip(
                    label: Text(k.value),
                    selected: _kind == k.key,
                    onSelected: (_) => setState(() => _kind = k.key),
                  ),
                FilterChip(
                  label: const Text('Yaklaşanlar'),
                  selected: _upcoming,
                  onSelected: (v) => setState(() => _upcoming = v),
                ),
                if (_isSecretary)
                  FilledButton.icon(
                    onPressed: () => _edit(data),
                    icon: const Icon(Icons.add),
                    label: const Text('Sınav ekle'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (byDate.isEmpty)
              const EmptyState(
                icon: Icons.event_busy,
                message: 'Programda sınav yok.',
              ),
            for (final entry in byDate.entries) ...[
              SectionHeader(
                () {
                  final d = DateTime.parse(entry.key);
                  return '${Helpers.formatDate(d)} ${Helpers.weekdayName(d)}';
                }(),
                icon: Icons.event,
              ),
              for (final s in entry.value)
                Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: _kindColor(s.kind).withValues(alpha: 0.15),
                      child: Icon(Icons.edit_document, color: _kindColor(s.kind)),
                    ),
                    title: Text(data.courses[s.courseId]?.fullName ?? s.courseId),
                    subtitle: Text(
                      '${s.kindLabel} • ${s.startTime}-${s.endTime} • '
                      '${s.roomIds.map((r) => data.rooms[r]?.name ?? r).join(', ')}'
                      '${_isSecretary ? ' • ${data.load[s.courseId] ?? 0} öğrenci' : ''}'
                      '${s.note.isEmpty ? '' : '\n${s.note}'}',
                    ),
                    trailing: _isSecretary
                        ? PopupMenuButton<String>(
                            onSelected: (v) =>
                                v == 'edit' ? _edit(data, s) : _delete(s, data),
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                              PopupMenuItem(value: 'delete', child: Text('Sil')),
                            ],
                          )
                        : null,
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  static Color _kindColor(String kind) => switch (kind) {
        'vize' => const Color(0xFF007799),
        'final' => Colors.indigo,
        'butunleme' => Colors.deepPurple,
        _ => Colors.orange,
      };
}

class _SlotDialog extends StatefulWidget {
  const _SlotDialog({required this.data, this.slot});

  final _Data data;
  final ExamSlot? slot;

  @override
  State<_SlotDialog> createState() => _SlotDialogState();
}

class _SlotDialogState extends State<_SlotDialog> {
  late String? _courseId = widget.slot?.courseId;
  late String _kind = widget.slot?.kind ?? 'final';
  late DateTime _date = DateTime.tryParse(widget.slot?.date ?? '') ??
      DateTime.now().add(const Duration(days: 14));
  late TimeOfDay _start = _parse(widget.slot?.startTime) ?? const TimeOfDay(hour: 9, minute: 30);
  late TimeOfDay _end = _parse(widget.slot?.endTime) ?? const TimeOfDay(hour: 11, minute: 0);
  late final Set<String> _rooms = {...?widget.slot?.roomIds};
  late final _note = TextEditingController(text: widget.slot?.note ?? '');
  String? _error;
  bool _busy = false;

  static TimeOfDay? _parse(String? hhmm) {
    final m = hhmm == null ? null : Helpers.minutesOf(hhmm);
    return m == null ? null : TimeOfDay(hour: m ~/ 60, minute: m % 60);
  }

  static String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_courseId == null) return setState(() => _error = 'Ders seçiniz.');
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = context.read<IDataService>();
    try {
      await service.saveExamSlot(ExamSlot(
        id: widget.slot?.id ?? Helpers.newId('x'),
        courseId: _courseId!,
        kind: _kind,
        date: Helpers.dateKey(_date),
        startTime: _fmt(_start),
        endTime: _fmt(_end),
        roomIds: _rooms.toList(),
        note: _note.text.trim(),
      ));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final courses = data.courses.values.toList()..sort((a, b) => a.code.compareTo(b.code));
    final need = _courseId == null ? 0 : data.load[_courseId] ?? 0;
    final capacity =
        _rooms.fold<int>(0, (t, id) => t + (data.rooms[id]?.capacity ?? 0));
    final soon = _date.difference(DateTime.now()).inDays < 14;
    return AlertDialog(
      title: Text(widget.slot == null ? 'Sınav ekle' : 'Sınavı düzenle'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LabeledDropdown<String>(
                label: 'Ders',
                icon: Icons.menu_book_outlined,
                value: _courseId,
                items: [
                  for (final c in courses)
                    DropdownMenuItem(
                      value: c.id,
                      child: Text('${c.fullName} (${data.load[c.id] ?? 0})',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _courseId = v),
              ),
              const SizedBox(height: 10),
              LabeledDropdown<String>(
                label: 'Sınav türü',
                icon: Icons.category_outlined,
                value: _kind,
                items: [
                  for (final k in ExamSlot.kinds.entries)
                    DropdownMenuItem(value: k.key, child: Text(k.value)),
                ],
                onChanged: (v) => setState(() => _kind = v ?? _kind),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _date,
                        firstDate: DateTime(2026),
                        lastDate: DateTime(2028),
                      );
                      if (d != null) setState(() => _date = d);
                    },
                    icon: const Icon(Icons.event),
                    label: Text('${Helpers.formatDate(_date)} ${Helpers.weekdayName(_date)}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final t = await showTimePicker(context: context, initialTime: _start);
                      if (t != null) setState(() => _start = t);
                    },
                    icon: const Icon(Icons.schedule),
                    label: Text('Başlangıç ${_fmt(_start)}'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final t = await showTimePicker(context: context, initialTime: _end);
                      if (t != null) setState(() => _end = t);
                    },
                    icon: const Icon(Icons.schedule),
                    label: Text('Bitiş ${_fmt(_end)}'),
                  ),
                ],
              ),
              if (soon)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Uyarı: sınav tarihleri en az iki hafta önceden ilan edilmelidir.',
                      style: TextStyle(color: Colors.deepOrange)),
                ),
              const SizedBox(height: 10),
              Text('Salonlar (kapasite $capacity / gereken $need)',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: capacity < need ? Theme.of(context).colorScheme.error : null,
                  )),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final r in data.rooms.values)
                    FilterChip(
                      label: Text('${r.name} (${r.capacity})'),
                      selected: _rooms.contains(r.id),
                      onSelected: (v) =>
                          setState(() => v ? _rooms.add(r.id) : _rooms.remove(r.id)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                decoration: const InputDecoration(
                  labelText: 'Not (ör. hesap makinesi serbest)',
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_error!,
                      style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Kaydet')),
      ],
    );
  }
}
