import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import 'youtube_practice_controller.dart';
import 'youtube_practice_range.dart';

/// The confirmed clip on one line, with how much of it has been played.
class YoutubePracticeClip extends StatelessWidget {
  const YoutubePracticeClip({
    super.key,
    required this.range,
    required this.position,
    required this.practice,
    required this.onEdit,
  });

  final PracticeRange range;
  final ValueListenable<double> position;
  final YoutubePracticeController practice;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final length = range.end - range.start;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: ValueListenableBuilder<double>(
            valueListenable: position,
            builder: (context, seconds, _) => LinearProgressIndicator(
              value: ((seconds - range.start) / length).clamp(0, 1).toDouble(),
              minHeight: 6,
              borderRadius: BorderRadius.circular(3),
              backgroundColor: AppColors.softAccentSurface(
                  context, AppColors.accent(context)),
            ),
          ),
        ),
        Row(children: [
          Expanded(
            child: ListenableBuilder(
              listenable: practice,
              builder: (context, _) => practice.resting
                  ? Semantics(
                      liveRegion: true,
                      child: Text(
                        'Đến lượt bạn nói',
                        style: TextStyle(
                            color: AppColors.accent(context),
                            fontWeight: FontWeight.w700),
                      ),
                    )
                  : Text.rich(TextSpan(children: [
                      TextSpan(
                        text: 'Đoạn ${formatPracticeRange(range)}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      TextSpan(
                        text: '  ${formatPracticeLength(length)}',
                        style:
                            TextStyle(color: AppColors.secondaryText(context)),
                      ),
                    ])),
            ),
          ),
          TextButton(onPressed: onEdit, child: const Text('Đổi đoạn')),
        ]),
      ],
    );
  }
}

class YoutubePracticeRangePicker extends StatelessWidget {
  const YoutubePracticeRangePicker({
    super.key,
    required this.duration,
    required this.range,
    required this.onChanged,
    required this.onConfirm,
    this.onChangeStart,
    this.onChangeEnd,
  });

  final double duration;
  final PracticeRange range;
  final ValueChanged<PracticeRange> onChanged;
  final VoidCallback onConfirm;
  final VoidCallback? onChangeStart;
  final VoidCallback? onChangeEnd;

  void _changeRange(RangeValues values) {
    var start = values.start;
    var end = values.end;
    if (end > start + maxYoutubePracticeSeconds) {
      final startMoved = (start - range.start).abs() > (end - range.end).abs();
      if (startMoved) {
        start = end - maxYoutubePracticeSeconds;
      } else {
        end = start + maxYoutubePracticeSeconds;
      }
    }
    final next = (start: start, end: end);
    if (next != range) onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final total = formatPracticeTime(duration);
    final limit = formatPracticeTime(maxYoutubePracticeSeconds.toDouble());
    final canUseRange = isValidYoutubePracticeRange(range, duration);
    final selection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Đoạn luyện ${formatPracticeRange(range)} · Video $total'),
        const SizedBox(height: 6),
        Text('Tối đa $limit mỗi đoạn',
            style: Theme.of(context).textTheme.bodySmall),
        RangeSlider(
          values: RangeValues(range.start, range.end),
          max: duration,
          divisions: duration.ceil(),
          semanticFormatterCallback: formatPracticeTime,
          onChangeStart: (_) => onChangeStart?.call(),
          onChanged: _changeRange,
          onChangeEnd: (_) => onChangeEnd?.call(),
        ),
      ],
    );
    final confirm = FilledButton(
      onPressed: canUseRange ? onConfirm : null,
      child: const Text('Xác nhận đoạn'),
    );
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 480) {
        return Row(children: [
          Expanded(child: selection),
          const SizedBox(width: 16),
          confirm
        ]);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [selection, confirm],
      );
    });
  }
}
