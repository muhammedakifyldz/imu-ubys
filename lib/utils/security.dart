import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Kullanıcı doğrulama ve şifreleme.
///
/// * Şifre düz metin olarak saklanmaz. Her kullanıcıya rastgele bir "salt"
///   üretilir ve PBKDF2-HMAC-SHA256 ile binlerce tur özet alınır. Aynı şifreye
///   sahip iki kullanıcının özeti farklıdır; kaba kuvvet denemesi yavaşlar.
/// * Saklanan biçim: `pbkdf2_sha256$<tur>$<salt>$<özet>`
/// * Karşılaştırma sabit sürede yapılır (zamanlama saldırısına karşı).
class Security {
  Security._();

  static const int iterations = 3000;
  static const String _prefix = 'pbkdf2_sha256';

  static String _randomSalt() {
    final rnd = Random.secure();
    return base64Url.encode(List<int>.generate(16, (_) => rnd.nextInt(256)));
  }

  /// RFC 8018 PBKDF2 (tek blok: 32 bayt = SHA-256 çıktısı).
  static List<int> _pbkdf2(String password, String salt, int rounds) {
    final hmac = Hmac(sha256, utf8.encode(password));
    final block = Uint8List.fromList([...utf8.encode(salt), 0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final out = List<int>.of(u);
    for (var i = 1; i < rounds; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }

  static String hashPassword(String password, {String? salt, int? rounds}) {
    final s = salt ?? _randomSalt();
    final r = rounds ?? iterations;
    final hash = base64Url.encode(_pbkdf2(password, s, r));
    return '$_prefix\$$r\$$s\$$hash';
  }

  static bool verify(String password, String stored) {
    final parts = stored.split(r'$');
    if (parts.length != 4 || parts[0] != _prefix) return false;
    final rounds = int.tryParse(parts[1]);
    if (rounds == null || rounds < 1) return false;
    final expected = base64Url.decode(parts[3]);
    final actual = _pbkdf2(password, parts[2], rounds);
    return _constantTimeEquals(expected, actual);
  }

  static bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static const int minLength = 8;

  /// Şifre politikası. Uygunsa null, değilse kullanıcıya gösterilecek neden.
  static String? policyError(String password, {String username = ''}) {
    if (password.length < minLength) {
      return 'Şifre en az $minLength karakter olmalı.';
    }
    if (password.length > 64) return 'Şifre en fazla 64 karakter olabilir.';
    if (!RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]').hasMatch(password)) {
      return 'Şifre en az bir harf içermeli.';
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Şifre en az bir rakam içermeli.';
    }
    if (username.isNotEmpty &&
        password.toLowerCase().contains(username.toLowerCase())) {
      return 'Şifre kullanıcı adınızı içeremez.';
    }
    const weak = ['12345678', 'password1', 'sifre123', 'qwerty123', 'imu12345'];
    if (weak.contains(password.toLowerCase())) return 'Bu şifre çok yaygın.';
    return null;
  }
}
