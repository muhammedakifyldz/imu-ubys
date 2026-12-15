import 'dart:convert';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/app_models.dart';
import '../services/data_service.dart';

/// Kullanıcının profil fotoğrafı; fotoğraf yoksa baş harfleri gösterir.
///
/// Fotoğraf sunucudan bir kez indirilir ve [User.photoUpdatedAt] değişene
/// kadar bellekte tutulur (her ekran yenilemesinde tekrar indirilmez).
class ProfileAvatar extends StatefulWidget {
  const ProfileAvatar({
    super.key,
    required this.user,
    this.radius = 20,
    this.backgroundColor,
    this.foregroundColor,
  });

  final User user;
  final double radius;
  final Color? backgroundColor;
  final Color? foregroundColor;

  static final Map<String, Uint8List?> _cache = {};

  static String _key(User u) => '${u.id}@${u.photoUpdatedAt}';

  /// Yeni yüklenen fotoğrafı önbelleğe koyar (tekrar indirmeye gerek kalmaz).
  static void remember(User u, Uint8List? bytes) => _cache[_key(u)] = bytes;

  @override
  State<ProfileAvatar> createState() => _ProfileAvatarState();
}

class _ProfileAvatarState extends State<ProfileAvatar> {
  Uint8List? _bytes;
  String? _loadedKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProfileAvatar old) {
    super.didUpdateWidget(old);
    if (ProfileAvatar._key(old.user) != ProfileAvatar._key(widget.user)) _load();
  }

  Future<void> _load() async {
    final user = widget.user;
    final key = ProfileAvatar._key(user);
    // Eşzamanlı durumlar initState / didUpdateWidget içinde çalışır; ardından
    // zaten build edileceği için setState gerekmez.
    if (!user.hasPhoto || ProfileAvatar._cache.containsKey(key)) {
      _bytes = user.hasPhoto ? ProfileAvatar._cache[key] : null;
      _loadedKey = key;
      return;
    }
    Uint8List? bytes;
    try {
      final b64 = await context.read<IDataService>().getProfilePhoto(user.id);
      bytes = b64 == null ? null : base64Decode(b64);
    } catch (_) {
      bytes = null; // Görüntüleme yetkisi yoksa ya da ağ hatasında baş harfler.
    }
    ProfileAvatar._cache[key] = bytes;
    if (!mounted || ProfileAvatar._key(widget.user) != key) return;
    setState(() {
      _bytes = bytes;
      _loadedKey = key;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = _loadedKey == ProfileAvatar._key(widget.user) ? _bytes : null;
    return CircleAvatar(
      radius: widget.radius,
      backgroundColor: widget.backgroundColor ?? scheme.primaryContainer,
      foregroundImage: bytes == null ? null : MemoryImage(bytes),
      child: Text(
        widget.user.initials,
        style: TextStyle(
          color: widget.foregroundColor ?? scheme.onPrimaryContainer,
          fontWeight: FontWeight.bold,
          fontSize: widget.radius * 0.75,
        ),
      ),
    );
  }
}
