import '../roleplay_theme.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';

class GrammarFeedbackBox extends StatelessWidget {
  final String error;
  final String correction;
  final String explanation;

  const GrammarFeedbackBox({
    super.key,
    required this.error,
    required this.correction,
    required this.explanation,
  });

  @override
  Widget build(BuildContext context) {
    final text = AppColors.primaryText(context);
    final muted = AppColors.secondaryText(context);

    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width < 600
              ? MediaQuery.sizeOf(context).width - 64
              : 650,
        ),
        child: Container(
          margin: const EdgeInsets.only(top: 5, bottom: 15),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface(context),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: RoleplayTheme.accent.withValues(alpha: .3),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.shadow(context, opacity: .045),
                blurRadius: 14,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: AppColors.softAccentSurface(
                        context,
                        RoleplayTheme.accent,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.lightbulb_outline_rounded,
                      color: RoleplayTheme.accentInk(context),
                      size: 18,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Gợi ý diễn đạt',
                      style: TextStyle(
                        color: text,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    'SENSEI',
                    style: TextStyle(
                      color: muted,
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _PhraseBlock(
                label: 'Bạn đã viết',
                phrase: error,
                color: muted,
                background: AppColors.inputFill(context),
                strikeThrough: true,
              ),
              const SizedBox(height: 9),
              _PhraseBlock(
                label: 'Tự nhiên hơn',
                phrase: correction,
                color: AppColors.successGreen,
                background: AppColors.successGreen.withValues(alpha: .08),
              ),
              if (explanation.trim().isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  explanation,
                  style: TextStyle(
                    color: muted,
                    fontSize: 13,
                    height: 1.45,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _PhraseBlock extends StatelessWidget {
  final String label;
  final String phrase;
  final Color color;
  final Color background;
  final bool strikeThrough;

  const _PhraseBlock({
    required this.label,
    required this.phrase,
    required this.color,
    required this.background,
    this.strikeThrough = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: AppColors.secondaryText(context),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            phrase,
            style: TextStyle(
              color: color,
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.4,
              decoration: strikeThrough ? TextDecoration.lineThrough : null,
            ),
          ),
        ],
      ),
    );
  }
}
