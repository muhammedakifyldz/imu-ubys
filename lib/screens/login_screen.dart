import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../services/data_service.dart';
import '../services/data_service_factory.dart';
import '../services/seed_data.dart';
import '../widgets/common_widgets.dart';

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

  /// Sunumda hızlı geçiş: bilgileri doldurup normal giriş akışını çalıştırır.
  void _demoLogin(String username) {
    _usernameCtrl.text = username;
    _passwordCtrl.text = SeedData.demoPassword;
    _login();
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
    final serviceName = describeDataService(
      Provider.of<IDataService>(context, listen: false),
    );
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

    return Scaffold(
      body: Stack(
        children: [
          // Üst bant: kurumsal renklerle geçişli arka plan.
          Container(
            height: 300 + topPad,
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF003B5C), Color(0xFF00658A), Color(0xFF0090A8)],
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: AppLogo(size: 76)),
                      const SizedBox(height: 14),
                      const Text(
                        'İMÜ ÜBYS',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const Text(
                        'İstanbul Medeniyet Üniversitesi\nÜniversite Bilgi Yönetim Sistemi',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white70, height: 1.4),
                      ),
                      const SizedBox(height: 24),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 10,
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
                      Text(
                        'Sunum için hızlı demo girişi',
                        textAlign: TextAlign.center,
                        style: textTheme.labelLarge,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final (user, icon, label, color) in const [
                            ('sekreter', Icons.admin_panel_settings_outlined, 'Sekreter',
                                Color(0xFF8E24AA)),
                            ('hoca', Icons.co_present_outlined, 'Akademisyen',
                                Color(0xFF3F51B5)),
                            ('ogrenci', Icons.school_outlined, 'Öğrenci',
                                Color(0xFF007799)),
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: _DemoButton(
                                  icon: icon,
                                  label: label,
                                  color: color,
                                  onTap: busy ? null : () => _demoLogin(user),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Demo şifresi: ${SeedData.demoPassword}  •  Veri: $serviceName',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Bu uygulama bir mobil programlama ders projesidir; resmî ÜBYS '
                        'değildir. Tüm kişi ve not bilgileri kurgusal demo verisidir.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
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
