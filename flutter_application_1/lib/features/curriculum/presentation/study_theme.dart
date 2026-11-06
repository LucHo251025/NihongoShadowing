import 'package:flutter/material.dart';

const studyStages = <String, String>{
  'flashcards': 'Thẻ từ',
  'vocab_test': 'Kiểm tra từ',
  'grammar_lesson': 'Ngữ pháp',
  'grammar_test': 'Kiểm tra ngữ pháp',
  'integration': 'Vận dụng',
  'shadowing_handoff': 'Shadowing',
};

ThemeData studyTheme(BuildContext context) {
  final inherited = Theme.of(context);
  final dark = inherited.brightness == Brightness.dark;
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFF166B61),
    brightness: inherited.brightness,
  ).copyWith(
    primary: dark ? const Color(0xFF8DD8C7) : const Color(0xFF17675D),
    onPrimary: dark ? const Color(0xFF093830) : Colors.white,
    primaryContainer: dark ? const Color(0xFF23483F) : const Color(0xFFDBEEE6),
    onPrimaryContainer:
        dark ? const Color(0xFFCBEFE1) : const Color(0xFF153E35),
    surface: dark ? const Color(0xFF132320) : const Color(0xFFF6F7F1),
    surfaceContainerLow: dark ? const Color(0xFF1C302C) : Colors.white,
    onSurface: dark ? const Color(0xFFEAF4EE) : const Color(0xFF172F2B),
    onSurfaceVariant: dark ? const Color(0xFFB2C8BF) : const Color(0xFF4B625A),
    outlineVariant: dark ? const Color(0xFF3D5750) : const Color(0xFFD3E0D8),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: colors,
    fontFamilyFallback: inherited.textTheme.bodyMedium?.fontFamilyFallback,
    scaffoldBackgroundColor: colors.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: colors.surface,
      foregroundColor: colors.onSurface,
      surfaceTintColor: Colors.transparent,
    ),
  );
}
