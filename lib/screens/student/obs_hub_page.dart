import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/role_shell.dart';
import '../common/portal_home.dart';
import 'student_snapshot.dart';

/// "Öğrenci Bilgi Ekranı" — ÜBYS'deki ikon ızgaralı merkez ekran.
///
/// Üstte öğrenci özeti (sınıf, yarıyıl, GANO, AKTS) ve kısa yollar
/// (transkript, danışman, harç, kayıt özeti); altta renkli işlem kutuları.
class ObsHubPage extends StatefulWidget {
  const ObsHubPage({super.key, required this.user});

  final User user;

  @override
  State<ObsHubPage> createState() => _ObsHubPageState();
}

class _ObsHubPageState extends State<ObsHubPage> {
  late final Future<StudentSnapshot> _future =
      StudentSnapshot.load(context.read<IDataService>(), widget.user);

  static const _tiles = [
    ('derslerim', Icons.menu_book, 'Derslerim'),
    ('canli', Icons.laptop, 'Canlı Derslerim'),
    ('takvim', Icons.calendar_month, 'Takvim'),
    ('sinavlar', Icons.quiz_outlined, 'Online Sınav'),
    ('sinavprogrami', Icons.event_available_outlined, 'Sınav Programı'),
    ('basvurular', Icons.assignment_late_outlined, 'Mazeret / İtiraz / Dondurma'),
    ('secim', Icons.sync, 'Ders Seçimi'),
    ('program', Icons.calendar_view_week, 'Ders Programı'),
    ('devamsizlik', Icons.fact_check_outlined, 'Devamsızlık'),
    ('belge', Icons.file_present_outlined, 'Belge Talebi'),
    ('cap', Icons.call_split, 'ÇAP / Yandal'),
    ('erasmus', Icons.flight_takeoff, 'Erasmus'),
    ('kart', Icons.credit_card, 'Kartım & Yemekhane'),
    ('katalog', Icons.account_tree_outlined, 'Eğitim Kataloğu'),
  ];

  void _dialog(String title, List<Widget> children) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }

  void _other(String which, StudentSnapshot snap) {
    switch (which) {
      case 'harc':
        _dialog('Harç Bilgileri', [
          InfoRow(Icons.calendar_today, 'Dönem: ${snap.settings.term}'),
          const InfoRow(Icons.payments_outlined, 'Öğrenim ücreti: 0,00 ₺ (normal öğretim)'),
          const InfoRow(Icons.check_circle_outline, 'Harç borcunuz bulunmamaktadır.'),
        ]);
      case 'danisman':
        final a = snap.advisor;
        _dialog('Danışman Bilgileri', [
          if (a == null)
            const Text('Danışman atanmamış.')
          else ...[
            InfoRow(Icons.person, a.displayName),
            InfoRow(Icons.alternate_email, a.email),
            const InfoRow(Icons.meeting_room_outlined, 'Görüşme: ofis saatlerinde'),
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: () {
                Navigator.pop(context);
                ShellScope.maybeOf(context)?.open('mesajlar');
              },
              icon: const Icon(Icons.chat_bubble_outline),
              label: const Text('Danışmana mesaj gönder'),
            ),
          ],
        ]);
      case 'ozet':
        _dialog('Ders Kayıt Özeti — ${snap.settings.term}', [
          for (final e in snap.current)
            InfoRow(
              e.status.isActive ? Icons.check_circle_outline : Icons.info_outline,
              '${snap.courses[e.courseId]?.code ?? e.courseId} • ${e.status.label}',
            ),
          const Divider(),
          Text('Toplam: ${snap.active.length} ders, ${snap.activeEcts} AKTS',
              style: const TextStyle(fontWeight: FontWeight.bold)),
        ]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context);
    return FutureBuilder<StudentSnapshot>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final snap = snapshot.requireData;
        final s = snap.student;
        final colors = Theme.of(context).colorScheme;
        final gano = snap.hasHistory ? snap.gano.toStringAsFixed(2) : '-';
        Widget stat(String label, String value) => Expanded(
              child: Column(
                children: [
                  Text(value,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700)),
                  Text(label, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            );
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
          children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 980),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 2),
                            Text(
                              '${s.studentNo} • Mühendislik ve Doğa Bilimleri Fakültesi • '
                              '${s.department} (Lisans)',
                              style: TextStyle(color: colors.onSurfaceVariant),
                            ),
                            const SizedBox(height: 14),
                            Row(
                              children: [
                                stat('Sınıf', '${s.classYear}'),
                                stat('Yarıyıl', '${s.classYear * 2 - 1}'),
                                stat('GANO', gano),
                                stat('Bu dönem AKTS', '${snap.activeEcts}'),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ActionChip(
                                  avatar: const Icon(Icons.description_outlined, size: 18),
                                  label: const Text('Transkript'),
                                  onPressed: () => shell?.open('transkript'),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.person_outline, size: 18),
                                  label: const Text('Danışman'),
                                  onPressed: () => _other('danisman', snap),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.payments_outlined, size: 18),
                                  label: const Text('Harç'),
                                  onPressed: () => _other('harc', snap),
                                ),
                                ActionChip(
                                  avatar: const Icon(Icons.list_alt, size: 18),
                                  label: const Text('Kayıt özeti'),
                                  onPressed: () => _other('ozet', snap),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    HomeSection(
                      title: 'Öğrenci işlemleri',
                      icon: Icons.apps_rounded,
                      child: QuickGrid(
                        minTile: 110,
                        children: [
                          for (final (id, icon, label) in _tiles)
                            if (shell?.destinations.any((d) => d.id == id) ?? false)
                              QuickTile(
                                icon: icon,
                                label: label,
                                color: destinationColor(id),
                                onTap: () => shell?.open(id),
                              ),
                        ],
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
