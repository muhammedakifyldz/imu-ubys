import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'models/app_models.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/common/password_change.dart';
import 'screens/login_screen.dart';
import 'screens/secretary/secretary_home.dart';
import 'screens/student/student_home.dart';
import 'screens/teacher/teacher_home.dart';
import 'services/data_service.dart';
import 'services/api_data_service.dart';
import 'services/data_service_factory.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Repository Pattern: veri kaynağı seçilir (sunucu ya da cihazda).
  final source = await DataSourceController.start();
  final theme = ThemeProvider();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: source),
        ChangeNotifierProvider.value(value: theme),
      ],
      child: const DataScope(child: ImuObsApp()),
    ),
  );
}

/// Seçili veri servisini ve oturum durumunu (AuthProvider) tüm ekranlara
/// Provider ile "enjekte" eder. Veri kaynağı değişince (giriş ekranından
/// sunucu seçilince) bu kapsam yeni servisle baştan kurulur.
class DataScope extends StatelessWidget {
  const DataScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final service = context.watch<DataSourceController>().service;
    return MultiProvider(
      key: ObjectKey(service),
      providers: [
        Provider<IDataService>.value(value: service),
        ChangeNotifierProvider(create: (_) {
          final auth = AuthProvider(service);
          // Sunucudaki oturum düşerse kullanıcı giriş ekranına döner.
          if (service is ApiDataService) service.onSessionLost = auth.sessionLost;
          return auth;
        }),
      ],
      child: child,
    );
  }
}

class ImuObsApp extends StatelessWidget {
  const ImuObsApp({super.key});

  /// ÜBYS kurumsal renkleri: koyu lacivert (ana) ve petrol mavisi (ikincil).
  static const Color seedColor = Color(0xFF003B5C);
  static const Color secondaryColor = Color(0xFF007799);

  /// Material 3 paleti seed renkten üretilir; ana ve ikincil renkler ÜBYS
  /// tonlarına sabitlenir. Açık temada gri-beyaz zemin, karanlıkta koyu zemin.
  static ThemeData buildTheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    ).copyWith(
      primary: dark ? const Color(0xFF8CCDF0) : seedColor,
      onPrimary: dark ? const Color(0xFF00344F) : Colors.white,
      secondary: dark ? const Color(0xFF5FD4F0) : secondaryColor,
      onSecondary: dark ? const Color(0xFF00363F) : Colors.white,
      surface: dark ? const Color(0xFF161C22) : Colors.white,
      surfaceContainerLow: dark ? const Color(0xFF12181D) : const Color(0xFFF7F9FB),
      surfaceContainerHighest: dark ? const Color(0xFF252D35) : const Color(0xFFEDF1F5),
      outlineVariant: dark ? const Color(0xFF2E3740) : const Color(0xFFE2E7EC),
    );
    final border = dark ? const Color(0xFF2A333C) : const Color(0xFFE3E8ED);
    final rounded = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    OutlineInputBorder input(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );
    return ThemeData(
      colorScheme: scheme,
      // Uygulamayla gelen yazı tipi (assets/fonts): internet olmadan da çalışır.
      fontFamily: 'Roboto',
      scaffoldBackgroundColor: dark ? const Color(0xFF0E1317) : const Color(0xFFF2F5F8),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF0B2233) : seedColor,
        foregroundColor: Colors.white,
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: const TextStyle(
          fontFamily: 'Roboto',
          fontSize: 18,
          fontWeight: FontWeight.w600,
          color: Colors.white,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: border),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xFF1A2128) : const Color(0xFFF7F9FB),
        border: input(border),
        enabledBorder: input(border),
        focusedBorder: input(scheme.secondary, 2),
        errorBorder: input(scheme.error),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: rounded,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 18),
          textStyle: const TextStyle(
            fontFamily: 'Roboto',
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: rounded,
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          side: BorderSide(color: border),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: rounded),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: BorderSide(color: border),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          shape: rounded,
          side: BorderSide(color: border),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        elevation: 0,
        backgroundColor: scheme.surface,
        indicatorColor: scheme.secondary.withValues(alpha: 0.16),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Roboto',
            fontSize: 12,
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w700
                : FontWeight.w500,
          ),
        ),
      ),
      listTileTheme: ListTileThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerTheme: DividerThemeData(color: border, space: 1),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: rounded,
      ),
      popupMenuTheme: PopupMenuThemeData(
        shape: rounded,
        color: scheme.surface,
        surfaceTintColor: Colors.transparent,
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        elevation: 2,
        highlightElevation: 4,
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      expansionTileTheme: const ExpansionTileThemeData(
        shape: Border(),
        collapsedShape: Border(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeProvider>().isDark;
    // Her dokunuş / tuş, oturumun boşta kalma sayacını sıfırlar.
    final auth = context.read<AuthProvider>();
    // Flutter 3.16+ sürümlerinde Material 3 varsayılan olarak açıktır.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => auth.touch(),
      child: MaterialApp(
        title: 'İMÜ ÜBYS',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
        // Tarih seçici, "Tamam/İptal" gibi metinler Türkçe olsun.
        locale: const Locale('tr', 'TR'),
        supportedLocales: const [Locale('tr', 'TR'), Locale('en', 'US')],
        // Material + Cupertino + Widgets yerelleştirmelerinin üçü birden.
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const AuthGate(),
      ),
    );
  }
}

/// Rol bazlı yönlendirme güvenliği.
///
/// Hangi panelin açılacağına buton/rota değil, AuthProvider'daki oturum
/// kararı verir: giriş yoksa sadece LoginScreen gösterilir; giriş varsa
/// kullanıcı yalnızca KENDİ rolünün paneline ulaşabilir.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().currentUser;
    if (user == null) return const LoginScreen();
    // Geçici şifreyle girildiyse önce şifre değiştirilmeli.
    if (user.mustChangePassword) {
      return ForcePasswordChangeScreen(username: user.username);
    }
    return switch (user.role) {
      UserRole.sekreter => SecretaryHome(key: ValueKey(user.id), user: user),
      UserRole.hoca => TeacherHome(key: ValueKey(user.id), user: user),
      UserRole.ogrenci => StudentHome(key: ValueKey(user.id), user: user),
    };
  }
}
