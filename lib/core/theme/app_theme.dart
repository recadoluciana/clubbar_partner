import 'package:flutter/material.dart';

import 'clubbar_colors.dart';

class AppTheme {
  static ThemeData get light {
    final tipografia = ThemeData.light().typography;
    return ThemeData(
      useMaterial3: true,

      scaffoldBackgroundColor: Colors.white,

      typography: tipografia.copyWith(
        englishLike: tipografia.englishLike.apply(fontSizeFactor: 0.92),
      ),

      colorScheme:
          ColorScheme.fromSeed(
            seedColor: ClubbarColors.primaria,
            brightness: Brightness.light,
          ).copyWith(
            primary: ClubbarColors.primaria,
            onPrimary: ClubbarColors.branco,
            primaryContainer: ClubbarColors.primariaClaro,
            onPrimaryContainer: ClubbarColors.primariaEscuro,
          ),

      appBarTheme: const AppBarTheme(
        backgroundColor: ClubbarColors.primaria,
        foregroundColor: ClubbarColors.branco,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
      ),

      cardTheme: const CardThemeData(color: Colors.white, elevation: 2),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: ClubbarColors.primaria, width: 2),
        ),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: ClubbarColors.primaria,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
        ),
      ),

      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: ClubbarColors.primaria,
          foregroundColor: Colors.white,
          textStyle: const TextStyle(fontSize: 13),
        ),
      ),

      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: ClubbarColors.primaria,
        foregroundColor: Colors.white,
      ),

      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: ClubbarColors.primaria,
      ),

      navigationBarTheme: const NavigationBarThemeData(
        indicatorColor: ClubbarColors.primariaClaro,
        iconTheme: WidgetStatePropertyAll(
          IconThemeData(color: ClubbarColors.primariaEscuro),
        ),
      ),
    );
  }

  static ThemeData get dark {
    return ThemeData.dark();
  }
}
