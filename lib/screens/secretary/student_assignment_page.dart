import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../widgets/common_widgets.dart';

/// Öğrenci İşleri: öğrenciyi derse kaydetme (re'sen ders kaydı) ve toplu
/// danışman atama. ÜBYS / Proliz'deki "Öğrenci Ders Kayıt İşlemleri
/// (Öğrenci İşleri)" ve "Danışman Atama" ekranlarının karşılığıdır.
class StudentAssignmentPage extends StatefulWidget {
  const StudentAssignmentPage({super.key});

  @override
  State<StudentAssignmentPage> createState() => _StudentAssignmentPageState();
}

class _Data {
  _Data(
    this.students,
    this.teachers,
    this.courses,
    this.enrollments,
    this.term,
  );

  final List<User> students;
  final List<User> teachers;
  final Map<String, Course> courses;
  final List<Enrollment> enrollments;
  final String term;

  String teacherName(String? id) =>
      teachers.where((t) => t.id == id).firstOrNull?.displayName ?? 'Atanmamış';

  /// Bu dönem dersteki aktif kayıt sayısı.
  int taken(String courseId) => enrollments
      .where((e) => e.courseId == courseId && e.term == term && e.isActive)
      .length;
}

class _StudentAssignmentPageState extends State<StudentAssignmentPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();

  // Ders kaydı sekmesi
  String? _studentId;

  // Danışman atama sekmesi
  final Set<String> _selected = {};
  int _yearFilter = 0;
  String? _targetAdvisor;

  Future<_Data> _load() async {
    final settings = await _service.getSettings();
    final students = await _service.getUsers(role: UserRole.ogrenci)
      ..sort((a, b) => (a.studentNo ?? '').compareTo(b.studentNo ?? ''));
    return _Data(
      students,
      await _service.getUsers(role: UserRole.hoca),
      {for (final c in await _service.getCourses()) c.id: c},
      await _service.getEnrollments(),
      settings.term,
    );
  }

  void _reload() => setState(() => _future = _load());

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        return DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(icon: Icon(Icons.playlist_add), text: 'Ders kaydı'),
                  Tab(
                    icon: Icon(Icons.supervisor_account_outlined),
                    text: 'Danışman atama',
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [_courseTab(data), _advisorTab(data)],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------------------
  // Ders kaydı
  // ------------------------------------------------------------------

  Widget _courseTab(_Data data) {
    final student = data.students.where((s) => s.id == _studentId).firstOrNull;
    final current = student == null
        ? <Enrollment>[]
        : (data.enrollments
              .where(
                (e) =>
                    e.studentId == student.id &&
                    e.term == data.term &&
                    e.status != EnrollmentStatus.tamamlandi,
              )
              .toList()
            ..sort((a, b) => a.courseId.compareTo(b.courseId)));
    final credits = current
        .where((e) => e.isActive)
        .fold<int>(0, (s, e) => s + (data.courses[e.courseId]?.ects ?? 0));
    return PageBody(
      maxWidth: 820,
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Re\'sen ders kaydı'),
            subtitle: Text(
              'Öğrenci İşleri, kayıt dönemi dışında da öğrenciyi '
              'derse kaydedebilir (ör. geç kayıt, Yönetim Kurulu kararı). '
              'Kontenjan ve ders saati çakışması denetlenir; öğrenciye '
              'bildirim gider.',
            ),
          ),
        ),
        const SizedBox(height: 12),
        LabeledDropdown<String>(
          label: 'Öğrenci',
          icon: Icons.person_search_outlined,
          value: _studentId,
          items: [
            for (final s in data.students)
              DropdownMenuItem(
                value: s.id,
                child: Text(
                  '${s.studentNo} - ${s.name} (${s.classYear}. sınıf)',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => setState(() => _studentId = v),
        ),
        if (student == null)
          const EmptyState(
            icon: Icons.person_search_outlined,
            message: 'Ders kaydını görmek için bir öğrenci seçin.',
          )
        else ...[
          const SizedBox(height: 12),
          Card(
            child: ListTile(
              leading: CircleAvatar(child: Text(student.initials)),
              title: Text(student.name),
              subtitle: Text(
                '${student.studentNo} • ${student.classYear}. sınıf\n'
                'Danışman: ${data.teacherName(student.advisorId)}',
              ),
              trailing: Tag(
                student.status.label,
                color: student.status == StudentStatus.aktif
                    ? Colors.green
                    : Colors.orange,
              ),
            ),
          ),
          SectionHeader(
            '${data.term} dersleri ($credits AKTS)',
            icon: Icons.menu_book_outlined,
            trailing: FilledButton.tonalIcon(
              onPressed: student.status == StudentStatus.aktif
                  ? () => _addCourse(data, student, current)
                  : null,
              icon: const Icon(Icons.add),
              label: const Text('Derse kaydet'),
            ),
          ),
          if (current.isEmpty)
            const EmptyState(
              icon: Icons.event_busy,
              message: 'Bu dönem ders kaydı yok.',
            ),
          for (final e in current)
            Builder(
              builder: (context) {
                final c = data.courses[e.courseId];
                return Card(
                  margin: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    title: Text(c?.fullName ?? e.courseId),
                    subtitle: Text(
                      [
                        if (c != null)
                          '${c.dayName} ${c.timeRange} • ${c.ects} AKTS',
                        e.status.label,
                        if (e.statusNote != null && e.statusNote!.isNotEmpty)
                          e.statusNote!,
                      ].join('\n'),
                    ),
                    isThreeLine: true,
                    trailing: IconButton(
                      tooltip: e.scores.isEmpty
                          ? 'Kaydı sil'
                          : 'Notu girilmiş kayıt silinemez',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: e.scores.isEmpty
                          ? () => _removeCourse(e, c)
                          : null,
                    ),
                  ),
                );
              },
            ),
        ],
      ],
    );
  }

  Future<void> _addCourse(
    _Data data,
    User student,
    List<Enrollment> current,
  ) async {
    final busy = {
      for (final e in current)
        if (e.isActive || e.status.isPending) e.courseId,
    };
    final options =
        data.courses.values.where((c) => !busy.contains(c.id)).toList()..sort(
          (a, b) => a.classYear != b.classYear
              ? a.classYear.compareTo(b.classYear)
              : a.code.compareTo(b.code),
        );
    final course = await showDialog<Course>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${student.name} - derse kaydet'),
        content: SizedBox(
          width: 520,
          height: 420,
          child: ListView(
            children: [
              for (final c in options)
                Builder(
                  builder: (context) {
                    final taken = data.taken(c.id);
                    final full = taken >= c.quota;
                    return ListTile(
                      enabled: !full,
                      title: Text(c.fullName),
                      subtitle: Text(
                        '${c.classYear}. sınıf • ${c.dayName} ${c.timeRange}\n'
                        '${data.teacherName(c.teacherId)}',
                      ),
                      isThreeLine: true,
                      trailing: Tag(
                        '$taken/${c.quota}',
                        color: full ? Colors.red : const Color(0xFF007799),
                      ),
                      onTap: () => Navigator.pop(ctx, c),
                    );
                  },
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Vazgeç'),
          ),
        ],
      ),
    );
    if (course == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.assignCourse(student.id, course.id),
      success: '${student.name}, ${course.code} dersine kaydedildi.',
    );
    if (ok) _reload();
  }

  Future<void> _removeCourse(Enrollment e, Course? c) async {
    final yes = await confirm(
      context,
      title: 'Ders kaydını sil',
      message:
          '${c?.fullName ?? e.courseId} kaydı silinsin mi? Öğrenciye bildirim gider.',
      okText: 'Sil',
    );
    if (!yes || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.unassignCourse(e.id),
      success: 'Ders kaydı silindi.',
    );
    if (ok) _reload();
  }

  // ------------------------------------------------------------------
  // Danışman atama
  // ------------------------------------------------------------------

  Widget _advisorTab(_Data data) {
    final shown = data.students
        .where((s) => _yearFilter == 0 || s.classYear == _yearFilter)
        .toList();
    return Column(
      children: [
        Expanded(
          child: PageBody(
            maxWidth: 820,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final t in data.teachers)
                    Tag(
                      '${t.displayName}: '
                      '${data.students.where((s) => s.advisorId == t.id).length} öğrenci',
                      color: const Color(0xFF003B5C),
                      icon: Icons.person_outline,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final y in const [0, 1, 2, 3, 4])
                    ChoiceChip(
                      label: Text(y == 0 ? 'Tüm sınıflar' : '$y. sınıf'),
                      selected: _yearFilter == y,
                      onSelected: (_) => setState(() => _yearFilter = y),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      final ids = shown.map((s) => s.id);
                      if (ids.every(_selected.contains)) {
                        _selected.removeAll(ids);
                      } else {
                        _selected.addAll(ids);
                      }
                    }),
                    child: const Text('Görünenleri seç / bırak'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (final s in shown)
                Card(
                  margin: const EdgeInsets.only(bottom: 4),
                  child: CheckboxListTile(
                    value: _selected.contains(s.id),
                    onChanged: (v) => setState(
                      () => v == true
                          ? _selected.add(s.id)
                          : _selected.remove(s.id),
                    ),
                    title: Text(s.name),
                    subtitle: Text(
                      '${s.studentNo} • ${s.classYear}. sınıf • '
                      'Danışman: ${data.teacherName(s.advisorId)}',
                    ),
                  ),
                ),
            ],
          ),
        ),
        Material(
          elevation: 6,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('${_selected.length} öğrenci seçili'),
                  SizedBox(
                    width: 260,
                    child: LabeledDropdown<String>(
                      label: 'Yeni danışman',
                      value: _targetAdvisor,
                      items: [
                        for (final t in data.teachers)
                          DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              t.displayName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (v) => setState(() => _targetAdvisor = v),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _selected.isEmpty || _targetAdvisor == null
                        ? null
                        : () => _assignAdvisor(data),
                    icon: const Icon(Icons.how_to_reg),
                    label: const Text('Danışman ata'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _assignAdvisor(_Data data) async {
    var changed = 0;
    final ok = await runGuarded(context, () async {
      changed = await _service.assignAdvisor(
        _selected.toList(),
        _targetAdvisor!,
      );
    });
    if (!ok || !mounted) return;
    showMessage(
      context,
      changed == 0
          ? 'Seçilen öğrencilerin danışmanı zaten ${data.teacherName(_targetAdvisor)}.'
          : '$changed öğrencinin danışmanı ${data.teacherName(_targetAdvisor)} olarak '
                'güncellendi; öğrencilere bildirim gitti.',
    );
    _selected.clear();
    _reload();
  }
}
