import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/app_models.dart';
import '../../services/data_service.dart';
import '../../utils/helpers.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/role_shell.dart';
import 'notifications_screen.dart';
import '../../utils/app_images.dart';
import '../../widgets/slot_image.dart';
import '../../widgets/profile_avatar.dart';

/// Ana sayfa (üç rol için ortak).
///
/// Yukarıdan aşağı: karşılama kartı (dönem ve tarih), role özel özet
/// (uyarılar, bugünkü dersler), renkli hızlı erişim kutuları, son
/// bildirimler ve faydalı bağlantılar. Geniş ekranda iki sütun.
class PortalHome extends StatefulWidget {
  const PortalHome({
    super.key,
    required this.user,
    this.summary,
    this.defaultShortcuts = const [],
  });

  final User user;

  /// Role özel özet (ör. öğrenci için uyarılar + bugünkü dersler).
  final Widget? summary;
  final List<String> defaultShortcuts;

  @override
  State<PortalHome> createState() => _PortalHomeState();
}

class _PortalHomeState extends State<PortalHome> {
  /// Oturum boyunca kullanıcının seçtiği kısayollar.
  static final Map<String, List<String>> _shortcuts = {};

  late final IDataService _service = context.read<IDataService>();
  late Future<List<AppNotification>> _notifications;
  late final Future<SystemSettings> _settings = _service.getSettings();

  List<String> get _mine => _shortcuts.putIfAbsent(
    widget.user.id,
    () => List.of(widget.defaultShortcuts),
  );

  @override
  void initState() {
    super.initState();
    _notifications = _service.getNotifications(widget.user.id);
  }

  Future<void> _editShortcuts(List<ShellDestination> all) async {
    final chosen = Set<String>.of(_mine);
    final result = await showDialog<Set<String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Hızlı erişimi düzenle'),
          content: SizedBox(
            width: 420,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final d in all.where((d) => d.id != 'portal'))
                  CheckboxListTile(
                    value: chosen.contains(d.id),
                    secondary: Icon(d.icon, color: destinationColor(d.id)),
                    title: Text(d.label),
                    subtitle: d.group == null ? null : Text(d.group!),
                    onChanged: (v) => setLocal(
                      () => v == true ? chosen.add(d.id) : chosen.remove(d.id),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Vazgeç'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, chosen),
              child: const Text('Kaydet'),
            ),
          ],
        ),
      ),
    );
    if (result == null) return;
    setState(() {
      _mine
        ..clear()
        ..addAll(all.where((d) => result.contains(d.id)).map((d) => d.id));
    });
  }

  Future<void> _openNotifications() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => NotificationsScreen(user: widget.user)),
    );
    if (mounted) {
      setState(
        () => _notifications = _service.getNotifications(widget.user.id),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context);
    final all = shell?.destinations ?? const <ShellDestination>[];
    final hero = _WelcomeCard(user: widget.user, settings: _settings);
    final quick = _QuickAccessCard(
      destinations: [for (final id in _mine) ...all.where((d) => d.id == id)],
      onOpen: (id) => shell?.open(id),
      onEdit: () => _editShortcuts(all),
    );
    final notifications = _NotificationsCard(
      future: _notifications,
      onOpenAll: _openNotifications,
    );
    final links = _LinksCard(shell: shell);

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        const gap = SizedBox(height: 14);
        if (!wide) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
            children: [
              hero,
              gap,
              if (widget.summary != null) ...[widget.summary!, gap],
              quick,
              gap,
              notifications,
              gap,
              links,
            ],
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            hero,
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: Column(children: [quick, gap, links])),
                const SizedBox(width: 16),
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      if (widget.summary != null) ...[widget.summary!, gap],
                      notifications,
                    ],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Lacivert-petrol geçişli karşılama kartı.
class _WelcomeCard extends StatelessWidget {
  const _WelcomeCard({required this.user, required this.settings});

  final User user;
  final Future<SystemSettings> settings;

  @override
  Widget build(BuildContext context) {
    final line = switch (user.role) {
      UserRole.ogrenci =>
        '${user.studentNo ?? ''} • ${user.department} • ${user.classYear}. sınıf',
      UserRole.hoca => '${user.department} • Akademisyen',
      UserRole.sekreter => '${user.department} • Öğrenci İşleri',
    };
    final first = user.name.split(' ').first;
    Widget pill(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12.5),
            ),
          ),
        ],
      ),
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF003B5C), Color(0xFF00658A), Color(0xFF0090A8)],
        ),
      ),
      child: Stack(
        children: [
          // Görsel eklenmişse arkada; yazılar okunsun diye üstü lacivert perdeli.
          Positioned.fill(
            child: SlotImage(
              ImageSlot.anaSayfa,
              builder: (_, image) => Stack(
                fit: StackFit.expand,
                children: [
                  image,
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [
                          const Color(0xFF003B5C).withValues(alpha: 0.92),
                          const Color(0xFF00658A).withValues(alpha: 0.55),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ProfileAvatar(
                      user: user,
                      radius: 26,
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF003B5C),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Merhaba, $first',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FutureBuilder<SystemSettings>(
                  future: settings,
                  builder: (context, snapshot) {
                    final s = snapshot.data;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        pill(
                          Icons.calendar_today_outlined,
                          Helpers.longDate(DateTime.now()),
                        ),
                        if (s != null) pill(Icons.school_outlined, s.term),
                        if (s != null)
                          pill(Icons.how_to_reg_outlined, s.phase.label),
                        if (s != null && user.role != UserRole.ogrenci)
                          pill(
                            Icons.edit_note,
                            'Not girişi: ${s.gradePhase.short}',
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Başlıklı beyaz kart (ana sayfa bölümleri).
class HomeSection extends StatelessWidget {
  const HomeSection({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.trailing,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: colors.secondary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

/// Uyarı satırı (ikon + metin + gidilecek menü).
class AlertItem {
  const AlertItem(this.icon, this.color, this.text, [this.target]);
  final IconData icon;
  final Color color;
  final String text;
  final String? target;
}

/// Ana sayfadaki "Yapılacaklar / Uyarılar" kartı.
class AlertsCard extends StatelessWidget {
  const AlertsCard({
    super.key,
    required this.items,
    this.title = 'Yapılacaklar',
    this.trailing,
    this.emptyText = 'Bekleyen bir işiniz yok.',
  });

  final List<AlertItem> items;
  final String title;
  final Widget? trailing;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final shell = ShellScope.maybeOf(context);
    return HomeSection(
      title: title,
      icon: Icons.notifications_active_outlined,
      trailing: trailing,
      child: Column(
        children: [
          if (items.isEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.check_circle_outline,
                color: Colors.green,
              ),
              title: Text(emptyText),
            ),
          for (final a in items)
            ListTile(
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: a.color.withValues(alpha: 0.13),
                child: Icon(a.icon, size: 18, color: a.color),
              ),
              title: Text(a.text, style: const TextStyle(fontSize: 13.5)),
              trailing: a.target == null
                  ? null
                  : const Icon(Icons.chevron_right),
              onTap: a.target == null ? null : () => shell?.open(a.target!),
            ),
        ],
      ),
    );
  }
}

/// Renkli yuvarlak ikonlu kısayol kutusu.
class QuickTile extends StatelessWidget {
  const QuickTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.color,
    this.width = 104,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Color.lerp(color, Colors.white, 0.35)! : color;
    return SizedBox(
      width: width,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Column(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: dark ? 0.25 : 0.12),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(icon, color: fg, size: 26),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 34,
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Kutuları kart genişliğine göre eşit sütunlara dizer.
class QuickGrid extends StatelessWidget {
  const QuickGrid({super.key, required this.children, this.minTile = 100});

  final List<QuickTile> children;
  final double minTile;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = (constraints.maxWidth / minTile).floor().clamp(3, 8);
        final w = constraints.maxWidth / columns;
        return Wrap(
          children: [
            for (final t in children)
              QuickTile(
                icon: t.icon,
                label: t.label,
                onTap: t.onTap,
                color: t.color,
                width: w,
              ),
          ],
        );
      },
    );
  }
}

class _QuickAccessCard extends StatelessWidget {
  const _QuickAccessCard({
    required this.destinations,
    required this.onOpen,
    required this.onEdit,
  });

  final List<ShellDestination> destinations;
  final ValueChanged<String> onOpen;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return HomeSection(
      title: 'Hızlı erişim',
      icon: Icons.apps_rounded,
      trailing: TextButton.icon(
        onPressed: onEdit,
        icon: const Icon(Icons.tune, size: 18),
        label: const Text('Düzenle'),
      ),
      child: destinations.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Kısayol eklemek için "Düzenle"ye dokunun.'),
            )
          : QuickGrid(
              children: [
                for (final d in destinations)
                  QuickTile(
                    icon: d.icon,
                    label: d.shortLabel ?? d.label,
                    color: destinationColor(d.id),
                    onTap: () => onOpen(d.id),
                  ),
              ],
            ),
    );
  }
}

class _NotificationsCard extends StatelessWidget {
  const _NotificationsCard({required this.future, required this.onOpenAll});

  final Future<List<AppNotification>> future;
  final VoidCallback onOpenAll;

  static IconData _icon(String type) => switch (type) {
    'not' => Icons.grading,
    'kayit' => Icons.how_to_reg_outlined,
    'danisman' => Icons.supervisor_account_outlined,
    'yoklama' => Icons.fact_check_outlined,
    'sinav' => Icons.event_available_outlined,
    'basvuru' => Icons.gavel_outlined,
    'mesaj' => Icons.chat_bubble_outline,
    _ => Icons.notifications_none,
  };

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return FutureBuilder<List<AppNotification>>(
      future: future,
      builder: (context, snapshot) {
        final list = [...?snapshot.data]
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        final unread = list.where((n) => !n.isRead).length;
        return HomeSection(
          title: 'Son bildirimler',
          icon: Icons.notifications_none,
          trailing: TextButton(
            onPressed: onOpenAll,
            child: Text(unread > 0 ? 'Tümü ($unread yeni)' : 'Tümü'),
          ),
          child: Column(
            children: [
              if (list.isEmpty)
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('Bildirim yok.'),
                ),
              for (final n in list.take(4))
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                  leading: CircleAvatar(
                    radius: 17,
                    backgroundColor: colors.secondary.withValues(alpha: 0.12),
                    child: Icon(
                      _icon(n.type),
                      size: 18,
                      color: colors.secondary,
                    ),
                  ),
                  title: Text(
                    n.title,
                    style: TextStyle(
                      fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w700,
                    ),
                  ),
                  subtitle: Text(
                    n.body,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Text(
                    Helpers.formatDateTime(n.createdAt).split(' ').first,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  onTap: onOpenAll,
                ),
            ],
          ),
        );
      },
    );
  }
}

class _LinksCard extends StatelessWidget {
  const _LinksCard({required this.shell});

  final ShellScope? shell;

  @override
  Widget build(BuildContext context) {
    Widget chip(IconData icon, String label, VoidCallback onTap) => ActionChip(
      avatar: Icon(icon, size: 18),
      label: Text(label),
      onPressed: onTap,
    );
    return HomeSection(
      title: 'Bağlantılar',
      icon: Icons.link,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (shell?.destinations.any((d) => d.id == 'takvim') ?? false)
            chip(
              Icons.event_note,
              'Akademik takvim',
              () => shell?.open('takvim'),
            ),
          chip(Icons.phone_outlined, 'Telefon rehberi', () {
            showDialog<void>(
              context: context,
              builder: (_) => const _DirectoryDialog(),
            );
          }),
          chip(
            Icons.language,
            'Web sayfası',
            () => launchUrl(Uri.parse('https://www.medeniyet.edu.tr')),
          ),
          chip(Icons.help_outline, 'ÜBYS destek', () {
            showDialog<void>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: const Text('ÜBYS destek'),
                content: const Text(
                  '• Şifrenizi unuttuysanız Öğrenci İşleri yeni şifreyi '
                  'e-posta adresinize gönderir.\n'
                  '• Ders kaydı sorunları için danışmanınıza mesaj atın.\n'
                  '• Not itirazı, mazeret ve kayıt dondurma için '
                  '"Dilekçe / Başvurular" menüsünü kullanın.',
                ),
                actions: [
                  FilledButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Tamam'),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _DirectoryDialog extends StatelessWidget {
  const _DirectoryDialog();

  @override
  Widget build(BuildContext context) {
    final service = context.read<IDataService>();
    return AlertDialog(
      title: const Text('Telefon rehberi'),
      content: SizedBox(
        width: 460,
        height: 380,
        child: FutureBuilder<List<User>>(
          future: service.getUsers(),
          builder: (context, snapshot) {
            final state = buildAsyncState(snapshot);
            if (state != null) return state;
            final staff = snapshot.requireData
                .where((u) => u.role != UserRole.ogrenci)
                .toList();
            return ListView(
              children: [
                for (var i = 0; i < staff.length; i++)
                  ListTile(
                    leading: CircleAvatar(child: Text(staff[i].initials)),
                    title: Text(staff[i].displayName),
                    subtitle: Text(
                      '${staff[i].role.label} • Dahili: ${4100 + i * 7}\n'
                      '${staff[i].email}',
                    ),
                    isThreeLine: true,
                  ),
              ],
            );
          },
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
