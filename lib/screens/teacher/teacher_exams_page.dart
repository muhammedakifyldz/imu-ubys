import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Online sınavlar (akademisyen): oluştur, düzenle, sonuçları gör.
///
/// Çoktan seçmeli sorular otomatik puanlanır. Sınav bir not bileşenine
/// (ör. Quiz) bağlanırsa öğrencinin puanı not çizelgesine kendiliğinden
/// yazılır.
class TeacherExamsPage extends StatefulWidget {
  const TeacherExamsPage({super.key, required this.user});

  final User user;

  @override
  State<TeacherExamsPage> createState() => _TeacherExamsPageState();
}

class _ExamData {
  final List<Course> courses;
  final List<OnlineExam> exams;
  final Map<String, int> submissions;
  _ExamData(this.courses, this.exams, this.submissions);
}

class _TeacherExamsPageState extends State<TeacherExamsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_ExamData> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_ExamData> _load() async {
    final courses = await _service.getCourses(teacherId: widget.user.id);
    final ids = courses.map((c) => c.id).toSet();
    final exams =
        (await _service.getExams()).where((e) => ids.contains(e.courseId)).toList();
    final counts = <String, int>{};
    for (final e in exams) {
      counts[e.id] = (await _service.getSubmissions(examId: e.id)).length;
    }
    return _ExamData(courses, exams, counts);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _openEditor(List<Course> courses, [OnlineExam? exam]) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ExamEditorScreen(courses: courses, exam: exam),
      ),
    );
    if (saved == true) _reload();
  }

  Future<void> _delete(OnlineExam exam) async {
    final ok = await confirm(
      context,
      title: 'Sınavı sil',
      message: '"${exam.title}" ve tüm cevaplar silinecek.',
      okText: 'Sil',
    );
    if (!ok) return;
    await _service.deleteExam(exam.id);
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ExamData>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final courses = {for (final c in data.courses) c.id: c};
        final now = DateTime.now();
        return Scaffold(
          floatingActionButton: data.courses.isEmpty
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => _openEditor(data.courses),
                  icon: const Icon(Icons.add),
                  label: const Text('Sınav oluştur'),
                ),
          body: data.exams.isEmpty
              ? const EmptyState(
                  icon: Icons.quiz_outlined,
                  message: 'Henüz online sınav yok.\n"Sınav oluştur" ile başlayın.',
                )
              : PageBody(
                  maxWidth: 900,
                  children: [
                    for (final e in data.exams)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: CircleAvatar(
                            child: Icon(switch (e.statusAt(now)) {
                              'Açık' => Icons.play_circle_outline,
                              'Yaklaşan' => Icons.schedule,
                              _ => Icons.task_alt,
                            }),
                          ),
                          title: Text(e.title),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${courses[e.courseId]?.code ?? ''} • '
                                '${Helpers.formatDateTime(e.startAt)} » '
                                '${Helpers.formatDateTime(e.endAt)}',
                              ),
                              const SizedBox(height: 4),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Tag(e.statusAt(now),
                                      color: switch (e.statusAt(now)) {
                                        'Açık' => Colors.green,
                                        'Yaklaşan' => Colors.blue,
                                        _ => Colors.grey,
                                      }),
                                  Tag('${e.questions.length} soru • '
                                      '${e.durationMinutes} dk',
                                      color: Colors.indigo),
                                  Tag('${data.submissions[e.id] ?? 0} katılım',
                                      color: Colors.teal),
                                  if (e.componentId != null)
                                    const Tag('Not çizelgesine işlenir',
                                        color: Colors.purple,
                                        icon: Icons.link),
                                ],
                              ),
                            ],
                          ),
                          isThreeLine: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ExamResultsScreen(
                                exam: e,
                                course: courses[e.courseId],
                              ),
                            ),
                          ),
                          trailing: PopupMenuButton<String>(
                            onSelected: (v) => v == 'edit'
                                ? _openEditor(data.courses, e)
                                : _delete(e),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'edit',
                                enabled: (data.submissions[e.id] ?? 0) == 0,
                                child: const Text('Düzenle'),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Text('Sil'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }
}

/// Sınav sonuçları: dersin öğrencileri ve puanları.
class ExamResultsScreen extends StatelessWidget {
  const ExamResultsScreen({super.key, required this.exam, required this.course});

  final OnlineExam exam;
  final Course? course;

  Future<(List<RosterEntry>, Map<String, ExamSubmission>)> _load(
    IDataService service,
  ) async {
    final roster = await service.roster(exam.courseId);
    final subs = await service.getSubmissions(examId: exam.id);
    return (roster, {for (final s in subs) s.studentId: s});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${exam.title} — sonuçlar')),
      body: FutureBuilder(
        future: _load(context.read<IDataService>()),
        builder: (context, snapshot) {
          final state = buildAsyncState(snapshot);
          if (state != null) return state;
          final (roster, subs) = snapshot.requireData;
          final scores = subs.values.map((s) => s.percent).toList();
          final avg = scores.isEmpty
              ? null
              : scores.reduce((a, b) => a + b) / scores.length;
          return PageBody(
            maxWidth: 800,
            children: [
              StatGrid(
                children: [
                  StatCard(
                    label: 'Katılım',
                    value: '${subs.length} / ${roster.length}',
                    icon: Icons.how_to_reg,
                  ),
                  StatCard(
                    label: 'Ortalama (100 üzerinden)',
                    value: Helpers.fmtScore(avg),
                    icon: Icons.functions,
                    color: Colors.teal,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              for (final r in roster)
                Card(
                  margin: const EdgeInsets.only(bottom: 4),
                  child: ListTile(
                    title: Text(r.student.name),
                    subtitle: Text(subs[r.student.id] == null
                        ? '${r.student.studentNo} • Girmedi'
                        : '${r.student.studentNo} • Gönderim: '
                            '${Helpers.formatDateTime(subs[r.student.id]!.submittedAt)}'),
                    trailing: Text(
                      subs[r.student.id] == null
                          ? '—'
                          : Helpers.fmtScore(subs[r.student.id]!.percent),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _QuestionDraft {
  final TextEditingController text;
  final List<TextEditingController> options;
  final TextEditingController points;
  int correct;

  _QuestionDraft([ExamQuestion? q])
      : text = TextEditingController(text: q?.text),
        options = List.generate(
          4,
          (i) => TextEditingController(
            text: q != null && i < q.options.length ? q.options[i] : '',
          ),
        ),
        points = TextEditingController(
          text: q == null ? '10' : Helpers.fmtScore(q.points),
        ),
        correct = q?.correctIndex ?? 0;

  void dispose() {
    text.dispose();
    points.dispose();
    for (final o in options) {
      o.dispose();
    }
  }
}

/// Sınav oluşturma / düzenleme ekranı.
class ExamEditorScreen extends StatefulWidget {
  const ExamEditorScreen({super.key, required this.courses, this.exam});

  final List<Course> courses;
  final OnlineExam? exam;

  @override
  State<ExamEditorScreen> createState() => _ExamEditorScreenState();
}

class _ExamEditorScreenState extends State<ExamEditorScreen> {
  late final IDataService _service = context.read<IDataService>();
  late final OnlineExam? _e = widget.exam;
  late final _title = TextEditingController(text: _e?.title);
  late final _desc = TextEditingController(text: _e?.description);
  late final _duration =
      TextEditingController(text: '${_e?.durationMinutes ?? 20}');
  late String _courseId = _e?.courseId ?? widget.courses.first.id;
  late DateTime _start =
      _e?.start ?? DateTime.now().add(const Duration(days: 1));
  late DateTime _end = _e?.end ?? _start.add(const Duration(hours: 2));
  late String? _componentId = _e?.componentId;
  late bool _showResults = _e?.showResults ?? true;
  late final List<_QuestionDraft> _questions = _e == null
      ? [_QuestionDraft()]
      : _e.questions.map(_QuestionDraft.new).toList();
  List<GradeComponent> _components = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadComponents();
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _duration.dispose();
    for (final q in _questions) {
      q.dispose();
    }
    super.dispose();
  }

  Future<void> _loadComponents() async {
    final scheme = await _service.getGradingScheme(_courseId);
    if (!mounted) return;
    setState(() {
      _components = scheme.components;
      if (!_components.any((c) => c.id == _componentId)) _componentId = null;
    });
  }

  Future<DateTime?> _pickDateTime(DateTime initial) async {
    final d = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2026, 1, 1),
      lastDate: DateTime(2027, 12, 31),
    );
    if (d == null || !mounted) return null;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (t == null) return null;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _save() async {
    final duration = int.tryParse(_duration.text) ?? 0;
    String? error;
    if (_title.text.trim().isEmpty) error = 'Sınav başlığı girin.';
    if (duration < 1) error = 'Süre (dakika) girin.';
    if (!_end.isAfter(_start)) error = 'Bitiş, başlangıçtan sonra olmalı.';
    final questions = <ExamQuestion>[];
    for (var i = 0; i < _questions.length && error == null; i++) {
      final q = _questions[i];
      final options = q.options.map((o) => o.text.trim()).toList();
      final filled = options.where((o) => o.isNotEmpty).length;
      if (q.text.text.trim().isEmpty || filled < 2) {
        error = '${i + 1}. soru: metin ve en az 2 şık gerekli.';
      } else if (options[q.correct].isEmpty) {
        error = '${i + 1}. soru: doğru şık boş olamaz.';
      } else {
        // Boş şıklar atılır, doğru cevabın yeni sırası korunur.
        final kept = <String>[];
        var correct = 0;
        for (var j = 0; j < options.length; j++) {
          if (options[j].isEmpty) continue;
          if (j == q.correct) correct = kept.length;
          kept.add(options[j]);
        }
        questions.add(ExamQuestion(
          text: q.text.text.trim(),
          options: kept,
          correctIndex: correct,
          points: double.tryParse(q.points.text.replaceAll(',', '.')) ?? 10,
        ));
      }
    }
    if (questions.isEmpty && error == null) error = 'En az bir soru ekleyin.';
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    await _service.saveExam(OnlineExam(
      id: _e?.id ?? Helpers.newId('ex'),
      courseId: _courseId,
      title: _title.text.trim(),
      description: _desc.text.trim(),
      startAt: _start.toIso8601String(),
      endAt: _end.toIso8601String(),
      durationMinutes: duration,
      questions: questions,
      componentId: _componentId,
      showResults: _showResults,
    ));
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_e == null ? 'Yeni online sınav' : 'Sınavı düzenle'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              onPressed: _save,
              icon: const Icon(Icons.save),
              label: const Text('Kaydet'),
            ),
          ),
        ],
      ),
      body: PageBody(
        maxWidth: 820,
        children: [
          if (_error != null)
            Card(
              color: colors.errorContainer,
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: Text(_error!),
              ),
            ),
          LabeledDropdown<String>(
            label: 'Ders',
            icon: Icons.menu_book,
            value: _courseId,
            items: [
              for (final c in widget.courses)
                DropdownMenuItem(value: c.id, child: Text(c.fullName)),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _courseId = v);
              _loadComponents();
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _title,
            decoration: const InputDecoration(
              labelText: 'Sınav başlığı',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _desc,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Açıklama (isteğe bağlı)',
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await _pickDateTime(_start);
                  if (d != null) setState(() => _start = d);
                },
                icon: const Icon(Icons.play_arrow),
                label: Text('Başlangıç: ${Helpers.formatDateTime(_start.toIso8601String())}'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await _pickDateTime(_end);
                  if (d != null) setState(() => _end = d);
                },
                icon: const Icon(Icons.stop),
                label: Text('Bitiş: ${Helpers.formatDateTime(_end.toIso8601String())}'),
              ),
              SizedBox(
                width: 130,
                child: TextField(
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Süre (dk)',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LabeledDropdown<String?>(
            label: 'Sonucu not çizelgesine işle',
            icon: Icons.link,
            value: _componentId,
            items: [
              const DropdownMenuItem(value: null, child: Text('İşleme')),
              for (final c in _components)
                DropdownMenuItem(
                  value: c.id,
                  child: Text('${c.name} (%${Helpers.fmtScore(c.weight)})'),
                ),
            ],
            onChanged: (v) => setState(() => _componentId = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _showResults,
            onChanged: (v) => setState(() => _showResults = v),
            title: const Text('Öğrenci sınav bitince puanını görsün'),
          ),
          SectionHeader(
            'Sorular (${_questions.length})',
            icon: Icons.list_alt,
            trailing: FilledButton.tonalIcon(
              onPressed: () => setState(() => _questions.add(_QuestionDraft())),
              icon: const Icon(Icons.add),
              label: const Text('Soru ekle'),
            ),
          ),
          for (var i = 0; i < _questions.length; i++)
            _questionCard(context, i),
        ],
      ),
    );
  }

  Widget _questionCard(BuildContext context, int i) {
    final q = _questions[i];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(radius: 14, child: Text('${i + 1}')),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: q.text,
                    maxLines: null,
                    decoration: const InputDecoration(
                      labelText: 'Soru metni',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 76,
                  child: TextField(
                    controller: q.points,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Puan',
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Soruyu sil',
                  onPressed: _questions.length == 1
                      ? null
                      : () => setState(() => _questions.removeAt(i).dispose()),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (var j = 0; j < 4; j++)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Doğru cevap',
                      onPressed: () => setState(() => q.correct = j),
                      icon: Icon(
                        q.correct == j
                            ? Icons.check_circle
                            : Icons.radio_button_unchecked,
                        color: q.correct == j ? Colors.green : null,
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        controller: q.options[j],
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: '${String.fromCharCode(65 + j)} şıkkı',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
