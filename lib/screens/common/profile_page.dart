import 'dart:convert';

import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../services/data_service.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/profile_avatar.dart';

/// "Profilim": kimlik / öğrenim bilgileri (yalnızca Öğrenci İşleri
/// değiştirir), düzenlenebilir iletişim bilgileri ve profil fotoğrafı.
/// Değişiklikler sunucu üzerinden veritabanına yazılır.
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _mail = TextEditingController();
  final _address = TextEditingController();
  final _eName = TextEditingController();
  final _ePhone = TextEditingController();
  late Future<User?> _advisor;
  bool _busy = false;
  bool _dirty = false;

  User get _user => context.read<AuthProvider>().currentUser!;

  @override
  void initState() {
    super.initState();
    _fill(_user);
    final advisorId = _user.advisorId;
    _advisor = advisorId == null
        ? Future.value(null)
        : context.read<IDataService>().getUser(advisorId);
    for (final c in [_phone, _mail, _address, _eName, _ePhone]) {
      c.addListener(_markDirty);
    }
  }

  void _fill(User u) {
    _phone.text = u.phone;
    _mail.text = u.personalEmail;
    _address.text = u.address;
    _eName.text = u.emergencyName;
    _ePhone.text = u.emergencyPhone;
  }

  void _markDirty() {
    final u = _user;
    final dirty = _phone.text != u.phone ||
        _mail.text != u.personalEmail ||
        _address.text != u.address ||
        _eName.text != u.emergencyName ||
        _ePhone.text != u.emergencyPhone;
    if (dirty != _dirty) setState(() => _dirty = dirty);
  }

  @override
  void dispose() {
    for (final c in [_phone, _mail, _address, _eName, _ePhone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    final service = context.read<IDataService>();
    final auth = context.read<AuthProvider>();
    User? saved;
    final ok = await runGuarded(context, () async {
      saved = await service.updateContactInfo(
        _user.id,
        phone: _phone.text,
        personalEmail: _mail.text,
        address: _address.text,
        emergencyName: _eName.text,
        emergencyPhone: _ePhone.text,
      );
      await auth.refreshUser();
    }, success: 'İletişim bilgileriniz kaydedildi.');
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (ok && saved != null) {
        _fill(saved!); // telefonlar "0532 123 45 67" biçiminde döner
        _dirty = false;
      }
    });
  }

  Future<void> _photoMenu() async {
    final hasPhoto = _user.hasPhoto;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Kamerayla çek'),
              onTap: () => Navigator.pop(ctx, 'camera'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Galeriden seç'),
              onTap: () => Navigator.pop(ctx, 'gallery'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline),
                title: const Text('Fotoğrafı kaldır'),
                onTap: () => Navigator.pop(ctx, 'remove'),
              ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'remove') return _upload(null);
    try {
      // Fotoğraf telefonda küçültülür (512 px, JPEG %80): genelde 30-80 KB.
      final file = await ImagePicker().pickImage(
        source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
        preferredCameraDevice: CameraDevice.front,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      await _upload(base64Encode(bytes));
    } catch (e) {
      if (mounted) showMessage(context, 'Fotoğraf alınamadı: $e', error: true);
    }
  }

  Future<void> _upload(String? b64) async {
    setState(() => _busy = true);
    final service = context.read<IDataService>();
    final auth = context.read<AuthProvider>();
    await runGuarded(context, () async {
      final updated = await service.setProfilePhoto(_user.id, b64);
      ProfileAvatar.remember(updated, b64 == null ? null : base64Decode(b64));
      await auth.refreshUser();
    }, success: b64 == null ? 'Profil fotoğrafı kaldırıldı.' : 'Profil fotoğrafı güncellendi.');
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser!;
    final scheme = Theme.of(context).colorScheme;
    return PageBody(
      maxWidth: 720,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ProfileAvatar(user: user, radius: 52),
                    Positioned(
                      right: -4,
                      bottom: -4,
                      child: IconButton.filled(
                        tooltip: 'Fotoğrafı değiştir',
                        onPressed: _busy ? null : _photoMenu,
                        icon: const Icon(Icons.photo_camera),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(user.displayName,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge),
                Text(
                  user.isStudent
                      ? '${user.studentNo} • ${user.department} • ${user.classYear}. sınıf'
                      : '${user.role.label} • ${user.department}',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.onSurfaceVariant),
                ),
                if (_busy) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
              ],
            ),
          ),
        ),
        SectionHeader(user.isStudent ? 'Kimlik ve öğrenim bilgileri' : 'Hesap bilgileri',
            icon: Icons.badge_outlined),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              children: [
                if (user.isStudent) _Field('Öğrenci no', user.studentNo ?? '-'),
                _Field('Kullanıcı adı', user.username),
                _Field('Kurumsal e-posta', user.email),
                _Field('Bölüm', user.department),
                if (user.isStudent) ...[
                  _Field('Sınıf', '${user.classYear}. sınıf'),
                  _Field('Kayıt durumu', user.status.label),
                  FutureBuilder<User?>(
                    future: _advisor,
                    builder: (context, s) =>
                        _Field('Danışman', s.data?.displayName ?? '-'),
                  ),
                ],
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text(
                    'Bu bilgileri yalnızca Öğrenci İşleri değiştirebilir.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SectionHeader('İletişim bilgileri', icon: Icons.contact_phone_outlined),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Cep telefonu',
                      hintText: '0532 123 45 67',
                      prefixIcon: Icon(Icons.phone_outlined),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _mail,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Kişisel e-posta',
                      prefixIcon: Icon(Icons.alternate_email),
                    ),
                    validator: (v) {
                      final t = v?.trim() ?? '';
                      return t.isEmpty || RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$').hasMatch(t)
                          ? null
                          : 'Geçerli bir e-posta adresi girin';
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _address,
                    maxLines: 3,
                    minLines: 2,
                    maxLength: 300,
                    decoration: const InputDecoration(
                      labelText: 'Adres',
                      prefixIcon: Icon(Icons.home_outlined),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('Acil durumda aranacak kişi',
                      style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _eName,
                    decoration: const InputDecoration(
                      labelText: 'Adı soyadı (yakınlığı)',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _ePhone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Telefonu',
                      prefixIcon: Icon(Icons.phone_in_talk_outlined),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy || !_dirty ? null : _save,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Kaydet'),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'İletişim bilgileriniz yalnızca sizin, danışmanınızın ve '
                    'Öğrenci İşleri\'nin görebileceği şekilde saklanır.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Salt okunur bilgi satırı: solda etiket, sağda değer.
class _Field extends StatelessWidget {
  const _Field(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(label,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(
            child: Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
