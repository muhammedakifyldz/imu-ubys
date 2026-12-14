import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import 'student_snapshot.dart';

enum _View { gun, hafta, ay, gundem }

/// Haftalık Ders Programı — Gün / Hafta / Ay / Gündem görünümleri.
/// Ders blokları: ders kodu ve adı, öğretim üyesi, derslik, saat aralığı.
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, required this.user});

  final User user;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  late final Future<StudentSnapshot> _future =
      StudentSnapshot.load(context.read<IDataService>(), widget.user);
  _View _view = _View.hafta;
  DateTime _anchor = DateTime.now();

  /// Dersler bu tarihler arasında yapılır (akademik takvim).
  static final DateTime termStart = DateTime(2026, 9, 28);
  static final DateTime termEnd = DateTime(2027, 1, 8);

  static const _months = [
    'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', //
    'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
  ];

  DateTime get _day => DateTime(_anchor.year, _anchor.month, _anchor.day);
  DateTime get _monday => _day.subtract(Duration(days: _day.weekday - 1));

  bool _inTerm(DateTime d) => !d.isBefore(termStart) && !d.isAfter(termEnd);

  List<Course> _on(List<Course> courses, DateTime d) {
    if (!_inTerm(d) || d.weekday > 5) return const [];
    return courses.where((c) => c.day == d.weekday).toList()
      ..sort((a, b) => a.startTime.compareTo(b.startTime));
  }

  void _move(int dir) {
    setState(() {
      _anchor = switch (_view) {
        _View.gun => _anchor.add(Duration(days: dir)),
        _View.hafta || _View.gundem => _anchor.add(Duration(days: 7 * dir)),
        _View.ay => DateTime(_anchor.year, _anchor.month + dir, 1),
      };
    });
  }

  String _rangeText() {
    String long(DateTime d) =>
        '${d.day} ${_months[d.month - 1]} ${d.year} ${Helpers.weekdayName(d)}';
    return switch (_view) {
      _View.gun => long(_day),
      _View.hafta =>
        '${long(_monday)} - ${long(_monday.add(const Duration(days: 6)))}',
      _View.ay => '${_months[_anchor.month - 1]} ${_anchor.year}',
      _View.gundem =>
        '${Helpers.formatDate(_day)} - ${Helpers.formatDate(_day.add(const Duration(days: 13)))}',
    };
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final snap = snapshot.requireData;
        final courses = snap.activeCourses;
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton(
                    onPressed: () => setState(() => _anchor = DateTime.now()),
                    child: const Text('Bugün'),
                  ),
                  IconButton.outlined(
                    onPressed: () => _move(-1),
                    icon: const Icon(Icons.chevron_left),
                  ),
                  IconButton.outlined(
                    onPressed: () => _move(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                  Text(_rangeText(), style: Theme.of(context).textTheme.titleSmall),
                  SegmentedButton<_View>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: _View.gun, label: Text('Gün')),
                      ButtonSegment(value: _View.hafta, label: Text('Hafta')),
                      ButtonSegment(value: _View.ay, label: Text('Ay')),
                      ButtonSegment(value: _View.gundem, label: Text('Gündem')),
                    ],
                    selected: {_view},
                    onSelectionChanged: (v) => setState(() => _view = v.first),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: courses.isEmpty
                  ? const EmptyState(
                      icon: Icons.calendar_view_week,
                      message: 'Programınızda ders yok.',
                    )
                  : switch (_view) {
                      _View.gun => _TimeGrid(
                          days: [_day],
                          coursesOn: (d) => _on(courses, d),
                          snap: snap,
                        ),
                      _View.hafta => _TimeGrid(
                          days: [
                            for (var i = 0; i < 7; i++)
                              _monday.add(Duration(days: i)),
                          ],
                          coursesOn: (d) => _on(courses, d),
                          snap: snap,
                        ),
                      _View.ay => _month(context, courses),
                      _View.gundem => _agenda(context, courses, snap),
                    },
            ),
          ],
        );
      },
    );
  }

  Widget _month(BuildContext context, List<Course> courses) {
    final first = DateTime(_anchor.year, _anchor.month, 1);
    final start = first.subtract(Duration(days: first.weekday - 1));
    final today = DateTime.now();
    final colors = Theme.of(context).colorScheme;
    const names = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        Row(
          children: [
            for (final n in names)
              Expanded(
                child: Center(
                  child: Text(n, style: const TextStyle(fontWeight: FontWeight.bold)),
                ),
              ),
          ],
        ),
        for (var w = 0; w < 6; w++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < 7; i++)
                Builder(builder: (context) {
                  final d = start.add(Duration(days: w * 7 + i));
                  final inMonth = d.month == _anchor.month;
                  final isToday = d.year == today.year &&
                      d.month == today.month &&
                      d.day == today.day;
                  final list = _on(courses, d);
                  return Expanded(
                    child: InkWell(
                      onTap: () => setState(() {
                        _anchor = d;
                        _view = _View.gun;
                      }),
                      child: Container(
                        height: 92,
                        margin: const EdgeInsets.all(1),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: isToday
                              ? colors.secondaryContainer
                              : inMonth
                                  ? colors.surface
                                  : colors.surfaceContainerHighest,
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${d.day}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: inMonth ? null : colors.outline,
                              ),
                            ),
                            for (final c in list.take(3))
                              Container(
                                width: double.infinity,
                                margin: const EdgeInsets.only(top: 2),
                                padding: const EdgeInsets.symmetric(horizontal: 2),
                                color: _TimeGrid.blockColor,
                                child: Text(
                                  c.code,
                                  maxLines: 1,
                                  overflow: TextOverflow.clip,
                                  style: const TextStyle(color: Colors.white, fontSize: 10),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          ),
      ],
    );
  }

  Widget _agenda(BuildContext context, List<Course> courses, StudentSnapshot snap) {
    final days = [
      for (var i = 0; i < 14; i++) _day.add(Duration(days: i)),
    ].where((d) => _on(courses, d).isNotEmpty).toList();
    if (days.isEmpty) {
      return const EmptyState(
        icon: Icons.event_busy,
        message: 'Bu aralıkta ders yok (dönem dışı veya tatil).',
      );
    }
    return PageBody(
      maxWidth: 760,
      children: [
        for (final d in days) ...[
          SectionHeader(Helpers.formatDateKey(Helpers.dateKey(d)), icon: Icons.event),
          for (final c in _on(courses, d))
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                leading: Container(width: 6, color: _TimeGrid.blockColor),
                title: Text(c.fullName),
                subtitle: Text(
                  '${c.timeRange} • ${snap.teacherName(c)} • ${snap.roomName(c)}',
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Saat ızgarası (Gün ve Hafta görünümü).
class _TimeGrid extends StatelessWidget {
  const _TimeGrid({
    required this.days,
    required this.coursesOn,
    required this.snap,
  });

  static const Color blockColor = Color(0xFF0288D1);
  static const int firstHour = 8;
  static const int lastHour = 19;
  static const double hourHeight = 64;
  static const double timeColWidth = 56;

  final List<DateTime> days;
  final List<Course> Function(DateTime) coursesOn;
  final StudentSnapshot snap;

  static double _offset(String hhmm) {
    final p = hhmm.split(':');
    final minutes = (int.parse(p[0]) - firstHour) * 60 + int.parse(p[1]);
    return minutes / 60 * hourHeight;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final today = DateTime.now();
    const names = ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz'];
    final gridHeight = (lastHour - firstHour) * hourHeight;

    return LayoutBuilder(builder: (context, constraints) {
      final minCol = days.length == 1 ? 240.0 : 150.0;
      final colWidth = ((constraints.maxWidth - timeColWidth) / days.length)
          .clamp(minCol, 600.0);
      final width = timeColWidth + colWidth * days.length;

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: width,
          child: Column(
            children: [
              Row(
                children: [
                  const SizedBox(width: timeColWidth),
                  for (final d in days)
                    Container(
                      width: colWidth,
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                      color: _same(d, today) ? colors.secondaryContainer : null,
                      child: Text(
                        '${names[d.weekday - 1]} ${d.day.toString().padLeft(2, '0')}/'
                        '${d.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                ],
              ),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  child: SizedBox(
                    height: gridHeight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: timeColWidth,
                          child: Column(
                            children: [
                              for (var h = firstHour; h < lastHour; h++)
                                SizedBox(
                                  height: hourHeight,
                                  child: Align(
                                    alignment: Alignment.topCenter,
                                    child: Text(
                                      '${h.toString().padLeft(2, '0')}:00',
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        for (final d in days)
                          Container(
                            width: colWidth,
                            decoration: BoxDecoration(
                              color: _same(d, today)
                                  ? colors.secondaryContainer.withValues(alpha: 0.35)
                                  : null,
                              border: Border(
                                left: BorderSide(color: colors.outlineVariant),
                              ),
                            ),
                            child: Stack(
                              children: [
                                for (var h = 0; h < lastHour - firstHour; h++)
                                  Positioned(
                                    top: h * hourHeight,
                                    left: 0,
                                    right: 0,
                                    child: Divider(height: 1, color: colors.outlineVariant),
                                  ),
                                for (final c in coursesOn(d))
                                  Positioned(
                                    top: _offset(c.startTime),
                                    height: _offset(c.endTime) - _offset(c.startTime),
                                    left: 3,
                                    right: 3,
                                    child: _Block(course: c, snap: snap),
                                  ),
                              ],
                            ),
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
    });
  }

  static bool _same(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _Block extends StatelessWidget {
  const _Block({required this.course, required this.snap});

  final Course course;
  final StudentSnapshot snap;

  @override
  Widget build(BuildContext context) {
    final c = course;
    return Container(
      padding: const EdgeInsets.all(4),
      color: _TimeGrid.blockColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${c.code} ${c.name}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 11,
            ),
          ),
          Flexible(
            child: Text(
              '${snap.teacherName(c)} | ${snap.roomName(c)} | ${c.timeRange}',
              overflow: TextOverflow.fade,
              style: const TextStyle(color: Colors.white, fontSize: 10),
            ),
          ),
        ],
      ),
    );
  }
}
