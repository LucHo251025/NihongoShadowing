import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A physical two-sided card. Hidden readings are excluded from semantics.
class VocabularyFlipCard extends StatelessWidget {
  const VocabularyFlipCard({
    super.key,
    required this.word,
    required this.reading,
    required this.meaning,
    required this.flipped,
    required this.onFlip,
    this.romaji,
    this.reverse = false,
    this.onPrevious,
    this.onNext,
  });

  final String word, reading, meaning;
  final String? romaji;
  final bool flipped, reverse;
  final VoidCallback? onFlip;
  final VoidCallback? onPrevious, onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget face(bool back) => Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 310),
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 30),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: back
                  ? [colors.primaryContainer, colors.surfaceContainerLow]
                  : [colors.surfaceContainerLow, colors.surface],
            ),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: colors.primary.withValues(alpha: .25)),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: .12),
                blurRadius: 24,
                offset: const Offset(0, 10),
              )
            ],
          ),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(back ? Icons.translate_rounded : Icons.local_florist_outlined,
                color: colors.primary, size: 26),
            const SizedBox(height: 14),
            Text(
                reverse
                    ? (back ? 'TỪ TIẾNG NHẬT' : 'NGHĨA TIẾNG VIỆT')
                    : (back ? 'CÁCH ĐỌC VÀ NGHĨA' : 'TỪ TIẾNG NHẬT'),
                style: theme.textTheme.labelMedium
                    ?.copyWith(color: colors.primary, letterSpacing: 1.5)),
            const SizedBox(height: 24),
            // Deliberately plain Text: furigana would reveal the answer on the front.
            Text(back ? reading : word,
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: back || reverse ? 32 : 48,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                    color: colors.onSurface)),
            if (back) ...[
              if (romaji?.isNotEmpty == true) ...[
                const SizedBox(height: 8),
                Text('Phiên âm: $romaji',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: colors.onSurfaceVariant)),
              ],
              const SizedBox(height: 20),
              Text(meaning,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.w600)),
            ] else ...[
              const SizedBox(height: 22),
              Text(
                  reverse
                      ? 'Từ này nói thế nào trong tiếng Nhật?'
                      : 'Bạn nhớ từ này nghĩa là gì?',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant)),
            ],
            const SizedBox(height: 28),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.flip_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(back ? 'Chạm để xem lại từ' : 'Chạm để lật thẻ',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelLarge
                          ?.copyWith(color: colors.primary))),
            ]),
          ]),
        );

    return Align(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(end: flipped ? math.pi : 0),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 460),
              curve: Curves.easeInOutCubic,
              builder: (context, angle, _) {
                final back = angle > math.pi / 2;
                return Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0012)
                    ..rotateY(angle),
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.rotationY(back ? math.pi : 0),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        key: const ValueKey('flashcard-face'),
                        onTap: onFlip,
                        borderRadius: BorderRadius.circular(26),
                        child: Semantics(
                          label:
                              'Thẻ từ vựng, ${back ? 'mặt nghĩa' : 'mặt từ'}',
                          child: IndexedStack(
                              index: back ? 1 : 0,
                              alignment: Alignment.center,
                              children: [face(false), face(true)]),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 18),
            Row(mainAxisSize: MainAxisSize.min, children: [
              OutlinedButton.icon(
                key: const ValueKey('flashcard-back'),
                onPressed: onPrevious,
                icon: const Icon(Icons.arrow_back_rounded, size: 18),
                label: const Text('Trước'),
              ),
              const SizedBox(width: 12),
              FilledButton.tonalIcon(
                key: const ValueKey('flashcard-next'),
                onPressed: onNext,
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Tiếp'),
              ),
            ]),
          ],
        ),
      ),
    );
  }
}
