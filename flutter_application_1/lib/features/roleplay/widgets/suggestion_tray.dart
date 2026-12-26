import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../roleplay_theme.dart';

/// Reply ideas kept outside the conversation, closed until the learner asks.
class SuggestionTray extends StatelessWidget {
  final List<({String text, String? translation})> suggestions;
  final bool open;

  /// The suggestion currently sitting in the answer box, if any.
  final String? chosen;
  final ValueChanged<bool> onOpenChanged;
  final ValueChanged<String> onSelect;

  const SuggestionTray({
    super.key,
    required this.suggestions,
    required this.open,
    required this.onOpenChanged,
    required this.onSelect,
    this.chosen,
  });

  @override
  Widget build(BuildContext context) {
    final ink = RoleplayTheme.accentInk(context);
    if (!open) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: OutlinedButton.icon(
            onPressed: () => onOpenChanged(true),
            style: OutlinedButton.styleFrom(
              foregroundColor: ink,
              backgroundColor: AppColors.surface(context),
              side: BorderSide(color: ink.withValues(alpha: .5)),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: const Icon(Icons.lightbulb_outline_rounded, size: 20),
            label: Text(chosen == null ? 'Cần gợi ý?' : 'Đổi gợi ý'),
          ),
        ),
      );
    }

    final size = MediaQuery.sizeOf(context);
    // A phone on its side is too short for a list: it would hide the question.
    final sideways = size.height < 500 && size.width >= 560;
    return Container(
      constraints: BoxConstraints(maxHeight: size.height * .42),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        border: Border(top: BorderSide(color: AppColors.border(context))),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 940),
          child: sideways
              ? _buildRow(context)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
                      child: Row(children: [
                        Icon(Icons.lightbulb_outline_rounded,
                            size: 20, color: ink),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('Bạn có thể nói',
                              style: TextStyle(
                                  color: ink, fontWeight: FontWeight.w700)),
                        ),
                        TextButton.icon(
                          onPressed: () => onOpenChanged(false),
                          style: TextButton.styleFrom(
                              foregroundColor:
                                  AppColors.secondaryText(context)),
                          iconAlignment: IconAlignment.end,
                          icon: const Icon(Icons.expand_more_rounded, size: 20),
                          label: const Text('Ẩn'),
                        ),
                      ]),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(children: [
                          for (final suggestion in suggestions)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: _buildOption(context, suggestion),
                            ),
                        ]),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildRow(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: IntrinsicHeight(
        child: Row(
          spacing: 8,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final suggestion in suggestions)
              Expanded(child: _buildOption(context, suggestion)),
            IconButton(
              tooltip: 'Ẩn gợi ý',
              onPressed: () => onOpenChanged(false),
              icon: const Icon(Icons.expand_more_rounded),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOption(
      BuildContext context, ({String text, String? translation}) suggestion) {
    final selected = suggestion.text == chosen;
    return Material(
      color: AppColors.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected
              ? RoleplayTheme.actionBackground
              : AppColors.border(context),
          width: selected ? 2 : 1,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onSelect(suggestion.text),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(suggestion.text,
                  style: TextStyle(
                      color: AppColors.primaryText(context),
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
              if (suggestion.translation case final translation?)
                Text(translation,
                    style: TextStyle(
                        color: AppColors.secondaryText(context), fontSize: 13)),
            ],
          ),
        ),
      ),
    );
  }
}
