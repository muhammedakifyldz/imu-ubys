import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/role_shell.dart';

/// Öğrenci İşleri'nin "gelen kutusu": öğrencilerin tüm talepleri tek yerde.
///
/// * **Talepler:** staj, ÇAP / yandal, Erasmus başvuruları ve belge talepleri
///   (Öğrenci İşleri sonuçlandırır).
/// * **Dilekçeler:** mazeret, not itirazı, not düzeltme, kayıt dondurma
///   (karar "Başvurular (Yönetim Kurulu)" sayfasında verilir).
/// * **Ders kaydı:** danışman onayı bekleyen kayıtlanmalar ve ekle-bırak
///   talepleri (karar danışmanındır; burada izlenir).
class StudentRequestsPage extends StatefulWidget {
  const StudentRequestsPage({super.key});

  @override
  State<StudentRequestsPage> createState() => _StudentRequestsPageState();
}

class _Data {
  _Data(
    this.requests,
    this.petitions,
    this.registrations,
    this.pendingCourses,
    this.users,
    this.courses,
  );

  final List<StudentRequest> requests;
  final List<Petition> petitions;
  final List<TermRegistration> registrations;
  final List<Enrollment> pendingCourses;
  final Map<String, User> users;
  final Map<String, Course> courses;

  String who(String id) {
    final u = users[id];
    return u == null ? id : '${u.studentNo ?? ''} ${u.name}'.trim();
  }
}

class _StudentRequestsPageState extends State<StudentRequestsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();
  bool _openOnly = true;
  String _kind = '';

  Future<_Data> _load() async {
    final enrollments = await _service.getEnrollments();
    return _Data(
      await _service.getStudentRequests(),
      await _service.getPetitions(),
      await _service.getRegistrations(),
      enrollments
          .where(
            (e) =>
                e.status.isPending || e.status == EnrollmentStatus.birakTalebi,
          )
          .toList(),
      {for (final u in await _service.getUsers()) u.id: u},
      {for (final c in await _service.getCourses()) c.id: c},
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
        final openRequests = data.requests.where((r) => r.status.isOpen).length;
        final openPetitions = data.petitions
            .where((p) => p.status.isOpen)
            .length;
        final waitingRegs = data.registrations
            .where((r) => r.stage == RegistrationStage.danismanOnayinda)
            .length;
        return DefaultTabController(
          length: 3,
          child: Column(
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'Talepler ($openRequests)'),
                  Tab(text: 'Dilekçeler ($openPetitions)'),
                  Tab(
                    text:
                        'Ders kaydı (${waitingRegs + data.pendingCourses.length})',
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _requestsTab(data),
                    _petitionsTab(data),
                    _registrationTab(data),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _filters(List<(String, String)> kinds) => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      FilterChip(
        label: const Text('Yalnızca açık olanlar'),
        selected: _openOnly,
        onSelected: (v) => setState(() => _openOnly = v),
      ),
      for (final k in kinds)
        ChoiceChip(
          label: Text(k.$2),
          selected: _kind == k.$1,
          onSelected: (_) => setState(() => _kind = k.$1),
        ),
    ],
  );

  // ------------------------------------------------------------------

  Widget _requestsTab(_Data data) {
    final list = data.requests
        .where((r) => !_openOnly || r.status.isOpen)
        .where((r) => _kind.isEmpty || r.kind == _kind)
        .toList();
    return PageBody(
      maxWidth: 860,
      children: [
        _filters([
          ('', 'Tümü'),
          for (final k in StudentRequest.kinds.entries) (k.key, k.value),
        ]),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.inbox_outlined,
            message: 'Bekleyen talep yok.',
          ),
        for (final r in list)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${r.kindLabel}: ${r.subject}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Tag(r.status.label, color: _statusColor(r.status)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${data.who(r.studentId)} • '
                    '${Helpers.formatDate(DateTime.parse(r.createdAt))}',
                  ),
                  if (r.details.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(r.details),
                  ],
                  if (r.code != null) Text('Doğrulama kodu: ${r.code}'),
                  if (r.decidedBy != null)
                    Text(
                      'Karar: ${r.decidedBy}'
                      '${r.decisionNote.isEmpty ? '' : ' - ${r.decisionNote}'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (r.status.isOpen) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: () => _decide(r, approve: true),
                          icon: const Icon(Icons.check),
                          label: Text(
                            r.kind == 'belge' ? 'Belgeyi hazırla' : 'Onayla',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _decide(r, approve: false),
                          icon: const Icon(Icons.close),
                          label: const Text('Reddet'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  static Color _statusColor(RequestStatus s) => switch (s) {
    RequestStatus.beklemede => Colors.orange,
    RequestStatus.reddedildi => Colors.red,
    _ => Colors.green,
  };

  Future<void> _decide(StudentRequest r, {required bool approve}) async {
    final note = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve
              ? (r.kind == 'belge' ? 'Belgeyi hazırla' : 'Talebi onayla')
              : 'Talebi reddet',
        ),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: note,
            maxLines: 3,
            decoration: InputDecoration(
              labelText: approve ? 'Açıklama (isteğe bağlı)' : 'Ret gerekçesi',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Vazgeç'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Kaydet'),
          ),
        ],
      ),
    );
    final text = note.text;
    note.dispose();
    if (go != true || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.decideStudentRequest(r.id, approve: approve, note: text),
      success: 'Talep sonuçlandırıldı; öğrenciye bildirim gitti.',
    );
    if (ok) _reload();
  }

  // ------------------------------------------------------------------

  Widget _petitionsTab(_Data data) {
    final list =
        data.petitions.where((p) => !_openOnly || p.status.isOpen).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final shell = ShellScope.maybeOf(context);
    return PageBody(
      maxWidth: 860,
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: const Text('Dilekçeler Yönetim Kurulu kararıyla sonuçlanır'),
            subtitle: const Text(
              'Not itirazları önce dersin hocasına gider. '
              'Karar "Başvurular (Yönetim Kurulu)" sayfasında işlenir.',
            ),
            trailing: shell == null
                ? null
                : TextButton(
                    onPressed: () => shell.open('basvurular'),
                    child: const Text('Karar ver'),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        FilterChip(
          label: const Text('Yalnızca açık olanlar'),
          selected: _openOnly,
          onSelected: (v) => setState(() => _openOnly = v),
        ),
        const SizedBox(height: 8),
        if (list.isEmpty)
          const EmptyState(
            icon: Icons.inbox_outlined,
            message: 'Açık dilekçe yok.',
          ),
        for (final p in list)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              title: Text(p.type.label),
              subtitle: Text(
                [
                  data.who(p.studentId),
                  if (p.courseId != null)
                    data.courses[p.courseId]?.fullName ?? p.courseId!,
                  Helpers.formatDate(DateTime.parse(p.createdAt)),
                ].join('\n'),
              ),
              isThreeLine: true,
              trailing: Tag(
                p.status.label,
                color: p.status.isOpen
                    ? Colors.orange
                    : (p.status == PetitionStatus.onaylandi
                          ? Colors.green
                          : Colors.red),
              ),
            ),
          ),
      ],
    );
  }

  // ------------------------------------------------------------------

  Widget _registrationTab(_Data data) {
    final regs =
        data.registrations
            .where((r) => r.stage != RegistrationStage.onaylandi)
            .toList()
          ..sort((a, b) => a.stage.index.compareTo(b.stage.index));
    return PageBody(
      maxWidth: 860,
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('Kararı danışman verir'),
            subtitle: Text(
              'Ders kaydı ve ekle-bırak talepleri öğrencinin '
              'danışmanının onayına gider. Gerekirse "Ders & Danışman Atama" '
              'sayfasından re\'sen kayıt yapılabilir.',
            ),
          ),
        ),
        SectionHeader(
          'Kayıtlanma (${regs.length})',
          icon: Icons.how_to_reg_outlined,
        ),
        if (regs.isEmpty)
          const EmptyState(
            icon: Icons.done_all,
            message: 'Bekleyen kayıtlanma yok.',
          ),
        for (final r in regs)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              title: Text(data.who(r.studentId)),
              subtitle: Text(
                'Danışman: '
                '${data.users[data.users[r.studentId]?.advisorId]?.displayName ?? '-'}'
                '${r.note.isEmpty ? '' : '\nNot: ${r.note}'}',
              ),
              trailing: Tag(
                r.stage.label,
                color: r.stage == RegistrationStage.danismanOnayinda
                    ? Colors.orange
                    : const Color(0xFF007799),
              ),
            ),
          ),
        SectionHeader(
          'Ekle-bırak ve seçim (${data.pendingCourses.length})',
          icon: Icons.swap_horiz,
        ),
        if (data.pendingCourses.isEmpty)
          const EmptyState(
            icon: Icons.done_all,
            message: 'Bekleyen ders talebi yok.',
          ),
        for (final e in data.pendingCourses)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              title: Text(data.who(e.studentId)),
              subtitle: Text(data.courses[e.courseId]?.fullName ?? e.courseId),
              trailing: Tag(
                e.status.label.split(' - ').first,
                color: Colors.orange,
              ),
            ),
          ),
      ],
    );
  }
}
