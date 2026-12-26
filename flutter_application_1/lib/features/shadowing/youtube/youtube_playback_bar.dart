import 'package:flutter/material.dart';

import 'youtube_practice_controller.dart';

class YoutubePlaybackBar extends StatelessWidget {
  const YoutubePlaybackBar({
    super.key,
    required this.practice,
    required this.playing,
    required this.canPlay,
    required this.onTogglePlayback,
    required this.onSeek,
  });

  static const _seekStep = Duration(seconds: 5);

  final YoutubePracticeController practice;
  final bool playing;
  final bool canPlay;
  final VoidCallback onTogglePlayback;
  final ValueChanged<Duration>? onSeek;

  @override
  Widget build(BuildContext context) {
    final onSeek = this.onSeek;
    return ListenableBuilder(
      listenable: practice,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Lùi ${_seekStep.inSeconds} giây',
              onPressed: onSeek == null ? null : () => onSeek(-_seekStep),
              icon: const Icon(Icons.replay_5),
            ),
            const SizedBox(width: 12),
            IconButton.filled(
              tooltip: playing ? 'Tạm dừng' : 'Phát',
              onPressed: canPlay && !practice.resting ? onTogglePlayback : null,
              icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            ),
            const SizedBox(width: 12),
            IconButton.outlined(
              tooltip: 'Tiến ${_seekStep.inSeconds} giây',
              onPressed: onSeek == null ? null : () => onSeek(_seekStep),
              icon: const Icon(Icons.forward_5),
            ),
          ],
        ),
      ),
    );
  }
}
