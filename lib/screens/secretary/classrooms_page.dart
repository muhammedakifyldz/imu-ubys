import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Derslikler ve kontenjanlar.
///
/// Okuldaki derslik sayısı ve kapasitelerine göre her dersin en fazla kaç
/// öğrenci alabileceği (kontenjan) belirlenir. Kontenjan, dersin yapıldığı
/// dersliğin kapasitesini aşamaz. Talep (seçim yapan öğrenci) kontenjanı
/// aşarsa yerleştirmede öncelik sırası uygulanır.
class ClassroomsPage extends StatefulWidget {
  const ClassroomsPage({super.key});

  @override
  State<ClassroomsPage> createState() => _ClassroomsPageState();
}

class _Data {
  final List<Classroom> rooms;
  final List<Course> courses;
  final Map<String, int> registered;
  final Map<String, int> demand;
  _Data(this.rooms, this.courses, this.registered, this.demand);
}

class _ClassroomsPageState extends State<ClassroomsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  int _year = 0; // 0 = tümü

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Data> _load() async {
    final term = (await _service.getSettings()).term;
    final registered = <String, int>{};
    final demand = <String, int>{};
    for (final e in await _service.getEnrollments()) {
      if (e.term != term) continue;
      if (e.status.isActive) {
        registered[e.courseId] = (registered[e.courseId] ?? 0) + 1;
      } else if (e.status.isPending) {
        demand[e.courseId] = (demand[e.courseId] ?? 0) + 1;
      }
    }
    return _Data(
      await _service.getClassrooms(),
      await _service.getCourses(),
      registered,
      demand,
    );
  }

  void _reload() => setState(() => _future = _load());

  static int _minutes(Course c) {
    int m(String t) =>
        int.parse(t.split(':')[0]) * 60 + int.parse(t.split(':')[1]);
    return m(c.endTime) - m(c.startTime);
  }

  Future<void> _editRoom([Classroom? room]) async {
    final saved = await showDialog<Classroom>(
      context: context,
      builder: (_) => _RoomDialog(room: room),
    );
    if (saved == null) return;
    await _service.saveClassroom(saved);
    _reload();
  }

  Future<void> _deleteRoom(Classroom room) async {
    try {
      await _service.deleteClassroom(room.id);
      _reload();
    } catch (e) {
      if (mounted) {
        showMessage(context, '$e'.replaceFirst('Bad state: ', ''), error: true);
      }
    }
  }

  Future<void> _editQuota(Course course, Classroom? room) async {
    final ctrl = TextEditingController(text: '${course.quota}');
    final max = room?.capacity ?? 999;
    final value = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${course.code} kontenjanı'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            helperText: 'Derslik kapasitesi: $max',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, int.tryParse(ctrl.text)),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (value == null || !mounted) return;
    if (value < 1 || value > max) {
      showMessage(context, 'Kontenjan 1 ile $max arasında olmalı.', error: true);
      return;
    }
    course.quota = value;
    await _service.addCourse(course);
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
        final rooms = {for (final r in data.rooms) r.id: r};
        final totalCapacity = data.rooms.fold<int>(0, (s, r) => s + r.capacity);
        final totalQuota = data.courses.fold<int>(0, (s, c) => s + c.quota);
        final courses = data.courses
            .where((c) => _year == 0 || c.classYear == _year)
            .toList();

        return PageBody(
          children: [
            StatGrid(
              children: [
                StatCard(
                  label: 'Derslik',
                  value: '${data.rooms.length}',
                  icon: Icons.meeting_room_outlined,
                ),
                StatCard(
                  label: 'Toplam kapasite',
                  value: '$totalCapacity kişi',
                  icon: Icons.event_seat_outlined,
                ),
                StatCard(
                  label: 'Açılan ders',
                  value: '${data.courses.length}',
                  icon: Icons.menu_book_outlined,
                ),
                StatCard(
                  label: 'Toplam kontenjan',
                  value: '$totalQuota',
                  icon: Icons.people_outline,
                ),
              ],
            ),
            SectionHeader(
              'Derslikler',
              icon: Icons.meeting_room,
              trailing: FilledButton.tonalIcon(
                onPressed: () => _editRoom(),
                icon: const Icon(Icons.add),
                label: const Text('Derslik ekle'),
              ),
            ),
            StatGrid(
              minWidth: 240,
              minColumns: 1,
              children: [
                for (final r in data.rooms)
                  Builder(builder: (context) {
                    final used =
                        data.courses.where((c) => c.classroomId == r.id);
                    final hours = used.fold<int>(0, (s, c) => s + _minutes(c)) / 60;
                    return SizedBox(
                      width: 250,
                      child: Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 4, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (v) => v == 'edit'
                                        ? _editRoom(r)
                                        : _deleteRoom(r),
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
                                  ),
                                ],
                              ),
                              InfoRow(Icons.apartment, '${r.building} • ${r.type}'),
                              InfoRow(Icons.event_seat, 'Kapasite: ${r.capacity}'),
                              InfoRow(
                                Icons.schedule,
                                '${used.length} ders • '
                                '${hours.toStringAsFixed(1)} saat/hafta',
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
            const SectionHeader('Ders kontenjanları', icon: Icons.people),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var y = 0; y <= 4; y++)
                  ChoiceChip(
                    label: Text(y == 0 ? 'Tüm sınıflar' : '$y. sınıf'),
                    selected: _year == y,
                    onSelected: (_) => setState(() => _year = y),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final c in courses)
              _QuotaTile(
                course: c,
                room: rooms[c.classroomId],
                registered: data.registered[c.id] ?? 0,
                demand: data.demand[c.id] ?? 0,
                onEdit: () => _editQuota(c, rooms[c.classroomId]),
              ),
          ],
        );
      },
    );
  }
}

class _QuotaTile extends StatelessWidget {
  const _QuotaTile({
    required this.course,
    required this.room,
    required this.registered,
    required this.demand,
    required this.onEdit,
  });

  final Course course;
  final Classroom? room;
  final int registered;
  final int demand;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final ratio = c.quota == 0 ? 0.0 : (registered / c.quota).clamp(0.0, 1.0);
    final overCapacity = room != null && c.quota > room!.capacity;
    final overDemand = registered + demand > c.quota;
    final full = registered >= c.quota;
    final color = full
        ? Colors.red
        : ratio > 0.8
            ? Colors.orange
            : Colors.green;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.fullName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '$registered / ${c.quota}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(Icons.edit, size: 16),
                ],
              ),
              const SizedBox(height: 6),
              LinearProgressIndicator(
                value: ratio,
                color: color,
                minHeight: 6,
                borderRadius: BorderRadius.circular(4),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  Tag(
                    '${room?.name ?? 'Derslik yok'} (kap. ${room?.capacity ?? '-'})',
                    color: Theme.of(context).colorScheme.primary,
                    icon: Icons.meeting_room_outlined,
                  ),
                  Tag('${c.classYear}. sınıf • ${c.type}',
                      color: Theme.of(context).colorScheme.secondary),
                  if (demand > 0)
                    Tag('$demand bekleyen talep',
                        color: Colors.orange, icon: Icons.hourglass_top),
                  if (overCapacity)
                    const Tag('Kontenjan derslik kapasitesini aşıyor',
                        color: Colors.red, icon: Icons.error_outline),
                  if (overDemand && !overCapacity)
                    const Tag('Talep kontenjanı aşıyor',
                        color: Colors.deepOrange, icon: Icons.warning_amber),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomDialog extends StatefulWidget {
  const _RoomDialog({required this.room});

  final Classroom? room;

  @override
  State<_RoomDialog> createState() => _RoomDialogState();
}

class _RoomDialogState extends State<_RoomDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.room?.name);
  late final _building = TextEditingController(text: widget.room?.building);
  late final _capacity =
      TextEditingController(text: widget.room?.capacity.toString());
  late String _type = widget.room?.type ?? 'Derslik';

  @override
  void dispose() {
    _name.dispose();
    _building.dispose();
    _capacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.room == null ? 'Derslik ekle' : 'Dersliği düzenle'),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Derslik adı (ör. D-103)',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Ad girin' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _building,
                decoration: const InputDecoration(
                  labelText: 'Bina',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _capacity,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Kapasite',
                      ),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        return (n == null || n < 1) ? 'Sayı girin' : null;
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LabeledDropdown<String>(
                      label: 'Tür',
                      value: _type,
                      items: [
                        for (final t in Classroom.types)
                          DropdownMenuItem(value: t, child: Text(t)),
                      ],
                      onChanged: (v) => setState(() => _type = v ?? _type),
                    ),
                  ),
                ],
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
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              Classroom(
                id: widget.room?.id ?? Helpers.newId('r'),
                name: _name.text.trim(),
                building: _building.text.trim(),
                capacity: int.parse(_capacity.text),
                type: _type,
              ),
            );
          },
          child: const Text('Kaydet'),
        ),
      ],
    );
  }
}
