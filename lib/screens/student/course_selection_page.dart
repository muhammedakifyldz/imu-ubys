import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/registration_rules.dart';
import '../../widgets/common_widgets.dart';
import 'student_snapshot.dart';

/// Ders seçimi / ekle-bırak.
///
/// Renkler: alttan (kırmızı), bu yılın dersi (mavi), üstten (mor),
/// geçildi (gri). Kartlarda kredi, AKTS, öğretim elemanı, derslik, gün-saat
/// ve kontenjan doluluğu görünür. Üstte AKTS sınırı ve danışman bilgisi var.
class CourseSelectionPage extends StatefulWidget {
  const CourseSelectionPage({super.key, required this.user});

  final User user;

  @override
  State<CourseSelectionPage> createState() => _CourseSelectionPageState();
}

class _Data {
  final StudentSnapshot snap;
  final Map<String, int> registered;
  final TermRegistration reg;
  _Data(this.snap, this.registered, this.reg);
}

class _CourseSelectionPageState extends State<CourseSelectionPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  final Set<CourseCategory> _visible = {
    CourseCategory.alttan,
    CourseCategory.donem,
    CourseCategory.ustten,
  };
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Data> _load() async {
    final snap = await StudentSnapshot.load(_service, widget.user);
    // Kontenjan doluluğu: yalnızca sayılar (başkalarının kaydı görünmez).
    final registered = await _service.getCourseLoad();
    return _Data(snap, registered, await _service.getRegistration(widget.user.id));
  }

  Future<void> _submit(_Data data) async {
    final ok = await confirm(
      context,
      title: 'Danışman onayına gönder',
      message: 'Ders listeniz danışmanınıza gönderilecek. Danışmanınız onaylayana '
          'ya da düzeltme isteyene kadar değişiklik yapamazsınız.',
      okText: 'Gönder',
    );
    if (!ok) return;
    await _run(() => _service.submitRegistration(widget.user.id),
        'Ders kaydınız danışman onayına gönderildi.');
  }

  Future<void> _run(Future<String?> Function() action, String success) async {
    setState(() => _busy = true);
    final error = await action();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _future = _load();
    });
    showMessage(context, error ?? success, error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final snap = data.snap;
        final phase = snap.settings.phase;
        final open = phase != RegistrationPhase.kapali;

        final mine = snap.current
            .where((e) => e.status != EnrollmentStatus.birakildi)
            .toList();
        final mineIds = mine
            .where((e) => e.status != EnrollmentStatus.reddedildi)
            .map((e) => e.courseId)
            .toSet();
        final counted = mine.where((e) =>
            e.status.isActive || e.status.isPending);
        final selectedEcts = counted.fold<int>(
            0, (s, e) => s + (snap.courses[e.courseId]?.ects ?? 0));
        const maxEcts = RegistrationRules.maxEctsPerTerm;
        final reg = data.reg;
        // Ders seçimi döneminde danışmana gönderilen liste kilitlenir.
        final editable =
            phase != RegistrationPhase.dersSecimi || reg.stage.studentCanEdit;
        final failed = RegistrationRules.failedCourseIds(snap.enrollments)
            .where(snap.courses.containsKey)
            .where((id) => !mineIds.contains(id))
            .toList();

        final byCategory = <CourseCategory, List<Course>>{};
        for (final c in snap.courses.values) {
          final cat = RegistrationRules.categorize(c, snap.student, snap.enrollments);
          byCategory.putIfAbsent(cat, () => []).add(c);
        }
        for (final list in byCategory.values) {
          list.sort((a, b) => a.classYear != b.classYear
              ? a.classYear.compareTo(b.classYear)
              : a.code.compareTo(b.code));
        }

        return PageBody(
          children: [
            _SummaryCard(
              snap: snap,
              selectedEcts: selectedEcts,
              maxEcts: maxEcts,
            ),
            if (!open)
              const _Banner(
                icon: Icons.lock_outline,
                text: 'Kayıt dönemi şu an kapalı. Ders ekleyip bırakamazsınız.',
              ),
            if (open) _StageCard(reg: reg, phase: phase),
            if (phase == RegistrationPhase.dersSecimi && reg.stage.studentCanEdit)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.icon(
                  onPressed: _busy || mine.isEmpty ? null : () => _submit(data),
                  icon: const Icon(Icons.send),
                  label: const Text('Danışman onayına gönder'),
                ),
              ),
            if (phase == RegistrationPhase.ekleBirak)
              const _Banner(
                icon: Icons.swap_horiz,
                text: 'Ekle-bırak haftası: eklediğiniz / bıraktığınız dersler '
                    'danışmanınızın onayından sonra kesinleşir.',
              ),
            for (final id in failed)
              _Banner(
                icon: Icons.priority_high,
                color: categoryColor(CourseCategory.alttan),
                text: 'Alttan zorunlu: ${snap.courses[id]!.fullName} dersini '
                    'seçmelisiniz.',
              ),
            SectionHeader(
              'Seçtiğim dersler (${mineIds.length})',
              icon: Icons.playlist_add_check,
            ),
            if (mine.isEmpty)
              const Card(child: ListTile(title: Text('Henüz ders seçmediniz.'))),
            for (final e in mine)
              _MyCourseTile(
                enrollment: e,
                course: snap.courses[e.courseId],
                category: snap.courses[e.courseId] == null
                    ? CourseCategory.donem
                    : RegistrationRules.categorize(
                        snap.courses[e.courseId]!, snap.student, snap.enrollments),
                phase: phase,
                busy: _busy || !editable,
                onDrop: () => _run(
                  () => _service.dropCourse(e.id),
                  switch (e.status) {
                    EnrollmentStatus.kayitli when phase == RegistrationPhase.ekleBirak =>
                      'Bırakma talebi danışmanınıza gönderildi.',
                    EnrollmentStatus.birakTalebi => 'Bırakma talebi geri alındı.',
                    _ => 'Ders listenizden çıkarıldı.',
                  },
                ),
              ),
            SectionHeader('Açılan dersler', icon: Icons.library_books_outlined),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final cat in CourseCategory.values)
                  FilterChip(
                    avatar: Icon(categoryIcon(cat), size: 16, color: categoryColor(cat)),
                    label: Text('${cat.label} (${byCategory[cat]?.length ?? 0})'),
                    selected: _visible.contains(cat),
                    selectedColor: categoryColor(cat).withValues(alpha: 0.18),
                    onSelected: (v) => setState(
                        () => v ? _visible.add(cat) : _visible.remove(cat)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (final cat in CourseCategory.values)
              if (_visible.contains(cat))
                for (final c in byCategory[cat] ?? const <Course>[])
                  _CatalogCard(
                    course: c,
                    category: cat,
                    snap: snap,
                    registered: data.registered[c.id] ?? 0,
                    selected: mineIds.contains(c.id),
                    canAdd: open && editable && !_busy && cat != CourseCategory.gecildi,
                    addLabel: phase == RegistrationPhase.ekleBirak
                        ? 'Ekleme talebi'
                        : 'Seç',
                    onAdd: () => _run(
                      () => _service.selectCourse(widget.user.id, c.id),
                      phase == RegistrationPhase.ekleBirak
                          ? '${c.code} ekleme talebi danışmanınıza gönderildi.'
                          : '${c.code} seçildi; yerleştirme sonrası kesinleşir.',
                    ),
                  ),
          ],
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.snap,
    required this.selectedEcts,
    required this.maxEcts,
  });

  final StudentSnapshot snap;
  final int selectedEcts;
  final int maxEcts;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = (selectedEcts / maxEcts).clamp(0.0, 1.0);
    final over = selectedEcts > maxEcts;
    Widget item(String label, String value) => SizedBox(
          width: 150,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              Text(
                value,
                style: const TextStyle(fontWeight: FontWeight.bold),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        );
    return Card(
      color: colors.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                item('Dönem', snap.settings.term),
                item('Aşama', snap.settings.phase.label),
                item('Sınıf', '${snap.student.classYear}. sınıf'),
                item('GANO', snap.hasHistory ? snap.gano.toStringAsFixed(2) : '—'),
                item('Danışman', snap.advisor?.displayName ?? '—'),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'AKTS: $selectedEcts seçili • dönemlik üst sınır $maxEcts '
                    '• asgari ${RegistrationRules.minCoursesPerTerm} kredili ders',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                if (over)
                  Tag('Sınır aşıldı', color: colors.error, icon: Icons.warning_amber),
              ],
            ),
            const SizedBox(height: 6),
            LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              borderRadius: BorderRadius.circular(6),
            ),
          ],
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return NoticeBanner(icon: icon, text: text, color: color ?? const Color(0xFF007799));
  }
}

/// Öğrencinin seçtiği bir dersin satırı (durum + çıkar / bırak).
class _MyCourseTile extends StatelessWidget {
  const _MyCourseTile({
    required this.enrollment,
    required this.course,
    required this.category,
    required this.phase,
    required this.busy,
    required this.onDrop,
  });

  final Enrollment enrollment;
  final Course? course;
  final CourseCategory category;
  final RegistrationPhase phase;
  final bool busy;
  final VoidCallback onDrop;

  @override
  Widget build(BuildContext context) {
    final e = enrollment;
    final statusColor = switch (e.status) {
      EnrollmentStatus.kayitli => Colors.green,
      EnrollmentStatus.reddedildi => Colors.red,
      EnrollmentStatus.secildi => Colors.blue,
      _ => Colors.orange,
    };
    final String? action = switch (e.status) {
      EnrollmentStatus.secildi || EnrollmentStatus.ekleTalebi => 'Çıkar',
      EnrollmentStatus.kayitli => phase == RegistrationPhase.ekleBirak ? 'Bırak' : 'Çıkar',
      EnrollmentStatus.birakTalebi => 'Talebi geri al',
      _ => null,
    };
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: categoryColor(category)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(course?.fullName ?? e.courseId,
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Tag(e.status.label, color: statusColor),
                              if (course != null)
                                Tag('${course!.ects} AKTS', color: Colors.indigo),
                              if (e.statusNote != null && e.statusNote!.isNotEmpty)
                                Tag(e.statusNote!, color: Colors.blueGrey),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (action != null && phase != RegistrationPhase.kapali)
                      TextButton(
                        onPressed: busy ? null : onDrop,
                        child: Text(action),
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

/// Ders kataloğu kartı.
class _CatalogCard extends StatelessWidget {
  const _CatalogCard({
    required this.course,
    required this.category,
    required this.snap,
    required this.registered,
    required this.selected,
    required this.canAdd,
    required this.addLabel,
    required this.onAdd,
  });

  final Course course;
  final CourseCategory category;
  final StudentSnapshot snap;
  final int registered;
  final bool selected;
  final bool canAdd;
  final String addLabel;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = course;
    final color = categoryColor(category);
    final full = registered >= c.quota;
    final ratio = c.quota == 0 ? 0.0 : (registered / c.quota).clamp(0.0, 1.0);
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 8, color: color),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Tag(category.label, color: color, icon: categoryIcon(category)),
                        Tag(c.type,
                            color: c.type == 'Seçmeli' ? Colors.teal : Colors.indigo),
                        Tag('${c.classYear}. sınıf', color: Colors.blueGrey),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      c.fullName,
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 14,
                      runSpacing: 2,
                      children: [
                        _Info(Icons.star_outline, 'Kredi ${c.credit}'),
                        _Info(Icons.school_outlined, 'AKTS ${c.ects}'),
                        _Info(Icons.person_outline, snap.teacherName(c)),
                        _Info(Icons.meeting_room_outlined, snap.roomName(c)),
                        _Info(Icons.schedule, '${c.dayName} ${c.timeRange}'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Kontenjan: $registered / ${c.quota}'
                                '${full ? ' (DOLU)' : ''}',
                                style: textTheme.bodySmall?.copyWith(
                                  color: full ? Colors.red : null,
                                  fontWeight: full ? FontWeight.bold : null,
                                ),
                              ),
                              const SizedBox(height: 4),
                              LinearProgressIndicator(
                                value: ratio,
                                color: full ? Colors.red : color,
                                minHeight: 5,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (selected)
                          const Tag('Listemde', color: Colors.green, icon: Icons.check)
                        else if (category == CourseCategory.gecildi)
                          const Tag('Başarıyla tamamlandı', color: Colors.grey)
                        else
                          FilledButton.tonalIcon(
                            onPressed: canAdd ? onAdd : null,
                            icon: const Icon(Icons.add),
                            label: Text(addLabel),
                          ),
                      ],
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

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(text, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

/// Kayıtlanma aşaması kartı (ÜBYS: kırmızı = danışman onayında,
/// turuncu = düzeltme istendi, yeşil = onaylandı).
class _StageCard extends StatelessWidget {
  const _StageCard({required this.reg, required this.phase});

  final TermRegistration reg;
  final RegistrationPhase phase;

  @override
  Widget build(BuildContext context) {
    final (color, icon, text) = switch (reg.stage) {
      RegistrationStage.hazirlaniyor => (
          Colors.blueGrey,
          Icons.edit_calendar,
          'Derslerinizi seçip "Danışman onayına gönder" butonuna basın. '
              'Kontenjan yerleştirmesi yalnızca danışmanı onaylanmış kayıtlar '
              'için yapılır.'
        ),
      RegistrationStage.danismanOnayinda => (
          Colors.red,
          Icons.hourglass_top,
          'Ders listeniz danışman onayında. Onaylanana ya da size geri '
              'gönderilene kadar değişiklik yapamazsınız.'
        ),
      RegistrationStage.ogrenciOnayinda => (
          Colors.orange,
          Icons.undo,
          'Danışmanınız düzeltme istedi'
              '${reg.note.isEmpty ? '.' : ': "${reg.note}"'} Listenizi '
              'düzenleyip yeniden gönderin.'
        ),
      RegistrationStage.onaylandi => (
          Colors.green,
          Icons.verified,
          phase == RegistrationPhase.ekleBirak
              ? 'Kayıtlanmanız tamamlandı. Ekle-bırak taleplerinizi danışmanınız '
                  'ayrıca onaylar.'
              : 'Kayıtlanmanız tamamlandı (danışman onaylı).'
        ),
    };
    return Card(
      color: color.withValues(alpha: 0.10),
      child: ListTile(
        leading: Icon(icon, color: color),
        title: Text('Kayıtlanma aşaması: ${reg.stage.label}',
            style: TextStyle(fontWeight: FontWeight.bold, color: color)),
        subtitle: Text(text),
      ),
    );
  }
}
