import '../roleplay_theme.dart';
import 'package:flutter/material.dart';

class SuggestionChips extends StatelessWidget {
  final List<String> suggestions;
  final Function(String) onSelect;

  const SuggestionChips({
    super.key,
    required this.suggestions,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 8.0,
      runSpacing: 4.0,
      children: suggestions.map((suggestion) {
        return ActionChip(
          label: Text(suggestion),
          onPressed: () => onSelect(suggestion),
          backgroundColor: RoleplayTheme.inset(context),
          side: BorderSide(color: RoleplayTheme.accent.withValues(alpha: 0.16)),
          labelStyle: TextStyle(
            color: RoleplayTheme.accentInk(context),
            fontWeight: FontWeight.w600,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        );
      }).toList(),
    );
  }
}
