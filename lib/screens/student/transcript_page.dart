import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/grade_calculator.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/grade_distribution_chart.dart';
import 'student_snapshot.dart';

/// Bir dönemin transkript bloğu.
class _TermBlock {
  _TermBlock(this.term, this.rows);
  final String term;
  final List<(Enrollment, Course)> rows;
}

int termOrder(String term) => Helpers.termOrder(term);

/// Transkript: yarıyıl tabloları (Ders Kodu, Ders Adı, Kredi|AKTS, HBN,
/// Açıklama), dönem sonu YANO ve GANO, not ortalaması hesaplama,
/// yazdırma önizlemesi ve harf notu istatistikleri.
class TranscriptPage extends StatefulWidget {
  const TranscriptPage({super.key, required this.user});

  final User user;

  @override
  State<TranscriptPage> createState() => _TranscriptPageState();
}

class _TranscriptPageState extends State<TranscriptPage> {
  late final IDataService _service = context.read<IDataService>();
  late final Future<(StudentSnapshot, Set<String>)> _future = _load();

  Future<(StudentSnapshot, Set<String>)> _load() async {
    final snap = await StudentSnapshot.load(_service, widget.user);
    // Harf notu ilan edilmiş dersler (bu dönem).
    final published = <String>{};
    for (final e in snap.active) {
      if ((await _service.getGradingScheme(e.courseId)).published) {
        published.add(e.courseId);
      }
    }
    return (snap, published);
  }

  List<_TermBlock> _blocks(StudentSnapshot snap) {
    final byTerm = <String, List<(Enrollment, Course)>>{};
    for (final e in snap.enrollments) {
      final c = snap.courses[e.courseId];
      if (c == null) continue;
      if (e.status != EnrollmentStatus.tamamlandi && !e.status.isActive) continue;
      byTerm.putIfAbsent(e.term, () => []).add((e, c));
    }
    final terms = byTerm.keys.toList()
      ..sort((a, b) => termOrder(a).compareTo(termOrder(b)));
    return [
      for (final t in terms)
        _TermBlock(t, byTerm[t]!..sort((a, b) => a.$2.code.compareTo(b.$2.code))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(StudentSnapshot, Set<String>)>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final (snap, published) = snapshot.requireData;
        final blocks = _blocks(snap);

        // Bu dönemin ilan edilmemiş harfleri transkriptte görünmez.
        String? letterOf(Enrollment e) =>
            e.status == EnrollmentStatus.tamamlandi || published.contains(e.courseId)
                ? e.letterGrade
                : null;

        // Sonradan tekrar alınıp geçilen dersler.
        final retaken = <String>{};
        for (final b in blocks) {
          for (final (e, _) in b.rows) {
            if (snap.enrollments.any((o) =>
                o.courseId == e.courseId &&
                termOrder(o.term) > termOrder(e.term))) {
              retaken.add(e.id);
            }
          }
        }

        final counts = <String, int>{};
        for (final e in snap.history) {
          counts[e.letterGrade!] = (counts[e.letterGrade!] ?? 0) + 1;
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => _GpaCalculator(snap: snap),
                  ),
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Not Ortalaması Hesaplama'),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => _PrintPreview(
                        snap: snap,
                        blocks: blocks,
                        letterOf: letterOf,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.print_outlined),
                  label: const Text('PDF / Yazdır'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _StudentHeader(snap: snap),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (var i = 0; i < blocks.length; i++)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: _TermTable(
                      index: i + 1,
                      block: blocks[i],
                      previous: blocks.take(i).toList(),
                      letterOf: letterOf,
                      retaken: retaken,
                    ),
                  ),
              ],
            ),
            const SectionHeader('İstatistik Paneli', icon: Icons.bar_chart),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final l in const ['AA', 'BB', 'CC', 'DD', 'FF'])
                  StatCard(
                    width: 120,
                    label: l == 'FF' ? 'FF / DZ / GR' : '$l + üstü yarım',
                    value: '${(counts[l] ?? 0) + (counts[_half(l)] ?? 0) + (l == 'FF' ? counts['GR'] ?? 0 : 0)}',
                    icon: Icons.grade_outlined,
                    color: gradeColor(l),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: counts.isEmpty
                    ? const Text('Henüz tamamlanmış ders yok.')
                    : GradeDistributionChart(counts: counts, height: 200),
              ),
            ),
          ],
        );
      },
    );
  }

  /// AA kartına BA, BB'ye CB... eklenir (özet sayaç).
  static String _half(String l) => switch (l) {
        'AA' => 'BA',
        'BB' => 'CB',
        'CC' => 'DC',
        'FF' => 'DZ',
        _ => '',
      };
}

class _StudentHeader extends StatelessWidget {
  const _StudentHeader({required this.snap});

  final StudentSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final s = snap.student;
    Widget pair(String k, String v) => SizedBox(
          width: 330,
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: Text(k, style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              Expanded(child: Text(': $v', overflow: TextOverflow.ellipsis)),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 24,
          runSpacing: 4,
          children: [
            pair('Öğrenci No', s.studentNo ?? '-'),
            pair('Ad Soyad', s.name),
            pair('Sınıf', '${s.classYear}. sınıf'),
            pair('Fakülte', 'Mühendislik ve Doğa Bilimleri Fakültesi'),
            pair('Bölüm', s.department),
            pair('Eğitim Düzeyi', 'Lisans'),
            pair('Eğitim Dili', 'Türkçe'),
            pair('GANO', snap.hasHistory ? snap.gano.toStringAsFixed(2) : '-'),
          ],
        ),
      ),
    );
  }
}

class _TermTable extends StatelessWidget {
  const _TermTable({
    required this.index,
    required this.block,
    required this.previous,
    required this.letterOf,
    required this.retaken,
  });

  final int index;
  final _TermBlock block;
  final List<_TermBlock> previous;
  final String? Function(Enrollment) letterOf;
  final Set<String> retaken;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final rows = block.rows;
    final takenCredit = rows.fold<int>(0, (s, r) => s + r.$2.credit);
    final takenEcts = rows.fold<int>(0, (s, r) => s + r.$2.ects);
    final passed = rows.where((r) => GradeCalculator.isPassing(letterOf(r.$1)));
    final doneCredit = passed.fold<int>(0, (s, r) => s + r.$2.credit);
    final doneEcts = passed.fold<int>(0, (s, r) => s + r.$2.ects);
    final yano = GradeCalculator.gano(
      rows.map((r) => (ects: r.$2.ects, letter: letterOf(r.$1))),
    );
    // GANO: bu döneme kadarki tüm notlar; tekrar edilen derste İMÜ
    // yönetmeliği gereği SON alınan not geçerlidir (dönemler sıralı).
    final best = <String, (int, String)>{};
    for (final b in [...previous, block]) {
      for (final (e, c) in b.rows) {
        final l = letterOf(e);
        if (l == null) continue;
        best[c.id] = (c.ects, l);
      }
    }
    final gano = GradeCalculator.gano(
      best.values.map((v) => (ects: v.$1, letter: v.$2)),
    );
    final hasLetters = rows.any((r) => letterOf(r.$1) != null);
    const bold = TextStyle(fontWeight: FontWeight.bold, fontSize: 13);
    const cell = TextStyle(fontSize: 13);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: colors.surfaceContainerHighest,
            padding: const EdgeInsets.all(10),
            child: Text(
              '$index. Yarıyıl  •  ${block.term}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Table(
            columnWidths: const {
              0: FixedColumnWidth(72),
              1: FlexColumnWidth(),
              2: FixedColumnWidth(64),
              3: FixedColumnWidth(48),
              4: FixedColumnWidth(96),
            },
            border: TableBorder(
              horizontalInside: BorderSide(color: colors.outlineVariant),
            ),
            children: [
              const TableRow(children: [
                _Cell('Ders Kodu', style: bold),
                _Cell('Ders Adı', style: bold),
                _Cell('Kredi|AKTS', style: bold),
                _Cell('HBN', style: bold),
                _Cell('Açıklama', style: bold),
              ]),
              for (final (e, c) in rows)
                TableRow(
                  decoration: BoxDecoration(
                    color: retaken.contains(e.id) ? Colors.grey.withValues(alpha: 0.3) : null,
                  ),
                  children: [
                    _Cell(c.code, style: cell),
                    _Cell(c.name, style: cell),
                    _Cell('${c.credit} | ${c.ects}', style: cell),
                    _Cell(
                      letterOf(e) ?? '',
                      style: cell.copyWith(
                        fontWeight: FontWeight.bold,
                        color: gradeColor(letterOf(e)),
                      ),
                    ),
                    _Cell(
                      retaken.contains(e.id)
                          ? 'Tekrar alındı'
                          : e.status == EnrollmentStatus.tamamlandi
                              ? ''
                              : letterOf(e) == null
                                  ? 'Devam ediyor'
                                  : 'İlan edildi',
                      style: cell,
                    ),
                  ],
                ),
            ],
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Wrap(
              spacing: 18,
              runSpacing: 4,
              children: [
                Text('Alınan: $takenCredit | $takenEcts', style: cell),
                Text('Tamamlanan: $doneCredit | $doneEcts', style: cell),
                Text('YANO: ${hasLetters ? yano.toStringAsFixed(2) : '-'}', style: bold),
                Text('GANO: ${best.isEmpty ? '-' : gano.toStringAsFixed(2)}', style: bold),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Text(text, style: style),
      );
}

/// Bu dönemin derslerine varsayımsal harf notları seçip YANO / GANO hesaplar.
class _GpaCalculator extends StatefulWidget {
  const _GpaCalculator({required this.snap});

  final StudentSnapshot snap;

  @override
  State<_GpaCalculator> createState() => _GpaCalculatorState();
}

class _GpaCalculatorState extends State<_GpaCalculator> {
  late final Map<String, String> _letters = {
    for (final c in widget.snap.activeCourses) c.id: 'CC',
  };

  @override
  Widget build(BuildContext context) {
    final snap = widget.snap;
    final courses = snap.activeCourses;
    final yano = GradeCalculator.gano(
      courses.map((c) => (ects: c.ects, letter: _letters[c.id])),
    );
    // Geçmiş + varsayımsal notlar (aynı ders tekrar alınıyorsa yenisi sayılır).
    final hypothetical = [
      ...snap.history.where((e) => !_letters.containsKey(e.courseId)),
      for (final c in courses)
        Enrollment(
          id: 'calc_${c.id}',
          studentId: snap.student.id,
          courseId: c.id,
          term: snap.settings.term,
          status: EnrollmentStatus.tamamlandi,
          letterGrade: _letters[c.id],
        ),
    ];
    final gano = GradeCalculator.ganoFromHistory(hypothetical, snap.courses);
    return AlertDialog(
      title: const Text('Not Ortalaması Hesaplama'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Bu dönemki dersleriniz için beklediğiniz harf '
                  'notlarını seçin:'),
              const SizedBox(height: 8),
              for (final c in courses)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(child: Text('${c.code} (${c.ects} AKTS)')),
                      DropdownButton<String>(
                        value: _letters[c.id],
                        items: [
                          for (final l in GradeCalculator.letters)
                            DropdownMenuItem(value: l, child: Text(l)),
                        ],
                        onChanged: (v) => setState(() => _letters[c.id] = v ?? 'CC'),
                      ),
                    ],
                  ),
                ),
              const Divider(),
              ListTile(
                title: const Text('Tahmini YANO (bu dönem)'),
                trailing: Text(yano.toStringAsFixed(2),
                    style: Theme.of(context).textTheme.titleLarge),
              ),
              ListTile(
                title: const Text('Tahmini GANO'),
                subtitle: Text('Şu anki GANO: ${snap.gano.toStringAsFixed(2)}'),
                trailing: Text(gano.toStringAsFixed(2),
                    style: Theme.of(context).textTheme.titleLarge),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Kapat'),
        ),
      ],
    );
  }
}

/// Yazdırılabilir (beyaz, sade) transkript görünümü.
class _PrintPreview extends StatelessWidget {
  const _PrintPreview({
    required this.snap,
    required this.blocks,
    required this.letterOf,
  });

  final StudentSnapshot snap;
  final List<_TermBlock> blocks;
  final String? Function(Enrollment) letterOf;

  String _asText() {
    final b = StringBuffer()
      ..writeln('İSTANBUL MEDENİYET ÜNİVERSİTESİ — TRANSKRİPT (örnek)')
      ..writeln('${snap.student.studentNo}  ${snap.student.name}')
      ..writeln('Bilgisayar Mühendisliği • GANO ${snap.gano.toStringAsFixed(2)}')
      ..writeln();
    for (final t in blocks) {
      b.writeln('== ${t.term} ==');
      for (final (e, c) in t.rows) {
        b.writeln('${c.code}\t${c.name}\t${c.credit}|${c.ects}\t${letterOf(e) ?? '-'}');
      }
      b.writeln();
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: ThemeData(brightness: Brightness.light, colorSchemeSeed: const Color(0xFF003B5C)),
      child: Scaffold(
        backgroundColor: Colors.grey.shade300,
        appBar: AppBar(
          title: const Text('Yazdırma önizleme'),
          actions: [
            IconButton(
              tooltip: 'Metin olarak kopyala',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: _asText()));
                if (context.mounted) showMessage(context, 'Transkript kopyalandı.');
              },
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'İpucu: Tarayıcıda Ctrl+P » "PDF olarak kaydet" ile bu sayfayı '
              'PDF\'e aktarabilirsiniz.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Center(
              child: Container(
                width: 760,
                color: Colors.white,
                padding: const EdgeInsets.all(32),
                child: DefaultTextStyle.merge(
                  style: const TextStyle(color: Colors.black, fontSize: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Center(
                        child: Text(
                          'İSTANBUL MEDENİYET ÜNİVERSİTESİ\nÖĞRENCİ TRANSKRİPTİ',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Öğrenci No: ${snap.student.studentNo}    '
                          'Ad Soyad: ${snap.student.name}'),
                      Text('Fakülte: Mühendislik ve Doğa Bilimleri    '
                          'Program: Bilgisayar Mühendisliği'),
                      const Divider(color: Colors.black),
                      for (final t in blocks) ...[
                        const SizedBox(height: 8),
                        Text(t.term, style: const TextStyle(fontWeight: FontWeight.bold)),
                        for (final (e, c) in t.rows)
                          Row(
                            children: [
                              SizedBox(width: 70, child: Text(c.code)),
                              Expanded(child: Text(c.name)),
                              SizedBox(width: 60, child: Text('${c.credit} | ${c.ects}')),
                              SizedBox(width: 30, child: Text(letterOf(e) ?? '-')),
                            ],
                          ),
                      ],
                      const Divider(color: Colors.black),
                      Text(
                        'GANO: ${snap.gano.toStringAsFixed(2)}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Bu belge ders projesi kapsamında örnek verilerle '
                        'üretilmiştir; resmî belge değildir.',
                        style: TextStyle(fontSize: 10, fontStyle: FontStyle.italic),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
