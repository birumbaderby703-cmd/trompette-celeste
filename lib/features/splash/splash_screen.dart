import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [AppColors.navy, AppColors.navyDark, AppColors.black]),
        ),
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            builder: (_, v, child) => Opacity(opacity: v, child: child),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Placez votre logo dans assets/images/logo.png
              Image.asset('assets/images/logo.jpeg',
                  width: 140,
                  height: 140,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.music_note_rounded, size: 110, color: AppColors.white)),
              const SizedBox(height: 24),
              const Text('LA TROMPETTE CÉLESTE',
                  style: TextStyle(
                      color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
              const SizedBox(height: 6),
              const Text('TROMPETTE CÉLESTE APP', style: TextStyle(color: Colors.white70, fontSize: 14)),
              const SizedBox(height: 18),
              const Text('Une voix, une foi, une mission.',
                  style: TextStyle(color: Colors.white, fontStyle: FontStyle.italic)),
              const SizedBox(height: 36),
              const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white)),
            ]),
          ),
        ),
      ),
    );
  }
}
