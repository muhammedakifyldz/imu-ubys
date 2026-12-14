import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/graduation.dart';
import '../../utils/helpers.dart';
import '../../utils/registration_rules.dart';
import '../../widgets/common_widgets.dart';

/// Danışmanlık (ÜBYS "Danışmanı olduğum öğrenciler"):
///
/// * **Ders kayıt onayı**: öğrencinin gönderdiği ders listesi onaylanır ya
///   da açıklamayla öğrenciye geri gönderilir (kırmızı = danışman onayında,
///   turuncu = öğrenci onayında, yeşil = onaylandı).
/// * **Ekle-bırak talepleri** onay/ret.
/// * Öğrenci kartı: kayıtlanma aşaması, sınıf, durum, GANO, tamamlanan
///   AKTS, alttan dersler, devamsızlık riski, danışman notları, transkript.
class AdvisingPage extends StatefulWidget {
  const AdvisingPage({super.key, required this.user});

  final User user;

  @override
  State<AdvisingPage> createState() => _AdvisingPageState();
}

class _Advisee {
  final User student;
  final List<Enrollment> all;
  final List<Enrollment> current;
  final TermRegistration reg;
  final List<AdvisorNote> notes;
  final GraduationCheck progress;
  final Map<String, int> absences;
  _Advisee({
    required this.student,
    required this.all,
    required this.current,
    required this.reg,
    required this.notes,
    required this.progress,
    required this.absences,
  });

  double get gano => progress.gano;
}

class _Data {
  final SystemSettings settings;
  final List<_Advisee> advisees;
  final Map<String, Course> courses;
  _Data(this.settings, this.advisees, this.courses);
}

Color stageColor(RegistrationStage s) => switch (s) {
      RegistrationStage.hazirlaniyor => Colors.blueGrey,
      RegistrationStage.danismanOnayinda => Colors.red,
      RegistrationStage.ogrenciOnayinda => Colors.orange,
      RegistrationStage.onaylandi => Colors.green,
    };

class _AdvisingPageState extends State<AdvisingPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Data> _load() async {
    final settings = await _service.getSettings();
    final courses = await _service.courseMap();
    final students = (await _service.getUsers(role: UserRole.ogrenci))
        .where((s) => s.advisorId == widget.user.id);
    final list = <_Advisee>[];
    for (final s in students) {
      final all = await _service.getEnrollments(studentId: s.id);
      final absences = <String, int>{};
      for (final a in await _service.getAttendance(studentId: s.id)) {
        if (!a.isPresent) absences[a.courseId] = (absences[a.courseId] ?? 0) + 1;
      }
      list.add(_Advisee(
        student: s,
        all: all,
        current: all.where((e) => e.term == settings.term).toList(),
        reg: await _service.getRegistration(s.id),
        notes: await _service.getAdvisorNotes(s.id),
        progress: GraduationCheck.of(all, courses),
        absences: absences,
      ));
    }
    list.sort((a, b) => (a.student.studentNo ?? '').compareTo(b.student.studentNo ?? ''));
    return _Data(settings, list, courses);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _decideRequest(Enrollment e, bool approve) async {
    final ok = await runGuarded(
      context,
      () => _service.decideRequest(
        e.id,
        approve: approve,
        advisorName: widget.user.displayName,
      ),
      success: approve ? 'Talep onaylandı.' : 'Talep reddedildi.',
    );
    if (ok) _reload();
  }

  Future<void> _approveRegistration(_Advisee a) async {
    final ok = await runGuarded(
      context,
      () => _service.decideRegistration(a.student.id, approve: true),
      success: '${a.student.name}: ders kaydı onaylandı.',
    );
    if (ok) _reload();
  }

  Future<void> _returnRegistration(_Advisee a, {bool revoke = false}) async {
    final note = await _askText(
      title: revoke ? 'Onayı kaldır' : 'Öğrenciye geri gönder',
      label: 'Öğrenciye açıklama',
      hint: 'Ör. MAT201 yerine alttan FIZ101 dersini seçmelisin.',
    );
    if (note == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.decideRegistration(a.student.id, approve: false, note: note),
      success: 'Kayıt öğrenciye geri gönderildi.',
    );
    if (ok) _reload();
  }

  Future<void> _addNote(_Advisee a) async {
    final text = await _askText(
      title: '${a.student.name} — danışman notu',
      label: 'Not (yalnızca danışman ve Öğrenci İşleri görür)',
    );
    if (text == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.addAdvisorNote(a.student.id, text),
      success: 'Not eklendi.',
    );
    if (ok) _reload();
  }

  Future<void> _message(_Advisee a) async {
    final text = await _askText(
      title: '${a.student.name} — mesaj',
      label: 'Mesajınız',
    );
    if (text == null || !mounted) return;
    await runGuarded(
      context,
      () => _service.sendMessage(Message(
        id: Helpers.newId('msg'),
        senderId: widget.user.id,
        senderName: widget.user.displayName,
        receiverId: a.student.id,
        content: text,
        timestamp: DateTime.now().toIso8601String(),
      )),
      success: 'Mesaj gönderildi.',
    );
  }

  Future<String?> _askText({
    required String title,
    required String label,
    String? hint,
  }) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 3,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: label,
              hintText: hint,
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Vazgeç')),
          FilledButton(
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.isNotEmpty) Navigator.pop(ctx, t);
            },
            child: const Text('Gönder'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  void _transcript(_Advisee a, Map<String, Course> courses) {
    final byTerm = <String, List<Enrollment>>{};
    for (final e in a.all.where((e) => e.status == EnrollmentStatus.tamamlandi)) {
      byTerm.putIfAbsent(e.term, () => []).add(e);
    }
    final terms = byTerm.keys.toList()
      ..sort((x, y) => Helpers.termOrder(x).compareTo(Helpers.termOrder(y)));
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${a.student.name} — transkript'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              Text('AGNO ${a.gano.toStringAsFixed(2)} • '
                  '${a.progress.completedEcts}/${GraduationCheck.requiredEcts} AKTS'),
              for (final t in terms) ...[
                const SizedBox(height: 10),
                Text(t, style: const TextStyle(fontWeight: FontWeight.bold)),
                for (final e in byTerm[t]!)
                  Row(
                    children: [
                      Expanded(child: Text(courses[e.courseId]?.fullName ?? e.courseId)),
                      Text('${courses[e.courseId]?.ects ?? 0} AKTS  '),
                      LetterGradeChip(letter: e.letterGrade),
                    ],
                  ),
              ],
            ],
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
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
        final waiting = data.advisees
            .where((a) => a.reg.stage == RegistrationStage.danismanOnayinda)
            .toList();
        final requests = [
          for (final a in data.advisees)
            for (final e in a.current)
              if (e.status == EnrollmentStatus.ekleTalebi ||
                  e.status == EnrollmentStatus.birakTalebi)
                (a, e),
        ];
        final stageCounts = <RegistrationStage, int>{};
        for (final a in data.advisees) {
          stageCounts[a.reg.stage] = (stageCounts[a.reg.stage] ?? 0) + 1;
        }
        final q = Helpers.normalize(_query);
        final shown = data.advisees
            .where((a) =>
                q.isEmpty ||
                Helpers.normalize(a.student.name).contains(q) ||
                (a.student.studentNo ?? '').contains(q))
            .toList();

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: PageBody(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${data.settings.term} • ${data.settings.phase.label}',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          Tag('${data.advisees.length} danışman öğrenci',
                              color: Theme.of(context).colorScheme.primary,
                              icon: Icons.groups),
                          for (final s in RegistrationStage.values)
                            if ((stageCounts[s] ?? 0) > 0)
                              Tag('${s.label}: ${stageCounts[s]}', color: stageColor(s)),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              SectionHeader('Onay bekleyen ders kayıtları (${waiting.length})',
                  icon: Icons.how_to_reg_outlined),
              if (waiting.isEmpty)
                const Card(child: ListTile(title: Text('Onayınızı bekleyen ders kaydı yok.'))),
              for (final a in waiting)
                _RegistrationApprovalCard(
                  advisee: a,
                  courses: data.courses,
                  onApprove: () => _approveRegistration(a),
                  onReturn: () => _returnRegistration(a),
                ),
              SectionHeader('Ekle-bırak talepleri (${requests.length})',
                  icon: Icons.pending_actions),
              if (requests.isEmpty)
                const Card(child: ListTile(title: Text('Bekleyen talep yok.'))),
              for (final (a, e) in requests)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      e.status == EnrollmentStatus.ekleTalebi
                          ? Icons.add_circle
                          : Icons.remove_circle,
                      color: e.status == EnrollmentStatus.ekleTalebi
                          ? Colors.green
                          : Colors.red,
                    ),
                    title: Text(
                      '${a.student.name} — '
                      '${e.status == EnrollmentStatus.ekleTalebi ? 'EKLEME' : 'BIRAKMA'}: '
                      '${data.courses[e.courseId]?.fullName ?? e.courseId}',
                    ),
                    subtitle: Text(
                      '${a.student.studentNo} • ${a.student.classYear}. sınıf • '
                      'GANO ${a.gano.toStringAsFixed(2)} • ${e.statusNote ?? ''}',
                    ),
                    trailing: Wrap(
                      spacing: 4,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Reddet',
                          onPressed: () => _decideRequest(e, false),
                          icon: const Icon(Icons.close),
                        ),
                        IconButton.filled(
                          tooltip: 'Onayla',
                          onPressed: () => _decideRequest(e, true),
                          icon: const Icon(Icons.check),
                        ),
                      ],
                    ),
                  ),
                ),
              SectionHeader(
                'Danışmanı olduğum öğrenciler (${data.advisees.length})',
                icon: Icons.groups,
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  decoration: const InputDecoration(
                    isDense: true,
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Öğrenci adı veya numarası ile ara',
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              for (final a in shown)
                _AdviseeCard(
                  advisee: a,
                  data: data,
                  onNote: () => _addNote(a),
                  onMessage: () => _message(a),
                  onTranscript: () => _transcript(a, data.courses),
                  onRevoke: data.settings.phase == RegistrationPhase.dersSecimi &&
                          a.reg.stage == RegistrationStage.onaylandi
                      ? () => _returnRegistration(a, revoke: true)
                      : null,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _RegistrationApprovalCard extends StatelessWidget {
  const _RegistrationApprovalCard({
    required this.advisee,
    required this.courses,
    required this.onApprove,
    required this.onReturn,
  });

  final _Advisee advisee;
  final Map<String, Course> courses;
  final VoidCallback onApprove;
  final VoidCallback onReturn;

  @override
  Widget build(BuildContext context) {
    final a = advisee;
    final selected = a.current
        .where((e) => e.status == EnrollmentStatus.secildi)
        .map((e) => courses[e.courseId])
        .whereType<Course>()
        .toList()
      ..sort((x, y) => x.code.compareTo(y.code));
    final ects = selected.fold<int>(0, (s, c) => s + c.ects);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Colors.red),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.student.studentNo} ${a.student.name}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            Text('${a.student.classYear}. sınıf • GANO ${a.gano.toStringAsFixed(2)} • '
                '${selected.length} ders, $ects AKTS '
                '(üst sınır ${RegistrationRules.maxEctsPerTerm})'),
            if (a.reg.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(a.reg.note, style: const TextStyle(color: Colors.deepOrange)),
              ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in selected)
                  () {
                    final cat = RegistrationRules.categorize(c, a.student, a.all);
                    return Tag('${c.code} • ${c.ects} AKTS',
                        color: categoryColor(cat), icon: categoryIcon(cat));
                  }(),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: onApprove,
                  icon: const Icon(Icons.check),
                  label: const Text('Onayla'),
                ),
                OutlinedButton.icon(
                  onPressed: onReturn,
                  icon: const Icon(Icons.undo),
                  label: const Text('Öğrenciye geri gönder'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdviseeCard extends StatelessWidget {
  const _AdviseeCard({
    required this.advisee,
    required this.data,
    required this.onNote,
    required this.onMessage,
    required this.onTranscript,
    required this.onRevoke,
  });

  final _Advisee advisee;
  final _Data data;
  final VoidCallback onNote;
  final VoidCallback onMessage;
  final VoidCallback onTranscript;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final a = advisee;
    final courses = data.courses;
    final active = a.current.where((e) => e.status.isActive).toList();
    final ects = active.fold<int>(0, (s, e) => s + (courses[e.courseId]?.ects ?? 0));
    final risky = active.where((e) {
      final c = courses[e.courseId];
      if (c == null) return false;
      return (a.absences[c.id] ?? 0) >= Helpers.maxAbsenceFor(c.practical);
    }).toList();
    final color = stageColor(a.reg.stage);
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Text(a.student.initials, style: TextStyle(color: color)),
        ),
        title: Text('${a.student.studentNo} ${a.student.name}'),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              Tag(a.reg.stage.label, color: color),
              Tag('${a.student.classYear}. sınıf', color: Colors.indigo),
              Tag('GANO ${a.gano.toStringAsFixed(2)}',
                  color: a.gano < 2 ? Colors.red : Colors.teal),
              Tag('${a.progress.completedEcts}/${GraduationCheck.requiredEcts} AKTS',
                  color: Colors.blueGrey),
              if (a.student.status != StudentStatus.aktif)
                Tag(a.student.status.label, color: Colors.brown),
              if (a.progress.failedCodes.isNotEmpty)
                Tag('Alttan: ${a.progress.failedCodes.join(', ')}', color: Colors.red),
              if (risky.isNotEmpty)
                Tag('Devamsızlık riski: ${risky.length}',
                    color: Colors.deepOrange, icon: Icons.warning_amber),
            ],
          ),
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Bu dönem: ${active.length} ders, $ects AKTS', style: textTheme.titleSmall),
          for (final e in a.current)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(courses[e.courseId]?.fullName ?? e.courseId),
              subtitle: Text('Devamsızlık: ${a.absences[e.courseId] ?? 0}'),
              trailing: Tag(
                e.status.label,
                color: e.status.isActive
                    ? Colors.green
                    : e.status.isPending || e.status == EnrollmentStatus.birakTalebi
                        ? Colors.orange
                        : Colors.grey,
              ),
            ),
          const Divider(),
          Text('Danışman notları', style: textTheme.titleSmall),
          if (a.notes.isEmpty) const Text('Not yok.'),
          for (final n in a.notes)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• ${Helpers.formatDateTime(n.createdAt)} — ${n.text}'),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: onTranscript,
                icon: const Icon(Icons.description_outlined),
                label: const Text('Transkript'),
              ),
              OutlinedButton.icon(
                onPressed: onMessage,
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Mesaj'),
              ),
              OutlinedButton.icon(
                onPressed: onNote,
                icon: const Icon(Icons.note_add_outlined),
                label: const Text('Not ekle'),
              ),
              if (onRevoke != null)
                OutlinedButton.icon(
                  onPressed: onRevoke,
                  icon: const Icon(Icons.undo),
                  label: const Text('Onayı kaldır'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
