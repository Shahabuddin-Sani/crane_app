// lib/app/theme.dart
import 'package:flutter/material.dart';

// Crane teal palette (mirrors the UI mockup)
const _craneGreen50  = Color(0xFFE1F5EE);
const _craneGreen100 = Color(0xFF9FE1CB);
const _craneGreen400 = Color(0xFF1D9E75);
const _craneGreen600 = Color(0xFF0F6E56);
const _craneGreen800 = Color(0xFF085041);

const _surface0 = Color(0xFFF5F4F2);
const _surface1 = Color(0xFFEFEEEC);
const _surface2 = Color(0xFFFFFFFF);

const _surface0Dark = Color(0xFF1A1A18);
const _surface1Dark = Color(0xFF222220);
const _surface2Dark = Color(0xFF2C2C2A);

ThemeData craneTheme({bool dark = false}) {
  final base = dark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);

  return base.copyWith(
    colorScheme: ColorScheme.fromSeed(
      seedColor: _craneGreen400,
      brightness: dark ? Brightness.dark : Brightness.light,
      primary: _craneGreen400,
      onPrimary: Colors.white,
      secondary: _craneGreen600,
      surface: dark ? _surface1Dark : _surface1,
      onSurface: dark ? const Color(0xFFDDDCD5) : const Color(0xFF1C1C1A),
    ),
    scaffoldBackgroundColor: dark ? _surface0Dark : _surface0,
    cardTheme: CardThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: dark ? const Color(0xFF3A3A38) : const Color(0xFFDDDCD5),
          width: 0.5,
        ),
      ),
      color: dark ? _surface2Dark : _surface2,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? _surface2Dark : const Color(0xFFF5F4F2),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: dark ? const Color(0xFF3A3A38) : const Color(0xFFCCCBC4),
          width: 0.5,
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(
          color: dark ? const Color(0xFF3A3A38) : const Color(0xFFCCCBC4),
          width: 0.5,
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _craneGreen400, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    dividerTheme: DividerThemeData(
      color: dark ? const Color(0xFF333331) : const Color(0xFFE2E1DA),
      thickness: 0.5,
    ),
    textTheme: base.textTheme.copyWith(
      bodyLarge: base.textTheme.bodyLarge?.copyWith(fontSize: 14, height: 1.6),
      bodyMedium: base.textTheme.bodyMedium?.copyWith(fontSize: 13, height: 1.55),
      bodySmall: base.textTheme.bodySmall?.copyWith(fontSize: 11),
      labelSmall: base.textTheme.labelSmall?.copyWith(fontSize: 10, letterSpacing: 0.08),
    ),
    extensions: [CraneColors(dark: dark)],
  );
}

/// Custom color extension for Crane-specific tokens.
@immutable
class CraneColors extends ThemeExtension<CraneColors> {
  final bool dark;

  const CraneColors({required this.dark});

  Color get green50  => dark ? const Color(0xFF04342C) : _craneGreen50;
  Color get green100 => dark ? const Color(0xFF085041) : _craneGreen100;
  Color get green400 => _craneGreen400;
  Color get green600 => _craneGreen600;
  Color get green800 => dark ? const Color(0xFF9FE1CB) : _craneGreen800;

  Color get sidebarBg   => dark ? const Color(0xFF1E1E1C) : const Color(0xFFEBEAE7);
  Color get topbarBg    => dark ? const Color(0xFF202020) : const Color(0xFFEFEEEC);
  Color get inputBarBg  => dark ? const Color(0xFF1E1E1C) : const Color(0xFFEBEAE7);
  Color get userBubble  => dark ? const Color(0xFF2A2A28) : const Color(0xFFF0EFEC);
  Color get assistBubble=> dark ? const Color(0xFF252523) : Colors.white;
  Color get border      => dark ? const Color(0xFF353533) : const Color(0xFFDDDCD5);
  Color get borderStrong=> dark ? const Color(0xFF454543) : const Color(0xFFCCCBC4);
  Color get metricCard  => dark ? const Color(0xFF222220) : const Color(0xFFEFEEEC);

  @override
  CraneColors copyWith({bool? dark}) => CraneColors(dark: dark ?? this.dark);

  @override
  CraneColors lerp(CraneColors? other, double t) => this;
}
