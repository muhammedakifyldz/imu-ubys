import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import 'grade_requests.dart';
import 'letter_scale_dialog.dart';

/// Not girişi — ÜBYS akışı:
///
/// 1. **Değerlendirme planı** (Vize, Ödev, Proje, Quiz, Final ve yüzdeleri).
///    Yönetmelik: toplam %100, final %40-%60. İlk ilandan sonra plan kilitlenir.
/// 2. **Kaydet**: notlar kaydedilir ama öğrenci GÖRMEZ.
/// 3. **İlan et** (her sınav için ayrı): öğrenci görür, bildirim gider,
///    3 iş günlük itiraz süresi başlar. İlan edilen not artık tablodan
///    değiştirilemez; yalnızca "Not düzeltme talebi" (Yönetim Kurulu).
/// 4. **Sonuçlandır**: tüm notlar girilince harf notları ilan edilir.
/// 5. **Bütünleme**: bütünleme döneminde ayrı sütun; final yerine geçer.
///
/// Hangi sütuna ne zaman not girilebileceğini Öğrenci İşleri'nin açtığı not
/// giriş dönemi belirler (yıl içi / yarıyıl sonu / bütünleme / kapalı).
class GradebookPage extends StatefulWidget {
  const GradebookPage({super.key, required this.user});

  final User user;

  @override
  State<GradebookPage> createState() => _GradebookPageState();
}

class _GradebookPageState extends State<GradebookPage> {
  late final IDataService _service = context.read<IDataService>();

  List<Course> _courses = [];
  Course? _course;

  /// Düzenlenen plan (kaydedilmemiş değişiklikler burada).
  GradingScheme? _scheme;

  /// Veritabanındaki plan: ilan bilgisi buradan okunur.
  GradingScheme? _stored;
  SystemSettings? _settings;
  List<RosterEntry> _roster = [];
  Map<String, int> _absences = {};
  List<Petition> _petitions = [];
  final Map<String, TextEditingController> _ctrl = {};
  bool _loading = true;
  bool _dirty = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      _courses = await _service.getCourses(teacherId: widget.user.id);
      if (_courses.isEmpty) {
        setState(() => _loading = false);
        return;
      }
      await _openCourse(_courses.first);
    } catch (e) {
      setState(() => _error = describeError(e));
    }
  }

  Future<void> _openCourse(Course course) async {
    setState(() => _loading = true);
    try {
      final settings = await _service.getSettings();
      final stored = await _service.getGradingScheme(course.id);
      final roster = await _service.roster(course.id);
      final petitions = await _service.getPetitions(courseId: course.id);
      final absences = <String, int>{};
      for (final a in await _service.getAttendance(courseId: course.id)) {
        if (!a.isPresent) absences[a.studentId] = (absences[a.studentId] ?? 0) + 1;
      }
      for (final c in _ctrl.values) {
        c.dispose();
      }
      _ctrl.clear();
      if (!mounted) return;
      setState(() {
        _course = course;
        _settings = settings;
        _stored = stored;
        _scheme = stored.copy();
        _roster = roster;
        _absences = absences;
        _petitions = petitions;
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = describeError(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _changeCourse(Course c) async {
    if (_dirty) {
      final ok = await confirm(
        context,
        title: 'Kaydedilmemiş değişiklikler',
        message: 'Girdiğiniz notlar kaydedilmedi. Yine de ders değiştirilsin mi?',
        okText: 'Değiştir',
      );
      if (!ok) return;
    }
    await _openCourse(c);
  }

  // ------------------------------------------------------ Durum bilgisi
  GradeEntryPhase get _phase => _settings!.gradePhase;
  bool get _finalized => _stored!.published;

  /// İlk ilandan sonra bileşenler/yüzdeler değiştirilemez.
  bool get _planLocked => _stored!.published || _stored!.anyPublished;
  int get _maxAbsence => Helpers.maxAbsenceFor(_course!.practical);
  bool _isDz(String studentId) => (_absences[studentId] ?? 0) > _maxAbsence;

  bool get _showBut =>
      (_phase == GradeEntryPhase.butunleme && _finalized) ||
      _roster.any((r) => (r.enrollment.scores[GradingScheme.butunlemeId] ?? '').isNotEmpty);

  /// Tablodaki not sütunları: plan bileşenleri (+ bütünleme).
  List<(String, String, double?)> get _columns => [
        for (final c in _scheme!.components) (c.id, c.name, c.weight),
        if (_showBut) (GradingScheme.butunlemeId, 'Bütünleme', null),
      ];

  List<Petition> get _openObjections => _petitions
      .where((p) =>
          p.type == PetitionType.notItiraz && p.status == PetitionStatus.hocaInceliyor)
      .toList();

  TextEditingController _cell(Enrollment e, String componentId) {
    return _ctrl.putIfAbsent(
      '${e.id}|$componentId',
      () => TextEditingController(text: e.scores[componentId] ?? ''),
    );
  }

  Map<String, String> _scoresOf(Enrollment e) => {
        for (final col in _columns) col.$1: _cell(e, col.$1).text.trim().toUpperCase(),
      };

  GradeResult _resultOf(Enrollment e, [GradingScheme? scheme]) => GradeCalculator.evaluate(
        scheme ?? _scheme!,
        _scoresOf(e),
        absences: _absences[e.studentId] ?? 0,
        maxAbsence: _maxAbsence,
      );

  /// Bu hücreye şu an not girilebilir mi? (null = evet, değilse neden)
  /// Servisteki kuralın aynısıdır; ekran yalnızca kullanıcıyı önceden uyarır.
  String? _block(Enrollment e, String componentId) {
    final s = _stored!;
    final isBut = componentId == GradingScheme.butunlemeId;
    final comp = _scheme!.components.where((c) => c.id == componentId).firstOrNull;
    if (_phase == GradeEntryPhase.kapali) {
      return 'Not girişi Öğrenci İşleri tarafından kapatıldı.';
    }
    if ((isBut || comp?.type == 'final') && _isDz(e.studentId)) {
      return 'Devamsız (DZ): yarıyıl sonu ve bütünleme sınavına giremez.';
    }
    if (isBut) {
      if (_phase != GradeEntryPhase.butunleme) {
        return 'Bütünleme notu bütünleme döneminde girilir.';
      }
      if (!s.published) return 'Önce dersin sonuçlandırılması gerekir.';
      if (s.publishedComponents.containsKey(componentId)) {
        return 'Bütünleme notları ilan edildi.';
      }
      return null;
    }
    if (e.makeups.contains(componentId)) return null; // kabul edilmiş mazeret
    if (s.published) return 'Ders sonuçlandırıldı; notlar kilitli.';
    if (s.isPublished(componentId)) {
      return 'İlan edildi. Maddi hata için "Not düzeltme talebi" gönderin.';
    }
    if (_phase == GradeEntryPhase.butunleme) {
      return 'Bütünleme döneminde yalnızca bütünleme notu girilir.';
    }
    if (comp?.type == 'final') {
      if (_phase != GradeEntryPhase.donemSonu) {
        return 'Final notu yarıyıl sonu not giriş döneminde girilir.';
      }
      final waiting = _scheme!.components
          .where((c) => c.type != 'final' && !s.isPublished(c.id))
          .map((c) => c.name)
          .toList();
      if (waiting.isNotEmpty) {
        return 'Final için önce yıl içi notları ilan edin: ${waiting.join(', ')}';
      }
    }
    return null;
  }

  /// Sütun başlığında "İlan et" gösterilsin mi?
  bool _canPublish(String componentId) {
    final s = _stored!;
    if (s.publishedComponents.containsKey(componentId)) return false;
    if (componentId == GradingScheme.butunlemeId) {
      return _phase == GradeEntryPhase.butunleme && s.published;
    }
    if (s.published || _phase == GradeEntryPhase.kapali) return false;
    if (_phase == GradeEntryPhase.butunleme) return false;
    // Bileşen kaydedilmiş planda olmalı.
    final comp = s.components.where((c) => c.id == componentId).firstOrNull;
    if (comp == null) return false;
    if (comp.type == 'final') {
      return _phase == GradeEntryPhase.donemSonu &&
          s.components.every((c) => c.type == 'final' || s.isPublished(c.id));
    }
    return true;
  }

  // ------------------------------------------------ Değerlendirme planı
  Future<void> _addComponent(String type) async {
    final scheme = _scheme!;
    final existing = scheme.components.where((c) => c.type == type).length;
    final result = await showDialog<_ComponentDraft>(
      context: context,
      builder: (_) => _ComponentDialog(
        type: type,
        startIndex: existing + 1,
        allowCount: type == 'odev' || type == 'quiz',
      ),
    );
    if (result == null) return;
    setState(() {
      for (var i = 0; i < result.count; i++) {
        final n = existing + i + 1;
        var id = '$type$n';
        while (scheme.components.any((c) => c.id == id)) {
          id = '${id}_';
        }
        // Ödev/quiz ve ikinci vize gibi tekrar eden bileşenler numaralanır.
        final numbered = type == 'odev' || type == 'quiz' || n > 1;
        final name = numbered ? '${result.name} $n' : result.name;
        // Final hep en sonda dursun.
        final finalIndex = scheme.components.indexWhere((c) => c.type == 'final');
        final comp = GradeComponent(
          id: id,
          type: type,
          name: name,
          weight: result.weight,
        );
        if (type != 'final' && finalIndex >= 0) {
          scheme.components.insert(finalIndex, comp);
        } else {
          scheme.components.add(comp);
        }
      }
      _dirty = true;
    });
  }

  Future<void> _editComponent(GradeComponent comp) async {
    final result = await showDialog<_ComponentDraft>(
      context: context,
      builder: (_) => _ComponentDialog(
        type: comp.type,
        startIndex: 1,
        allowCount: false,
        initial: comp,
      ),
    );
    if (result == null) return;
    setState(() {
      if (result.delete) {
        _scheme!.components.remove(comp);
      } else {
        comp
          ..name = result.name
          ..weight = result.weight;
      }
      _dirty = true;
    });
  }

  Future<void> _editScale() async {
    final updated = await showDialog<GradingScheme>(
      context: context,
      builder: (_) => LetterScaleDialog(
        scheme: _scheme!.copy(),
        preview: (s) {
          final counts = <String, int>{};
          for (final r in _roster) {
            final letter = _resultOf(r.enrollment, s).letter;
            if (letter != null) counts[letter] = (counts[letter] ?? 0) + 1;
          }
          return counts;
        },
      ),
    );
    if (updated == null) return;
    setState(() {
      _scheme!
        ..scale = updated.scale
        ..finalMin = updated.finalMin
        ..averageMin = updated.averageMin;
      _dirty = true;
    });
  }

  // ------------------------------------------------------------ Kaydet
  Future<void> _save() async {
    final scheme = _scheme!;
    final problem =
        scheme.validate(enforceFinalWeight: _settings!.enforceFinalWeight);
    if (problem != null) {
      showMessage(context, problem, error: true);
      return;
    }
    final invalid = _ctrl.values
        .where((c) => !GradeCalculator.isValidInput(c.text))
        .length;
    if (invalid > 0) {
      showMessage(context, '$invalid hücrede geçersiz değer var (0-100 veya G).',
          error: true);
      return;
    }
    setState(() => _saving = true);
    final ok = await runGuarded(context, () async {
      await _service.saveGradingScheme(scheme);
      await _service.saveScores(_course!.id, {
        for (final r in _roster) r.enrollment.id: _scoresOf(r.enrollment),
      });
    }, success: 'Kaydedildi. Notlar ilan edilene kadar öğrenciler göremez.');
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) await _openCourse(_course!);
  }

  Future<void> _publish(String componentId, String name) async {
    if (_dirty) {
      showMessage(context, 'Önce değişiklikleri kaydedin.', error: true);
      return;
    }
    final isFinal = _stored!.components
        .any((c) => c.id == componentId && c.type == 'final');
    final empty = _roster.where((r) {
      if (componentId == GradingScheme.butunlemeId) return false;
      if (isFinal && _isDz(r.student.id)) return false;
      return (r.enrollment.scores[componentId] ?? '').isEmpty;
    }).length;
    if (empty > 0) {
      showMessage(
        context,
        '$empty öğrencinin $name notu boş. Sınava girmeyenler için "G" yazıp kaydedin.',
        error: true,
      );
      return;
    }
    final ok = await confirm(
      context,
      title: '$name notlarını ilan et',
      message: 'Notlar öğrencilere açılacak ve bildirim gidecek. İlanı izleyen '
          '3 iş günü içinde öğrenciler itiraz edebilir.\n\nİlandan sonra not '
          'tablodan değiştirilemez; maddi hata için Öğrenci İşleri\'ne '
          '"Not düzeltme talebi" gönderilir.',
      okText: 'İlan et',
    );
    if (!ok || !mounted) return;
    final done = await runGuarded(
      context,
      () => _service.publishComponent(_course!.id, componentId),
      success: '$name notları ilan edildi.',
    );
    if (done && mounted) await _openCourse(_course!);
  }

  Future<void> _finalize() async {
    if (_dirty) {
      showMessage(context, 'Önce değişiklikleri kaydedin.', error: true);
      return;
    }
    final missing =
        _roster.where((r) => _resultOf(r.enrollment).letter == null).length;
    if (missing > 0) {
      showMessage(context, '$missing öğrencinin notu eksik; sonuçlandırılamaz.',
          error: true);
      return;
    }
    final counts = <String, int>{};
    for (final r in _roster) {
      final l = _resultOf(r.enrollment).letter!;
      counts[l] = (counts[l] ?? 0) + 1;
    }
    final summary = (counts.entries.toList()..sort((a, b) => a.key.compareTo(b.key)))
        .map((e) => '${e.key}: ${e.value}')
        .join('  ');
    final ok = await confirm(
      context,
      title: 'Dersi sonuçlandır',
      message: 'Harf notları ilan edilecek ve ders kilitlenecek.\n\n$summary',
      okText: 'Sonuçlandır',
    );
    if (!ok || !mounted) return;
    final done = await runGuarded(
      context,
      () => _service.finalizeGrades(_course!.id),
      success: 'Başarı notları ilan edildi.',
    );
    if (done && mounted) await _openCourse(_course!);
  }

  Future<void> _requestCorrection({String? studentId, String? componentId}) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => CorrectionRequestDialog(
        teacher: widget.user,
        course: _course!,
        scheme: _stored!,
        roster: _roster,
        studentId: studentId,
        componentId: componentId,
      ),
    );
    if (sent == true && mounted) {
      showMessage(context, 'Düzeltme talebi Öğrenci İşleri\'ne gönderildi.');
      await _openCourse(_course!);
    }
  }

  Future<void> _reviewObjection(Petition p) async {
    final entry = _roster.where((r) => r.student.id == p.studentId).firstOrNull;
    final done = await showDialog<bool>(
      context: context,
      builder: (_) => ObjectionReviewDialog(
        petition: p,
        studentName: entry == null
            ? p.requesterName
            : '${entry.student.studentNo} ${entry.student.name}',
        courseLabel: _course!.code,
        componentLabel: componentName(_stored!, p.componentId),
        currentScore: entry?.enrollment.scores[p.componentId] ?? '—',
      ),
    );
    if (done == true && mounted) {
      showMessage(context, 'İnceleme sonucu Öğrenci İşleri\'ne iletildi.');
      await _openCourse(_course!);
    }
  }

  Future<void> _copyCsv() async {
    final cols = _columns;
    final lines = <String>[
      ['No', 'Ad Soyad', ...cols.map((c) => c.$2), 'Ortalama', 'Harf'].join(';'),
      for (final r in _roster) _csvRow(r, cols),
    ];
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (mounted) {
      showMessage(context, 'Not listesi panoya kopyalandı (Excel\'e yapıştırılabilir).');
    }
  }

  String _csvRow(RosterEntry r, List<(String, String, double?)> cols) {
    final res = _resultOf(r.enrollment);
    return [
      r.student.studentNo ?? '',
      r.student.name,
      for (final c in cols) _cell(r.enrollment, c.$1).text,
      res.average == null ? '' : Helpers.fmtScore(res.average),
      res.letter ?? '',
    ].join(';');
  }

  // ------------------------------------------------------------- Arayüz
  @override
  Widget build(BuildContext context) {
    if (_error != null) return ErrorView(message: _error!);
    if (_loading && _course == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_courses.isEmpty) {
      return const EmptyState(
        icon: Icons.menu_book_outlined,
        message: 'Size atanmış ders bulunmuyor.',
      );
    }
    final scheme = _scheme!;
    final narrow = MediaQuery.sizeOf(context).width < 600;
    final objections = _openObjections;
    final pendingCorrections = _petitions
        .where((p) => p.type == PetitionType.notDuzeltme && p.status.isOpen)
        .length;
    final planProblem =
        scheme.validate(enforceFinalWeight: _settings!.enforceFinalWeight);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: CourseSelector(
                  courses: _courses,
                  selected: _course!,
                  onChanged: _changeCourse,
                ),
              ),
              const SizedBox(width: 8),
              // Sağ üst: harf aralıkları (çan) ve baraj ayarları.
              if (narrow)
                IconButton.filledTonal(
                  tooltip: 'Harf aralıkları',
                  onPressed: _finalized ? null : _editScale,
                  icon: const Icon(Icons.tune),
                )
              else
                FilledButton.tonalIcon(
                  onPressed: _finalized ? null : _editScale,
                  icon: const Icon(Icons.tune),
                  label: const Text('Harf aralıkları'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Column(
            children: [
              _PhaseBanner(phase: _phase, finalized: _finalized, course: _course!),
              if (objections.isNotEmpty)
                NoticeBanner(
                  icon: Icons.report_outlined,
                  color: Colors.deepOrange,
                  text: '${objections.length} not itirazı incelemenizi bekliyor.',
                  action: TextButton(
                    onPressed: () => _reviewObjection(objections.first),
                    child: const Text('İncele'),
                  ),
                ),
              if (pendingCorrections > 0)
                NoticeBanner(
                  icon: Icons.hourglass_top,
                  color: Colors.blueGrey,
                  text: '$pendingCorrections not düzeltme talebi Yönetim '
                      'Kurulu kararını bekliyor.',
                ),
            ],
          ),
        ),
        _PlanBar(
          scheme: scheme,
          locked: _planLocked,
          problem: planProblem,
          onAdd: _addComponent,
          onEdit: _editComponent,
        ),
        _ActionBar(
          scheme: _stored!,
          dirty: _dirty,
          saving: _saving,
          canFinalize: _phase == GradeEntryPhase.donemSonu && !_finalized,
          onSave: _save,
          onFinalize: _finalize,
          onCorrection: _stored!.anyPublished || _finalized
              ? () => _requestCorrection()
              : null,
          onCopy: _copyCsv,
        ),
        const Divider(height: 1),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _roster.isEmpty
                  ? const EmptyState(
                      icon: Icons.people_outline,
                      message: 'Bu derse kayıtlı öğrenci yok.',
                    )
                  : _table(context),
        ),
      ],
    );
  }

  static const double _noW = 92;
  static const double _nameW = 170;
  static const double _cellW = 84;
  static const double _avgW = 64;
  static const double _letterW = 64;

  Widget _publishState(BuildContext context, (String, String, double?) col) {
    final (id, name, weight) = col;
    final textTheme = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final at = _stored!.publishedComponents[id] ??
        (_stored!.published && id != GradingScheme.butunlemeId
            ? _stored!.publishedAt
            : null);
    final small = textTheme.labelSmall;
    final weightText = weight == null ? 'final yerine' : '%${Helpers.fmtScore(weight)}';
    if (at != null) {
      return Tooltip(
        message: 'İlan: ${Helpers.formatDateTime(at)}',
        child: Text('$weightText • ilan edildi',
            style: small?.copyWith(color: Colors.green.shade700)),
      );
    }
    if (_canPublish(id)) {
      return SizedBox(
        height: 24,
        child: TextButton(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            visualDensity: VisualDensity.compact,
          ),
          onPressed: () => _publish(id, name),
          child: Text('$weightText • İlan et',
              style: small?.copyWith(color: colors.primary, fontWeight: FontWeight.bold)),
        ),
      );
    }
    return Text(weightText, style: small);
  }

  Widget _table(BuildContext context) {
    final cols = _columns;
    final colors = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final width = _noW + _nameW + cols.length * _cellW + _avgW + _letterW + 24;

    Widget head(String text, double w, {Widget? sub}) => SizedBox(
          width: w,
          child: Column(
            children: [
              Text(
                text,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.bold),
              ),
              if (sub != null) sub,
            ],
          ),
        );

    return Scrollbar(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 80),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  color: colors.surfaceContainerHighest,
                  child: Row(
                    children: [
                      head('No', _noW),
                      head('Ad Soyad', _nameW),
                      for (final c in cols)
                        head(c.$2, _cellW, sub: _publishState(context, c)),
                      head('Ort.', _avgW),
                      head('Harf', _letterW,
                          sub: Text(_finalized ? 'ilan edildi' : 'geçici',
                              style: textTheme.labelSmall)),
                    ],
                  ),
                ),
                for (var i = 0; i < _roster.length; i++)
                  _row(context, _roster[i], i.isOdd),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, RosterEntry r, bool odd) {
    final colors = Theme.of(context).colorScheme;
    final result = _resultOf(r.enrollment);
    final absent = _absences[r.student.id] ?? 0;
    final dz = absent > _maxAbsence;
    return Container(
      color: odd ? colors.surfaceContainerLow : null,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: _noW,
            child: Text(r.student.studentNo ?? '', textAlign: TextAlign.center),
          ),
          SizedBox(
            width: _nameW,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(r.student.name, overflow: TextOverflow.ellipsis),
                if (absent > 0)
                  Text(
                    'Devamsızlık: $absent / $_maxAbsence${dz ? ' (DZ)' : ''}',
                    style: TextStyle(
                      fontSize: 11,
                      color: dz ? colors.error : colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          for (final col in _columns)
            SizedBox(
              width: _cellW,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: _buildCell(r, col.$1),
              ),
            ),
          SizedBox(
            width: _avgW,
            child: Tooltip(
              message: result.note ?? '',
              child: Text(
                result.average != null
                    ? Helpers.fmtScore(result.average)
                    : '(${Helpers.fmtScore(result.partial)})',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: result.average == null ? colors.outline : null,
                ),
              ),
            ),
          ),
          SizedBox(
            width: _letterW,
            child: Center(
              child: Tooltip(
                message: result.note ?? 'Harf notu',
                child: LetterGradeChip(letter: result.letter),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCell(RosterEntry r, String componentId) {
    final e = r.enrollment;
    final controller = _cell(e, componentId);
    final block = _block(e, componentId);
    final makeup = e.makeups.contains(componentId);
    if (block == null) {
      return _ScoreField(
        controller: controller,
        makeup: makeup,
        onChanged: () => setState(() => _dirty = true),
      );
    }
    // Kilitli hücre: değer görünür; ilan edilmişse dokununca düzeltme talebi.
    final published = _stored!.isPublished(componentId) ||
        _stored!.publishedComponents.containsKey(componentId);
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: block,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: published
            ? () => _requestCorrection(studentId: r.student.id, componentId: componentId)
            : () => showMessage(context, block),
        child: Container(
          height: 38,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                controller.text.isEmpty ? '—' : controller.text,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: controller.text == 'G'
                      ? Colors.orange.shade800
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 2),
              Icon(published ? Icons.lock : Icons.lock_clock,
                  size: 11, color: colors.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// Not giriş dönemi bandı: hangi notların girilebildiğini söyler.
class _PhaseBanner extends StatelessWidget {
  const _PhaseBanner({required this.phase, required this.finalized, required this.course});

  final GradeEntryPhase phase;
  final bool finalized;
  final Course course;

  @override
  Widget build(BuildContext context) {
    final (color, text) = switch (phase) {
      GradeEntryPhase.kapali => (Colors.grey, 'Not girişi kapalı; notlar yalnızca görüntülenir.'),
      GradeEntryPhase.yilIci => (
          const Color(0xFF007799),
          'Yıl içi: ara sınav, ödev, proje ve quiz notları girilir ve ayrı ayrı ilan edilir.'
        ),
      GradeEntryPhase.donemSonu => (
          Colors.indigo,
          finalized
              ? 'Ders sonuçlandırıldı; başarı notları ilan edildi.'
              : 'Yarıyıl sonu: final notlarını girip ilan edin, sonra "Sonuçlandır".'
        ),
      GradeEntryPhase.butunleme => (
          Colors.deepPurple,
          finalized
              ? 'Bütünleme: girilen not finalin yerine geçer.'
              : 'Bütünleme: ders sonuçlandırılmadığı için not girilemez.'
        ),
    };
    return NoticeBanner(
      icon: Icons.event_note,
      color: color,
      text: '$text${course.practical ? ' Uygulamalı ders (devam %80).' : ''}',
    );
  }
}

/// Tek not hücresi: 0-100 arası sayı, "G" (girmedi) veya boş.
/// Mazeret sınavı hakkı olan öğrencinin hücresi sarı vurgulanır.
class _ScoreField extends StatelessWidget {
  const _ScoreField({
    required this.controller,
    required this.makeup,
    required this.onChanged,
  });

  final TextEditingController controller;
  final bool makeup;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final valid = GradeCalculator.isValidInput(controller.text);
    final isAbsent = controller.text.trim().toUpperCase() == 'G';
    final colors = Theme.of(context).colorScheme;
    final field = TextField(
      controller: controller,
      textAlign: TextAlign.center,
      textInputAction: TextInputAction.next,
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,gG]')),
        LengthLimitingTextInputFormatter(5),
      ],
      style: TextStyle(
        fontWeight: FontWeight.w600,
        color: isAbsent ? Colors.orange.shade800 : null,
      ),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        hintText: makeup ? 'M' : '—',
        filled: !valid || makeup,
        fillColor: !valid ? colors.errorContainer : Colors.amber.withValues(alpha: 0.18),
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(
            color: !valid
                ? colors.error
                : makeup
                    ? Colors.amber.shade700
                    : colors.outlineVariant,
          ),
        ),
      ),
      onChanged: (_) => onChanged(),
    );
    return makeup
        ? Tooltip(message: 'Mazeret sınavı notu (Yönetim Kurulu kabul etti)', child: field)
        : field;
  }
}

/// Değerlendirme planı çubuğu: bileşen çipleri + ekleme menüsü + kontrol.
class _PlanBar extends StatelessWidget {
  const _PlanBar({
    required this.scheme,
    required this.locked,
    required this.problem,
    required this.onAdd,
    required this.onEdit,
  });

  final GradingScheme scheme;
  final bool locked;
  final String? problem;
  final ValueChanged<String> onAdd;
  final ValueChanged<GradeComponent> onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ok = problem == null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final c in scheme.components)
            InputChip(
              label: Text('${c.name} %${Helpers.fmtScore(c.weight)}'),
              avatar: Icon(_icon(c.type), size: 16),
              onPressed: locked ? null : () => onEdit(c),
            ),
          if (!locked)
            PopupMenuButton<String>(
              tooltip: 'Bileşen ekle',
              onSelected: onAdd,
              itemBuilder: (_) => [
                for (final t in GradeComponent.typeLabels.entries)
                  if (t.key != 'final' || scheme.finalComponent == null)
                    PopupMenuItem(
                      value: t.key,
                      child: ListTile(
                        dense: true,
                        leading: Icon(_icon(t.key)),
                        title: Text('${t.value} ekle'),
                      ),
                    ),
              ],
              child: const Chip(
                avatar: Icon(Icons.add, size: 18),
                label: Text('Ekle'),
              ),
            ),
          Tag(
            ok
                ? 'Plan uygun (toplam %${Helpers.fmtScore(scheme.totalWeight)})'
                : problem!,
            color: ok ? Colors.green : colors.error,
            icon: ok ? Icons.check_circle : Icons.error_outline,
          ),
          if (locked)
            const Tag('Plan kilitli (ilan yapıldı)',
                color: Colors.blueGrey, icon: Icons.lock_outline),
        ],
      ),
    );
  }

  static IconData _icon(String type) => switch (type) {
        'vize' => Icons.edit_note,
        'final' => Icons.flag_outlined,
        'odev' => Icons.assignment_outlined,
        'proje' => Icons.engineering_outlined,
        _ => Icons.quiz_outlined,
      };
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.scheme,
    required this.dirty,
    required this.saving,
    required this.canFinalize,
    required this.onSave,
    required this.onFinalize,
    required this.onCorrection,
    required this.onCopy,
  });

  final GradingScheme scheme;
  final bool dirty;
  final bool saving;
  final bool canFinalize;
  final VoidCallback onSave;
  final VoidCallback onFinalize;
  final VoidCallback? onCorrection;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          FilledButton.icon(
            onPressed: dirty && !saving ? onSave : null,
            icon: saving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save),
            label: Text(dirty ? 'Kaydet' : 'Kaydedildi'),
          ),
          if (canFinalize)
            OutlinedButton.icon(
              onPressed: onFinalize,
              icon: const Icon(Icons.verified_outlined),
              label: const Text('Sonuçlandır'),
            ),
          if (scheme.published)
            Tag(
              'Sonuçlandı ${scheme.publishedAt == null ? '' : Helpers.formatDateTime(scheme.publishedAt!)}',
              color: Colors.green,
              icon: Icons.verified,
            ),
          OutlinedButton.icon(
            onPressed: onCorrection,
            icon: const Icon(Icons.edit_note),
            label: const Text('Not düzeltme talebi'),
          ),
          IconButton(
            tooltip: 'Listeyi kopyala (CSV)',
            onPressed: onCopy,
            icon: const Icon(Icons.copy_all_outlined),
          ),
          Text(
            'G: girmedi • M: mazeret • Final ${Helpers.fmtScore(scheme.finalMin)} altı: FF '
            '• Finale girmeyen: GR',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ComponentDraft {
  final String name;
  final double weight;
  final int count;
  final bool delete;
  _ComponentDraft(this.name, this.weight, this.count, {this.delete = false});
}

/// Bileşen ekleme / düzenleme. Ödev ve quizde adet verilebilir:
/// "5 ödev, her biri %6" -> Ödev 1 ... Ödev 5 (toplam %30).
class _ComponentDialog extends StatefulWidget {
  const _ComponentDialog({
    required this.type,
    required this.startIndex,
    required this.allowCount,
    this.initial,
  });

  final String type;
  final int startIndex;
  final bool allowCount;
  final GradeComponent? initial;

  @override
  State<_ComponentDialog> createState() => _ComponentDialogState();
}

class _ComponentDialogState extends State<_ComponentDialog> {
  late final _name = TextEditingController(
    text: widget.initial?.name ?? GradeComponent.typeLabels[widget.type],
  );
  late final _weight = TextEditingController(
    text: widget.initial == null ? '' : Helpers.fmtScore(widget.initial!.weight),
  );
  final _count = TextEditingController(text: '1');
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _weight.dispose();
    _count.dispose();
    super.dispose();
  }

  void _ok() {
    final w = double.tryParse(_weight.text.replaceAll(',', '.'));
    final n = int.tryParse(_count.text) ?? 1;
    if (_name.text.trim().isEmpty || w == null || w <= 0 || w > 100) {
      setState(() => _error = 'Ad ve 0-100 arası yüzde girin.');
      return;
    }
    if (n < 1 || n > 10) {
      setState(() => _error = 'Adet 1-10 arası olmalı.');
      return;
    }
    Navigator.pop(context, _ComponentDraft(_name.text.trim(), w, n));
  }

  @override
  Widget build(BuildContext context) {
    final count = int.tryParse(_count.text) ?? 1;
    final w = double.tryParse(_weight.text.replaceAll(',', '.')) ?? 0;
    final isEdit = widget.initial != null;
    return AlertDialog(
      title: Text(isEdit
          ? '${widget.initial!.name} düzenle'
          : '${GradeComponent.typeLabels[widget.type]} ekle'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: widget.allowCount ? 'Ad (numara otomatik eklenir)' : 'Ad',
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                if (widget.allowCount) ...[
                  Expanded(
                    child: TextField(
                      controller: _count,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Adet',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: TextField(
                    controller: _weight,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: widget.allowCount ? 'Her biri %' : 'Yüzde %',
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _ok(),
                  ),
                ),
              ],
            ),
            if (widget.allowCount && count > 1)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '$count × %${Helpers.fmtScore(w)} = '
                  '%${Helpers.fmtScore(count * w)} toplam',
                ),
              ),
            if (widget.type == 'final')
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Yönetmelik: finalin katkısı %40-%60 arasında olmalı.'),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
      actions: [
        if (isEdit)
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              _ComponentDraft('', 0, 0, delete: true),
            ),
            child: Text(
              'Sil',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(onPressed: _ok, child: const Text('Tamam')),
      ],
    );
  }
}
