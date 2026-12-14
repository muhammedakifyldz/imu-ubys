import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import 'student_snapshot.dart';

/// Devamsızlık: her ders için devamsızlık sayısı, sınıra yakınlık çubuğu
/// ve tarih tarih Var/Yok listesi.
class StudentAttendancePage extends StatefulWidget {
  const StudentAttendancePage({super.key, required this.user});

  final User user;

  @override
  State<StudentAttendancePage> createState() => _StudentAttendancePageState();
}

class _StudentAttendancePageState extends State<StudentAttendancePage> {
  late final Future<StudentSnapshot> _future =
      StudentSnapshot.load(context.read<IDataService>(), widget.user);

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<StudentSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final snap = snapshot.requireData;
        final courses = snap.activeCourses;
        if (courses.isEmpty) {
          return const EmptyState(
            icon: Icons.fact_check_outlined,
            message: 'Kayıtlı dersiniz yok.',
          );
        }
        final colors = Theme.of(context).colorScheme;
        return PageBody(
          maxWidth: 860,
          children: [
            Card(
              child: ListTile(
                leading: const Icon(Icons.info_outline),
                title: Text(
                  'Devam zorunluluğu: teorik derslerde %70 (en çok '
                  '${Helpers.maxAbsenceFor(false)} hafta), uygulamalı derslerde %80 '
                  '(en çok ${Helpers.maxAbsenceFor(true)} hafta). Aşılırsa ders "DZ" '
                  'ile sonuçlanır; final ve bütünlemeye girilemez.',
                ),
              ),
            ),
            for (final c in courses)
              Builder(builder: (context) {
                final absent = snap.absences(c.id);
                final total = snap.sessions(c.id);
                final limit = Helpers.maxAbsenceFor(c.practical);
                final over = absent > limit;
                final atLimit = absent == limit;
                final color = over
                    ? colors.error
                    : atLimit
                        ? Colors.orange
                        : Colors.green;
                final records = snap.attendance
                    .where((a) => a.courseId == c.id)
                    .toList()
                  ..sort((a, b) => b.date.compareTo(a.date));
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    title: Text(c.fullName),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Text(
                          '$absent / $limit hafta devamsız • '
                          '$total oturum'
                          '${over ? ' • SINIR AŞILDI' : atLimit ? ' • Sınırda!' : ''}',
                          style: TextStyle(color: color, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: (absent / limit).clamp(0.0, 1.0),
                          color: color,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                    children: [
                      for (final r in records)
                        ListTile(
                          dense: true,
                          leading: Icon(
                            r.isPresent ? Icons.check_circle : Icons.cancel,
                            color: r.isPresent ? Colors.green : colors.error,
                          ),
                          title: Text(Helpers.formatDateKey(r.date)),
                          trailing: Text(r.isPresent ? 'Var' : 'Yok'),
                        ),
                    ],
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
