import 'package:flutter/material.dart';

class AppColors {
  static const navy = Color(0xFF0B1B3A);
  static const blue = Color(0xFF2548D9);
  static const bg = Color(0xFFF4F6FC);
  static const ink = Color(0xFF0B1B3A);
  static const muted = Color(0xFF5B6784);
  static const border = Color(0xFFD5DCEE);
  static const track = Color(0xFFE8ECF6);
  static const green = Color(0xFF0F7B4A);
  static const greenBg = Color(0xFFD9F2E4);
  static const red = Color(0xFFC0392B);
  static const redBg = Color(0xFFFCE3E0);
  static const redText = Color(0xFF9B2A1F);
  static const amber = Color(0xFFB7791F);
  static const amberBg = Color(0xFFFAEDCB);
  static const amberText = Color(0xFF7A4B00);
}

/// Style d'un sentiment. L'icône ET le libellé accompagnent la couleur
/// (exigence d'accessibilité 6.1 : ne jamais se fier à la couleur seule).
class SentimentStyle {
  final String key, label;
  final Color color, background, text;
  final IconData icon;
  const SentimentStyle(this.key, this.label, this.color, this.background, this.text, this.icon);

  static const positif = SentimentStyle('positif', 'Positif', AppColors.green,
      AppColors.greenBg, Color(0xFF0B5A37), Icons.sentiment_satisfied_alt);
  static const negatif = SentimentStyle('negatif', 'Négatif', AppColors.red,
      AppColors.redBg, AppColors.redText, Icons.sentiment_dissatisfied);
  static const neutre = SentimentStyle('neutre', 'Neutre', AppColors.amber,
      AppColors.amberBg, AppColors.amberText, Icons.sentiment_neutral);

  static const all = [positif, negatif, neutre];

  static SentimentStyle of(String key) =>
      all.firstWhere((s) => s.key == key, orElse: () => neutre);
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: AppColors.blue).copyWith(
    primary: AppColors.blue,
    surface: Colors.white,
  );
  OutlineInputBorder border(Color c, [double w = 1.5]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.bg,
    textTheme: ThemeData(useMaterial3: true)
        .textTheme
        .apply(bodyColor: AppColors.ink, displayColor: AppColors.ink),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      focusedBorder: border(AppColors.blue, 2),
      errorBorder: border(AppColors.red),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        backgroundColor: AppColors.blue,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        foregroundColor: AppColors.blue,
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.border, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ),
    navigationBarTheme: const NavigationBarThemeData(
      backgroundColor: Colors.white,
      indicatorColor: Color(0xFFE3E9FC),
      height: 68,
    ),
  );
}
