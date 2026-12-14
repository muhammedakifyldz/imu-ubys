import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_queries.dart';
import '../../services/data_service.dart';
import '../../utils/graduation.dart';
import '../../widgets/common_widgets.dart';

/// Mezuniyet kontrolü (İMÜ Lisans Yönetmeliği): tüm dersler başarılı,
/// en az 240 AKTS ve AGNO en az 2,00. Şartları sağlayan öğrenci "Mezun"
/// durumuna alınır; onur / yüksek onur belirtilir.
class GraduationPage extends StatefulWidget {
  const GraduationPage({super.key});

  @override
  State<GraduationPage> createState() => _GraduationPageState();
}

class _Row {
  final User student;
  final GraduationCheck check;
  _Row(this.student, this.check);
}

class _GraduationPageState extends State<GraduationPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<_Row>> _future = _load();
  bool _onlyFinalYear = true;

  Future<List<_Row>> _load() async {
    final courses = await _service.courseMap();
    final rows = <_Row>[];
    for (final s in await _service.getUsers(role: UserRole.ogrenci)) {
      final history = await _service.getEnrollments(studentId: s.id);
      rows.add(_Row(s, GraduationCheck.of(history, courses)));
    }
    rows.sort((a, b) => b.check.completedEcts.compareTo(a.check.completedEcts));
    return rows;
  }

  Future<void> _graduate(_Row r) async {
    final ok = await confirm(
      context,
      title: 'Mezuniyet',
      message: '${r.student.name} mezun olarak işaretlenecek'
          '${r.check.honor == null ? '' : ' (${r.check.honor})'}. Diploma '
          'hazırlığı başlatılır.',
      okText: 'Mezun et',
    );
    if (!ok || !mounted) return;
    await runGuarded(
      context,
      () => _service.setStudentStatus(r.student.id, StudentStatus.mezun,
          note: 'Mezuniyet kontrolü'),
      success: '${r.student.name} mezun edildi.',
    );
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<_Row>>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final rows = snapshot.requireData
            .where((r) => !_onlyFinalYear || r.student.classYear >= 4)
            .toList();
        final eligible = rows.where((r) => r.check.eligible).length;
        return PageBody(
          maxWidth: 900,
          children: [
            const NoticeBanner(
              icon: Icons.school_outlined,
              text: 'Mezuniyet şartları: programdaki tüm derslerin başarıyla '
                  'tamamlanması, en az ${GraduationCheck.requiredEcts} AKTS ve '
                  'AGNO en az 2,00. AGNO 3,00-3,49 onur, 3,50 ve üzeri yüksek onur. '
                  'DC/DD notları AGNO 1,80\'in üzerindeyse geçer sayılır.',
            ),
            Row(
              children: [
                Expanded(
                  child: Text('$eligible / ${rows.length} öğrenci mezuniyet şartlarını sağlıyor',
                      style: Theme.of(context).textTheme.titleSmall),
                ),
                FilterChip(
                  label: const Text('Yalnızca 4. sınıf'),
                  selected: _onlyFinalYear,
                  onSelected: (v) => setState(() => _onlyFinalYear = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (rows.isEmpty)
              const EmptyState(icon: Icons.school_outlined, message: 'Öğrenci yok.'),
            for (final r in rows)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${r.student.studentNo} ${r.student.name} • '
                              '${r.student.classYear}. sınıf',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ),
                          if (r.student.status == StudentStatus.mezun)
                            const Tag('Mezun', color: Colors.green, icon: Icons.school)
                          else if (r.check.eligible)
                            FilledButton.icon(
                              onPressed: () => _graduate(r),
                              icon: const Icon(Icons.school),
                              label: const Text('Mezun et'),
                            )
                          else
                            const Tag('Şartlar eksik', color: Colors.orange),
                        ],
                      ),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: (r.check.completedEcts / GraduationCheck.requiredEcts)
                            .clamp(0.0, 1.0),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Tag('${r.check.completedEcts}/${GraduationCheck.requiredEcts} AKTS',
                              color: r.check.ectsOk ? Colors.green : Colors.blueGrey),
                          Tag('AGNO ${r.check.gano.toStringAsFixed(2)}',
                              color: r.check.ganoOk ? Colors.green : Colors.red),
                          if (r.check.honor != null)
                            Tag(r.check.honor!, color: Colors.amber.shade800, icon: Icons.star),
                          if (r.check.failedCodes.isNotEmpty)
                            Tag('Başarısız: ${r.check.failedCodes.join(', ')}', color: Colors.red),
                        ],
                      ),
                      if (r.check.missingMandatory.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            'Henüz tamamlanmamış zorunlu dersler: '
                            '${r.check.missingMandatory.join(', ')}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
