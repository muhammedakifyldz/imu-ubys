import 'package:flutter/foundation.dart';

/// Karanlık tema (Dark Mode) için global state.
///
/// ChangeNotifier'dan türetilir; [toggle] çağrılınca notifyListeners() ile
/// MaterialApp yeniden çizilir ve tüm uygulama temayı değiştirir.
class ThemeProvider extends ChangeNotifier {
  bool _isDark = false;

  bool get isDark => _isDark;

  void toggle() {
    _isDark = !_isDark;
    notifyListeners();
  }
}
