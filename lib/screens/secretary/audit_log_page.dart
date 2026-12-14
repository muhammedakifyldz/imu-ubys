import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';

/// İşlem kayıtları (audit log): kim, ne zaman, ne yaptı?
///
/// Girişler, hatalı denemeler, hesap kilitleri, not kaydetme / ilan /
/// düzeltme, ayar değişiklikleri ve başvuru kararları burada izlenir.
/// Kayıtlar değiştirilemez ve silinemez; şifreler asla yazılmaz.
class AuditLogPage extends StatefulWidget {
  const AuditLogPage({super.key});

  @override
  State<AuditLogPage> createState() => _AuditLogPageState();
}

class _AuditLogPageState extends State<AuditLogPage> {
  late final IDataService _service = context.read<IDataService>();
  late Future<List<AuditEntry>> _future = _service.getAuditLog();
  String _group = 'tumu';
  String _query = '';

  static const Map<String, String> _groups = {
    'tumu': 'Tümü',
    'guvenlik': 'Güvenlik',
    'not': 'Not işlemleri',
    'kayit': 'Kayıt / danışman',
    'basvuru': 'Başvurular',
    'yonetim': 'Yönetim',
  };

  static String _groupOf(String action) {
    if (action.startsWith('giris') ||
        action.startsWith('sifre') ||
        action.startsWith('hesap') ||
        action == 'cikis' ||
        action == 'kilit_ac') {
      return 'guvenlik';
    }
    if (action.startsWith('not') || action == 'sonuclandir' || action == 'yoklama') {
      return 'not';
    }
    if (action.startsWith('kayit') || action == 'ekle_birak' || action == 'yerlestirme') {
      return 'kayit';
    }
    if (action.startsWith('basvuru') || action.startsWith('itiraz')) return 'basvuru';
    return 'yonetim';
  }

  static (IconData, Color) _style(String action) => switch (_groupOf(action)) {
        'guvenlik' => action.contains('hata') || action.contains('kilit')
            ? (Icons.gpp_maybe, Colors.red)
            : (Icons.verified_user, Colors.teal),
        'not' => (Icons.grading, Colors.indigo),
        'kayit' => (Icons.how_to_reg, Colors.blue),
        'basvuru' => (Icons.gavel, Colors.deepOrange),
        _ => (Icons.settings, Colors.blueGrey),
      };

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<AuditEntry>>(
      future: _future,
      builder: (context, snapshot) {
        final state = buildAsyncState(snapshot);
        if (state != null) return state;
        final q = Helpers.normalize(_query);
        final list = snapshot.requireData
            .where((e) => _group == 'tumu' || _groupOf(e.action) == _group)
            .where((e) =>
                q.isEmpty ||
                Helpers.normalize('${e.userName} ${e.action} ${e.detail}').contains(q))
            .toList();
        final failures = snapshot.requireData
            .where((e) => e.action == 'giris_hata' || e.action == 'hesap_kilit')
            .length;
        return PageBody(
          maxWidth: 1000,
          children: [
            NoticeBanner(
              icon: Icons.policy_outlined,
              color: failures > 0 ? Colors.red : null,
              text: 'Kayıtlar değiştirilemez ve silinemez; şifreler hiçbir zaman '
                  'kaydedilmez. Hatalı giriş / kilitleme olayı: $failures.',
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    decoration: const InputDecoration(
                      isDense: true,
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Kullanıcı, işlem veya ayrıntı ara',
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                ),
                IconButton(
                  tooltip: 'Yenile',
                  onPressed: () => setState(() => _future = _service.getAuditLog()),
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Kopyala (CSV)',
                  onPressed: () async {
                    final text = [
                      'Zaman;Kullanıcı;Rol;İşlem;Ayrıntı',
                      for (final e in list)
                        '${e.at};${e.userName};${e.role};${e.action};${e.detail}',
                    ].join('\n');
                    await Clipboard.setData(ClipboardData(text: text));
                    if (context.mounted) showMessage(context, '${list.length} kayıt kopyalandı.');
                  },
                  icon: const Icon(Icons.copy_all_outlined),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final g in _groups.entries)
                  ChoiceChip(
                    label: Text(g.value),
                    selected: _group == g.key,
                    onSelected: (_) => setState(() => _group = g.key),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (list.isEmpty)
              const EmptyState(icon: Icons.history, message: 'Kayıt bulunamadı.'),
            for (final e in list.take(300))
              Card(
                margin: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  dense: true,
                  leading: Icon(_style(e.action).$1, color: _style(e.action).$2),
                  title: Text(e.detail),
                  subtitle: Text('${Helpers.formatDateTime(e.at)} • ${e.userName} '
                      '(${e.role}) • ${e.action}'),
                ),
              ),
            if (list.length > 300)
              Text('İlk 300 kayıt gösteriliyor (toplam ${list.length}).',
                  textAlign: TextAlign.center),
          ],
        );
      },
    );
  }
}
