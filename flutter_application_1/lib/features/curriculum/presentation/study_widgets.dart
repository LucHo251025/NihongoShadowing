import 'package:flutter/material.dart';
import 'japanese_text.dart';

/// Pieces shared by the lesson and the daily review.
class StudyPanel extends StatelessWidget {
  const StudyPanel({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class AnswerResultBox extends StatelessWidget {
  const AnswerResultBox(this.label, this.answer,
      {super.key, required this.correct});

  final String label;
  final String answer;
  final bool correct;

  @override
  Widget build(BuildContext context) {
    final accent = correct ? const Color(0xFF18794E) : const Color(0xFFB42332);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: correct ? const Color(0xFFE8F6ED) : const Color(0xFFFFEBEE),
        border: Border.all(color: accent, width: 2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(correct ? Icons.check_circle : Icons.cancel, color: accent),
          const SizedBox(width: 10),
          Expanded(
            child: JapaneseText('$label: $answer',
                style: Theme.of(context).textTheme.titleMedium),
          ),
        ],
      ),
    );
  }
}

/// The question itself, without its choices.
class QuestionCard extends StatelessWidget {
  const QuestionCard(this.question, {super.key});

  final Map<String, dynamic> question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Phones: smaller type and padding so a short sentence fits on one line
    // and the answer choices stay closer to the question.
    final compact = MediaQuery.sizeOf(context).width < 480;
    return Container(
      width: double.infinity,
      padding: compact
          ? const EdgeInsets.fromLTRB(14, 16, 14, 18)
          : const EdgeInsets.fromLTRB(20, 20, 20, 24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF2F6),
        border: Border.all(color: const Color(0xFFE9A9BE), width: 1.5),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CÂU HỎI',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 10),
          JapaneseText(
            '${question['prompt']}',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: compact ? 22 : 28,
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
              height: 1.35,
            ),
          ),
          if (question['sentence_ja'] case final String sentence) ...[
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: compact
                  ? const EdgeInsets.symmetric(horizontal: 14, vertical: 18)
                  : const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x140D1220),
                      blurRadius: 12,
                      offset: Offset(0, 4)),
                ],
              ),
              child: JapaneseText(
                sentence,
                style: TextStyle(
                  fontSize: compact ? 26 : 32,
                  fontWeight: FontWeight.w700,
                  height: 1.6,
                  color: const Color(0xFF271B22),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
