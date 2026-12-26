import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

class MainSideNavigation extends StatefulWidget {
  final int currentIndex;
  final bool expanded;
  final ValueChanged<int> onTap;
  final VoidCallback onToggle;

  const MainSideNavigation({
    super.key,
    required this.currentIndex,
    required this.expanded,
    required this.onTap,
    required this.onToggle,
  });

  @override
  State<MainSideNavigation> createState() => _MainSideNavigationState();
}

class _MainSideNavigationState extends State<MainSideNavigation> {
  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Trang chủ'),
    (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Lộ trình'),
    (
      Icons.record_voice_over_outlined,
      Icons.record_voice_over_rounded,
      'Shadowing'
    ),
    (Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chat'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Hồ sơ'),
  ];

  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final expanded = widget.expanded || _hovered;
    final accent = AppColors.isDark(context)
        ? AppColors.toriiRed
        : AppColors.learningAccent;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOutCubic,
        width: expanded ? 232 : 84,
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          border: Border(right: BorderSide(color: AppColors.border(context))),
        ),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final showLabels = constraints.maxWidth >= 166;
            // Tighter on a phone held sideways, so every item stays in view.
            final short = constraints.maxHeight < 420;
            return ListView(
              padding: EdgeInsets.fromLTRB(
                  15, short ? 4 : 18, 16, short ? 4 : 18),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: 52,
                    child: IconButton(
                      tooltip: widget.expanded ? 'Thu gọn menu' : 'Giữ menu mở',
                      onPressed: () {
                        setState(() => _hovered = false);
                        widget.onToggle();
                      },
                      icon: Icon(
                        widget.expanded
                            ? Icons.chevron_left_rounded
                            : Icons.menu_rounded,
                      ),
                    ),
                  ),
                ),
                SizedBox(height: short ? 2 : 24),
                for (final (index, (icon, selectedIcon, label))
                    in _items.indexed)
                  Padding(
                    padding: EdgeInsets.symmetric(vertical: short ? 1 : 4),
                    child: Semantics(
                      selected: widget.currentIndex == index,
                      label: showLabels ? null : label,
                      child: Material(
                        color: widget.currentIndex == index
                            ? AppColors.softAccentSurface(context, accent)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          onTap: () => widget.onTap(index),
                          borderRadius: BorderRadius.circular(14),
                          hoverColor:
                              AppColors.softAccentSurface(context, accent),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 52,
                                height: 52,
                                child: Icon(
                                  widget.currentIndex == index
                                      ? selectedIcon
                                      : icon,
                                  color: widget.currentIndex == index
                                      ? accent
                                      : AppColors.secondaryText(context),
                                  size: 23,
                                ),
                              ),
                              if (showLabels)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.only(right: 14),
                                    child: Text(
                                      label,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: widget.currentIndex == index
                                            ? accent
                                            : AppColors.primaryText(context),
                                        fontSize: 14,
                                        fontWeight: widget.currentIndex == index
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
