import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Bileşen kimliğinden okunur ad ("but" -> "Bütünleme").
String componentName(GradingScheme scheme, String? id) {
  if (id == null) return '-';
  if (id == GradingScheme.butunlemeId) return 'Bütünleme';
  return scheme.components.where((c) => c.id == id).firstOrNull?.name ?? id;
}

/// Hocanın, ilan edilmiş bir nottaki maddi hatanın düzeltilmesi için
/// Öğrenci İşleri'ne (Yönetim Kurulu kararına) gönderdiği talep.
///
/// İMÜ yönetmeliği: ilan edilen notlarda maddi hata, öğretim elemanınca
/// ilandan itibaren 10 gün içinde bildirilir; düzeltme yönetim kurulu
/// kararıyla yapılır. Bu yüzden ilan sonrası tablo doğrudan değiştirilemez.
class CorrectionRequestDialog extends StatefulWidget {
  const CorrectionRequestDialog({
    super.key,
    required this.teacher,
    required this.course,
    required this.scheme,
    required this.roster,
    this.studentId,
    this.componentId,
  });

  final User teacher;
  final Course course;
  final GradingScheme scheme;
  final List<RosterEntry> roster;
  final String? studentId;
  final String? componentId;

  @override
  State<CorrectionRequestDialog> createState() => _CorrectionRequestDialogState();
}

class _CorrectionRequestDialogState extends State<CorrectionRequestDialog> {
  late String? _student = widget.studentId;
  late String? _component = widget.componentId;
  final _value = TextEditingController();
  final _reason = TextEditingController();
  String? _error;
  bool _busy = false;

  List<String> get _published => [
        for (final c in widget.scheme.components)
          if (widget.scheme.isPublished(c.id)) c.id,
        if (widget.scheme.publishedComponents.containsKey(GradingScheme.butunlemeId))
          GradingScheme.butunlemeId,
      ];

  RosterEntry? get _entry =>
      widget.roster.where((r) => r.student.id == _student).firstOrNull;

  @override
  void dispose() {
    _value.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final entry = _entry;
    if (entry == null || _component == null) {
      return setState(() => _error = 'Öğrenci ve sınav seçiniz.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final service = context.read<IDataService>();
    try {
      final error = await service.submitPetition(Petition(
        id: Helpers.newId('pet'),
        type: PetitionType.notDuzeltme,
        status: PetitionStatus.beklemede,
        studentId: entry.student.id,
        requesterId: widget.teacher.id,
        requesterName: widget.teacher.displayName,
        courseId: widget.course.id,
        componentId: _component,
        oldValue: entry.enrollment.scores[_component] ?? '',
        newValue: _value.text.trim().toUpperCase(),
        reason: _reason.text.trim(),
      ));
      if (!mounted) return;
      if (error != null) {
        setState(() {
          _error = error;
          _busy = false;
        });
        return;
      }
      Navigator.pop(context, true);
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
    final entry = _entry;
    final current = entry == null || _component == null
        ? null
        : entry.enrollment.scores[_component];
    return AlertDialog(
      title: const Text('Not düzeltme talebi'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'İlan edilmiş not yalnızca maddi hata (toplama, okuma, '
                'aktarma hatası) varsa, ilandan itibaren 10 gün içinde ve '
                'Yönetim Kurulu kararıyla değiştirilebilir.',
              ),
              const SizedBox(height: 12),
              LabeledDropdown<String>(
                label: 'Öğrenci',
                icon: Icons.person_outline,
                value: _student,
                items: [
                  for (final r in widget.roster)
                    DropdownMenuItem(
                      value: r.student.id,
                      child: Text('${r.student.studentNo ?? ''} ${r.student.name}',
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (v) => setState(() => _student = v),
              ),
              const SizedBox(height: 10),
              LabeledDropdown<String>(
                label: 'İlan edilmiş sınav',
                icon: Icons.assignment_outlined,
                value: _published.contains(_component) ? _component : null,
                items: [
                  for (final id in _published)
                    DropdownMenuItem(
                      value: id,
                      child: Text(componentName(widget.scheme, id)),
                    ),
                ],
                onChanged: (v) => setState(() => _component = v),
              ),
              if (current != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text('İlan edilen not: ${current.isEmpty ? '—' : current}'),
                ),
              const SizedBox(height: 10),
              TextField(
                controller: _value,
                decoration: const InputDecoration(
                  labelText: 'Doğru not (0-100 veya G)',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _reason,
                maxLines: 3,
                maxLength: 500,
                decoration: const InputDecoration(
                  labelText: 'Maddi hatanın açıklaması',
                  hintText: 'Ör. 4. sorunun puanı toplama eklenmemiş.',
                ),
              ),
              if (_error != null)
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton.icon(
          onPressed: _busy ? null : _send,
          icon: const Icon(Icons.send),
          label: const Text('Öğrenci İşleri\'ne gönder'),
        ),
      ],
    );
  }
}

/// Öğrencinin not itirazını hocanın incelemesi: "maddi hata var / yok".
/// Sonuç Öğrenci İşleri'ne gider; nihai kararı Yönetim Kurulu verir.
class ObjectionReviewDialog extends StatefulWidget {
  const ObjectionReviewDialog({
    super.key,
    required this.petition,
    required this.studentName,
    required this.courseLabel,
    required this.componentLabel,
    required this.currentScore,
  });

  final Petition petition;
  final String studentName;
  final String courseLabel;
  final String componentLabel;
  final String currentScore;

  @override
  State<ObjectionReviewDialog> createState() => _ObjectionReviewDialogState();
}

class _ObjectionReviewDialogState extends State<ObjectionReviewDialog> {
  bool _hasError = false;
  final _value = TextEditingController();
  final _note = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _value.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_hasError && !GradeCalculator.isValidInput(_value.text.trim())) {
      return setState(() => _error = 'Doğru notu 0-100 arası ya da G yazın.');
    }
    final service = context.read<IDataService>();
    try {
      await service.reviewObjection(
        widget.petition.id,
        hasError: _hasError,
        note: _note.text,
        newValue: _hasError ? _value.text : null,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = describeError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Not itirazı incelemesi'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoRow(Icons.person_outline, widget.studentName),
              InfoRow(Icons.menu_book_outlined,
                  '${widget.courseLabel} • ${widget.componentLabel}'),
              InfoRow(Icons.grade_outlined, 'İlan edilen not: ${widget.currentScore}'),
              const SizedBox(height: 8),
              Text('Öğrencinin gerekçesi:',
                  style: Theme.of(context).textTheme.labelLarge),
              Text(widget.petition.reason),
              const SizedBox(height: 12),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Maddi hata yok')),
                  ButtonSegment(value: true, label: Text('Maddi hata var')),
                ],
                selected: {_hasError},
                onSelectionChanged: (s) => setState(() => _hasError = s.first),
              ),
              if (_hasError) ...[
                const SizedBox(height: 10),
                TextField(
                  controller: _value,
                  decoration: const InputDecoration(
                    labelText: 'Doğru not',
                  ),
                ),
              ],
              const SizedBox(height: 10),
              TextField(
                controller: _note,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'İnceleme notu',
                  hintText: 'Ör. Sınav kâğıdı yeniden incelendi.',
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
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Vazgeç')),
        FilledButton(onPressed: _send, child: const Text('Sonucu gönder')),
      ],
    );
  }
}
