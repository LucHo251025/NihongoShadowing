import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

class MainSideNavigation extends StatelessWidget {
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

  static const _items = [
    _SideNavData(Icons.home_outlined, Icons.home_rounded, 'Trang ch\u1ee7'),
    _SideNavData(Icons.menu_book_outlined, Icons.menu_book_rounded,
        'L\u1ed9 tr\u00ecnh'),
    _SideNavData(Icons.record_voice_over_outlined,
        Icons.record_voice_over_rounded, 'Shadowing'),
    _SideNavData(
        Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chat'),
    _SideNavData(
        Icons.person_outline_rounded, Icons.person_rounded, 'H\u1ed3 s\u01a1'),
  ];

  @override
  Widget build(BuildContext context) {
    final width = expanded ? 248.0 : 84.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeInOutCubic,
      width: width,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(
          right: BorderSide(
            color: AppColors.border(context).withValues(alpha: 0.55),
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow(context, opacity: 0.045),
            blurRadius: 16,
            offset: const Offset(5, 0),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 18),
          SizedBox(
            height: 56,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final showBrand = expanded && constraints.maxWidth >= 88;
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: expanded ? 16 : 18),
                  child: showBrand
                      ? Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: AppColors.softAccentSurface(
                                  context,
                                  AppColors.toriiRed,
                                ),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.translate_rounded,
                                color: AppColors.toriiRed,
                                size: 23,
                              ),
                            ),
                            const Spacer(),
                            _ToggleButton(expanded: true, onPressed: onToggle),
                          ],
                        )
                      : Center(
                          child: _ToggleButton(
                            expanded: false,
                            onPressed: onToggle,
                          ),
                        ),
                );
              },
            ),
          ),
          const SizedBox(height: 28),
          for (var i = 0; i < _items.length; i++)
            _SideNavItem(
              data: _items[i],
              selected: currentIndex == i,
              expanded: expanded,
              onTap: () => onTap(i),
            ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final bool expanded;
  final VoidCallback onPressed;

  const _ToggleButton({required this.expanded, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          expanded ? 'Thu g\u1ecdn thanh b\u00ean' : 'M\u1edf thanh b\u00ean',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(
              expanded ? Icons.chevron_left_rounded : Icons.menu_rounded,
              color: AppColors.secondaryText(context),
              size: 24,
            ),
          ),
        ),
      ),
    );
  }
}

class _SideNavItem extends StatefulWidget {
  final _SideNavData data;
  final bool selected;
  final bool expanded;
  final VoidCallback onTap;

  const _SideNavItem({
    required this.data,
    required this.selected,
    required this.expanded,
    required this.onTap,
  });

  @override
  State<_SideNavItem> createState() => _SideNavItemState();
}

class _SideNavItemState extends State<_SideNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final accent = AppColors.toriiRed;
    final showHover = _hovered && !selected;

    return LayoutBuilder(
      builder: (context, constraints) {
        final expanded = widget.expanded && constraints.maxWidth >= 232;

        return Padding(
          padding:
              EdgeInsets.fromLTRB(expanded ? 12 : 10, 4, expanded ? 12 : 10, 4),
          child: MouseRegion(
            onEnter: (_) => setState(() => _hovered = true),
            onExit: (_) => setState(() => _hovered = false),
            child: Tooltip(
              message: widget.data.label,
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: widget.onTap,
                  borderRadius: BorderRadius.circular(14),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    height: 56,
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.softAccentSurface(context, accent)
                          : showHover
                              ? AppColors.divider(context)
                                  .withValues(alpha: 0.55)
                              : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Stack(
                      children: [
                        if (selected)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Container(
                              width: 4,
                              height: 28,
                              decoration: BoxDecoration(
                                color: accent,
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                        Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: expanded ? 12 : 0,
                          ),
                          child: Row(
                            mainAxisAlignment: expanded
                                ? MainAxisAlignment.start
                                : MainAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: expanded ? 44 : 54,
                                child: Icon(
                                  selected
                                      ? widget.data.selectedIcon
                                      : widget.data.icon,
                                  size: 23,
                                  color: selected
                                      ? accent
                                      : AppColors.secondaryText(context),
                                ),
                              ),
                              SizedBox(width: expanded ? 8 : 0),
                              SizedBox(
                                width: expanded ? 132 : 0,
                                child: ClipRect(
                                  child: AnimatedOpacity(
                                    duration: const Duration(milliseconds: 160),
                                    opacity: expanded ? 1 : 0,
                                    child: Text(
                                      widget.data.label,
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.clip,
                                      style: TextStyle(
                                        color: selected
                                            ? accent
                                            : AppColors.secondaryText(context),
                                        fontSize: 14,
                                        fontWeight: selected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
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
      },
    );
  }
}

class _SideNavData {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const _SideNavData(this.icon, this.selectedIcon, this.label);
}
