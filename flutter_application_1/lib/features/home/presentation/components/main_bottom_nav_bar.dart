import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

class MainBottomNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  /// The colour that page content fades into behind the bar.
  final Color? fadeColor;

  static const _radius = 24.0;

  const MainBottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.fadeColor,
  });

  static const _items = [
    _NavItemData(Icons.home_outlined, Icons.home_rounded, 'Trang chủ'),
    _NavItemData(Icons.menu_book_outlined, Icons.menu_book_rounded, 'Lộ trình'),
    _NavItemData(Icons.record_voice_over_outlined,
        Icons.record_voice_over_rounded, 'Shadowing'),
    _NavItemData(
        Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chat'),
    _NavItemData(Icons.person_outline_rounded, Icons.person_rounded, 'Hồ sơ'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = AppColors.isDark(context);

    final fade = fadeColor;
    return Container(
      decoration: fade == null
          ? null
          : BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [fade.withValues(alpha: 0), fade],
                stops: const [0, 0.6],
              ),
            ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        // The shadow sits outside the clip, or the clip would hide it.
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(_radius),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow(context, opacity: 0.10),
                blurRadius: 18,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(_radius),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 66,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: AppColors.surface(context).withValues(
                    alpha: isDark ? 0.92 : 0.98,
                  ),
                  borderRadius: BorderRadius.circular(_radius),
                  border: Border.all(
                    color: AppColors.border(context).withValues(alpha: 0.65),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < _items.length; i++)
                      Expanded(
                        child: _BottomNavItem(
                          data: _items[i],
                          isSelected: currentIndex == i,
                          showBadge: i == 3,
                          onTap: () => onTap(i),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One item. Its pink cell never grows, so it always stays inside the bar.
class _BottomNavItem extends StatelessWidget {
  final _NavItemData data;
  final bool isSelected;
  final bool showBadge;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.data,
    required this.isSelected,
    required this.showBadge,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    // The same colours as the selected item in the side navigation.
    final isDark = AppColors.isDark(context);
    final accent = isDark ? AppColors.toriiRed : AppColors.learningAction;
    final highlight = isDark
        ? AppColors.softAccentSurface(context, accent)
        : AppColors.learningAccentSurface;
    final color = isSelected ? accent : AppColors.secondaryText(context);

    return Semantics(
      selected: isSelected,
      button: true,
      child: Material(
        color: isSelected ? highlight : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          hoverColor: accent.withValues(alpha: 0.05),
          highlightColor: accent.withValues(alpha: 0.08),
          splashColor: accent.withValues(alpha: 0.08),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Badge(
                  isLabelVisible: showBadge && !isSelected,
                  smallSize: 8,
                  backgroundColor: AppColors.learningAction,
                  child: Icon(
                    isSelected ? data.selectedIcon : data.icon,
                    color: color,
                    size: 24,
                  ),
                ),
                const SizedBox(height: 3),
                // Shrinks on narrow phones instead of cutting the word.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      data.label,
                      maxLines: 1,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItemData {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _NavItemData(this.icon, this.selectedIcon, this.label);
}
