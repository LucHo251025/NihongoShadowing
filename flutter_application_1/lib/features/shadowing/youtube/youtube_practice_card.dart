import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

/// The rounded box behind each part of the practice page.
class YoutubePracticeCard extends StatelessWidget {
  const YoutubePracticeCard({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: child,
      );
}

typedef YoutubeMenuItems = List<PopupMenuEntry<VoidCallback>>;

PopupMenuEntry<VoidCallback> youtubeMenuHeading(String text) =>
    PopupMenuItem<VoidCallback>(
      enabled: false,
      height: 32,
      child: Builder(
        builder: (context) => Text(
          text,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppColors.accent(context), fontWeight: FontWeight.w700),
        ),
      ),
    );

PopupMenuEntry<VoidCallback> youtubeMenuChoice(
  String label, {
  required bool selected,
  required VoidCallback? onSelect,
}) =>
    CheckedPopupMenuItem<VoidCallback>(
      value: onSelect,
      enabled: onSelect != null,
      checked: selected,
      height: 44,
      child: Text(label),
    );

/// A small button that shows the current choice and opens the others.
class YoutubeMenuPill extends StatelessWidget {
  const YoutubeMenuPill({
    super.key,
    required this.tooltip,
    required this.label,
    required this.items,
    this.icon,
    this.highlighted = false,
  });

  final String tooltip;
  final String label;

  /// Shown instead of the label where there is little room.
  final IconData? icon;

  /// Marks a choice that differs from the usual one.
  final bool highlighted;
  final YoutubeMenuItems Function() items;

  @override
  Widget build(BuildContext context) {
    final accent = AppColors.accent(context);
    final icon = this.icon;
    if (icon != null) {
      return PopupMenuButton<VoidCallback>(
        tooltip: '$tooltip: $label',
        position: PopupMenuPosition.under,
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: highlighted ? accent : null),
        onSelected: (action) => action(),
        itemBuilder: (_) => items(),
      );
    }
    return PopupMenuButton<VoidCallback>(
      tooltip: tooltip,
      position: PopupMenuPosition.under,
      borderRadius: BorderRadius.circular(24),
      onSelected: (action) => action(),
      itemBuilder: (_) => items(),
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        decoration: BoxDecoration(
          color:
              highlighted ? AppColors.softAccentSurface(context, accent) : null,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
              color: highlighted ? accent : AppColors.border(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: highlighted ? accent : AppColors.primaryText(context),
                ),
              ),
            ),
            Icon(Icons.arrow_drop_down,
                color: highlighted ? accent : AppColors.secondaryText(context)),
          ],
        ),
      ),
    );
  }
}
