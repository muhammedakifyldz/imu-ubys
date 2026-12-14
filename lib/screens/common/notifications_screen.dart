import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// Bildirim listesi. Açılınca tüm bildirimler okundu sayılır.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.user});

  final User user;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<AppNotification>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<AppNotification>> _load() async {
    // Önce okunmamışları al (vurgulamak için), sonra okundu işaretle.
    final list = await _service.getNotifications(widget.user.id);
    await _service.markNotificationsRead(widget.user.id);
    return list;
  }

  static IconData _icon(String type) => switch (type) {
        'kayit' => Icons.how_to_reg,
        'not' => Icons.grading,
        'duyuru' => Icons.campaign,
        'mesaj' => Icons.chat_bubble_outline,
        'sinav' => Icons.quiz_outlined,
        'kart' => Icons.account_balance_wallet_outlined,
        'danisman' => Icons.supervisor_account,
        'yoklama' => Icons.warning_amber,
        _ => Icons.notifications_none,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Bildirimler')),
      body: FutureBuilder<List<AppNotification>>(
        future: _future,
        builder: (context, snapshot) {
          final state = buildAsyncState(snapshot);
          if (state != null) return state;
          final list = snapshot.requireData;
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.notifications_off_outlined,
              message: 'Bildiriminiz yok.',
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 6),
            itemBuilder: (context, i) {
              final n = list[i];
              return Card(
                margin: EdgeInsets.zero,
                color: n.isRead ? null : scheme.primaryContainer,
                child: ListTile(
                  leading: CircleAvatar(child: Icon(_icon(n.type))),
                  title: Text(
                    n.title,
                    style: TextStyle(
                      fontWeight: n.isRead ? null : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${n.body}\n${Helpers.formatDateTime(n.createdAt)}',
                  ),
                  isThreeLine: true,
                ),
              );
            },
          );
        },
      ),
    );
  }
}
