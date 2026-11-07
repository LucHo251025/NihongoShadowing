import 'package:flutter/material.dart';

import '../models/shadowing_model.dart';
import 'youtube_practice_controller.dart';
import 'youtube_practice_range.dart';

class YoutubePracticeTranscript extends StatelessWidget {
  const YoutubePracticeTranscript({
    super.key,
    required this.range,
    required this.sentences,
    required this.practice,
    required this.scrollable,
    required this.hasPlayerError,
    required this.playing,
    required this.canPlay,
    required this.onTogglePlayback,
    required this.onSeek,
  });

  final PracticeRange? range;
  final List<ShadowingSentenceModel>? sentences;
  final YoutubePracticeController practice;
  final bool scrollable;
  final bool hasPlayerError;
  final bool playing;
  final bool canPlay;
  final VoidCallback onTogglePlayback;
  final ValueChanged<Duration>? onSeek;

  static const _seekStep = Duration(seconds: 5);

  @override
  Widget build(BuildContext context) {
    final range = this.range;
    final cues = range == null
        ? const <ShadowingSentenceModel>[]
        : sentences
                ?.where((sentence) =>
                    sentence.startTime >= range.start &&
                    sentence.endTime <= range.end)
                .toList(growable: false) ??
            const <ShadowingSentenceModel>[];
    final Widget content;
    if (hasPlayerError || range == null || cues.isEmpty) {
      final message = switch ((hasPlayerError, sentences, range)) {
        (true, _, _) => 'Mở video để luyện theo lời thoại.',
        (_, _, null) => 'Chọn khoảng thời gian rồi bấm Xác nhận đoạn.',
        (_, null, _) => 'Chưa có nguồn lời thoại cho video này.',
        _ => 'Đoạn đã chọn không chứa trọn câu mẫu nào.',
      };
      content =
          Padding(padding: const EdgeInsets.all(16), child: Text(message));
    } else {
      content = ListenableBuilder(
        listenable: practice,
        builder: (context, child) => ListView.builder(
          primary: false,
          shrinkWrap: !scrollable,
          physics: scrollable ? null : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: cues.length,
          itemBuilder: (context, index) {
            final sentence = cues[index];
            final selected = identical(practice.sentence, sentence);
            final theme = Theme.of(context);
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: ListTile(
                leading: const Icon(Icons.play_arrow),
                title: Text(sentence.kanji),
                subtitle: Text(
                  formatPracticeRange(
                      (start: sentence.startTime, end: sentence.endTime)),
                ),
                selected: selected,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: selected
                      ? BorderSide(color: theme.colorScheme.primary)
                      : BorderSide.none,
                ),
                onTap: () => practice.playSentence(sentence, range),
              ),
            );
          },
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child:
              Text('Lời thoại', style: Theme.of(context).textTheme.titleLarge),
        ),
        const Divider(height: 1),
        if (scrollable) Expanded(child: content) else content,
        const Divider(height: 1),
        _buildPlaybackBar(),
      ],
    );
  }

  Widget _buildPlaybackBar() {
    return ListenableBuilder(
      listenable: practice,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton.outlined(
              tooltip: 'Lùi ${_seekStep.inSeconds} giây',
              onPressed: onSeek == null ? null : () => onSeek!(-_seekStep),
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
              onPressed: onSeek == null ? null : () => onSeek!(_seekStep),
              icon: const Icon(Icons.forward_5),
            ),
          ],
        ),
      ),
    );
  }
}
