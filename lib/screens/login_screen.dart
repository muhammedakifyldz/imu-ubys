import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../models/app_models.dart';
import '../services/data_service.dart';
import '../services/data_service_factory.dart';
import '../widgets/common_widgets.dart';
import '../widgets/login_background.dart';

/// ÜBYS tarzı giriş ekranı (kullanıcı adı + şifre).
///
/// Başarılı girişte bu ekran kendisi yönlendirme yapmaz; AuthProvider
/// notifyListeners() çağırır ve AuthGate rolüne uygun paneli açar.
/// Portalda rol değiştirilince çıkış yapılır ve seçilen rolün demo kullanıcı
/// adı burada önceden doldurulur ([AuthProvider.prefillUsername]).
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _usernameCtrl = TextEditingController(
    text: context.read<AuthProvider>().prefillUsername ?? '',
  );
  final _passwordCtrl = TextEditingController();
  final _captchaCtrl = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _captchaCtrl.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final auth = context.read<AuthProvider>();
    final ok = await auth.login(
      _usernameCtrl.text,
      _passwordCtrl.text,
      captchaAnswer: _captchaCtrl.text,
    );
    _captchaCtrl.clear();
    if (!mounted || ok) return;
    _passwordCtrl.clear();
    showMessage(context, auth.error ?? 'Giriş başarısız.', error: true);
  }

  /// KVKK aydınlatma metni (6698 sayılı Kanun, md. 10) — kısa örnek.
  void _privacyNotice() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('KVKK Aydınlatma Metni'),
        content: const SingleChildScrollView(
          child: Text(
            'Bu ders projesinde kişisel veri işlenmez; tüm kayıtlar kurgusal '
            'demo verisidir.\n\n'
            "Gerçek bir ÜBYS'de kimlik, iletişim, öğrenim ve sınav bilgileri "
            '6698 sayılı Kişisel Verilerin Korunması Kanunu kapsamında '
            'yalnızca eğitim-öğretim hizmetinin yürütülmesi amacıyla, yetkili '
            'birimlerce ve gerektiği kadar işlenir.\n\n'
            'Uygulamadaki güvenlik önlemleri: tuzlanmış PBKDF2 şifre özeti, '
            '5 hatalı denemede geçici hesap kilidi, doğrulama sorusu, 15 '
            'dakika işlemsizlikte otomatik çıkış, rol bazlı yetki kontrolü '
            've işlem kaydı (log).',
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  /// Sunumda hızlı geçiş: veritabanındaki demo hesabıyla şifresiz giriş
  /// (sunucu yalnızca demo_accounts tablosundaki hesaplara izin verir).
  Future<void> _demoLogin(DemoAccount account) async {
    final auth = context.read<AuthProvider>();
    final ok = await auth.demoLogin(account.userId);
    if (!mounted || ok) return;
    showMessage(context, auth.error ?? 'Giriş başarısız.', error: true);
  }

  Future<void> _retryServer(DataSourceController source) async {
    try {
      await source.retry();
    } on StateError catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  void _forgotPassword() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Şifremi unuttum'),
        content: const Text(
          'Şifreniz Öğrenci İşleri (sekreterlik) tarafından kurumsal e-posta '
          'adresinize gönderilir. Şifrenizi yenilemek için bölüm '
          'sekreterliğine başvurunuz.',
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Tamam')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final theme = context.watch<ThemeProvider>();
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final source = context.watch<DataSourceController>();
    final busy = auth.isLoading;
    final topPad = MediaQuery.paddingOf(context).top;

    final form = Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Hoş geldiniz',
              style: textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text('Kullanıcı adınız ve şifrenizle oturum açın.',
              style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 18),
          if (source.notice != null) ...[
            NoticeBanner(
              icon: Icons.cloud_off_outlined,
              color: Colors.orange,
              text: source.notice!,
              action: TextButton(
                onPressed: busy ? null : () => _retryServer(source),
                child: const Text('Tekrar dene'),
              ),
            ),
            const SizedBox(height: 4),
          ],
          if (auth.info != null) ...[
            NoticeBanner(
              icon: Icons.timer_off_outlined,
              color: Colors.orange,
              text: auth.info!,
            ),
            const SizedBox(height: 4),
          ],
          TextFormField(
            controller: _usernameCtrl,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.username],
            decoration: const InputDecoration(
              labelText: 'Kullanıcı Adı',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Kullanıcı adını giriniz' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _passwordCtrl,
            obscureText: _obscure,
            autofillHints: const [AutofillHints.password],
            decoration: InputDecoration(
              labelText: 'Şifre',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Şifreyi göster' : 'Şifreyi gizle',
                icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: (v) => (v == null || v.isEmpty) ? 'Şifrenizi giriniz' : null,
            onFieldSubmitted: (_) => _login(),
          ),
          // Art arda hatalı denemeden sonra basit captcha
          // (Proliz/ÜBYS girişindeki toplama sorusu gibi).
          if (auth.needsCaptcha) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: _captchaCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Güvenlik sorusu: ${auth.captchaQuestion}',
                prefixIcon: const Icon(Icons.verified_user_outlined),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Sorunun cevabını yazınız' : null,
              onFieldSubmitted: (_) => _login(),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _privacyNotice,
                child: const Text('KVKK aydınlatma'),
              ),
              TextButton(
                onPressed: _forgotPassword,
                child: const Text('Şifremi unuttum'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              onPressed: busy ? null : _login,
              icon: busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.login),
              label: const Text('Giriş Yap'),
            ),
          ),
        ],
      ),
    );

    const onBlue = TextStyle(color: Colors.white70, height: 1.4);
    return Scaffold(
      body: Stack(
        children: [
          // Kütüphane fotoğrafı + alttan saydamlaşan dalgalı mavi alan.
          Positioned.fill(child: LoginBackground(dark: theme.isDark)),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight - 42),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // En üstte okul logosu.
                          const Center(
                            child: SchoolLogo(size: 72, fallback: AppLogo(size: 64)),
                          ),
                          const SizedBox(height: 12),
                          // Başlık, fotoğrafın üstünde okunsun diye buzlu cam
                          // görünümlü yarı saydam bir kutuda.
                          const Center(child: _TitleGlass()),
                          // Kart, fotoğrafın koyulaştığı yere iner; ama kısa
                          // ekranlarda demo düğmeleri kaydırmadan görünsün diye
                          // boşluk ekran yüksekliğine göre kısılır.
                          SizedBox(
                            height: math
                                .min(
                                  LoginBackground.photoHeight(
                                              MediaQuery.sizeOf(context).height) *
                                          0.74 -
                                      186,
                                  MediaQuery.sizeOf(context).height - 800,
                                )
                                .clamp(16.0, 200.0),
                          ),
                          Card(
                            margin: EdgeInsets.zero,
                            elevation: 4,
                            shadowColor: Colors.black26,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(22, 22, 22, 24),
                              child: form,
                            ),
                          ),
                          const SizedBox(height: 22),
                          // Sunum için hızlı demo girişi (hesaplar veritabanından).
                          _DemoButtons(
                            service: source.service,
                            enabled: !busy,
                            onSelected: _demoLogin,
                          ),
                          const SizedBox(height: 10),
                          Center(child: _DataSourceButton(source: source, enabled: !busy)),
                          const SizedBox(height: 14),
                          Text(
                            'Bu uygulama bir mobil programlama ders projesidir; resmî ÜBYS '
                            'değildir. Tüm kişi ve not bilgileri kurgusal demo verisidir.',
                            textAlign: TextAlign.center,
                            style: (textTheme.bodySmall ?? const TextStyle()).merge(onBlue),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: topPad + 8,
            right: 8,
            child: IconButton(
              tooltip: theme.isDark ? 'Açık tema' : 'Koyu tema',
              color: Colors.white,
              icon: Icon(theme.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
              onPressed: theme.toggle,
            ),
          ),
        ],
      ),
    );
  }
}

/// Fotoğrafın üstündeki başlık: bulanıklaştırılmış, yarı saydam koyu kutu.
class _TitleGlass extends StatelessWidget {
  const _TitleGlass();

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 10),
          decoration: BoxDecoration(
            color: const Color(0xFF00263D).withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
          ),
          child: const Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'İMÜ ÜBYS',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'İstanbul Medeniyet Üniversitesi\nÜniversite Bilgi Yönetim Sistemi',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, height: 1.35, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Hızlı demo girişi kutusu.
class _DemoButton extends StatelessWidget {
  const _DemoButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(icon, color: color),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Giriş ekranının altında bağlı olunan sunucuyu gösteren ve değiştiren düğme.
class _DataSourceButton extends StatelessWidget {
  const _DataSourceButton({required this.source, required this.enabled});

  final DataSourceController source;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final ok = source.notice == null;
    return ActionChip(
      avatar: Icon(
        ok ? Icons.dns_outlined : Icons.cloud_off_outlined,
        size: 18,
        color: ok ? Colors.green.shade700 : Colors.orange.shade800,
      ),
      label: Text('Veri: ${describeDataService(source.service)}'),
      tooltip: 'Sunucu adresini değiştir',
      onPressed: enabled
          ? () => showDialog<void>(
                context: context,
                builder: (_) => DataSourceDialog(source: source),
              )
          : null,
    );
  }
}

/// Sunucu adresi (backend API). Varsayılan: Android emülatöründe 10.0.2.2,
/// bilgisayarda 127.0.0.1; gerçek telefonda bilgisayarın Wi-Fi adresi.
class DataSourceDialog extends StatefulWidget {
  const DataSourceDialog({super.key, required this.source});

  final DataSourceController source;

  @override
  State<DataSourceDialog> createState() => _DataSourceDialogState();
}

class _DataSourceDialogState extends State<DataSourceDialog> {
  late final TextEditingController _address = TextEditingController(
    text: _show(widget.source.serverUri ?? defaultServerUri()),
  );
  bool _busy = false;
  String? _error;

  static String _show(Uri uri) => '${uri.host}:${uri.port}';

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final uri = normalizeServerAddress(_address.text);
    if (uri == null) {
      setState(() => _error = 'Geçerli bir adres yazın (ör. 192.168.1.20:8642).');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.source.useServer(uri);
      if (mounted) Navigator.pop(context);
    } on StateError catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return AlertDialog(
      title: const Text('Sunucu adresi'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Uygulama tüm verileri ÜBYS sunucusundan alır (sunucu da '
                'PostgreSQL veritabanını kullanır). Bilgisayarda '
                'UBYS_Sunucu.bat açık olmalı.\n\n'
                '- Android emülatörü: 10.0.2.2:8642\n'
                '- Gerçek telefon: sunucu penceresindeki "Telefondan" adresi '
                '(aynı Wi-Fi ağı)',
                style: textTheme.bodySmall?.copyWith(color: muted),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _address,
                enabled: !_busy,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  labelText: 'Sunucu adresi',
                  hintText: '192.168.1.20:8642',
                  prefixIcon: Icon(Icons.link),
                ),
                onSubmitted: (_) => _apply(),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy
                      ? null
                      : () => setState(() => _address.text = _show(defaultServerUri())),
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('Varsayılan adres'),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                NoticeBanner(
                  icon: Icons.error_outline,
                  color: Colors.red,
                  text: _error!,
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
        FilledButton(
          onPressed: _busy ? null : _apply,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Bağlan'),
        ),
      ],
    );
  }
}

/// Demo giriş düğmeleri: hesaplar veritabanından (demo_accounts) gelir.
class _DemoButtons extends StatefulWidget {
  const _DemoButtons({
    required this.service,
    required this.enabled,
    required this.onSelected,
  });

  final IDataService service;
  final bool enabled;
  final ValueChanged<DemoAccount> onSelected;

  @override
  State<_DemoButtons> createState() => _DemoButtonsState();
}

class _DemoButtonsState extends State<_DemoButtons> {
  late Future<List<DemoAccount>> _future = widget.service.getDemoAccounts();

  @override
  void didUpdateWidget(_DemoButtons old) {
    super.didUpdateWidget(old);
    if (old.service != widget.service) {
      _future = widget.service.getDemoAccounts();
    }
  }

  static (IconData, Color) _style(UserRole role) => switch (role) {
        UserRole.sekreter => (Icons.admin_panel_settings_outlined, const Color(0xFF8E24AA)),
        UserRole.hoca => (Icons.co_present_outlined, const Color(0xFF3F51B5)),
        UserRole.ogrenci => (Icons.school_outlined, const Color(0xFF007799)),
      };

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return FutureBuilder<List<DemoAccount>>(
      future: _future,
      builder: (context, snapshot) {
        final accounts = snapshot.data ?? const <DemoAccount>[];
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(height: 4);
        }
        if (accounts.isEmpty) {
          return Text(
            snapshot.hasError
                ? 'Demo hesapları sunucudan alınamadı.'
                : 'Bu sunucuda demo girişi kapalı.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: Colors.white70),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sunum için hızlı demo girişi',
              textAlign: TextAlign.center,
              style: textTheme.labelLarge?.copyWith(color: Colors.white),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (final a in accounts)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Tooltip(
                        message: '${a.name} (${a.username})',
                        child: _DemoButton(
                          icon: _style(a.role).$1,
                          label: a.label,
                          color: _style(a.role).$2,
                          onTap: widget.enabled ? () => widget.onSelected(a) : null,
                        ),
                      ),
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
