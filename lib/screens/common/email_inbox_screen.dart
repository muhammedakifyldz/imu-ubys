import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// E-posta kutusu.
///
/// Uygulama harici bir posta sunucusu olmadan çalıştığı için sistemin
/// gönderdiği e-postalar "giden kutusu" tablosunda saklanır:
/// * Öğrenci / akademisyen kendisine gelenleri görür.
/// * Sekreter tüm gönderim kayıtlarını (log) görür.
/// Bir e-posta, cihazın e-posta uygulamasında (mailto:) da açılabilir.
class EmailInboxScreen extends StatelessWidget {
  const EmailInboxScreen({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(user.role == UserRole.sekreter
            ? 'Gönderilen E-postalar'
            : 'E-posta Kutusu'),
      ),
      body: EmailList(user: user),
    );
  }
}

/// E-posta listesi (sekreter panelinde sekme olarak da kullanılır).
class EmailList extends StatefulWidget {
  const EmailList({super.key, required this.user});

  final User user;

  @override
  State<EmailList> createState() => _EmailListState();
}

class _EmailListState extends State<EmailList> {
  late Future<List<EmailMessage>> _future;
  String _category = 'tumu';

  static const _categories = {
    'tumu': 'Tümü',
    'giris': 'Giriş bilgisi',
    'kayit': 'Ders kaydı',
    'duyuru': 'Duyuru',
    'istatistik': 'Ders raporu',
    'basvuru': 'Başvuru / Belge',
  };

  @override
  void initState() {
    super.initState();
    final all = widget.user.role == UserRole.sekreter;
    _future = context
        .read<IDataService>()
        .getEmails(toUserId: all ? null : widget.user.id);
  }

  static IconData _icon(String category) => switch (category) {
        'giris' => Icons.key,
        'kayit' => Icons.event_note,
        'duyuru' => Icons.campaign,
        'istatistik' => Icons.insights,
        _ => Icons.mail_outline,
      };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<EmailMessage>>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final list = snapshot.requireData
            .where((m) => _category == 'tumu' || m.category == _category)
            .toList();
        return Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                children: [
                  for (final c in _categories.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(c.value),
                        selected: _category == c.key,
                        onSelected: (_) => setState(() => _category = c.key),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: list.isEmpty
                  ? const EmptyState(
                      icon: Icons.inbox_outlined,
                      message: 'E-posta bulunmuyor.',
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                      itemCount: list.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final m = list[i];
                        return ListTile(
                          leading: CircleAvatar(child: Icon(_icon(m.category))),
                          title: Text(
                            m.subject,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            '${m.fromName} » ${m.toAddress}\n'
                            '${Helpers.formatDateTime(m.createdAt)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          onTap: () => _showEmail(context, m),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  void _showEmail(BuildContext context, EmailMessage m) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(m.subject),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                InfoRow(Icons.person_outline, 'Kimden: ${m.fromName}'),
                InfoRow(Icons.alternate_email, 'Kime: ${m.toAddress}'),
                InfoRow(Icons.schedule, Helpers.formatDateTime(m.createdAt)),
                const Divider(height: 24),
                SelectableText(m.body),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.open_in_new),
            label: const Text('E-posta uygulamasında aç'),
            onPressed: () => openMailApp(m.toAddress, m.subject, m.body),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Kapat'),
          ),
        ],
      ),
    );
  }
}

/// Cihazın e-posta uygulamasını hazır alıcı/konu/metinle açar (mailto:).
Future<bool> openMailApp(String to, String subject, String body) {
  final uri = Uri(
    scheme: 'mailto',
    path: to,
    query: 'subject=${Uri.encodeComponent(subject)}'
        '&body=${Uri.encodeComponent(body)}',
  );
  return launchUrl(uri);
}
