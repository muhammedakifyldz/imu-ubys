import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../widgets/common_widgets.dart';

/// Eğitim Kataloğu: Fakülte > Bölüm > Program kırılımı ve programın
/// tanımı, çıktıları ve yarıyıl bazlı öğretim planı.
class CatalogPage extends StatefulWidget {
  const CatalogPage({super.key});

  @override
  State<CatalogPage> createState() => _CatalogPageState();
}

class _CatalogPageState extends State<CatalogPage> {
  late final IDataService _service = context.read<IDataService>();
  late final Future<(List<Course>, Map<String, Classroom>)> _future = _load();
  int _tab = 2;

  Future<(List<Course>, Map<String, Classroom>)> _load() async =>
      (await _service.getCourses(), await _service.classroomMap());

  static const _faculty = 'Mühendislik ve Doğa Bilimleri Fakültesi';
  static const _department = 'Bilgisayar Mühendisliği Bölüm Başkanlığı';
  static const _program = 'Bilgisayar Mühendisliği';

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 900;
      final content = _content(context);
      if (!wide) return content;
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 300, child: _tree(context)),
          const VerticalDivider(width: 1),
          Expanded(child: content),
        ],
      );
    });
  }

  Widget _tree(BuildContext context) {
    final selected = Theme.of(context).colorScheme.secondary;
    Widget node(String text, double indent, {bool open = false, bool sel = false}) =>
        Padding(
          padding: EdgeInsets.only(left: indent, top: 4, bottom: 4),
          child: Row(
            children: [
              Icon(
                sel
                    ? Icons.label
                    : open
                        ? Icons.arrow_drop_down
                        : Icons.arrow_right,
                size: 18,
                color: sel ? selected : null,
              ),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontWeight: sel ? FontWeight.bold : null,
                    color: sel ? selected : null,
                  ),
                ),
              ),
            ],
          ),
        );
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        node('Rektörlük', 0, open: true),
        node('Hukuk Fakültesi Dekanlığı', 16),
        node('Edebiyat Fakültesi Dekanlığı', 16),
        node('$_faculty Dekanlığı', 16, open: true),
        node('Biyomedikal Mühendisliği Bölüm Başkanlığı', 32),
        node(_department, 32, open: true),
        node(_program, 48, sel: true),
        node('Bilgisayar Mühendisliği ÇAP', 48),
        node('Elektrik-Elektronik Mühendisliği Bölüm Başkanlığı', 32),
        node('Endüstri Mühendisliği Bölüm Başkanlığı', 32),
        node('Sağlık Bilimleri Fakültesi Dekanlığı', 16),
      ],
    );
  }

  Widget _content(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const NoticeBanner(
          icon: Icons.account_tree_outlined,
          text: '$_faculty Dekanlığı • $_department / $_program',
        ),
        const SizedBox(height: 12),
        ChoiceSegments<int>(
          options: const [
            (0, Icons.info_outline, 'Program Tanımı'),
            (1, Icons.checklist_rtl, 'Program Çıktıları'),
            (2, Icons.table_chart_outlined, 'Öğretim Planı'),
          ],
          selected: _tab,
          onChanged: (v) => setState(() => _tab = v),
        ),
        const SizedBox(height: 12),
        if (_tab == 0)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Bilgisayar Mühendisliği lisans programı, yazılım, donanım ve '
                'veri sistemlerinin tasarımı, geliştirilmesi ve yönetimi '
                'konularında nitelikli mühendisler yetiştirmeyi amaçlar. '
                'Program 8 yarıyıl ve 240 AKTS\'den oluşur; öğretim dili '
                'Türkçedir. Mezunlar "Bilgisayar Mühendisi" unvanı alır.',
              ),
            ),
          ),
        if (_tab == 1)
          Card(
            child: Column(
              children: [
                for (final (i, o) in const [
                  'Matematik, fen ve mühendislik bilgilerini problem çözümünde uygular.',
                  'Karmaşık yazılım sistemlerini analiz eder ve tasarlar.',
                  'Modern geliştirme araçlarını ve teknikleri etkin kullanır.',
                  'Veri toplar, analiz eder ve sonuçları yorumlar.',
                  'Disiplin içi ve çok disiplinli takımlarda çalışır.',
                  'Mesleki ve etik sorumluluk bilincine sahiptir.',
                  'Yaşam boyu öğrenmenin gerekliliğinin bilincindedir.',
                ].indexed)
                  ListTile(
                    leading: CircleAvatar(radius: 14, child: Text('${i + 1}')),
                    title: Text(o),
                  ),
              ],
            ),
          ),
        if (_tab == 2)
          FutureBuilder<(List<Course>, Map<String, Classroom>)>(
            future: _future,
            builder: (context, snapshot) {
              final state = buildAsyncState(snapshot);
              if (state != null) return state;
              final (courses, rooms) = snapshot.requireData;
              final bySemester = <int, List<Course>>{};
              for (final c in courses) {
                bySemester.putIfAbsent(c.classYear * 2 - 1, () => []).add(c);
              }
              final keys = bySemester.keys.toList()..sort();
              return Column(
                children: [
                  for (final s in keys)
                    _SemesterTable(
                      semester: s,
                      courses: bySemester[s]!,
                      rooms: rooms,
                      headerColor: colors.surfaceContainerHighest,
                    ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _SemesterTable extends StatelessWidget {
  const _SemesterTable({
    required this.semester,
    required this.courses,
    required this.rooms,
    required this.headerColor,
  });

  final int semester;
  final List<Course> courses;
  final Map<String, Classroom> rooms;
  final Color headerColor;

  /// Haftalık ders saati: başlangıç-bitiş aralığından.
  static int _hours(Course c) {
    int m(String t) => int.parse(t.split(':')[0]) * 60 + int.parse(t.split(':')[1]);
    return ((m(c.endTime) - m(c.startTime)) / 50).round();
  }

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final c in courses)
        () {
          final hours = _hours(c);
          final extra = (hours - c.credit).clamp(0, 10);
          final isLab = rooms[c.classroomId]?.type == 'Laboratuvar';
          return (
            c,
            c.credit,
            isLab ? 0 : extra,
            isLab ? extra : 0,
          );
        }(),
    ];
    final totals = rows.fold<(int, int, int, int, int)>(
      (0, 0, 0, 0, 0),
      (t, r) => (
        t.$1 + r.$2,
        t.$2 + r.$3,
        t.$3 + r.$4,
        t.$4 + r.$1.credit,
        t.$5 + r.$1.ects,
      ),
    );
    const bold = TextStyle(fontWeight: FontWeight.bold);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: headerColor,
            padding: const EdgeInsets.all(10),
            child: Text(
              '$semester. Yarıyıl',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingTextStyle: bold,
              columnSpacing: 18,
              columns: const [
                DataColumn(label: Text('Ders Kodu')),
                DataColumn(label: Text('Ders Adı')),
                DataColumn(label: Text('Ders Tipi')),
                DataColumn(label: Text('Dil')),
                DataColumn(label: Text('Teorik'), numeric: true),
                DataColumn(label: Text('Uygulama'), numeric: true),
                DataColumn(label: Text('Lab'), numeric: true),
                DataColumn(label: Text('Yerel Kredi'), numeric: true),
                DataColumn(label: Text('AKTS'), numeric: true),
              ],
              rows: [
                for (final (c, t, u, l) in rows)
                  DataRow(cells: [
                    DataCell(Tag(c.code, color: Theme.of(context).colorScheme.secondary)),
                    DataCell(Text(c.name)),
                    DataCell(Text(c.type)),
                    const DataCell(Text('Türkçe')),
                    DataCell(Text('$t')),
                    DataCell(Text('$u')),
                    DataCell(Text('$l')),
                    DataCell(Text('${c.credit}')),
                    DataCell(Text('${c.ects}')),
                  ]),
                DataRow(cells: [
                  const DataCell(Text('')),
                  const DataCell(Text('')),
                  const DataCell(Text('')),
                  const DataCell(Text('Toplam:', style: bold)),
                  DataCell(Text('${totals.$1}', style: bold)),
                  DataCell(Text('${totals.$2}', style: bold)),
                  DataCell(Text('${totals.$3}', style: bold)),
                  DataCell(Text('${totals.$4}', style: bold)),
                  DataCell(Text('${totals.$5}', style: bold)),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
