import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/app_session.dart';
import 'core/config/env.dart';
import 'core/theme/app_theme.dart';
import 'core/ui.dart';
import 'features/auth/auth_screens.dart';
import 'features/home/home_shell.dart';
import 'features/splash/splash_screen.dart';
import 'package:onesignal_flutter/onesignal_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
    OneSignal.initialize("d6d2017a-516b-40ba-bc74-7e0d631ffa40");
  OneSignal.Notifications.requestPermission(true);
  if (Env.isConfigured) {
    await Supabase.initialize(url: Env.supabaseUrl, anonKey: Env.supabaseAnonKey);
    AppSession.I.init();
  }
  runApp(const TrompetteApp());
}

class TrompetteApp extends StatelessWidget {
  const TrompetteApp({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ThemeMode>(
        valueListenable: themeMode,
        builder: (_, mode, __) => MaterialApp(
          title: 'TROMPETTE CÉLESTE APP',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light,
          darkTheme: AppTheme.dark,
          themeMode: mode,
          home: Env.isConfigured ? const AuthGate() : const _MissingConfig(),
        ),
      );
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppSession.I,
        builder: (context, _) {
          final s = AppSession.I;
          if (s.recovery) return const NewPasswordScreen();
          if (s.session == null) return const LoginScreen();
          if (s.profile == null) {
            if (s.loading) return const SplashScreen();
            return ProfileErrorScreen(message: s.error ?? 'Profil introuvable.');
          }
          if (!s.isActive) return const BlockedScreen();
          return const HomeShell();
        },
      );
}

class _MissingConfig extends StatelessWidget {
  const _MissingConfig();
  @override
  Widget build(BuildContext context) => const Scaffold(
      body: Center(
          child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('SUPABASE_URL et SUPABASE_ANON_KEY manquants.\nVoir le README (compilation).', textAlign: TextAlign.center))));
}
