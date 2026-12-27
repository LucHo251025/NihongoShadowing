import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/core/widgets/kagego_logo.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/home_header.dart';

/// Floats the sidebar over a page that fills the whole window.
class SidebarOverlay extends StatelessWidget {
  static const _leftMargin = 12.0;

  final bool expanded;
  final double verticalMargin;
  final Widget sidebar;

  /// Builds the page, given the width that the sidebar covers.
  final Widget Function(double leftInset) pageBuilder;

  const SidebarOverlay({
    super.key,
    required this.expanded,
    required this.verticalMargin,
    required this.sidebar,
    required this.pageBuilder,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: TweenAnimationBuilder<double>(
            tween: Tween(
              end: _leftMargin +
                  (expanded
                      ? MainSideNavigation.expandedWidth
                      : MainSideNavigation.collapsedWidth),
            ),
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOutCubic,
            builder: (context, inset, _) => pageBuilder(inset),
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: SafeArea(
            right: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  _leftMargin, verticalMargin, 0, verticalMargin),
              child: sidebar,
            ),
          ),
        ),
      ],
    );
  }
}

/// A rounded panel that floats over the page.
class MainSideNavigation extends StatefulWidget {
  static const expandedWidth = 232.0;
  static const collapsedWidth = 84.0;

  final int currentIndex;
  final bool expanded;

  /// Shows the logo on top and the learner at the bottom.
  final bool showBrand;
  final UserModel user;

  /// Roadmap progress such as "N5 · 4%", or null until it has loaded.
  final String? progress;
  final ValueChanged<int> onTap;
  final VoidCallback onToggle;

  const MainSideNavigation({
    super.key,
    required this.currentIndex,
    required this.expanded,
    required this.user,
    this.showBrand = true,
    this.progress,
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

  static const _profileIndex = 4;

  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final expanded = widget.expanded || _hovered;
    // Dark enough to read as text on the pale selected background.
    final accent = AppColors.isDark(context)
        ? AppColors.toriiRed
        : AppColors.learningAction;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOutCubic,
        width: expanded
            ? MainSideNavigation.expandedWidth
            : MainSideNavigation.collapsedWidth,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          // Solid while it opens over the page's own text.
          color: AppColors.surface(context)
              .withValues(alpha: _hovered && !widget.expanded ? 1 : 0.9),
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: AppColors.shadow(context, opacity: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final showLabels = constraints.maxWidth >= 200;
              // Tighter on a phone held sideways, so every item stays in view.
              final short = constraints.maxHeight < 420;
              // What is left after the menu button and the gaps, for each item.
              final itemHeight = short
                  ? ((constraints.maxHeight - 58) / _items.length - 2)
                      .clamp(40.0, 52.0)
                  : 52.0;
              return Padding(
                padding:
                    EdgeInsets.fromLTRB(15, short ? 4 : 18, 16, short ? 4 : 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (widget.showBrand)
                      _brand(accent, showLabels)
                    else
                      Align(alignment: Alignment.centerLeft, child: _toggle()),
                    SizedBox(height: short ? 2 : 20),
                    Expanded(
                      child: ListView(
                        padding: EdgeInsets.zero,
                        children: [
                          for (final (index, item) in _items.indexed)
                            Padding(
                              padding:
                                  EdgeInsets.symmetric(vertical: short ? 1 : 3),
                              child: _item(
                                  index, item, accent, showLabels, itemHeight),
                            ),
                        ],
                      ),
                    ),
                    if (widget.showBrand) ...[
                      if (!showLabels) Center(child: _toggle()),
                      Divider(height: 17, color: AppColors.border(context)),
                      _account(showLabels),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Color _highlight(Color accent) => AppColors.isDark(context)
      ? AppColors.softAccentSurface(context, accent)
      : AppColors.learningAccentSurface;

  Widget _toggle() => SizedBox(
        width: widget.showBrand ? 40 : 52,
        child: IconButton(
          tooltip: widget.expanded ? 'Thu gọn menu' : 'Giữ menu mở',
          onPressed: () {
            setState(() => _hovered = false);
            widget.onToggle();
          },
          icon: Icon(
            widget.expanded ? Icons.menu_open_rounded : Icons.menu_rounded,
            color: AppColors.secondaryText(context),
          ),
        ),
      );

  Widget _brand(Color accent, bool showLabels) => SizedBox(
        height: 44,
        child: Row(
          children: [
            const SizedBox(width: 52, child: Center(child: KageGoLogo())),
            if (showLabels) ...[
              Expanded(
                child: Text(
                  'KageGo',
                  maxLines: 1,
                  style: TextStyle(
                    color: accent,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              _toggle(),
            ],
          ],
        ),
      );

  Widget _item(int index, (IconData, IconData, String) item, Color accent,
      bool showLabels, double height) {
    final (icon, selectedIcon, label) = item;
    final selected = widget.currentIndex == index;
    return Semantics(
      selected: selected,
      label: showLabels ? null : label,
      child: Material(
        color: selected ? _highlight(accent) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: () => widget.onTap(index),
          borderRadius: BorderRadius.circular(14),
          hoverColor: _highlight(accent),
          child: Row(
            children: [
              SizedBox(
                width: 52,
                height: height,
                child: Icon(
                  selected ? selectedIcon : icon,
                  color: selected ? accent : AppColors.secondaryText(context),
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
                        color:
                            selected ? accent : AppColors.primaryText(context),
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _account(bool showLabels) => Semantics(
        button: true,
        label: 'Mở hồ sơ',
        child: InkWell(
          onTap: () => widget.onTap(_profileIndex),
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  child: Center(child: UserAvatar(user: widget.user, size: 38)),
                ),
                if (showLabels) ...[
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.user.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.primaryText(context),
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (widget.progress case final progress?)
                          Text(
                            progress,
                            maxLines: 1,
                            style: TextStyle(
                              color: AppColors.secondaryText(context),
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
}
