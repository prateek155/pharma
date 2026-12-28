import 'package:flutter/material.dart';

/// PharmaHub Admin Portal Design Tokens — matching the crisp PharmaCore ERP aesthetic
/// (white sidebar, deep teal/emerald gradient active pills & hero banner, cool blue/teal accents).
class TwColors {
  TwColors._();

  // Deep Teal / Dark Slate
  static const teal950 = Color(0xFF06343A);
  static const teal900 = Color(0xFF084A50);
  static const teal800 = Color(0xFF0B5F65);
  static const teal700 = Color(0xFF0F766E);
  static const teal600 = Color(0xFF0D9488);
  static const teal500 = Color(0xFF14B8A6);
  static const teal100 = Color(0xFFCCFBF1);
  static const teal50 = Color(0xFFF0FDFA);

  // Legacy Navy aliases (used across secondary screens for clean contrast)
  static const navy950 = Color(0xFF082D34);
  static const navy900 = Color(0xFF0F172A);
  static const navy800 = Color(0xFF1E293B);
  static const navy700 = Color(0xFF334155);

  // Cool Neutrals
  static const slate50 = Color(0xFFF5F8FA);
  static const slate100 = Color(0xFFEEF2F6);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate300 = Color(0xFFCBD5E1);
  static const slate400 = Color(0xFF94A3B8);
  static const slate500 = Color(0xFF64748B);
  static const slate600 = Color(0xFF475569);
  static const slate700 = Color(0xFF334155);
  static const slate800 = Color(0xFF1E293B);
  static const slate900 = Color(0xFF0F172A);

  // Crisp Blue Accents
  static const indigo50 = Color(0xFFEFF6FF);
  static const indigo100 = Color(0xFFDBEAFE);
  static const indigo200 = Color(0xFFBFDBFE);
  static const indigo500 = Color(0xFF3B82F6);
  static const indigo600 = Color(0xFF0D9488);
  static const indigo700 = Color(0xFF0F766E);

  static const blue50 = Color(0xFFEFF6FF);
  static const blue100 = Color(0xFFDBEAFE);
  static const blue200 = Color(0xFFBFDBFE);
  static const blue500 = Color(0xFF3B82F6);
  static const blue600 = Color(0xFF2563EB);
  static const blue700 = Color(0xFF1D4ED8);

  static const emerald50 = Color(0xFFECFDF5);
  static const emerald100 = Color(0xFFD1FAE5);
  static const emerald200 = Color(0xFFA7F3D0);
  static const emerald500 = Color(0xFF10B981);
  static const emerald600 = Color(0xFF059669);
  static const emerald700 = Color(0xFF047857);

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
    colors: [Color(0xFF0E9F9A), Color(0xFF0B5F63), Color(0xFF06373E)],
  );

  static const activePillGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF0D9488), Color(0xFF084A50)],
  );
}

ThemeData buildSuperAdminTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: TwColors.slate50,
    colorScheme: ColorScheme.fromSeed(
      seedColor: TwColors.teal600,
      primary: TwColors.teal700,
      secondary: TwColors.blue600,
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
        borderSide: const BorderSide(color: TwColors.teal600, width: 1.6),
      ),
    ),
    dropdownMenuTheme: DropdownMenuThemeData(
      menuStyle: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.white),
        elevation: const WidgetStatePropertyAll(6),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: TwColors.slate200),
          ),
        ),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: TwColors.teal700,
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
      selectedColor: TwColors.teal100,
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
