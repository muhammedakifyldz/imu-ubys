import 'package:material_ui/material_ui.dart';

import '../../models/app_models.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Harf aralıkları ("çan") ve baraj ayarları.
///
/// Hoca her harfin alt sınırını yazar (AA >= 90 ...). "Çanı kaydır"
/// düğmeleri tüm sınırları birlikte aşağı/yukarı kaydırır. Sağdaki sayılar
/// mevcut notlarla her harften kaç öğrenci çıkacağını ANINDA gösterir.
class LetterScaleDialog extends StatefulWidget {
  const LetterScaleDialog({
    super.key,
    required this.scheme,
    required this.preview,
  });

  final GradingScheme scheme;

  /// Verilen ölçeğe göre harf dağılımı (önizleme).
  final Map<String, int> Function(GradingScheme) preview;

  @override
  State<LetterScaleDialog> createState() => _LetterScaleDialogState();
}

class _LetterScaleDialogState extends State<LetterScaleDialog> {
  late final GradingScheme _s = widget.scheme;
  late final Map<String, TextEditingController> _ctrl = {
    for (final r in _s.scale) r.letter: TextEditingController(text: _fmt(r.min)),
  };
  late final _finalMin = TextEditingController(text: _fmt(_s.finalMin));
  late final _avgMin = TextEditingController(text: _fmt(_s.averageMin));
  String? _error;

  static String _fmt(double v) => Helpers.fmtScore(v);

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    _finalMin.dispose();
    _avgMin.dispose();
    super.dispose();
  }

  /// Alanlardaki değerleri şemaya yazar; hata varsa mesaj döner.
  String? _apply() {
    double? p(TextEditingController c) =>
        double.tryParse(c.text.replaceAll(',', '.'));
    double? prev;
    for (final r in _s.scale) {
      final v = p(_ctrl[r.letter]!);
      if (v == null || v < 0 || v > 100) return '${r.letter} için 0-100 girin.';
      if (prev != null && v >= prev) {
        return 'Sınırlar yukarıdan aşağı azalmalı (${r.letter}).';
      }
      r.min = v;
      prev = v;
    }
    final f = p(_finalMin);
    final a = p(_avgMin);
    if (f == null || a == null || f < 0 || f > 100 || a < 0 || a > 100) {
      return 'Baraj değerleri 0-100 arası olmalı.';
    }
    _s
      ..finalMin = f
      ..averageMin = a;
    return null;
  }

  void _shift(double delta) {
    for (final r in _s.scale) {
      final v = double.tryParse(_ctrl[r.letter]!.text.replaceAll(',', '.')) ??
          r.min;
      _ctrl[r.letter]!.text = _fmt((v + delta).clamp(0, 100).toDouble());
    }
    _refresh();
  }

  void _reset() {
    for (final r in GradingScheme.defaultScale()) {
      _ctrl[r.letter]?.text = _fmt(r.min);
    }
    _finalMin.text = '50';
    _avgMin.text = '40';
    _refresh();
  }

  void _refresh() => setState(() => _error = _apply());

  @override
  Widget build(BuildContext context) {
    final counts = _error == null ? widget.preview(_s) : <String, int>{};
    final textTheme = Theme.of(context).textTheme;
    final ddMin = _s.scale.isEmpty ? 0 : _s.scale.last.min;

    Widget row(String letter, Widget field, {String? hint}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            children: [
              LetterGradeChip(letter: letter),
              const SizedBox(width: 12),
              const Text('en az '),
              SizedBox(width: 84, child: field),
              const SizedBox(width: 12),
              Expanded(
                child: Text(hint ?? '', style: textTheme.bodySmall),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  '${counts[letter] ?? 0} öğr.',
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        );

    Widget numField(TextEditingController c) => TextField(
          controller: c,
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            isDense: true,
          ),
          onChanged: (_) => _refresh(),
        );

    return AlertDialog(
      title: const Text('Harf aralıkları ve barajlar'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const Text('Çanı kaydır:'),
                  for (final d in const [-5.0, -1.0, 1.0, 5.0])
                    ActionChip(
                      label: Text(d > 0 ? '+${d.toInt()}' : '${d.toInt()}'),
                      onPressed: () => _shift(d),
                    ),
                  TextButton(onPressed: _reset, child: const Text('Varsayılan')),
                ],
              ),
              const Divider(),
              for (final r in _s.scale) row(r.letter, numField(_ctrl[r.letter]!)),
              row(
                'FF',
                Text('< ${_fmt(ddMin.toDouble())}', textAlign: TextAlign.center),
                hint: 'veya baraj altı',
              ),
              row('DZ', const Text('—', textAlign: TextAlign.center),
                  hint: 'devamsızlık sınırı aşıldı'),
              const Divider(height: 24),
              Text('Geçme barajları', style: textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _finalMin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Final en az',
                        helperText: 'Altındaysa doğrudan FF',
                      ),
                      onChanged: (_) => _refresh(),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _avgMin,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Ortalama en az',
                        helperText: 'Altındaysa FF',
                      ),
                      onChanged: (_) => _refresh(),
                    ),
                  ),
                ],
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
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: () {
            final err = _apply();
            if (err != null) {
              setState(() => _error = err);
              return;
            }
            Navigator.pop(context, _s);
          },
          child: const Text('Uygula'),
        ),
      ],
    );
  }
}
