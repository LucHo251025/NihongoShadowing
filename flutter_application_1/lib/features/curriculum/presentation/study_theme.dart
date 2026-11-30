import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

const studyStages = <String, String>{
  'flashcards': 'Thẻ từ',
  'vocab_test': 'Trắc nghiệm từ',
  'grammar_lesson': 'Ngữ pháp',
  'grammar_test': 'Trắc nghiệm ngữ pháp',
  'integration': 'Hái sao',
};

ThemeData studyTheme(BuildContext context) {
  final inherited = Theme.of(context);
  final colors = ColorScheme.fromSeed(
    seedColor: const Color(0xFFFF9EB1),
    brightness: Brightness.light,
  ).copyWith(
    primary: const Color(0xFFC33E67),
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFFFFE4EC),
    onPrimaryContainer: const Color(0xFF6D2440),
    surface: AppColors.backgroundLight,
    surfaceContainerLow: Colors.white,
    onSurface: const Color(0xFF33212A),
    onSurfaceVariant: const Color(0xFF78616C),
    outlineVariant: const Color(0xFFF0D8E1),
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
