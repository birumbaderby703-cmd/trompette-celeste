import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const navy = Color(0xFF0B2A5B);
  static const navyDark = Color(0xFF071A3A);
  static const black = Color(0xFF0A0A0A);
  static const white = Color(0xFFFFFFFF);
}

class AppTheme {
  static ThemeData _base(ColorScheme scheme) => ThemeData(
        useMaterial3: true,
        colorScheme: scheme,
        textTheme: GoogleFonts.poppinsTextTheme(ThemeData(brightness: scheme.brightness).textTheme),
        appBarTheme: AppBarTheme(
          centerTitle: true,
          elevation: 0,
          backgroundColor: scheme.brightness == Brightness.light ? AppColors.navy : AppColors.black,
          foregroundColor: AppColors.white,
        ),
        inputDecorationTheme: InputDecorationTheme(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)), filled: true),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                minimumSize: const Size(88, 48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)))),
      );

  static final light = _base(ColorScheme.fromSeed(
      seedColor: AppColors.navy, brightness: Brightness.light, primary: AppColors.navy));

  static final dark = _base(ColorScheme.fromSeed(
      seedColor: AppColors.navy, brightness: Brightness.dark, primary: const Color(0xFF6C93E0)));
}
