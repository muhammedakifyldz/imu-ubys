import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/grade_distribution_chart.dart';

/// Bir dersin hesaplanmış istatistikleri.
class CourseStats {
  CourseStats(this.course, this.scheme, this.roster, List<AttendanceRecord> att) {
    registered = roster.length;
    withScores = roster.where((r) => r.enrollment.scores.isNotEmpty).length;
    final graded = roster.where((r) => r.enrollment.letterGrade != null);
    withLetter = graded.length;
    for (final r in graded) {
      final l = r.enrollment.letterGrade!;
      letters[l] = (letters[l] ?? 0) + 1;
    }
    passRate = withLetter == 0
        ? null
        : graded.where((r) => GradeCalculator.isPassing(r.enrollment.letterGrade)).length /
            withLetter;

    // Ortalama, en yüksek, en düşük: tüm notlar girildiyse başarı notundan,
    // girilmediyse en çok girilen bileşenden (ör. Vize) hesaplanır.
    final averages =
        roster.map((r) => r.enrollment.average).whereType<double>().toList();
    if (averages.isNotEmpty) {
      basis = 'Başarı notu';
      _setRange(averages);
    } else {
      GradeComponent? best;
      var bestCount = 0;
      for (final c in scheme.components) {
        final n = roster.where((r) => r.enrollment.scores.containsKey(c.id)).length;
        if (n > bestCount) {
          best = c;
          bestCount = n;
        }
      }
      if (best != null) {
        basis = best.name;
        _setRange(roster
            .map((r) => GradeCalculator.parseScore(r.enrollment.scores[best!.id]))
            .whereType<double>()
            .toList());
      }
    }

    for (final c in scheme.components) {
      final values = roster
          .map((r) => GradeCalculator.parseScore(r.enrollment.scores[c.id]))
          .whereType<double>()
          .toList();
      if (values.isNotEmpty) {
        componentAverages[c.name] =
            values.reduce((a, b) => a + b) / values.length;
      }
    }

    final ids = roster.map((r) => r.student.id).toSet();
    final relevant = att.where((a) => ids.contains(a.studentId)).toList();
    participation = relevant.isEmpty
        ? null
        : relevant.where((a) => a.isPresent).length / relevant.length;
  }

  final Course course;
  final GradingScheme scheme;
  final List<RosterEntry> roster;
  late final int registered;
  late final int withScores;
  late final int withLetter;
  final Map<String, int> letters = {};
  final Map<String, double> componentAverages = {};
  double? passRate;
  double? average;
  double? highest;
  double? lowest;
  double? participation;
  String basis = '—';

  int get withoutScores => registered - withScores;

  void _setRange(List<double> values) {
    if (values.isEmpty) return;
    average = values.reduce((a, b) => a + b) / values.length;
    highest = values.reduce((a, b) => a > b ? a : b);
    lowest = values.reduce((a, b) => a < b ? a : b);
  }

  static String pct(double? v) => v == null ? '—' : '%${(v * 100).round()}';

  String summaryText() => 'Kayıtlı öğrenci: $registered\n'
      'Notu girilen: $withScores • Girilmeyen: $withoutScores\n'
      'Sınıf ortalaması ($basis): ${Helpers.fmtScore(average)}\n'
      'En yüksek: ${Helpers.fmtScore(highest)} • En düşük: ${Helpers.fmtScore(lowest)}\n'
      'Başarı oranı: ${pct(passRate)}\n'
      'Derse katılım: ${pct(participation)}';
}

/// İstatistik: hocanın dersleri listelenir; bir derse dokununca detay açılır.
class StatsPage extends StatefulWidget {
  const StatsPage({super.key, required this.user});

  final User user;

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<CourseStats>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<CourseStats>> _load() async {
    final courses = await _service.getCourses(teacherId: widget.user.id);
    return Future.wait(courses.map((c) async => CourseStats(
          c,
          await _service.getGradingScheme(c.id),
          await _service.roster(c.id),
          await _service.getAttendance(courseId: c.id),
        )));
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<CourseStats>>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final list = snapshot.requireData;
        if (list.isEmpty) {
          return const EmptyState(
            icon: Icons.insights,
            message: 'Size atanmış ders bulunmuyor.',
          );
        }
        final totalStudents = list.fold<int>(0, (s, c) => s + c.registered);
        return PageBody(
          maxWidth: 960,
          children: [
            Text(
              '${list.length} ders • $totalStudents öğrenci kaydı',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final s in list)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => CourseStatsScreen(
                        stats: s,
                        teacher: widget.user,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          child: Text(
                            s.course.code.substring(0, 3),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                s.course.fullName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Tag('${s.registered} öğrenci',
                                      color: Colors.indigo,
                                      icon: Icons.people_outline),
                                  Tag('Ort. ${Helpers.fmtScore(s.average)}',
                                      color: Colors.teal,
                                      icon: Icons.functions),
                                  Tag('Katılım ${CourseStats.pct(s.participation)}',
                                      color: Colors.orange,
                                      icon: Icons.fact_check_outlined),
                                  if (s.withoutScores > 0)
                                    Tag('${s.withoutScores} not girilmedi',
                                        color: Colors.red,
                                        icon: Icons.edit_off),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Bir dersin detaylı istatistiği + öğrencilere e-posta ile gönderme.
class CourseStatsScreen extends StatelessWidget {
  const CourseStatsScreen({
    super.key,
    required this.stats,
    required this.teacher,
  });

  final CourseStats stats;
  final User teacher;

  Future<void> _sendEmails(BuildContext context) async {
    final ok = await confirm(
      context,
      title: 'Öğrencilere gönder',
      message: 'Ders istatistikleri ve her öğrencinin İLAN EDİLMİŞ notları '
          '${stats.registered} öğrenciye e-posta ile gönderilecek. İlan '
          'edilmemiş notlar e-postada yer almaz.',
      okText: 'Gönder',
    );
    if (!ok || !context.mounted) return;
    final service = context.read<IDataService>();
    final now = DateTime.now().toIso8601String();
    final emails = [
      for (final r in stats.roster)
        EmailMessage(
          id: Helpers.newId('mail'),
          toUserId: r.student.id,
          toAddress: r.student.email,
          fromName: teacher.displayName,
          subject: '${stats.course.code} ders durumu',
          body: 'Sayın ${r.student.name},\n\n'
              '${stats.course.fullName} dersinin güncel istatistikleri:\n\n'
              '${stats.summaryText()}\n\n'
              'Sizin notlarınız:\n'
              '${stats.scheme.components.map((c) => '• ${c.name} (%${Helpers.fmtScore(c.weight)}): '
                  '${!stats.scheme.isPublished(c.id) ? 'henüz ilan edilmedi' : r.enrollment.scores[c.id] ?? 'Girilmedi'}').join('\n')}\n\n'
              '${teacher.displayName}',
          category: 'istatistik',
          createdAt: now,
        ),
    ];
    await service.sendEmails(emails);
    if (context.mounted) {
      showMessage(context, '${emails.length} öğrenciye e-posta gönderildi.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final cards = [
      StatCard(label: 'Kayıtlı öğrenci', value: '${s.registered}', icon: Icons.people),
      StatCard(
          label: 'Notu girilen',
          value: '${s.withScores}',
          icon: Icons.edit_note,
          color: Colors.green),
      StatCard(
          label: 'Notu girilmeyen',
          value: '${s.withoutScores}',
          icon: Icons.edit_off,
          color: Colors.red),
      StatCard(
          label: 'Sınıf ortalaması (${s.basis})',
          value: Helpers.fmtScore(s.average),
          icon: Icons.functions,
          color: Colors.teal),
      StatCard(
          label: 'Başarı oranı',
          value: CourseStats.pct(s.passRate),
          icon: Icons.emoji_events_outlined,
          color: Colors.amber.shade800),
      StatCard(
          label: 'En yüksek',
          value: Helpers.fmtScore(s.highest),
          icon: Icons.arrow_upward,
          color: Colors.green),
      StatCard(
          label: 'En düşük',
          value: Helpers.fmtScore(s.lowest),
          icon: Icons.arrow_downward,
          color: Colors.deepOrange),
      StatCard(
          label: 'Derse katılım',
          value: CourseStats.pct(s.participation),
          icon: Icons.fact_check,
          color: Colors.indigo),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(s.course.fullName)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: s.roster.isEmpty ? null : () => _sendEmails(context),
        icon: const Icon(Icons.forward_to_inbox),
        label: const Text('Öğrencilere e-posta gönder'),
      ),
      body: PageBody(
        maxWidth: 960,
        children: [
          StatGrid(children: cards),
          const SectionHeader('Harf notu dağılımı', icon: Icons.bar_chart),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: s.withLetter == 0
                  ? const Text(
                      'Henüz harf notu oluşmadı (tüm bileşenler girilince '
                      'hesaplanır).',
                    )
                  : GradeDistributionChart(counts: s.letters, height: 220),
            ),
          ),
          const SectionHeader('Bileşen ortalamaları', icon: Icons.stacked_bar_chart),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (s.componentAverages.isEmpty)
                    const Text('Henüz not girilmedi.'),
                  for (final e in s.componentAverages.entries)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          SizedBox(width: 90, child: Text(e.key)),
                          Expanded(
                            child: LinearProgressIndicator(
                              value: e.value / 100,
                              minHeight: 10,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          SizedBox(
                            width: 56,
                            child: Text(
                              Helpers.fmtScore(e.value),
                              textAlign: TextAlign.end,
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SectionHeader('Öğrenciler', icon: Icons.people_outline),
          for (final r in s.roster)
            Card(
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                dense: true,
                title: Text(r.student.name),
                subtitle: Text(
                  '${r.student.studentNo} • '
                  '${r.enrollment.resultNote ?? 'Notlar tamam'}',
                ),
                trailing: LetterGradeChip(letter: r.enrollment.letterGrade),
              ),
            ),
        ],
      ),
    );
  }
}
