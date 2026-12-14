import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import 'portal_home.dart';

/// Ana portalda "Bugünkü Dersler" kartı (öğrenci ve akademisyen).
class TodayClassesCard extends StatefulWidget {
  const TodayClassesCard({super.key, required this.user});

  final User user;

  @override
  State<TodayClassesCard> createState() => _TodayClassesCardState();
}

class _TodayClassesCardState extends State<TodayClassesCard> {
  late final Future<(List<Course>, Map<String, Classroom>, Map<String, User>)>
      _future = _load();

  Future<(List<Course>, Map<String, Classroom>, Map<String, User>)>
      _load() async {
    final service = context.read<IDataService>();
    final courses = widget.user.role == UserRole.hoca
        ? await service.getCourses(teacherId: widget.user.id)
        : await service.activeCoursesOf(widget.user.id);
    return (courses, await service.classroomMap(), await service.userMap());
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().weekday;
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder(
      future: _future,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final (courses, rooms, users) = snapshot.requireData;
        List<Course> on(int day) => courses.where((c) => c.day == day).toList()
          ..sort((a, b) => a.startTime.compareTo(b.startTime));
        var list = on(today);
        var title = 'Bugünkü dersler';
        if (list.isEmpty) {
          // Bugün ders yoksa sıradaki ders gününü göster.
          for (var i = 1; i <= 7; i++) {
            final day = (today - 1 + i) % 7 + 1;
            final next = on(day);
            if (next.isNotEmpty) {
              list = next;
              title = 'Sıradaki dersler • ${_days[day - 1]}';
              break;
            }
          }
        }
        return HomeSection(
          title: title,
          icon: Icons.today_outlined,
          child: Column(
            children: [
              if (list.isEmpty)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Bu dönem ders programınız boş.'),
                ),
              for (final c in list)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Container(
                        width: 58,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: colors.secondary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            Text(c.startTime,
                                style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: colors.secondary)),
                            Text(c.endTime,
                                style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(c.fullName,
                                style: const TextStyle(fontWeight: FontWeight.w600)),
                            Text(
                              '${rooms[c.classroomId]?.name ?? '-'}'
                              '${widget.user.role == UserRole.hoca ? '' : ' • ${users[c.teacherId]?.displayName ?? ''}'}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  static const _days = [
    'Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar', //
  ];
}
