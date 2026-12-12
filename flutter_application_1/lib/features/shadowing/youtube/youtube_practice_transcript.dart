import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../presentation/components/furigana_text.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_controller.dart';
import 'youtube_practice_range.dart';

enum _TranscriptMode {
  japanese('Chữ Nhật'),
  furigana('Furigana'),
  kana('Chỉ kana');

  const _TranscriptMode(this.label);
  final String label;
}

class YoutubePracticeTranscript extends StatefulWidget {
  const YoutubePracticeTranscript({
    super.key,
    required this.range,
    required this.sentences,
    required this.activeSentence,
    required this.practice,
    required this.scrollable,
    required this.hasPlayerError,
    required this.playing,
    required this.canPlay,
    required this.onTogglePlayback,
    required this.onSeek,
    this.onLookup,
    this.subtitleControls,
  });

  final PracticeRange? range;
  final List<YoutubePracticeSentence>? sentences;
  final ValueListenable<YoutubePracticeSentence?> activeSentence;
  final YoutubePracticeController practice;
  final bool scrollable;
  final bool hasPlayerError;
  final bool playing;
  final bool canPlay;
  final VoidCallback onTogglePlayback;
  final ValueChanged<Duration>? onSeek;
  final ValueChanged<YoutubePracticeSentence>? onLookup;
  final Widget? subtitleControls;

  @override
  State<YoutubePracticeTranscript> createState() =>
      _YoutubePracticeTranscriptState();
}

class _YoutubePracticeTranscriptState extends State<YoutubePracticeTranscript> {
  static const _seekStep = Duration(seconds: 5);
  static const _kanjiFontSize = 16.0;
  _TranscriptMode _mode = _TranscriptMode.japanese;
  bool _showTranslation = true;

  @override
  Widget build(BuildContext context) {
    final range = widget.range;
    final sentences = widget.sentences;
    final cues = range == null
        ? const <YoutubePracticeSentence>[]
        : sentences
                ?.where((sentence) => sentence.isWithin(range))
                .toList(growable: false) ??
            const <YoutubePracticeSentence>[];
    final showCues = !widget.hasPlayerError && range != null && cues.isNotEmpty;
    final content = showCues
        ? _buildCues(cues, range)
        : Padding(
            padding: const EdgeInsets.all(16),
            child: Text(switch ((widget.hasPlayerError, sentences, range)) {
              (true, _, _) => 'Mở video để luyện theo lời thoại.',
              (_, null, _) => 'Chưa có nguồn lời thoại cho video này.',
              (_, _, null) => 'Chọn khoảng thời gian rồi bấm Xác nhận đoạn.',
              _ => 'Đoạn đã chọn không có câu để luyện.',
            }),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child:
              Text('Lời thoại', style: Theme.of(context).textTheme.titleLarge),
        ),
        const Divider(height: 1),
        if (widget.subtitleControls case final controls?) controls,
        if (showCues) _buildDisplayOptions(),
        if (widget.scrollable) Expanded(child: content) else content,
        const Divider(height: 1),
        _buildPlaybackBar(),
      ],
    );
  }

  Widget _buildDisplayOptions() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final mode in _TranscriptMode.values)
              ChoiceChip(
                label: Text(mode.label),
                selected: _mode == mode,
                onSelected: (selected) {
                  if (selected) setState(() => _mode = mode);
                },
              ),
            FilterChip(
              label: const Text('Bản dịch tiếng Việt'),
              selected: _showTranslation,
              onSelected: (visible) =>
                  setState(() => _showTranslation = visible),
            ),
          ],
        ),
      );

  Widget _buildCues(List<YoutubePracticeSentence> cues, PracticeRange range) {
    return ValueListenableBuilder<YoutubePracticeSentence?>(
      valueListenable: widget.activeSentence,
      builder: (context, active, child) {
        final colors = Theme.of(context).colorScheme;
        return ListView.builder(
          primary: false,
          shrinkWrap: !widget.scrollable,
          physics:
              widget.scrollable ? null : const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(vertical: 4),
          itemCount: cues.length,
          itemBuilder: (context, index) {
            final sentence = cues[index];
            final selected = identical(active, sentence);
            final time = (start: sentence.startTime, end: sentence.endTime);
            final title = switch (_mode) {
              _TranscriptMode.japanese => Text(sentence.kanji),
              _TranscriptMode.furigana => Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FuriganaText(
                    text: sentence.kanji,
                    furigana: sentence.furiganaHtml,
                    kanjiFontSize: _kanjiFontSize,
                    furiganaFontSize: _kanjiFontSize / 2,
                    kanjiColor: selected ? colors.primary : colors.onSurface,
                    furiganaColor: colors.primary,
                  ),
                ),
              _TranscriptMode.kana => Text(sentence.kana ?? sentence.kanji),
            };
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: ListTile(
                leading: const Icon(Icons.play_arrow),
                title: title,
                trailing: widget.onLookup == null
                    ? null
                    : IconButton(
                        tooltip: 'Tra từ trong câu',
                        onPressed: () => widget.onLookup!(sentence),
                        icon: const Icon(Icons.translate),
                      ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_showTranslation && sentence.meaning.isNotEmpty)
                      Text(sentence.meaning),
                    Text(formatPracticeRange(time, precise: true)),
                  ],
                ),
                selected: selected,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: selected
                      ? BorderSide(color: colors.primary)
                      : BorderSide.none,
                ),
                onTap: () => widget.practice.playSentence(sentence, range),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPlaybackBar() {
    final practice = widget.practice;
    final onSeek = widget.onSeek;
    final playing = widget.playing;
    return ListenableBuilder(
      listenable: practice,
      builder: (context, child) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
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
              onPressed: widget.canPlay && !practice.resting
                  ? widget.onTogglePlayback
                  : null,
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
