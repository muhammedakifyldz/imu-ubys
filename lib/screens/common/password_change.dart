import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../utils/security.dart';
import '../../widgets/common_widgets.dart';

/// Şifre değiştirme formu: mevcut şifre + yeni şifre (iki kez).
///
/// Kurallar servis katmanında da kontrol edilir ([Security.policyError]);
/// burada kullanıcıya anlık geri bildirim için tekrar gösterilir.
class PasswordChangeForm extends StatefulWidget {
  const PasswordChangeForm({super.key, required this.username, this.onDone});

  final String username;

  /// Başarılı değişiklikten sonra çağrılır.
  final VoidCallback? onDone;

  @override
  State<PasswordChangeForm> createState() => _PasswordChangeFormState();
}

class _PasswordChangeFormState extends State<PasswordChangeForm> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _new.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final policy = Security.policyError(_new.text, username: widget.username);
    if (policy != null) return setState(() => _error = policy);
    if (_new.text != _again.text) {
      return setState(() => _error = 'Yeni şifreler eşleşmiyor.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error =
        await context.read<AuthProvider>().changePassword(_old.text, _new.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
    if (error == null) {
      showMessage(context, 'Şifreniz değiştirildi.');
      widget.onDone?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    InputDecoration deco(String label) =>
        InputDecoration(labelText: label);
    final pw = _new.text;
    Widget rule(bool ok, String text) => Row(
          children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked,
                size: 16, color: ok ? Colors.green : scheme.outline),
            const SizedBox(width: 6),
            Flexible(child: Text(text, style: Theme.of(context).textTheme.bodySmall)),
          ],
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(controller: _old, obscureText: true, decoration: deco('Mevcut şifre')),
        const SizedBox(height: 10),
        TextField(controller: _new, obscureText: true, decoration: deco('Yeni şifre')),
        const SizedBox(height: 10),
        TextField(
          controller: _again,
          obscureText: true,
          decoration: deco('Yeni şifre (tekrar)'),
          onSubmitted: (_) => _save(),
        ),
        const SizedBox(height: 10),
        rule(pw.length >= Security.minLength,
            'En az ${Security.minLength} karakter'),
        rule(RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]').hasMatch(pw) && RegExp(r'\d').hasMatch(pw),
            'Harf ve rakam içermeli'),
        rule(pw.isNotEmpty &&
                !pw.toLowerCase().contains(widget.username.toLowerCase()),
            'Kullanıcı adınızı içermemeli'),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: scheme.error)),
          ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            onPressed: _busy ? null : _save,
            icon: const Icon(Icons.lock_reset),
            label: const Text('Şifreyi değiştir'),
          ),
        ),
      ],
    );
  }
}

/// Profil menüsünden açılan şifre değiştirme penceresi.
class PasswordDialog extends StatelessWidget {
  const PasswordDialog({super.key, required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Şifre değiştir'),
      content: SizedBox(
        width: 380,
        child: SingleChildScrollView(
          child: PasswordChangeForm(
            username: username,
            onDone: () => Navigator.pop(context),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Vazgeç'),
        ),
      ],
    );
  }
}

/// Öğrenci İşleri'nin gönderdiği geçici şifreyle ilk girişte açılır:
/// şifre değiştirilmeden sisteme devam edilemez.
class ForcePasswordChangeScreen extends StatelessWidget {
  const ForcePasswordChangeScreen({super.key, required this.username});

  final String username;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Şifre yenileme'),
        actions: [
          TextButton.icon(
            onPressed: () => context.read<AuthProvider>().logout(),
            icon: const Icon(Icons.logout, color: Colors.white),
            label: const Text('Çıkış', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Geçici şifrenizi değiştirin',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    const Text(
                      'Giriş bilgileriniz e-posta ile gönderildiği için ilk '
                      'girişte yeni bir şifre belirlemeniz zorunludur.',
                    ),
                    const SizedBox(height: 16),
                    PasswordChangeForm(username: username),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
