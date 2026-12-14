import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../teacher/grade_requests.dart';

/// Dilekçe / başvuru işlemleri (ÜBYS "Başvurular").
///
/// * **Öğrenci**: kayıt dondurma, mazeret sınavı, sınav notuna itiraz.
/// * **Akademisyen**: derslerine gelen itirazları inceler ("maddi hata var /
///   yok"), kendi not düzeltme taleplerini izler.
/// * **Öğrenci İşleri**: Yönetim Kurulu kararını işler (kabul / ret + karar
///   açıklaması). Kabul edilen başvurunun sonucu otomatik uygulanır.
class PetitionsPage extends StatefulWidget {
  const PetitionsPage({super.key, required this.user});

  final User user;

  @override
  State<PetitionsPage> createState() => _PetitionsPageState();
}

class _Data {
  final List<Petition> petitions;
  final Map<String, Course> courses;
  final Map<String, User> users;
  final Map<String, GradingScheme> schemes;
  _Data(this.petitions, this.courses, this.users, this.schemes);

  String courseLabel(String? id) => id == null ? '' : (courses[id]?.fullName ?? id);
  String component(Petition p) =>
      p.componentId == null || p.courseId == null
          ? ''
          : componentName(
              schemes[p.courseId] ?? GradingScheme.defaults(p.courseId!), p.componentId);
}

class _PetitionsPageState extends State<PetitionsPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<_Data> _future = _load();
  bool _onlyOpen = true;

  User get _me => widget.user;

  Future<_Data> _load() async {
    final petitions = await _service.getPetitions();
    final courses = await _service.courseMap();
    final users = await _service.userMap();
    final schemes = <String, GradingScheme>{};
    for (final id in petitions.map((p) => p.courseId).whereType<String>().toSet()) {
      schemes[id] = await _service.getGradingScheme(id);
    }
    return _Data(petitions, courses, users, schemes);
  }

  void _reload() => setState(() => _future = _load());

  Future<void> _newPetition(PetitionType type) async {
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => _NewPetitionDialog(user: _me, type: type),
    );
    if (done == true && mounted) {
      showMessage(context, '${type.label} başvurunuz alındı.');
      _reload();
    }
  }

  Future<void> _review(Petition p, _Data data) async {
    final enrollment = (await _service.getEnrollments(courseId: p.courseId))
        .where((e) => e.studentId == p.studentId && e.status.isActive)
        .firstOrNull;
    if (!mounted) return;
    final student = data.users[p.studentId];
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => ObjectionReviewDialog(
        petition: p,
        studentName: '${student?.studentNo ?? ''} ${student?.name ?? p.requesterName}',
        courseLabel: data.courseLabel(p.courseId),
        componentLabel: data.component(p),
        currentScore: enrollment?.scores[p.componentId] ?? '—',
      ),
    );
    if (done == true && mounted) {
      showMessage(context, 'İnceleme sonucu Öğrenci İşleri\'ne iletildi.');
      _reload();
    }
  }

  Future<void> _decide(Petition p, bool approve) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => _DecisionDialog(approve: approve, petition: p),
    );
    if (note == null || !mounted) return;
    final ok = await runGuarded(
      context,
      () => _service.decidePetition(p.id, approve: approve, note: note),
      success: approve ? 'Karar işlendi: kabul.' : 'Karar işlendi: ret.',
    );
    if (ok) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_Data>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final data = snapshot.requireData;
        final role = _me.role;
        var list = data.petitions;
        if (_onlyOpen) list = list.where((p) => p.status.isOpen).toList();

        final List<Widget> header = switch (role) {
          UserRole.ogrenci => [
              const NoticeBanner(
                icon: Icons.info_outline,
                text: 'Mazeret sınavı: sınav haftasını izleyen bir hafta içinde • '
                    'Not itirazı: ilanı izleyen 3 iş günü içinde (yalnızca maddi '
                    'hata) • Kayıt dondurma: yarıyılın ilk iki haftası, en çok '
                    '4 yarıyıl. Kararı Yönetim Kurulu verir.',
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (type, icon) in const [
                    (PetitionType.mazeret, Icons.healing_outlined),
                    (PetitionType.notItiraz, Icons.report_outlined),
                    (PetitionType.kayitDondurma, Icons.pause_circle_outline),
                  ])
                    FilledButton.tonalIcon(
                      onPressed: () => _newPetition(type),
                      icon: Icon(icon),
                      label: Text(type.label),
                    ),
                ],
              ),
            ],
          UserRole.hoca => [
              const NoticeBanner(
                icon: Icons.info_outline,
                text: 'Derslerinize gelen not itirazlarını inceleyip "maddi hata '
                    'var / yok" sonucunu bildirin. Nihai kararı Yönetim Kurulu '
                    'verir; kabul edilirse not otomatik düzeltilir.',
              ),
            ],
          UserRole.sekreter => [
              NoticeBanner(
                icon: Icons.gavel_outlined,
                text: '${data.petitions.where((p) => p.status == PetitionStatus.beklemede).length} '
                    'başvuru Yönetim Kurulu kararı bekliyor. Kabul edilen kayıt '
                    'dondurma, mazeret ve not düzeltmeleri sisteme otomatik işlenir.',
              ),
            ],
        };

        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: PageBody(
            children: [
              ...header,
              SectionHeader(
                role == UserRole.ogrenci ? 'Başvurularım' : 'Başvurular',
                icon: Icons.inbox_outlined,
                trailing: FilterChip(
                  label: const Text('Yalnızca açık'),
                  selected: _onlyOpen,
                  onSelected: (v) => setState(() => _onlyOpen = v),
                ),
              ),
              if (list.isEmpty)
                const EmptyState(
                  icon: Icons.inbox_outlined,
                  message: 'Gösterilecek başvuru yok.',
                ),
              for (final p in list)
                _PetitionCard(
                  petition: p,
                  data: data,
                  actions: [
                    if (role == UserRole.hoca &&
                        p.type == PetitionType.notItiraz &&
                        p.status == PetitionStatus.hocaInceliyor &&
                        data.courses[p.courseId]?.teacherId == _me.id)
                      FilledButton.icon(
                        onPressed: () => _review(p, data),
                        icon: const Icon(Icons.rate_review_outlined),
                        label: const Text('İncele'),
                      ),
                    if (role == UserRole.sekreter &&
                        p.status == PetitionStatus.beklemede) ...[
                      OutlinedButton.icon(
                        onPressed: () => _decide(p, false),
                        icon: const Icon(Icons.close),
                        label: const Text('Reddet'),
                      ),
                      FilledButton.icon(
                        onPressed: () => _decide(p, true),
                        icon: const Icon(Icons.check),
                        label: const Text('Kabul et'),
                      ),
                    ],
                  ],
                ),
            ],
          ),
        );
      },
    );
  }
}

Color petitionStatusColor(PetitionStatus s) => switch (s) {
      PetitionStatus.hocaInceliyor => Colors.deepOrange,
      PetitionStatus.beklemede => Colors.amber.shade800,
      PetitionStatus.onaylandi => Colors.green,
      PetitionStatus.reddedildi => Colors.red,
    };

class _PetitionCard extends StatelessWidget {
  const _PetitionCard({required this.petition, required this.data, required this.actions});

  final Petition petition;
  final _Data data;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final p = petition;
    final textTheme = Theme.of(context).textTheme;
    final student = data.users[p.studentId];
    final color = petitionStatusColor(p.status);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 6, color: color),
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
                        Text(p.type.label,
                            style: textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                        Tag(p.status.label, color: color),
                        Text(Helpers.formatDateTime(p.createdAt), style: textTheme.bodySmall),
                      ],
                    ),
                    const SizedBox(height: 6),
                    InfoRow(Icons.person_outline,
                        '${student?.studentNo ?? ''} ${student?.name ?? ''}'
                        '${p.requesterId != p.studentId ? '  •  Talep eden: ${p.requesterName}' : ''}'),
                    if (p.courseId != null)
                      InfoRow(Icons.menu_book_outlined,
                          '${data.courseLabel(p.courseId)}'
                          '${p.componentId == null ? '' : ' • ${data.component(p)}'}'),
                    if (p.type == PetitionType.kayitDondurma)
                      InfoRow(Icons.pause_circle_outline,
                          '${p.semesters} yarıyıl${p.category == 'sonradan' ? ' • gerekçe sonradan ortaya çıktı' : ''}'),
                    if (p.type == PetitionType.mazeret && p.category.isNotEmpty)
                      InfoRow(Icons.healing_outlined, mazeretReasons[p.category] ?? p.category),
                    if (p.oldValue != null || p.newValue != null)
                      InfoRow(Icons.swap_horiz,
                          'Not: ${p.oldValue ?? '?'} » ${p.newValue ?? '(değişiklik yok)'}'),
                    const SizedBox(height: 4),
                    Text(p.reason),
                    if (p.attachment != null && p.attachment!.isNotEmpty)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () => showDialog<void>(
                            context: context,
                            builder: (ctx) => Dialog(
                              child: InteractiveViewer(
                                child: Image.memory(base64Decode(p.attachment!)),
                              ),
                            ),
                          ),
                          icon: const Icon(Icons.attach_file),
                          label: const Text('Eki görüntüle'),
                        ),
                      ),
                    if (p.teacherNote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('Öğretim elemanı: ${p.teacherNote}',
                            style: const TextStyle(fontStyle: FontStyle.italic)),
                      ),
                    if (p.decisionNote.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Karar: ${p.decisionNote}'
                          '${p.decidedBy == null ? '' : ' — ${p.decidedBy}'}'
                          '${p.decidedAt == null ? '' : ', ${Helpers.formatDateTime(p.decidedAt!)}'}',
                          style: TextStyle(color: color, fontWeight: FontWeight.w600),
                        ),
                      ),
                    if (actions.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          spacing: 8,
                          runSpacing: 8,
                          children: actions,
                        ),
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

/// Yönetim Kurulu kararının işlenmesi: karar açıklaması zorunludur.
class _DecisionDialog extends StatefulWidget {
  const _DecisionDialog({required this.approve, required this.petition});

  final bool approve;
  final Petition petition;

  @override
  State<_DecisionDialog> createState() => _DecisionDialogState();
}

class _DecisionDialogState extends State<_DecisionDialog> {
  late final _note = TextEditingController(
    text: 'FYK ${DateTime.now().year}/__ sayılı karar: ',
  );
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.petition;
    final effect = !widget.approve
        ? 'Başvuru reddedilecek ve öğrenciye bildirilecek.'
        : switch (p.type) {
            PetitionType.kayitDondurma =>
              'Öğrencinin durumu "Kayıt donduruldu" olacak ve bu dönemki ders '
                  'kayıtları kapatılacak.',
            PetitionType.mazeret =>
              'Öğretim elemanı bu sınav için mazeret notu girebilecek.',
            PetitionType.notItiraz => p.newValue == null
                ? 'Öğretim elemanı maddi hata bulmadı; itiraz reddedilmiş sayılır.'
                : 'Not ${p.oldValue ?? ''} » ${p.newValue} olarak düzeltilecek.',
            PetitionType.notDuzeltme =>
              'Not ${p.oldValue ?? ''} » ${p.newValue} olarak düzeltilecek.',
          };
    return AlertDialog(
      title: Text(widget.approve ? 'Kabul kararı' : 'Ret kararı'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(effect),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Karar açıklaması / karar numarası',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(
          onPressed: () {
            final text = _note.text.trim();
            if (text.length < 5) {
              setState(() => _error = 'Karar açıklaması yazınız.');
              return;
            }
            Navigator.pop(context, text);
          },
          child: const Text('Kararı işle'),
        ),
      ],
    );
  }
}

/// Öğrencinin yeni başvurusu.
class _NewPetitionDialog extends StatefulWidget {
  const _NewPetitionDialog({required this.user, required this.type});

  final User user;
  final PetitionType type;

  @override
  State<_NewPetitionDialog> createState() => _NewPetitionDialogState();
}

class _NewPetitionDialogState extends State<_NewPetitionDialog> {
  late final IDataService _service = context.read<IDataService>();
  final _reason = TextEditingController();
  List<(Course, Enrollment, GradingScheme)> _courses = [];
  String? _courseId;
  String? _componentId;
  String _category = '';
  String _freezeCause = 'Sağlık';
  int _semesters = 1;
  bool _late = false;
  String? _attachment;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadCourses();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadCourses() async {
    final settings = await _service.getSettings();
    final courses = await _service.courseMap();
    final list = <(Course, Enrollment, GradingScheme)>[];
    for (final e in await _service.getEnrollments(studentId: widget.user.id)) {
      final c = courses[e.courseId];
      if (c == null || e.term != settings.term || !e.status.isActive) continue;
      list.add((c, e, await _service.getGradingScheme(c.id)));
    }
    list.sort((a, b) => a.$1.code.compareTo(b.$1.code));
    if (mounted) {
      setState(() {
        _courses = list;
        _loading = false;
      });
    }
  }

  (Course, Enrollment, GradingScheme)? get _selected =>
      _courses.where((c) => c.$1.id == _courseId).firstOrNull;

  /// Seçilebilecek sınavlar: (id, ad, seçilebilir mi, açıklama).
  List<(String, String, bool, String)> get _components {
    final sel = _selected;
    if (sel == null) return const [];
    final (_, e, scheme) = sel;
    final out = <(String, String, bool, String)>[];
    if (widget.type == PetitionType.mazeret) {
      for (final c in scheme.components) {
        if (c.type == 'final') continue;
        final score = e.scores[c.id] ?? '';
        final ok = score.isEmpty || score == GradeCalculator.absentMark;
        out.add((c.id, c.name, ok, ok ? 'girmedi' : 'notunuz: $score'));
      }
    } else {
      for (final c in [
        ...scheme.components,
        if (scheme.publishedComponents.containsKey(GradingScheme.butunlemeId))
          GradeComponent(id: GradingScheme.butunlemeId, type: 'final', name: 'Bütünleme', weight: 0),
      ]) {
        final at = scheme.publishedComponents[c.id] ??
            (scheme.published ? scheme.publishedAt : null);
        if (at == null) continue;
        final limit = Helpers.addBusinessDays(DateTime.parse(at), 3);
        final ok = !DateTime.now().isAfter(limit);
        out.add((
          c.id,
          c.name,
          ok,
          '${e.scores[c.id] ?? '—'} • son gün ${Helpers.formatDate(limit)}',
        ));
      }
    }
    return out;
  }

  Future<void> _pickAttachment() async {
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 70,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _attachment = base64Encode(bytes));
    } catch (e) {
      if (mounted) showMessage(context, 'Belge alınamadı: $e', error: true);
    }
  }

  Future<void> _send() async {
    final type = widget.type;
    final sel = _selected;
    if (type != PetitionType.kayitDondurma && (sel == null || _componentId == null)) {
      return setState(() => _error = 'Ders ve sınav seçiniz.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final reason = type == PetitionType.kayitDondurma
        ? '[$_freezeCause] ${_reason.text.trim()}'
        : _reason.text.trim();
    try {
      final error = await _service.submitPetition(Petition(
        id: Helpers.newId('pet'),
        type: type,
        studentId: widget.user.id,
        requesterId: widget.user.id,
        requesterName: widget.user.name,
        courseId: sel?.$1.id,
        componentId: _componentId,
        oldValue: sel == null || _componentId == null ? null : sel.$2.scores[_componentId],
        category: type == PetitionType.kayitDondurma ? (_late ? 'sonradan' : '') : _category,
        semesters: type == PetitionType.kayitDondurma ? _semesters : 0,
        reason: reason,
        attachment: _attachment,
      ));
      if (!mounted) return;
      if (error != null) {
        setState(() {
          _error = error;
          _busy = false;
        });
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final type = widget.type;
    final components = _components;
    return AlertDialog(
      title: Text(type.label),
      content: SizedBox(
        width: 460,
        child: _loading
            ? const SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (type == PetitionType.kayitDondurma) ...[
                      LabeledDropdown<String>(
                        label: 'Gerekçe',
                        icon: Icons.help_outline,
                        value: _freezeCause,
                        items: [
                          for (final c in const [
                            'Sağlık',
                            'Askerlik',
                            'Maddi',
                            'Ailevi',
                            'Yurt içi / yurt dışı eğitim',
                          ])
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) => setState(() => _freezeCause = v ?? _freezeCause),
                      ),
                      const SizedBox(height: 10),
                      SegmentedButton<int>(
                        segments: const [
                          ButtonSegment(value: 1, label: Text('1 yarıyıl')),
                          ButtonSegment(value: 2, label: Text('2 yarıyıl')),
                        ],
                        selected: {_semesters},
                        onSelectionChanged: (s) => setState(() => _semesters = s.first),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _late,
                        onChanged: (v) => setState(() => _late = v ?? false),
                        title: const Text('Gerekçe yarıyılın ilk iki haftasından '
                            'sonra ortaya çıktı'),
                      ),
                    ] else ...[
                      LabeledDropdown<String>(
                        label: 'Ders',
                        icon: Icons.menu_book_outlined,
                        value: _courseId,
                        items: [
                          for (final (c, _, _) in _courses)
                            DropdownMenuItem(
                              value: c.id,
                              child: Text(c.fullName, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _courseId = v;
                          _componentId = null;
                        }),
                      ),
                      const SizedBox(height: 10),
                      LabeledDropdown<String>(
                        label: 'Sınav',
                        icon: Icons.assignment_outlined,
                        value: _componentId,
                        items: [
                          for (final (id, name, ok, info) in components)
                            DropdownMenuItem(
                              value: id,
                              enabled: ok,
                              child: Text('$name ($info)',
                                  overflow: TextOverflow.ellipsis,
                                  style: ok ? null : const TextStyle(color: Colors.grey)),
                            ),
                        ],
                        onChanged: (v) => setState(() => _componentId = v),
                      ),
                      if (_courseId != null && components.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(type == PetitionType.notItiraz
                              ? 'Bu derste ilan edilmiş sınav notu yok.'
                              : 'Bu derste mazeret başvurusu yapılabilecek sınav yok.'),
                        ),
                      if (type == PetitionType.mazeret) ...[
                        const SizedBox(height: 10),
                        LabeledDropdown<String>(
                          label: 'Mazeret türü',
                          icon: Icons.healing_outlined,
                          value: _category.isEmpty ? null : _category,
                          items: [
                            for (final r in mazeretReasons.entries)
                              DropdownMenuItem(
                                value: r.key,
                                child: Text(r.value, overflow: TextOverflow.ellipsis),
                              ),
                          ],
                          onChanged: (v) => setState(() => _category = v ?? ''),
                        ),
                      ],
                    ],
                    const SizedBox(height: 10),
                    TextField(
                      controller: _reason,
                      maxLines: 3,
                      maxLength: 1000,
                      decoration: InputDecoration(
                        labelText: type == PetitionType.notItiraz
                            ? 'İtiraz gerekçesi (maddi hata)'
                            : 'Açıklama',
                      ),
                    ),
                    if (type != PetitionType.notItiraz)
                      Row(
                        children: [
                          OutlinedButton.icon(
                            onPressed: _pickAttachment,
                            icon: const Icon(Icons.attach_file),
                            label: Text(_attachment == null
                                ? 'Belge / rapor ekle'
                                : 'Belge eklendi'),
                          ),
                          if (_attachment != null)
                            IconButton(
                              tooltip: 'Belgeyi kaldır',
                              onPressed: () => setState(() => _attachment = null),
                              icon: const Icon(Icons.close),
                            ),
                        ],
                      ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(_error!,
                            style: TextStyle(color: Theme.of(context).colorScheme.error)),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton.icon(
          onPressed: _busy || _loading ? null : _send,
          icon: const Icon(Icons.send),
          label: const Text('Başvur'),
        ),
      ],
    );
  }
}
