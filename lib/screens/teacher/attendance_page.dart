import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Yoklama: ders + tarih/saat seçilir, öğrenciler (numara, ad, sınıf)
/// listelenir, Var/Yok işaretlenir. İsteğe bağlı olarak imzalı yoklama
/// kâğıdının fotoğrafı eklenir ve daha sonra kontrol için saklanır.
class AttendancePage extends StatefulWidget {
  const AttendancePage({super.key, required this.user});

  final User user;

  @override
  State<AttendancePage> createState() => _AttendancePageState();
}

class _AttendancePageState extends State<AttendancePage> {
  late final IDataService _service = context.read<IDataService>();

  List<Course> _courses = [];
  Course? _course;
  List<RosterEntry> _roster = [];
  List<AttendanceSession> _sessions = [];
  Map<String, int> _absences = {};
  Future<List<AttendanceRecord>>? _allRecords;
  bool _loading = true;
  int _tab = 0; // 0 = yoklama al, 1 = geçmiş

  // Düzenlenen oturum
  DateTime _date = DateTime.now();
  TimeOfDay _start = const TimeOfDay(hour: 9, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 11, minute: 50);
  final Map<String, bool> _present = {};
  String? _photo;
  bool _existing = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _courses = await _service.getCourses(teacherId: widget.user.id);
    if (_courses.isNotEmpty) {
      await _openCourse(_courses.first);
    } else if (mounted) {
      setState(() => _loading = false);
    }
  }

  static TimeOfDay _parse(String hhmm) {
    final p = hhmm.split(':');
    return TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
  }

  static String _fmt(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _openCourse(Course c) async {
    setState(() => _loading = true);
    final roster = await _service.roster(c.id);
    final sessions = await _service.getAttendanceSessions(c.id);
    final absences = <String, int>{};
    for (final a in await _service.getAttendance(courseId: c.id)) {
      if (!a.isPresent) absences[a.studentId] = (absences[a.studentId] ?? 0) + 1;
    }
    if (!mounted) return;
    _course = c;
    _roster = roster;
    _sessions = sessions;
    _absences = absences;
    _allRecords = _service.getAttendance(courseId: c.id);
    // Varsayılan: bugün, dersin saatleri
    await _loadDate(DateTime.now());
  }

  /// Seçilen tarih için kayıtlı yoklama varsa onu yükler (düzenleme).
  Future<void> _loadDate(DateTime date) async {
    final c = _course!;
    final key = Helpers.dateKey(date);
    final session = _sessions.where((s) => s.date == key).firstOrNull;
    final records = await _service.getAttendance(courseId: c.id, date: key);
    if (!mounted) return;
    setState(() {
      _date = date;
      _existing = session != null;
      _start = _parse(session?.startTime ?? c.startTime);
      _end = _parse(session?.endTime ?? c.endTime);
      _photo = session?.photoBase64;
      _present
        ..clear()
        ..addAll({for (final r in _roster) r.student.id: true})
        ..addAll({for (final r in records) r.studentId: r.isPresent});
      _loading = false;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2026, 9, 1),
      lastDate: DateTime(2027, 7, 1),
    );
    if (picked != null) await _loadDate(picked);
  }

  Future<void> _pickTime(bool start) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
    );
    if (picked == null) return;
    setState(() => start ? _start = picked : _end = picked);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _photo = base64Encode(bytes));
    } catch (e) {
      if (mounted) showMessage(context, 'Fotoğraf alınamadı: $e', error: true);
    }
  }

  Future<void> _save() async {
    final c = _course!;
    final key = Helpers.dateKey(_date);
    setState(() => _saving = true);
    await _service.saveAttendanceSession(
      AttendanceSession(
        courseId: c.id,
        date: key,
        startTime: _fmt(_start),
        endTime: _fmt(_end),
        photoBase64: _photo,
      ),
      [
        for (final r in _roster)
          AttendanceRecord(
            courseId: c.id,
            studentId: r.student.id,
            date: key,
            isPresent: _present[r.student.id] ?? true,
          ),
      ],
    );
    if (!mounted) return;
    final absent = _present.values.where((v) => !v).length;
    showMessage(context, 'Yoklama kaydedildi: ${_roster.length - absent} var, '
        '$absent yok${_photo != null ? ' (fotoğraflı)' : ''}.');
    setState(() => _saving = false);
    await _openCourse(c);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _course == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_courses.isEmpty) {
      return const EmptyState(
        icon: Icons.fact_check_outlined,
        message: 'Size atanmış ders bulunmuyor.',
      );
    }
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 420,
                child: CourseSelector(
                  courses: _courses,
                  selected: _course!,
                  onChanged: _openCourse,
                ),
              ),
              SegmentedButton<int>(
                segments: [
                  const ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.fact_check_outlined),
                    label: Text('Yoklama al'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: const Icon(Icons.history),
                    label: Text('Geçmiş (${_sessions.length})'),
                  ),
                ],
                selected: {_tab},
                onSelectionChanged: (v) => setState(() => _tab = v.first),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _tab == 0
                  ? _editor(context)
                  : _history(context),
        ),
      ],
    );
  }

  Widget _editor(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final absent = _present.values.where((v) => !v).length;
    return PageBody(
      maxWidth: 900,
      children: [
        if (_existing)
          Card(
            color: colors.tertiaryContainer,
            child: const ListTile(
              leading: Icon(Icons.edit_calendar),
              title: Text('Bu tarih için yoklama alınmış — düzenliyorsunuz.'),
            ),
          ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today),
                  label: Text(Helpers.formatDateKey(Helpers.dateKey(_date))),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickTime(true),
                  icon: const Icon(Icons.schedule),
                  label: Text('Başlangıç ${_fmt(_start)}'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _pickTime(false),
                  icon: const Icon(Icons.schedule_outlined),
                  label: Text('Bitiş ${_fmt(_end)}'),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tag('Var: ${_roster.length - absent}',
                color: Colors.green, icon: Icons.check),
            Tag('Yok: $absent', color: colors.error, icon: Icons.close),
            TextButton(
              onPressed: () => setState(() {
                for (final r in _roster) {
                  _present[r.student.id] = true;
                }
              }),
              child: const Text('Hepsi var'),
            ),
            TextButton(
              onPressed: () => setState(() {
                for (final r in _roster) {
                  _present[r.student.id] = false;
                }
              }),
              child: const Text('Hepsi yok'),
            ),
          ],
        ),
        const SizedBox(height: 4),
        if (_roster.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            message: 'Bu derse kayıtlı öğrenci yok.',
          ),
        for (final r in _roster)
          Card(
            margin: const EdgeInsets.only(bottom: 4),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.student.name,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${r.student.studentNo} • ${r.student.classYear}. sınıf'
                          ' • Devamsızlık ${_absences[r.student.id] ?? 0}/'
                          '${Helpers.maxAbsenceFor(_course!.practical)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment(value: true, label: Text('Var')),
                      ButtonSegment(value: false, label: Text('Yok')),
                    ],
                    selected: {_present[r.student.id] ?? true},
                    onSelectionChanged: (v) =>
                        setState(() => _present[r.student.id] = v.first),
                  ),
                ],
              ),
            ),
          ),
        const SectionHeader('Yoklama kâğıdı fotoğrafı',
            icon: Icons.photo_camera_outlined),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_photo != null) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      base64Decode(_photo!),
                      height: 220,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 8),
                ] else
                  const Text(
                    'İmzalı yoklama kâğıdının fotoğrafını ekleyerek daha sonra '
                    'kontrol edebilirsiniz.',
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (!kIsWeb)
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.photo_camera),
                        label: const Text('Fotoğraf çek'),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _pickPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.upload),
                      label: Text(_photo == null
                          ? 'Galeriden / dosyadan yükle'
                          : 'Değiştir'),
                    ),
                    if (_photo != null)
                      TextButton.icon(
                        onPressed: () => setState(() => _photo = null),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Kaldır'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _roster.isEmpty || _saving ? null : _save,
          icon: const Icon(Icons.save),
          label: Text(_existing ? 'Yoklamayı güncelle' : 'Yoklamayı kaydet'),
        ),
      ],
    );
  }

  Widget _history(BuildContext context) {
    if (_sessions.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        message: 'Bu ders için henüz yoklama alınmamış.',
      );
    }
    return FutureBuilder<List<AttendanceRecord>>(
      future: _allRecords,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final byDate = <String, List<AttendanceRecord>>{};
        for (final r in snapshot.requireData) {
          byDate.putIfAbsent(r.date, () => []).add(r);
        }
        final names = {for (final r in _roster) r.student.id: r.student.name};
        return PageBody(
          maxWidth: 900,
          children: [
            for (final s in _sessions)
              Builder(builder: (context) {
                final records = byDate[s.date] ?? const [];
                final absent = records.where((r) => !r.isPresent).toList();
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Icon(s.hasPhoto
                          ? Icons.photo_library_outlined
                          : Icons.event_available),
                    ),
                    title: Text(Helpers.formatDateKey(s.date)),
                    subtitle: Text(
                      '${s.startTime} - ${s.endTime} • '
                      '${records.length - absent.length} var, ${absent.length} yok'
                      '${s.hasPhoto ? ' • fotoğraf var' : ''}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _showSession(s, absent, names),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  void _showSession(
    AttendanceSession s,
    List<AttendanceRecord> absent,
    Map<String, String> names,
  ) {
    Uint8List? bytes;
    if (s.hasPhoto) bytes = base64Decode(s.photoBase64!);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(Helpers.formatDateKey(s.date)),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InfoRow(Icons.schedule, '${s.startTime} - ${s.endTime}'),
                const SizedBox(height: 8),
                if (bytes != null)
                  InteractiveViewer(
                    child: Image.memory(bytes, fit: BoxFit.contain),
                  )
                else
                  const Text('Yoklama kâğıdı fotoğrafı eklenmemiş.'),
                const Divider(height: 24),
                Text('Gelmeyenler (${absent.length})'),
                for (final a in absent)
                  InfoRow(Icons.person_off_outlined, names[a.studentId] ?? a.studentId),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() => _tab = 0);
              _loadDate(DateTime.parse(s.date));
            },
            child: const Text('Düzenle'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }
}
