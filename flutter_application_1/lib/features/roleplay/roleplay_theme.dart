import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';

abstract final class RoleplayTheme {
  static const accent = AppColors.learningAccent;
  static const actionBackground = Color(0xFFC6284D);
  static const onAction = Colors.white;
  static const controlSize = 48.0;
  static const primaryControlHeight = 52.0;
  static const cardRadius = 18.0;

  static Color canvas(BuildContext context) => AppColors.isDark(context)
      ? AppColors.backgroundDark
      : AppColors.learningBackground;

  static Color inset(BuildContext context) => AppColors.isDark(context)
      ? AppColors.inputFill(context)
      : AppColors.learningAccentSurface;

  static Color accentInk(BuildContext context) => AppColors.isDark(context)
      ? AppColors.sakuraPink
      : const Color(0xFFAD2848);

  static const cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(cardRadius)),
  );

  static ButtonStyle get primaryButton => FilledButton.styleFrom(
        backgroundColor: actionBackground,
        foregroundColor: onAction,
        minimumSize: const Size(0, primaryControlHeight),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      );
}
