import 'package:flutter/material.dart';

import 'youtube_practice_controller.dart';
import 'youtube_practice_range.dart';

class YoutubePracticeControls extends StatelessWidget {
  const YoutubePracticeControls({
    super.key,
    required this.practice,
    required this.playbackRate,
    required this.availableRates,
    required this.onChangeRate,
  });

  final YoutubePracticeController practice;
  final double playbackRate;
  final List<double> availableRates;
  final ValueChanged<double> onChangeRate;

  static const repeatLimits = <int?>[2, 3, 5, null];
  static const _playbackRates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5];
  static const _rests = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(milliseconds: 1500),
    Duration(seconds: 2),
  ];
  static const _groupSpacing = 12.0;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: practice,
      builder: (context, child) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row([
            const Text('Tốc độ'),
            for (final rate in _playbackRates)
              _choice(
                label: '${_formatNumber(rate)}×',
                selected: playbackRate == rate,
                onSelect: availableRates.contains(rate)
                    ? () => onChangeRate(rate)
                    : null,
              ),
          ]),
          const SizedBox(height: _groupSpacing),
          _row([
            FilterChip(
              label: const Text('Lặp câu'),
              selected: practice.loop,
              onSelected: practice.setLoop,
            ),
            for (final limit in repeatLimits)
              _choice(
                label: limit == null ? 'Liên tục' : '$limit lượt',
                selected: practice.repeatLimit == limit,
                onSelect:
                    practice.loop ? () => practice.setRepeatLimit(limit) : null,
              ),
          ]),
          const SizedBox(height: _groupSpacing),
          _row([
            FilterChip(
              label: const Text('Nghỉ giữa lượt'),
              selected: practice.restBetweenLoops,
              onSelected: practice.setRestBetweenLoops,
            ),
            for (final duration in _rests)
              _choice(
                label:
                    '${_formatNumber(duration.inMilliseconds / Duration.millisecondsPerSecond)} giây',
                selected: practice.restDuration == duration,
                onSelect: practice.restBetweenLoops
                    ? () => practice.setRestDuration(duration)
                    : null,
              ),
          ]),
          if (practice.resting) ...[
            const SizedBox(height: _groupSpacing),
            Semantics(liveRegion: true, child: const Text('Đến lượt bạn nói')),
          ],
        ],
      ),
    );
  }

  static String _formatNumber(double number) =>
      number == number.truncateToDouble()
          ? number.toStringAsFixed(0)
          : '$number';

  Widget _choice(
          {required String label,
          required bool selected,
          required VoidCallback? onSelect}) =>
      ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: onSelect == null
            ? null
            : (value) {
                if (value) onSelect();
              },
      );

  Widget _row(List<Widget> children) => Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      );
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
