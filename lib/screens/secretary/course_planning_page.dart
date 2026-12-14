import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/registration_rules.dart';
import '../../widgets/common_widgets.dart';

/// Ders planlama: hangi dersi hangi hoca, hangi derslikte, hangi gün/saatte
/// veriyor. Kaydederken derslik ve hoca çakışması kontrol edilir.
class CoursePlanningPage extends StatefulWidget {
  const CoursePlanningPage({super.key});

  @override
  State<CoursePlanningPage> createState() => _CoursePlanningPageState();
}

class _Data {
  final List<Course> courses;
  final Map<String, User> teachers;
  final Map<String, Classroom> rooms;
  _Data(this.courses, this.teachers, this.rooms);
}

class _CoursePlanningPageState extends State<CoursePlanningPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Data> _load() async => _Data(
        await _service.getCourses(),
        {for (final t in await _service.getUsers(role: UserRole.hoca)) t.id: t},
        {for (final r in await _service.getClassrooms()) r.id: r},
      );

  void _reload() => setState(() => _future = _load());

  Future<void> _edit(_Data data, [Course? course]) async {
    final saved = await showDialog<Course>(
      context: context,
      builder: (_) => _CourseDialog(
        course: course,
        allCourses: data.courses,
        teachers: data.teachers.values.toList(),
        rooms: data.rooms.values.toList(),
      ),
    );
    if (saved == null || !mounted) return;
    await runGuarded(context, () => _service.addCourse(saved),
        success: '${saved.code} kaydedildi.');
    _reload();
  }

  Future<void> _delete(Course c) async {
    final ok = await confirm(
      context,
      title: '${c.code} silinsin mi?',
      message: 'Öğrenci kaydı olan ders silinemez (not geçmişi korunur); '
          'yalnızca hiç kaydı olmayan ders silinebilir.',
      okText: 'Sil',
    );
    if (!ok || !mounted) return;
    await runGuarded(context, () => _service.deleteCourse(c.id),
        success: '${c.code} silindi.');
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
        final q = _query.toLowerCase();
        final courses = data.courses.where((c) {
          if (q.isEmpty) return true;
          return c.code.toLowerCase().contains(q) ||
              c.name.toLowerCase().contains(q) ||
              (data.teachers[c.teacherId]?.name.toLowerCase().contains(q) ??
                  false);
        }).toList();

        return Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _edit(data),
            icon: const Icon(Icons.add),
            label: const Text('Ders ekle'),
          ),
          body: PageBody(
            children: [
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Ders kodu, adı veya hoca ara',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              for (var year = 1; year <= 4; year++) ...[
                if (courses.any((c) => c.classYear == year))
                  SectionHeader('$year. Sınıf', icon: Icons.school_outlined),
                for (final c in courses.where((c) => c.classYear == year))
                  Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: CircleAvatar(
                        child: Text(
                          '${c.credit}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ),
                      title: Text(c.fullName),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${data.teachers[c.teacherId]?.displayName ?? '—'}\n'
                            '${c.dayName} ${c.timeRange} • '
                            '${data.rooms[c.classroomId]?.name ?? 'Derslik yok'}',
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Tag('Kredi ${c.credit} • AKTS ${c.ects}',
                                  color: Theme.of(context).colorScheme.primary),
                              Tag(c.type,
                                  color: c.type == 'Seçmeli'
                                      ? Colors.teal
                                      : Colors.indigo),
                              Tag('Kontenjan ${c.quota}',
                                  color: Colors.brown),
                            ],
                          ),
                        ],
                      ),
                      isThreeLine: true,
                      trailing: PopupMenuButton<String>(
                        onSelected: (v) =>
                            v == 'edit' ? _edit(data, c) : _delete(c),
                        itemBuilder: (_) => const [
                          PopupMenuItem(value: 'edit', child: Text('Düzenle')),
                          PopupMenuItem(value: 'delete', child: Text('Sil')),
                        ],
                      ),
                      onTap: () => _edit(data, c),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _CourseDialog extends StatefulWidget {
  const _CourseDialog({
    required this.course,
    required this.allCourses,
    required this.teachers,
    required this.rooms,
  });

  final Course? course;
  final List<Course> allCourses;
  final List<User> teachers;
  final List<Classroom> rooms;

  @override
  State<_CourseDialog> createState() => _CourseDialogState();
}

class _CourseDialogState extends State<_CourseDialog> {
  static const _starts = [
    '08:00', '09:00', '10:00', '11:00', '12:00', '13:00', //
    '14:00', '15:00', '16:00', '17:00',
  ];

  final _formKey = GlobalKey<FormState>();
  late final Course? c = widget.course;
  late final _code = TextEditingController(text: c?.code);
  late final _name = TextEditingController(text: c?.name);
  late final _credit = TextEditingController(text: '${c?.credit ?? 3}');
  late final _ects = TextEditingController(text: '${c?.ects ?? 5}');
  late final _quota = TextEditingController(text: '${c?.quota ?? 40}');
  late int _year = c?.classYear ?? 1;
  late String _type = c?.type ?? 'Zorunlu';
  late bool _practical = c?.practical ?? false;
  late String? _teacher = c?.teacherId ??
      (widget.teachers.isEmpty ? null : widget.teachers.first.id);
  late String? _room =
      c?.classroomId ?? (widget.rooms.isEmpty ? null : widget.rooms.first.id);
  late int _day = c?.day ?? 1;
  late String _start =
      _starts.contains(c?.startTime) ? c!.startTime : '09:00';
  late int _hours = _initialHours();
  List<String> _problems = [];

  int _initialHours() {
    if (c == null) return 3;
    final s = int.parse(c!.startTime.split(':')[0]);
    final e = int.parse(c!.endTime.split(':')[0]);
    return (e - s + 1).clamp(1, 4);
  }

  String get _end {
    final h = int.parse(_start.split(':')[0]) + _hours - 1;
    return '${h.toString().padLeft(2, '0')}:50';
  }

  @override
  void dispose() {
    for (final ctrl in [_code, _name, _credit, _ects, _quota]) {
      ctrl.dispose();
    }
    super.dispose();
  }

  Course _build() => Course(
        id: c?.id ?? _code.text.trim().toLowerCase().replaceAll(' ', ''),
        code: _code.text.trim().toUpperCase(),
        name: _name.text.trim(),
        credit: int.tryParse(_credit.text) ?? 3,
        ects: int.tryParse(_ects.text) ?? 5,
        classYear: _year,
        type: _type,
        teacherId: _teacher ?? '',
        classroomId: _room ?? '',
        day: _day,
        startTime: _start,
        endTime: _end,
        quota: int.tryParse(_quota.text) ?? 0,
        practical: _practical,
        // İzlenceyi hoca yazar; servis kayıtlı izlenceyi korur.
        syllabus: c?.syllabus ?? '',
      );

  /// Derslik, hoca ve kontenjan kontrolleri.
  List<String> _check(Course draft) {
    final problems = <String>[];
    final room = widget.rooms.where((r) => r.id == draft.classroomId).firstOrNull;
    if (room != null && draft.quota > room.capacity) {
      problems.add('Kontenjan (${draft.quota}) derslik kapasitesini '
          '(${room.capacity}) aşıyor.');
    }
    for (final o in widget.allCourses) {
      if (o.id == draft.id || !RegistrationRules.overlaps(o, draft)) continue;
      if (o.classroomId == draft.classroomId) {
        problems.add('Derslik çakışması: ${o.code} aynı saatte ${room?.name}.');
      }
      if (o.teacherId == draft.teacherId) {
        problems.add('Hoca çakışması: ${o.code} aynı saatte.');
      }
    }
    final isNew = c == null;
    if (isNew && widget.allCourses.any((o) => o.id == draft.id)) {
      problems.add('${draft.code} kodlu ders zaten var.');
    }
    return problems;
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final draft = _build();
    final problems = _check(draft);
    if (problems.isNotEmpty) {
      setState(() => _problems = problems);
      return;
    }
    Navigator.pop(context, draft);
  }

  Widget _num(TextEditingController ctrl, String label) => TextFormField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: label,
        ),
        validator: (v) =>
            (int.tryParse(v ?? '') ?? 0) < 1 ? 'Sayı girin' : null,
      );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12, width: 12);
    return AlertDialog(
      title: Text(c == null ? 'Ders ekle' : '${c!.code} düzenle'),
      content: SizedBox(
        width: 560,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 140,
                      child: TextFormField(
                        controller: _code,
                        enabled: c == null,
                        decoration: const InputDecoration(
                          labelText: 'Kod',
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Kod' : null,
                      ),
                    ),
                    gap,
                    Expanded(
                      child: TextFormField(
                        controller: _name,
                        decoration: const InputDecoration(
                          labelText: 'Ders adı',
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Ad girin' : null,
                      ),
                    ),
                  ],
                ),
                gap,
                Row(
                  children: [
                    Expanded(child: _num(_credit, 'Kredi')),
                    gap,
                    Expanded(child: _num(_ects, 'AKTS')),
                    gap,
                    Expanded(child: _num(_quota, 'Kontenjan')),
                  ],
                ),
                gap,
                Row(
                  children: [
                    Expanded(
                      child: LabeledDropdown<int>(
                        label: 'Sınıf',
                        value: _year,
                        items: [
                          for (var y = 1; y <= 4; y++)
                            DropdownMenuItem(value: y, child: Text('$y. sınıf')),
                        ],
                        onChanged: (v) => setState(() => _year = v ?? 1),
                      ),
                    ),
                    gap,
                    Expanded(
                      child: LabeledDropdown<String>(
                        label: 'Tür',
                        value: _type,
                        items: const [
                          DropdownMenuItem(
                              value: 'Zorunlu', child: Text('Zorunlu')),
                          DropdownMenuItem(
                              value: 'Seçmeli', child: Text('Seçmeli')),
                        ],
                        onChanged: (v) => setState(() => _type = v ?? _type),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _practical,
                  onChanged: (v) => setState(() => _practical = v),
                  title: const Text('Uygulamalı ders (laboratuvar / atölye)'),
                  subtitle: const Text('Devam şartı %80 (teorik derslerde %70)'),
                ),
                gap,
                LabeledDropdown<String>(
                  label: 'Öğretim elemanı',
                  icon: Icons.person_outline,
                  value: _teacher,
                  items: [
                    for (final t in widget.teachers)
                      DropdownMenuItem(value: t.id, child: Text(t.displayName)),
                  ],
                  onChanged: (v) => setState(() => _teacher = v),
                ),
                gap,
                LabeledDropdown<String>(
                  label: 'Derslik',
                  icon: Icons.meeting_room_outlined,
                  value: _room,
                  items: [
                    for (final r in widget.rooms)
                      DropdownMenuItem(
                        value: r.id,
                        child: Text('${r.name} (kapasite ${r.capacity})'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _room = v),
                ),
                gap,
                Row(
                  children: [
                    Expanded(
                      child: LabeledDropdown<int>(
                        label: 'Gün',
                        value: _day,
                        items: [
                          for (var d = 1; d <= 5; d++)
                            DropdownMenuItem(
                              value: d,
                              child: Text(Course.dayNames[d - 1]),
                            ),
                        ],
                        onChanged: (v) => setState(() => _day = v ?? 1),
                      ),
                    ),
                    gap,
                    Expanded(
                      child: LabeledDropdown<String>(
                        label: 'Başlangıç',
                        value: _start,
                        items: [
                          for (final s in _starts)
                            DropdownMenuItem(value: s, child: Text(s)),
                        ],
                        onChanged: (v) => setState(() => _start = v ?? _start),
                      ),
                    ),
                    gap,
                    Expanded(
                      child: LabeledDropdown<int>(
                        label: 'Süre',
                        value: _hours,
                        items: [
                          for (var h = 1; h <= 4; h++)
                            DropdownMenuItem(value: h, child: Text('$h saat')),
                        ],
                        onChanged: (v) => setState(() => _hours = v ?? 3),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Ders saati: $_start - $_end'),
                  ),
                ),
                for (final p in _problems)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(Icons.error_outline,
                            size: 18,
                            color: Theme.of(context).colorScheme.error),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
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
