import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../screens/common/email_inbox_screen.dart';
import '../screens/common/notifications_screen.dart';
import '../screens/common/password_change.dart';
import '../screens/common/profile_page.dart';
import '../services/data_queries.dart';
import '../services/data_service.dart';
import '../utils/helpers.dart';
import 'common_widgets.dart';
import 'profile_avatar.dart';

/// Paneldeki bir menü öğesi.
///
/// [group] ÜBYS sol menüsündeki bölüm başlığıdır (ör. "Öğrenci Bilgi
/// Sistemi"); null ise öğe en üstte tek başına durur.
class ShellDestination {
  const ShellDestination({
    required this.id,
    required this.icon,
    required this.label,
    required this.builder,
    this.group,
    this.shortLabel,
    this.inGrid = true,
  });

  final String id;
  final IconData icon;
  final String label;
  final String? group;
  final WidgetBuilder builder;

  /// Alt gezinme çubuğundaki kısa ad (ör. "Derslerim").
  final String? shortLabel;

  /// Ana sayfadaki kısayol ızgarasında gösterilsin mi?
  final bool inGrid;
}

/// Her menü öğesine sabit bir vurgu rengi (kısayol kutuları için).
Color destinationColor(String id) {
  const palette = [
    Color(0xFF007799), // petrol
    Color(0xFF3F51B5), // çivit
    Color(0xFF2E7D32), // yeşil
    Color(0xFFEF6C00), // turuncu
    Color(0xFF8E24AA), // mor
    Color(0xFFD81B60), // pembe
    Color(0xFF00897B), // deniz yeşili
    Color(0xFF1565C0), // mavi
  ];
  final hash = id.codeUnits.fold<int>(7, (h, c) => (h * 31 + c) & 0x7fffffff);
  return palette[hash % palette.length];
}

/// Alt sayfaların başka bir menü öğesini açabilmesi için (ör. ÖBS
/// ekranındaki "Derslerim" kutusu). InheritedWidget ile aşağı aktarılır.
class ShellScope extends InheritedWidget {
  const ShellScope({
    super.key,
    required this.open,
    required this.destinations,
    required super.child,
  });

  final void Function(String id) open;
  final List<ShellDestination> destinations;

  static ShellScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellScope>();

  @override
  bool updateShouldNotify(ShellScope oldWidget) => false;
}

/// Üç rolün ortak panel iskeleti.
///
/// * **Telefon / dar ekran:** üstte sade başlık (bildirim + profil menüsü),
///   altta [bottomNav] sekmeleri ve tüm menüyü açan "Menü" sekmesi.
/// * **Geniş ekran (≥ 1000 px):** solda kullanıcı başlıklı, bölüm bölüm
///   gruplanmış sabit menü (İMÜ ÜBYS düzeni).
class RoleShell extends StatefulWidget {
  const RoleShell({
    super.key,
    required this.user,
    required this.destinations,
    this.showInbox = true,
    this.bottomNav = const [],
    this.homeId = 'portal',
  });

  final User user;
  final List<ShellDestination> destinations;
  final bool showInbox;

  /// Telefonda alt çubukta görünecek en fazla 4 menü kimliği.
  final List<String> bottomNav;
  final String homeId;

  @override
  State<RoleShell> createState() => _RoleShellState();
}

class _RoleShellState extends State<RoleShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  late String _current = widget.destinations.first.id;
  bool _menuOpen = true; // geniş ekranda sol menü açık mı
  int _tick = 0; // sayfa değiştikçe bildirim sayısı yenilenir
  String _query = '';

  ShellDestination get _dest =>
      widget.destinations.firstWhere((d) => d.id == _current,
          orElse: () => widget.destinations.first);

  List<ShellDestination> get _tabs => [
        for (final id in widget.bottomNav.take(4))
          ...widget.destinations.where((d) => d.id == id),
      ];

  void _open(String id) {
    if (!widget.destinations.any((d) => d.id == id)) return;
    setState(() {
      _current = id;
      _tick++;
    });
  }

  Widget _menu(BuildContext context, {required bool inDrawer}) {
    final colors = Theme.of(context).colorScheme;
    final q = Helpers.normalize(_query);
    final visible = widget.destinations
        .where((d) => q.isEmpty || Helpers.normalize(d.label).contains(q))
        .toList();
    // Grupsuz öğeler (Ana Sayfa, Takvim, Mesajlar...) her zaman en üstte.
    final groups = <String?>[if (visible.any((d) => d.group == null)) null];
    for (final d in visible) {
      if (!groups.contains(d.group)) groups.add(d.group);
    }

    Widget item(ShellDestination d) {
      final selected = d.id == _current;
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 1),
        child: ListTile(
          dense: true,
          selected: selected,
          selectedColor: colors.primary,
          selectedTileColor: colors.secondary.withValues(alpha: 0.14),
          visualDensity: const VisualDensity(vertical: -1),
          leading: Icon(d.icon, size: 20),
          title: Text(
            d.label,
            style: TextStyle(
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              fontSize: 13.5,
            ),
          ),
          onTap: () {
            if (inDrawer) Navigator.pop(context);
            _open(d.id);
          },
        ),
      );
    }

    return Material(
      color: colors.surfaceContainerLow,
      child: Column(
        children: [
          _UserHeader(user: widget.user),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Menüde ara',
                prefixIcon: Icon(Icons.search),
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                for (final g in groups)
                  if (g == null)
                    for (final d in visible.where((d) => d.group == null)) item(d)
                  else
                    ExpansionTile(
                      key: PageStorageKey('grp_$g$q'),
                      initiallyExpanded: q.isNotEmpty ||
                          visible.any((d) => d.group == g && d.id == _current),
                      dense: true,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                      title: Text(
                        Helpers.upperTr(g),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                          letterSpacing: 0.8,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      children: [
                        for (final d in visible.where((d) => d.group == g)) item(d),
                      ],
                    ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Text(
              'İstanbul Medeniyet Üniversitesi\nÜBYS • ders projesi',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 1000;
    final dest = _dest;
    final tabs = _tabs;
    final tabIndex = tabs.indexWhere((d) => d.id == _current);
    final hasHome = widget.destinations.any((d) => d.id == widget.homeId);

    final page = AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      child: KeyedSubtree(
        key: ValueKey('page_$_current'),
        child: Builder(builder: dest.builder),
      ),
    );

    final appBar = AppBar(
      automaticallyImplyLeading: false,
      leading: wide
          ? IconButton(
              tooltip: 'Menüyü aç / kapat',
              icon: const Icon(Icons.menu),
              onPressed: () => setState(() => _menuOpen = !_menuOpen),
            )
          : (tabIndex < 0 && hasHome && _current != widget.homeId)
              ? IconButton(
                  tooltip: 'Ana sayfa',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: () => _open(widget.homeId),
                )
              : null,
      titleSpacing: wide ? 0 : (tabIndex < 0 ? 0 : 16),
      title: Text(dest.label, overflow: TextOverflow.ellipsis),
      actions: [
        if (wide && hasHome && _current != widget.homeId)
          IconButton(
            tooltip: 'Ana sayfa',
            icon: const Icon(Icons.home_outlined),
            onPressed: () => _open(widget.homeId),
          ),
        _NotificationBell(key: ValueKey('bell_$_tick'), user: widget.user),
        if (widget.showInbox && wide) const _InboxButton(),
        _AccountButton(user: widget.user, showInbox: widget.showInbox && !wide),
        const SizedBox(width: 8),
      ],
    );

    return ShellScope(
      open: _open,
      destinations: widget.destinations,
      child: Scaffold(
        key: _scaffoldKey,
        appBar: appBar,
        drawer: wide
            ? null
            : Drawer(
                width: 310,
                child: _menu(context, inDrawer: true),
              ),
        bottomNavigationBar: wide || tabs.isEmpty
            ? null
            : NavigationBar(
                selectedIndex: tabIndex < 0 ? tabs.length : tabIndex,
                onDestinationSelected: (i) => i == tabs.length
                    ? _scaffoldKey.currentState?.openDrawer()
                    : _open(tabs[i].id),
                destinations: [
                  for (final d in tabs)
                    NavigationDestination(
                      icon: Icon(d.icon),
                      label: d.shortLabel ?? d.label,
                    ),
                  const NavigationDestination(
                    icon: Icon(Icons.grid_view_rounded),
                    label: 'Menü',
                  ),
                ],
              ),
        body: wide
            ? Row(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: _menuOpen ? 290 : 0,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: 290,
                        maxWidth: 290,
                        child: _menu(context, inDrawer: false),
                      ),
                    ),
                  ),
                  if (_menuOpen) const VerticalDivider(width: 1),
                  Expanded(child: page),
                ],
              )
            : page,
      ),
    );
  }
}

/// Menünün üstündeki kullanıcı kartı.
class _UserHeader extends StatelessWidget {
  const _UserHeader({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final subtitle = switch (user.role) {
      UserRole.ogrenci => '${user.studentNo ?? ''} • ${user.classYear}. sınıf',
      UserRole.hoca => 'Akademisyen',
      UserRole.sekreter => 'Öğrenci İşleri',
    };
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
          16, 16 + MediaQuery.paddingOf(context).top, 16, 16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF003B5C), Color(0xFF007799)],
        ),
      ),
      child: Row(
        children: [
          ProfileAvatar(
            user: user,
            radius: 22,
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF003B5C),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InboxButton extends StatelessWidget {
  const _InboxButton();

  @override
  Widget build(BuildContext context) {
    final user = context.read<AuthProvider>().currentUser;
    return IconButton(
      tooltip: 'E-posta kutusu',
      icon: const Icon(Icons.mail_outline),
      onPressed: user == null
          ? null
          : () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EmailInboxScreen(user: user)),
              ),
    );
  }
}

/// Sağ üstteki profil düğmesi: hesap bilgisi, şifre, tema, rol değiştirme
/// (demo) ve çıkış tek menüde toplanır.
class _AccountButton extends StatelessWidget {
  const _AccountButton({required this.user, required this.showInbox});

  final User user;
  final bool showInbox;

  /// Demo: başka roldeki demo hesabına geç (hesaplar veritabanından gelir).
  Future<void> _switchRole(BuildContext context) async {
    final service = context.read<IDataService>();
    final auth = context.read<AuthProvider>();
    List<DemoAccount> accounts;
    try {
      accounts = (await service.getDemoAccounts())
          .where((a) => a.userId != user.id)
          .toList();
    } catch (e) {
      if (context.mounted) showMessage(context, describeError(e), error: true);
      return;
    }
    if (!context.mounted) return;
    if (accounts.isEmpty) {
      showMessage(context, 'Bu sunucuda demo girişi kapalı.', error: true);
      return;
    }
    final target = await showDialog<DemoAccount>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Başka rolle giriş (demo)'),
        children: [
          for (final a in accounts)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, a),
              child: ListTile(
                leading: Icon(switch (a.role) {
                  UserRole.sekreter => Icons.admin_panel_settings_outlined,
                  UserRole.hoca => Icons.co_present_outlined,
                  UserRole.ogrenci => Icons.school_outlined,
                }),
                title: Text('${a.label} - ${a.name}'),
                subtitle: const Text('Oturum kapanır, bu hesapla giriş yapılır'),
              ),
            ),
        ],
      ),
    );
    if (target == null) return;
    auth.logout(reason: 'Rol değiştirme (demo)');
    await auth.demoLogin(target.userId);
  }

  Future<void> _onSelected(BuildContext context, String value) async {
    switch (value) {
      case 'inbox':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => EmailInboxScreen(user: user)),
        );
      case 'profile':
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('Profilim')),
              body: const ProfilePage(),
            ),
          ),
        );
      case 'password':
        await showDialog<void>(
          context: context,
          builder: (_) => PasswordDialog(username: user.username),
        );
      case 'theme':
        context.read<ThemeProvider>().toggle();
      case 'role':
        await _switchRole(context);
      case 'logout':
        final ok = await confirm(
          context,
          title: 'Çıkış yap',
          message: 'Oturumu kapatmak istiyor musunuz?',
          okText: 'Çıkış yap',
        );
        if (ok && context.mounted) context.read<AuthProvider>().logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = context.watch<ThemeProvider>().isDark;
    PopupMenuItem<String> entry(String value, IconData icon, String text) =>
        PopupMenuItem(
          value: value,
          child: Row(
            children: [
              Icon(icon, size: 20),
              const SizedBox(width: 12),
              Text(text),
            ],
          ),
        );
    return PopupMenuButton<String>(
      tooltip: 'Hesap',
      offset: const Offset(0, 48),
      onSelected: (v) => _onSelected(context, v),
      itemBuilder: (_) => [
        PopupMenuItem(
          enabled: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                user.displayName,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.onSurface,
                ),
              ),
              Text(
                '${user.role.label} • ${user.email}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        const PopupMenuDivider(),
        entry('profile', Icons.account_circle_outlined, 'Profilim'),
        if (showInbox) entry('inbox', Icons.mail_outline, 'E-posta kutusu'),
        entry('password', Icons.lock_reset, 'Şifre değiştir'),
        entry('theme', dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            dark ? 'Açık tema' : 'Koyu tema'),
        entry('role', Icons.swap_horiz, 'Başka rolle giriş (demo)'),
        const PopupMenuDivider(),
        entry('logout', Icons.logout, 'Çıkış yap'),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: ProfileAvatar(
          user: user,
          radius: 17,
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF003B5C),
        ),
      ),
    );
  }
}

/// Okunmamış bildirim sayısını rozetle gösteren zil.
class _NotificationBell extends StatefulWidget {
  const _NotificationBell({super.key, required this.user});

  final User user;

  @override
  State<_NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<_NotificationBell> {
  late Future<int> _count;

  @override
  void initState() {
    super.initState();
    _count = context.read<IDataService>().unreadNotificationCount(
          widget.user.id,
        );
  }

  Future<void> _open() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NotificationsScreen(user: widget.user),
      ),
    );
    if (!mounted) return;
    setState(() {
      _count = context.read<IDataService>().unreadNotificationCount(
            widget.user.id,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<int>(
      future: _count,
      builder: (context, snapshot) {
        final count = snapshot.data ?? 0;
        return IconButton(
          tooltip: 'Bildirimler',
          onPressed: _open,
          icon: Badge(
            isLabelVisible: count > 0,
            label: Text('$count'),
            child: Icon(
              count > 0
                  ? Icons.notifications_active
                  : Icons.notifications_none,
            ),
          ),
        );
      },
    );
  }
}
