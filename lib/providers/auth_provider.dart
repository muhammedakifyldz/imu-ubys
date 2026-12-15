import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/app_models.dart';
import '../services/data_service.dart';

/// Oturum (giriş yapan kullanıcı) bilgisini tutan global state.
///
/// [currentUser] değiştiğinde notifyListeners() çağrılır; main.dart içindeki
/// AuthGate bunu dinleyerek kullanıcıyı rolüne uygun panele yönlendirir.
///
/// Güvenlik:
/// * Şifre kontrolü, hatalı deneme sayacı ve hesap kilidi servis
///   katmanındadır ([IDataService.authenticate]); ekran bunları atlayamaz.
/// * Art arda hatalı denemelerden sonra giriş ekranı basit bir doğrulama
///   sorusu (captcha) ister.
/// * 15 dakika işlem yapılmazsa oturum kendiliğinden kapanır (ortak
///   bilgisayarda açık kalan oturum riskine karşı).
class AuthProvider extends ChangeNotifier {
  AuthProvider(this._service, {this.idleTimeout = const Duration(minutes: 15)});

  final IDataService _service;

  /// İşlem yapılmadan geçebilecek en uzun süre.
  final Duration idleTimeout;

  /// Kaç hatalı denemeden sonra doğrulama sorusu sorulur?
  static const int captchaAfter = 2;

  User? _currentUser;
  bool _isLoading = false;
  String? _error;
  String? _info;
  int _failedAttempts = 0;
  Timer? _idleTimer;
  final Random _random = Random();
  (int, int) _captcha = (3, 4);

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  String? get error => _error;

  /// Bilgi mesajı (ör. "Oturum süreniz doldu").
  String? get info => _info;
  bool get isLoggedIn => _currentUser != null;

  bool get needsCaptcha => _failedAttempts >= captchaAfter;
  String get captchaQuestion => '${_captcha.$1} + ${_captcha.$2} = ?';

  /// Giriş ekranında kullanıcı adı alanına önceden yazılacak değer
  /// (portalda rol değiştirince ilgili demo hesabı önerilir).
  String? prefillUsername;

  void _newCaptcha() {
    _captcha = (_random.nextInt(9) + 1, _random.nextInt(9) + 1);
  }

  /// Kullanıcı adı + şifre kontrolü. Başarılıysa true döner.
  Future<bool> login(
    String username,
    String password, {
    String? captchaAnswer,
  }) async {
    _isLoading = true;
    _error = null;
    _info = null;
    notifyListeners();
    try {
      if (needsCaptcha &&
          int.tryParse(captchaAnswer?.trim() ?? '') !=
              _captcha.$1 + _captcha.$2) {
        _error = 'Doğrulama sorusunun cevabı hatalı.';
        _newCaptcha();
        return false;
      }
      final result = await _service.authenticate(username, password);
      if (!result.success) {
        _failedAttempts++;
        if (needsCaptcha) _newCaptcha();
        _error = result.error;
        return false;
      }
      _failedAttempts = 0;
      _currentUser = result.user;
      touch();
      return true;
    } on StateError catch (e) {
      // Ör. "Sunucuya ulaşılamadı (192.168.1.20:8642)..."
      _error = e.message;
      return false;
    } catch (e) {
      _error = 'Giriş sırasında bir hata oluştu: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Kullanıcı ekrana dokunduğunda / tuşa bastığında çağrılır; boşta kalma
  /// sayacını yeniden başlatır.
  void touch() {
    if (_currentUser == null) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(idleTimeout, () {
      logout(reason: 'Oturum zaman aşımı');
      _info = 'Uzun süre işlem yapılmadığı için oturumunuz güvenlik amacıyla '
          'kapatıldı. Lütfen yeniden giriş yapın.';
      notifyListeners();
    });
  }

  /// Giriş ekranındaki demo düğmesi: veritabanında demo olarak işaretli
  /// hesaba şifresiz giriş (sunucu izin veriyorsa). Başarılıysa true döner.
  Future<bool> demoLogin(String userId) async {
    _isLoading = true;
    _error = null;
    _info = null;
    notifyListeners();
    try {
      final result = await _service.demoLogin(userId);
      if (!result.success) {
        _error = result.error;
        return false;
      }
      _failedAttempts = 0;
      _currentUser = result.user;
      touch();
      return true;
    } on StateError catch (e) {
      _error = e.message;
      return false;
    } catch (e) {
      _error = 'Giriş sırasında bir hata oluştu: $e';
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Kullanıcı bilgisi değiştiğinde (ör. kart bakiyesi) yeniden okur.
  Future<void> refreshUser() async {
    final id = _currentUser?.id;
    if (id == null) return;
    final fresh = await _service.getUser(id);
    if (fresh != null) {
      _currentUser = fresh;
      notifyListeners();
    }
  }

  /// Şifre değiştirir; hata varsa mesajını döndürür.
  Future<String?> changePassword(String oldPassword, String newPassword) async {
    try {
      await _service.changePassword(oldPassword, newPassword);
      await refreshUser();
      return null;
    } on StateError catch (e) {
      return e.message;
    } on AccessDenied catch (e) {
      return e.message;
    }
  }

  /// Sunucudaki oturum düştüğünde çağrılır (sunucu yeniden başlatıldı ya da
  /// oturum süresi doldu): kullanıcı giriş ekranına döner.
  void sessionLost() {
    if (_currentUser == null) return;
    _idleTimer?.cancel();
    _idleTimer = null;
    _currentUser = null;
    _info = 'Sunucudaki oturumunuz sona erdi (sunucu yeniden başlatılmış ya da '
        'uzun süre işlem yapılmamış olabilir). Lütfen yeniden giriş yapın.';
    notifyListeners();
  }

  void logout({String? prefill, String reason = 'Çıkış'}) {
    _idleTimer?.cancel();
    _idleTimer = null;
    _service.endSession(reason: reason);
    _currentUser = null;
    _error = null;
    _info = null;
    prefillUsername = prefill;
    notifyListeners();
  }

  @override
  void dispose() {
    _idleTimer?.cancel();
    super.dispose();
  }
}
