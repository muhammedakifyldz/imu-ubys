import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/grade_calculator.dart';
import 'common_widgets.dart';

/// "İstatistik Paneli": sınıfın harf notu dağılımını gösteren sütun grafiği.
///
/// Harici grafik paketi kullanılmadan, sadece Row / Column / AnimatedContainer
/// ile çizilmiştir. Sütun yüksekliği = (o harfi alan öğrenci / en kalabalık
/// harf) x kullanılabilir yükseklik.
class GradeDistributionChart extends StatelessWidget {
  const GradeDistributionChart({
    super.key,
    required this.counts,
    this.height = 240,
  });

  /// Örn. {'AA': 2, 'BB': 3, 'CC': 1, 'DD': 1, 'FF': 1}
  final Map<String, int> counts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final total = counts.values.fold<int>(0, (sum, v) => sum + v);
    final maxCount = counts.values.fold<int>(0, math.max);
    return SizedBox(
      height: height,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final letter in GradeCalculator.letters)
            Expanded(
              child: _Bar(
                letter: letter,
                count: counts[letter] ?? 0,
                total: total,
                maxCount: maxCount,
              ),
            ),
        ],
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.letter,
    required this.count,
    required this.total,
    required this.maxCount,
  });

  final String letter;
  final int count;
  final int total;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = gradeColor(letter);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Sayı, yüzde ve harf etiketleri için ayrılan alan.
        const labelSpace = 76.0;
        final available = math.max(0.0, constraints.maxHeight - labelSpace);
        final ratio = maxCount == 0 ? 0.0 : count / maxCount;
        final percent = total == 0 ? 0 : (count * 100 / total).round();
        return Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              '$count',
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text('%$percent', style: textTheme.labelSmall),
            const SizedBox(height: 4),
            AnimatedContainer(
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              height: math.max(4.0, available * ratio),
              margin: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: color,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(6),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              letter,
              style: textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        );
      },
    );
  }
}
