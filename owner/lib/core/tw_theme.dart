import 'package:flutter/material.dart';

/// PharmaHub Owner Portal Design Tokens — distinct Royal Sapphire & Indigo Blue palette
/// sharing the same clean ERP layout language as the Admin portal (white sidebar,
/// gradient active pills, crisp rounded cards, cool slate canvas).
class TwColors {
  TwColors._();

  // Primary Sapphire / Indigo Brand Palette
  static const indigo950 = Color(0xFF172554);
  static const indigo900 = Color(0xFF1E3A8A);
  static const indigo800 = Color(0xFF1E40AF);
  static const indigo700 = Color(0xFF2563EB);
  static const indigo600 = Color(0xFF3B82F6);
  static const indigo500 = Color(0xFF4F46E5);
  static const indigo100 = Color(0xFFDBEAFE);
  static const indigo50 = Color(0xFFEFF6FF);

  // Violet Accent for Secondary Charts
  static const violet600 = Color(0xFF7C3AED);
  static const violet500 = Color(0xFF8B5CF6);
  static const violet50 = Color(0xFFF5F3FF);

  // Cool Blue-Gray Neutrals
  static const slate50 = Color(0xFFF4F6FB);
  static const slate100 = Color(0xFFEAEEF6);
  static const slate200 = Color(0xFFDCE3EF);
  static const slate300 = Color(0xFFC3CEE0);
  static const slate400 = Color(0xFF8D9CB5);
  static const slate500 = Color(0xFF60708A);
  static const slate600 = Color(0xFF475569);
  static const slate700 = Color(0xFF334155);
  static const slate800 = Color(0xFF1E293B);
  static const slate900 = Color(0xFF0F172A);

  // Semantic Status Tokens
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);

  static const cyan500 = Color(0xFF06B6D4);

  static const amber50 = Color(0xFFFFFBEB);
  static const amber200 = Color(0xFFFDE68A);
  static const amber600 = Color(0xFFD97706);
  static const amber700 = Color(0xFFB45309);

  static const rose50 = Color(0xFFFFF1F2);
  static const rose200 = Color(0xFFFECDD3);
  static const rose600 = Color(0xFFE11D48);
  static const rose700 = Color(0xFFBE123C);

  static const heroGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF3730A3), Color(0xFF1D4ED8), Color(0xFF172554)],
  );

  static const activePillGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF4338CA), Color(0xFF1E40AF)],
  );
}

ThemeData buildOwnerTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: TwColors.slate50,
    colorScheme: ColorScheme.fromSeed(
      seedColor: TwColors.indigo700,
      primary: TwColors.indigo700,
      secondary: TwColors.violet600,
      surface: Colors.white,
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: TwColors.slate200),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TwColors.slate200),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TwColors.slate200),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: TwColors.indigo700, width: 1.6),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: TwColors.indigo700,
        foregroundColor: Colors.white,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: TwColors.slate800,
        side: const BorderSide(color: TwColors.slate300),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      side: const BorderSide(color: TwColors.slate200),
      selectedColor: TwColors.indigo100,
      backgroundColor: Colors.white,
      labelStyle: const TextStyle(
          fontSize: 12.5, fontWeight: FontWeight.w600, color: TwColors.slate800),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dividerTheme: const DividerThemeData(color: TwColors.slate200, thickness: 1),
  );
}
