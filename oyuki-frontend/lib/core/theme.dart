import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colours taken from the Oyuki Figma design (vendor screens).
class AppColors {
  AppColors._();

  // Brand
  static const green = Color(0xFF198754); // buttons, icons, chart bars
  static const greenDark = Color(0xFF075E36); // bottom navigation bar
  static const greenSoft = Color(0xFFE8F3ED);

  // Text
  static const ink = Color(0xFF212529);
  static const muted = Color(0xFF6C757D);
  static const faint = Color(0xFFADB5BD);

  // Surfaces
  static const background = Colors.white;
  static const surface = Colors.white;
  static const card = Color(0xFFF8F9FA); // order cards
  static const field = Color(0xFFF1F3F5);
  static const border = Color(0xFFE5E7EB);
  static const divider = Color(0xFFB5BABE);
  static const inputBorder = Color(0xFF6C757D);
  static const placeholder = Color(0xFFD9D9D9); // grey photo circles

  // Status
  static const success = Color(0xFF22C55E); // "completed"
  static const liveDot = Color(0xFF4ADE80); // active order dot
  static const orange = Color(0xFFF97316); // "pending"
  static const red = Color(0xFFDC2626); // reject / delete
  static const redSoft = Color(0xFFFDECEC);
  static const amber = Color(0xFFF97316);
  static const amberSoft = Color(0xFFFFF1E6);
  static const star = Color(0xFFFACC15);
  static const blue = Color(0xFF2F6FED);
  static const blueSoft = Color(0xFFE8F0FE);
  static const purple = Color(0xFF7A4DD8);
  static const purpleSoft = Color(0xFFF0EAFD);
}

/// Corner radius used by buttons, inputs and cards in the design.
const double kRadius = 8;

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.green,
    primary: AppColors.green,
    secondary: AppColors.greenDark,
    surface: AppColors.surface,
    error: AppColors.red,
  );

  final base = ThemeData(useMaterial3: true, colorScheme: scheme);
  final text = GoogleFonts.interTextTheme(base.textTheme).apply(
    bodyColor: AppColors.ink,
    displayColor: AppColors.ink,
  );

  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: color, width: width),
      );

  return base.copyWith(
    textTheme: text,
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: AppBarThemeData(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.ink,
      iconTheme: const IconThemeData(color: AppColors.green),
      actionsIconTheme: const IconThemeData(color: AppColors.green),
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      titleTextStyle: GoogleFonts.inter(
        color: AppColors.ink,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      hintStyle: const TextStyle(color: AppColors.faint, fontSize: 13),
      border: border(AppColors.inputBorder),
      enabledBorder: border(AppColors.inputBorder),
      focusedBorder: border(AppColors.green, 1.4),
      errorBorder: border(AppColors.red),
      focusedErrorBorder: border(AppColors.red, 1.4),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.green,
        foregroundColor: Colors.white,
        disabledBackgroundColor: const Color(0xFFBFD9CB),
        disabledForegroundColor: Colors.white,
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.green,
        minimumSize: const Size(64, 46),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        side: const BorderSide(color: AppColors.green),
        backgroundColor: AppColors.surface,
        textStyle: GoogleFonts.inter(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: AppColors.green),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: AppColors.green,
      foregroundColor: Colors.white,
      shape: CircleBorder(),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.green : AppColors.field,
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    dividerTheme: const DividerThemeData(color: AppColors.border, space: 1),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.green),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.white,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kRadius),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
