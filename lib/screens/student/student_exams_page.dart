import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Sınavlarım (Ölçme Değerlendirme): ders bazlı online sınav kartları.
class StudentExamsPage extends StatefulWidget {
  const StudentExamsPage({super.key, required this.user});

  final User user;

  @override
  State<StudentExamsPage> createState() => _StudentExamsPageState();
}

class _Data {
  final List<OnlineExam> exams;
  final Map<String, ExamSubmission> submissions;
  final Map<String, Course> courses;
  _Data(this.exams, this.submissions, this.courses);
}

class _StudentExamsPageState extends State<StudentExamsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();

  Future<_Data> _load() async {
    final courses = await _service.activeCoursesOf(widget.user.id);
    final ids = courses.map((c) => c.id).toSet();
    final exams = (await _service.getExams())
        .where((e) => ids.contains(e.courseId))
        .toList();
    final subs = await _service.getSubmissions(studentId: widget.user.id);
    return _Data(
      exams,
      {for (final s in subs) s.examId: s},
      {for (final c in courses) c.id: c},
    );
  }

  Future<void> _start(OnlineExam exam) async {
    final ok = await confirm(
      context,
      title: exam.title,
      message: '${exam.questions.length} soru, ${exam.durationMinutes} dakika. '
          'Sınava yalnızca bir kez girebilirsiniz. Süre bitince cevaplarınız '
          'otomatik gönderilir. Başlamak istiyor musunuz?',
      okText: 'Sınava başla',
    );
    if (!ok || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => ExamTakeScreen(exam: exam, user: widget.user),
      ),
    );
    if (mounted) setState(() => _future = _load());
  }

  void _info(OnlineExam exam, Course? course, ExamSubmission? sub) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sınav Açıklaması'),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(exam.title, style: Theme.of(ctx).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (exam.description.isNotEmpty) Text(exam.description),
              const SizedBox(height: 8),
              InfoRow(Icons.menu_book, course?.fullName ?? exam.courseId),
              InfoRow(Icons.timer_outlined, '${exam.durationMinutes} dakika'),
              InfoRow(Icons.list, '${exam.questions.length} soru • '
                  '${Helpers.fmtScore(exam.maxScore)} puan'),
              InfoRow(Icons.play_arrow, 'Başlangıç: ${Helpers.formatDateTime(exam.startAt)}'),
              InfoRow(Icons.stop, 'Bitiş: ${Helpers.formatDateTime(exam.endAt)}'),
              if (sub != null && exam.showResults)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Puanınız: ${Helpers.fmtScore(sub.percent)} / 100',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final now = DateTime.now();
        return PageBody(
          maxWidth: 820,
          children: [
            NoticeBanner(
              icon: Icons.schedule,
              text: 'Sunucu zamanı: ${Helpers.formatDateTime(now.toIso8601String())} • '
                  'Her sınava bir kez girebilirsiniz; süre bitince cevaplar '
                  'otomatik gönderilir.',
            ),
            if (data.exams.isEmpty)
              const EmptyState(
                icon: Icons.quiz_outlined,
                message: 'Derslerinize ait online sınav yok.',
              ),
            for (final e in data.exams)
              _ExamCard(
                exam: e,
                courseLabel: data.courses[e.courseId]?.fullName ?? e.courseId,
                submission: data.submissions[e.id],
                now: now,
                onStart: () => _start(e),
                onInfo: () => _info(e, data.courses[e.courseId], data.submissions[e.id]),
              ),
          ],
        );
      },
    );
  }
}

class _ExamCard extends StatelessWidget {
  const _ExamCard({
    required this.exam,
    required this.courseLabel,
    required this.submission,
    required this.now,
    required this.onStart,
    required this.onInfo,
  });

  final OnlineExam exam;
  final String courseLabel;
  final ExamSubmission? submission;
  final DateTime now;
  final VoidCallback onStart;
  final VoidCallback onInfo;

  @override
  Widget build(BuildContext context) {
    final sub = submission;
    final open = exam.isOpenAt(now);
    final upcoming = now.isBefore(exam.start);
    final (String status, Color color, IconData icon) = sub != null
        ? ('Tamamlandı', Colors.green, Icons.task_alt)
        : open
            ? ('Şu an açık', const Color(0xFF007799), Icons.play_circle_outline)
            : upcoming
                ? ('Yaklaşan', Colors.indigo, Icons.event)
                : ('Kaçırıldı', Colors.grey, Icons.event_busy);
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: color.withValues(alpha: 0.13),
                  child: Icon(icon, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(exam.title,
                          style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      Text(courseLabel, style: textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Sınav açıklaması',
                  onPressed: onInfo,
                  icon: const Icon(Icons.info_outline),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Tag(status, color: color),
                Tag('${exam.questions.length} soru • ${exam.durationMinutes} dk',
                    color: Colors.blueGrey, icon: Icons.timer_outlined),
                Tag('${Helpers.formatDateTime(exam.startAt)} - '
                    '${Helpers.formatDateTime(exam.endAt)}',
                    color: Colors.blueGrey, icon: Icons.date_range),
                if (sub != null && exam.showResults)
                  Tag('Puan: ${Helpers.fmtScore(sub.percent)}',
                      color: Colors.green, icon: Icons.grade_outlined),
              ],
            ),
            if (open && sub == null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilledButton.icon(
                    onPressed: onStart,
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Sınava başla'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Sınav ekranı: geri sayım, sorular, gönder. Süre bitince otomatik gönderir.
class ExamTakeScreen extends StatefulWidget {
  const ExamTakeScreen({super.key, required this.exam, required this.user});

  final OnlineExam exam;
  final User user;

  @override
  State<ExamTakeScreen> createState() => _ExamTakeScreenState();
}

class _ExamTakeScreenState extends State<ExamTakeScreen> {
  final DateTime _startedAt = DateTime.now();
  late final DateTime _deadline = () {
    final byDuration =
        _startedAt.add(Duration(minutes: widget.exam.durationMinutes));
    return byDuration.isBefore(widget.exam.end) ? byDuration : widget.exam.end;
  }();
  late final List<int> _answers =
      List.filled(widget.exam.questions.length, -1);
  Timer? _timer;
  Duration _left = Duration.zero;
  ExamSubmission? _result;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _tick();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    final left = _deadline.difference(DateTime.now());
    if (left.isNegative) {
      _timer?.cancel();
      _submit(auto: true);
      return;
    }
    setState(() => _left = left);
  }

  Future<void> _submit({bool auto = false}) async {
    if (_submitting || _result != null) return;
    if (!auto) {
      final blank = _answers.where((a) => a < 0).length;
      final ok = await confirm(
        context,
        title: 'Sınavı bitir',
        message: '${blank > 0 ? '$blank soru boş. ' : ''}'
            'Cevaplarınız gönderilecek ve değiştirilemeyecek.',
        okText: 'Gönder',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _submitting = true);
    _timer?.cancel();
    final result = await context.read<IDataService>().submitExam(
          widget.exam,
          widget.user.id,
          _answers,
          _startedAt,
        );
    if (!mounted) return;
    setState(() {
      _result = result;
      _submitting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.exam;
    final colors = Theme.of(context).colorScheme;
    final mm = _left.inMinutes.toString().padLeft(2, '0');
    final ss = (_left.inSeconds % 60).toString().padLeft(2, '0');

    if (_result != null) {
      return Scaffold(
        appBar: AppBar(title: Text(exam.title)),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.task_alt, size: 72, color: Colors.green),
                const SizedBox(height: 12),
                const Text('Cevaplarınız gönderildi.',
                    style: TextStyle(fontSize: 18)),
                if (exam.showResults) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Puanınız: ${Helpers.fmtScore(_result!.percent)} / 100',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
                if (exam.componentId != null)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Puanınız not çizelgesine işlendi.'),
                  ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Sınavlarıma dön'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          showMessage(context, 'Sınavdan çıkmak için "Sınavı bitir"e basın.');
        }
      },
      child: Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          title: Text(exam.title),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(
                avatar: const Icon(Icons.timer, size: 18),
                label: Text('$mm:$ss'),
                backgroundColor:
                    _left.inMinutes < 2 ? colors.errorContainer : null,
              ),
            ),
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: FilledButton.icon(
              onPressed: _submitting ? null : () => _submit(),
              icon: const Icon(Icons.send),
              label: Text(
                'Sınavı bitir (${_answers.where((a) => a >= 0).length}/'
                '${_answers.length} cevaplandı)',
              ),
            ),
          ),
        ),
        body: PageBody(
          maxWidth: 760,
          children: [
            for (var i = 0; i < exam.questions.length; i++)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${i + 1}. ${exam.questions[i].text}',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${Helpers.fmtScore(exam.questions[i].points)} puan',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 6),
                      for (var j = 0; j < exam.questions[i].options.length; j++)
                        ListTile(
                          dense: true,
                          selected: _answers[i] == j,
                          selectedTileColor:
                              colors.primaryContainer.withValues(alpha: 0.5),
                          leading: Icon(_answers[i] == j
                              ? Icons.radio_button_checked
                              : Icons.radio_button_unchecked),
                          title: Text(
                            '${String.fromCharCode(65 + j)}) '
                            '${exam.questions[i].options[j]}',
                          ),
                          onTap: () => setState(() => _answers[i] = j),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
