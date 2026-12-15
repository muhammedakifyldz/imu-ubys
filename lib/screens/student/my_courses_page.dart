import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../common/petitions_page.dart';
import 'student_snapshot.dart';
import '../../utils/app_images.dart';
import '../../widgets/slot_image.dart';

/// Derslerim: bu dönem kayıtlı olunan dersler. Bir derse dokununca o dersin
/// değerlendirme bileşenleri ve notları açılır:
/// * yalnızca İLAN EDİLMİŞ sınav notları görünür (hoca "Kaydet" dediğinde
///   öğrenci görmez), ilanı izleyen 3 iş günü içinde itiraz edilebilir;
/// * harf notu ancak ders sonuçlandırılınca görünür;
/// * dersin izlencesi (Bologna) ve hocanın ofis saatleri.
class MyCoursesPage extends StatefulWidget {
  const MyCoursesPage({super.key, required this.user});

  final User user;

  @override
  State<MyCoursesPage> createState() => _MyCoursesPageState();
}

class _MyCoursesPageState extends State<MyCoursesPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<(StudentSnapshot, Map<String, GradingScheme>)> _future = _load();

  Future<(StudentSnapshot, Map<String, GradingScheme>)> _load() async {
    final snap = await StudentSnapshot.load(_service, widget.user);
    final schemes = {
      for (final e in snap.active)
        e.courseId: await _service.getGradingScheme(e.courseId),
    };
    return (snap, schemes);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(StudentSnapshot, Map<String, GradingScheme>)>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final (snap, schemes) = snapshot.requireData;
        final active = snap.active
          ..sort((a, b) => (snap.courses[a.courseId]?.code ?? '')
              .compareTo(snap.courses[b.courseId]?.code ?? ''));
        if (active.isEmpty) {
          return const EmptyState(
            icon: Icons.menu_book_outlined,
            message: 'Bu dönem kayıtlı dersiniz yok.',
          );
        }
        return RefreshIndicator(
          onRefresh: () async {
            final f = _load();
            setState(() => _future = f);
            await f;
          },
          child: PageBody(
            maxWidth: 900,
            children: [
              const SlotBanner(ImageSlot.derslerim),
              Text(
                '${snap.settings.term} • ${active.length} ders • '
                '${snap.activeEcts} AKTS',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              for (final e in active)
                _CourseCard(
                  enrollment: e,
                  course: snap.courses[e.courseId]!,
                  scheme: schemes[e.courseId]!,
                  snap: snap,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CourseCard extends StatelessWidget {
  const _CourseCard({
    required this.enrollment,
    required this.course,
    required this.scheme,
    required this.snap,
  });

  final Enrollment enrollment;
  final Course course;
  final GradingScheme scheme;
  final StudentSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final e = enrollment;
    final absences = snap.absences(course.id);
    final limit = Helpers.maxAbsenceFor(course.practical);
    final entered = scheme.components.where((c) => e.scores.containsKey(c.id)).length;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        title: Text(course.fullName, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              Tag(snap.teacherName(course), color: Colors.indigo, icon: Icons.person_outline),
              Tag('$entered/${scheme.components.length} not ilan edildi',
                  color: Colors.teal, icon: Icons.edit_note),
              Tag('Devamsızlık $absences/$limit',
                  color: absences > limit
                      ? Colors.red
                      : absences == limit
                          ? Colors.orange
                          : Colors.green,
                  icon: Icons.fact_check_outlined),
            ],
          ),
        ),
        trailing: scheme.published
            ? LetterGradeChip(letter: e.letterGrade)
            : const Tooltip(
                message: 'Harf notu ders sonuçlandırılınca görünür',
                child: Icon(Icons.chevron_right),
              ),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => CourseDetailScreen(
              enrollment: e,
              course: course,
              scheme: scheme,
              snap: snap,
            ),
          ),
        ),
      ),
    );
  }
}

/// Bir dersin not ve devam ayrıntısı.
class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({
    super.key,
    required this.enrollment,
    required this.course,
    required this.scheme,
    required this.snap,
  });

  final Enrollment enrollment;
  final Course course;
  final GradingScheme scheme;
  final StudentSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final e = enrollment;
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final result = GradeCalculator.evaluate(
      scheme,
      e.scores,
      absences: snap.absences(course.id),
      maxAbsence: Helpers.maxAbsenceFor(course.practical),
    );
    final syllabus = Syllabus.decode(course.syllabus);
    final office = snap.users[course.teacherId]?.officeHours ?? '';
    final butPublished =
        scheme.publishedComponents.containsKey(GradingScheme.butunlemeId);
    final rows = <(String, String, double?)>[
      for (final c in scheme.components) (c.id, c.name, c.weight),
      if (butPublished) (GradingScheme.butunlemeId, 'Bütünleme (final yerine)', null),
    ];
    final now = DateTime.now();
    void openPetitions() => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Dilekçe / Başvurularım')),
              body: PetitionsPage(user: snap.student),
            ),
          ),
        );
    final records = snap.attendance.where((a) => a.courseId == course.id).toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    return Scaffold(
      appBar: AppBar(title: Text(course.code)),
      body: PageBody(
        maxWidth: 820,
        children: [
          Card(
            color: colors.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(course.name, style: textTheme.titleLarge),
                  const SizedBox(height: 8),
                  InfoRow(Icons.person_outline, snap.teacherName(course)),
                  InfoRow(Icons.schedule, '${course.dayName} ${course.timeRange}'),
                  InfoRow(Icons.meeting_room_outlined, snap.roomName(course)),
                  InfoRow(Icons.school_outlined,
                      'Kredi ${course.credit} • AKTS ${course.ects} • ${course.type}'
                      '${course.practical ? ' • Uygulamalı' : ''}'),
                  if (office.isNotEmpty)
                    InfoRow(Icons.access_time, 'Ofis saatleri: $office'),
                ],
              ),
            ),
          ),
          const SectionHeader('Notlarım', icon: Icons.grading),
          Card(
            child: Column(
              children: [
                for (final (id, name, weight) in rows)
                  Builder(builder: (context) {
                    final at = scheme.publishedComponents[id] ??
                        (scheme.published && id != GradingScheme.butunlemeId
                            ? scheme.publishedAt
                            : null);
                    final raw = e.scores[id];
                    final isAbsent = raw?.toUpperCase() == GradeCalculator.absentMark;
                    final makeup = e.makeups.contains(id);
                    final String text;
                    final Color? color;
                    if (at == null) {
                      text = 'İlan edilmedi';
                      color = colors.outline;
                    } else if (raw == null || raw.isEmpty) {
                      text = makeup ? 'Mazeret' : 'Girilmedi';
                      color = colors.outline;
                    } else if (isAbsent) {
                      text = 'G';
                      color = Colors.orange.shade800;
                    } else {
                      text = raw;
                      color = null;
                    }
                    final deadline = at == null
                        ? null
                        : Helpers.addBusinessDays(DateTime.parse(at), 3);
                    final canObject = deadline != null && !now.isAfter(deadline);
                    return ListTile(
                      leading: CircleAvatar(
                        child: Text(
                            weight == null ? 'B' : '%${Helpers.fmtScore(weight)}',
                            style: const TextStyle(fontSize: 12)),
                      ),
                      title: Text(name),
                      subtitle: Text([
                        if (isAbsent) 'Sınava girmedi',
                        if (makeup) 'Mazeret sınavı hakkı verildi',
                        if (at != null) 'İlan: ${Helpers.formatDateTime(at)}',
                        if (canObject) 'İtiraz son gün: ${Helpers.formatDate(deadline)}',
                      ].join(' • ')),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (canObject)
                            TextButton(
                              onPressed: openPetitions,
                              child: const Text('İtiraz'),
                            ),
                          Text(
                            text,
                            style: textTheme.titleMedium?.copyWith(
                              color: color,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                const Divider(height: 1),
                ListTile(
                  title: const Text('Şu ana kadarki ağırlıklı puan'),
                  trailing: Text(
                    Helpers.fmtScore(result.partial),
                    style: textTheme.titleMedium,
                  ),
                ),
                ListTile(
                  title: const Text('Başarı notu / Harf notu'),
                  subtitle: Text(scheme.published
                      ? (e.resultNote ?? 'Sonuçlandırıldı')
                      : 'Ders sonuçlandırılınca görünür'),
                  trailing: scheme.published
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(Helpers.fmtScore(e.average)),
                            const SizedBox(width: 10),
                            LetterGradeChip(letter: e.letterGrade),
                          ],
                        )
                      : const Text('İlan edilmedi'),
                ),
              ],
            ),
          ),
          if (!syllabus.isEmpty) ...[
            const SectionHeader('Ders izlencesi', icon: Icons.menu_book_outlined),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (syllabus.objective.isNotEmpty) ...[
                      Text('Amaç', style: textTheme.titleSmall),
                      Text(syllabus.objective),
                      const SizedBox(height: 8),
                    ],
                    if (syllabus.content.isNotEmpty) ...[
                      Text('İçerik', style: textTheme.titleSmall),
                      Text(syllabus.content),
                      const SizedBox(height: 8),
                    ],
                    if (syllabus.outcomes.isNotEmpty) ...[
                      Text('Öğrenme çıktıları', style: textTheme.titleSmall),
                      for (final o in syllabus.outcomes) Text('• $o'),
                      const SizedBox(height: 8),
                    ],
                    if (syllabus.weekly.isNotEmpty)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: const Text('Haftalık konular'),
                        children: [
                          for (var i = 0; i < syllabus.weekly.length; i++)
                            ListTile(
                              dense: true,
                              leading: Text('${i + 1}. hafta'),
                              title: Text(syllabus.weekly[i]),
                            ),
                        ],
                      ),
                    if (syllabus.resources.isNotEmpty)
                      Text('Kaynaklar: ${syllabus.resources}',
                          style: textTheme.bodySmall),
                  ],
                ),
              ),
            ),
          ],
          const SectionHeader('Devam durumu', icon: Icons.fact_check_outlined),
          Card(
            child: Column(
              children: [
                ListTile(
                  title: Text(
                    '${snap.absences(course.id)} hafta devamsız / '
                    '${records.length} oturum',
                  ),
                  subtitle: Text('Sınır: ${Helpers.maxAbsenceFor(course.practical)} hafta '
                      '(${course.practical ? 'uygulamalı ders, %80' : 'teorik ders, %70'} devam; '
                      'aşılırsa DZ ve final/bütünlemeye giremezsiniz)'),
                ),
                for (final r in records)
                  ListTile(
                    dense: true,
                    leading: Icon(
                      r.isPresent ? Icons.check_circle : Icons.cancel,
                      color: r.isPresent ? Colors.green : colors.error,
                    ),
                    title: Text(Helpers.formatDateKey(r.date)),
                    trailing: Text(r.isPresent ? 'Var' : 'Yok'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
