import 'package:flutter/material.dart';

import 'youtube_practice_card.dart';
import 'youtube_practice_controller.dart';

/// Play buttons, with the speed and repeat choices tucked into two menus.
class YoutubePlaybackBar extends StatelessWidget {
  const YoutubePlaybackBar({
    super.key,
    required this.practice,
    required this.playing,
    required this.canPlay,
    required this.onTogglePlayback,
    required this.onSeek,
    required this.playbackRate,
    required this.availableRates,
    required this.onChangeRate,
  });

  static const repeatLimits = <int?>[2, 3, 5, null];
  static const _seekStep = Duration(seconds: 5);
  static const _playbackRates = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5];
  static const _rests = [
    Duration(milliseconds: 500),
    Duration(seconds: 1),
    Duration(milliseconds: 1500),
    Duration(seconds: 2),
  ];
  // Room for the three buttons, then for short and full labels at usual size.
  static const _buttonsWidth = 180.0;
  static const _shortLabelsWidth = 170.0;
  static const _fullLabelsWidth = 285.0;

  final YoutubePracticeController practice;
  final bool playing;
  final bool canPlay;
  final VoidCallback onTogglePlayback;
  final ValueChanged<Duration>? onSeek;
  final double playbackRate;
  final List<double> availableRates;
  final ValueChanged<double> onChangeRate;

  static String _formatNumber(double number) =>
      number == number.truncateToDouble()
          ? number.toStringAsFixed(0)
          : '$number';

  static String _limitLabel(int? limit) =>
      limit == null ? 'Liên tục' : '$limit lượt';

  YoutubeMenuItems _rateItems() => [
        for (final rate in _playbackRates)
          youtubeMenuChoice(
            '${_formatNumber(rate)}×',
            selected: playbackRate == rate,
            onSelect:
                availableRates.contains(rate) ? () => onChangeRate(rate) : null,
          ),
      ];

  YoutubeMenuItems _repeatItems() => [
        youtubeMenuHeading('Lặp câu'),
        youtubeMenuChoice('Tắt',
            selected: !practice.loop, onSelect: () => practice.setLoop(false)),
        for (final limit in repeatLimits)
          youtubeMenuChoice(
            _limitLabel(limit),
            selected: practice.loop && practice.repeatLimit == limit,
            onSelect: () {
              practice.setRepeatLimit(limit);
              if (!practice.loop) practice.setLoop(true);
            },
          ),
        if (practice.loop) ...[
          const PopupMenuDivider(),
          youtubeMenuHeading('Nghỉ giữa lượt để bạn nói'),
          youtubeMenuChoice('Không nghỉ',
              selected: !practice.restBetweenLoops,
              onSelect: () => practice.setRestBetweenLoops(false)),
          for (final rest in _rests)
            youtubeMenuChoice(
              '${_formatNumber(rest.inMilliseconds / Duration.millisecondsPerSecond)} giây',
              selected:
                  practice.restBetweenLoops && practice.restDuration == rest,
              onSelect: () {
                practice.setRestDuration(rest);
                if (!practice.restBetweenLoops) {
                  practice.setRestBetweenLoops(true);
                }
              },
            ),
        ],
      ];

  @override
  Widget build(BuildContext context) {
    final onSeek = this.onSeek;
    final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return ListenableBuilder(
      listenable: practice,
      builder: (context, child) => LayoutBuilder(
        builder: (context, constraints) {
          final room = (constraints.maxWidth - _buttonsWidth) / textScale;
          final icons = room < _shortLabelsWidth;
          final full = room >= _fullLabelsWidth;
          final rate = '${_formatNumber(playbackRate)}×';
          final repeat =
              practice.loop ? _limitLabel(practice.repeatLimit) : 'Tắt';
          final play = [
            IconButton.outlined(
              tooltip: 'Lùi ${_seekStep.inSeconds} giây',
              onPressed: onSeek == null ? null : () => onSeek(-_seekStep),
              icon: const Icon(Icons.replay_5),
            ),
            IconButton.filled(
              tooltip: playing ? 'Tạm dừng' : 'Phát',
              onPressed: canPlay && !practice.resting ? onTogglePlayback : null,
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton.outlined(
              tooltip: 'Tiến ${_seekStep.inSeconds} giây',
              onPressed: onSeek == null ? null : () => onSeek(_seekStep),
              icon: const Icon(Icons.forward_5),
            ),
          ];
          final menus = [
            YoutubeMenuPill(
              tooltip: 'Tốc độ',
              label: full ? 'Tốc độ $rate' : rate,
              icon: icons ? Icons.speed : null,
              highlighted: playbackRate != 1,
              items: _rateItems,
            ),
            YoutubeMenuPill(
              tooltip: 'Lặp câu',
              label: full
                  ? 'Lặp câu: $repeat'
                  : icons || practice.loop
                      ? repeat
                      : 'Lặp',
              icon: icons ? Icons.repeat : null,
              highlighted: practice.loop,
              items: _repeatItems,
            ),
          ];
          return SizedBox(
            height: 56,
            child: icons
                ? Row(children: [
                    for (final button in [...play, ...menus])
                      Expanded(child: Center(child: button)),
                  ])
                : Row(children: [
                    for (final button in play) ...[
                      button,
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(child: menus.first),
                          const SizedBox(width: 8),
                          Flexible(child: menus.last),
                        ],
                      ),
                    ),
                  ]),
          );
        },
      ),
    );
  }
}
