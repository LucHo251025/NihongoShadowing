import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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
    this.onLookup,
    this.subtitleControls,
  });

  final PracticeRange? range;
  final List<YoutubePracticeSentence>? sentences;
  final ValueListenable<YoutubePracticeSentence?> activeSentence;
  final YoutubePracticeController practice;
  final bool scrollable;
  final bool hasPlayerError;
  final ValueChanged<YoutubePracticeSentence>? onLookup;
  final Widget? subtitleControls;

  @override
  State<YoutubePracticeTranscript> createState() =>
      _YoutubePracticeTranscriptState();
}

class _YoutubePracticeTranscriptState extends State<YoutubePracticeTranscript> {
  static const _kanjiFontSize = 16.0;
  _TranscriptMode _mode = _TranscriptMode.japanese;
  bool _showTranslation = true;
  final _cueKeys = Expando<GlobalKey>();
  YoutubePracticeSentence? _lastActive;

  @override
  void initState() {
    super.initState();
    widget.activeSentence.addListener(_followActiveSentence);
  }

  @override
  void didUpdateWidget(YoutubePracticeTranscript oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeSentence != widget.activeSentence) {
      oldWidget.activeSentence.removeListener(_followActiveSentence);
      widget.activeSentence.addListener(_followActiveSentence);
    }
  }

  @override
  void dispose() {
    widget.activeSentence.removeListener(_followActiveSentence);
    super.dispose();
  }

  /// Keeps the spoken sentence in view, unless the learner scrolled away from
  /// it to read or change something else.
  void _followActiveSentence() {
    final active = widget.activeSentence.value;
    final previous = _lastActive;
    if (active == null || identical(active, previous)) return;
    _lastActive = active;
    final target = _cueContext(active);
    if (target == null) return;
    final before = previous == null ? null : _cueContext(previous);
    final following =
        before == null && widget.scrollable || _isInView(before ?? target);
    final position = Scrollable.maybeOf(target)?.position;
    if (!following || (position?.isScrollingNotifier.value ?? true)) return;
    Scrollable.ensureVisible(target,
        alignment: .3,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut);
  }

  BuildContext? _cueContext(YoutubePracticeSentence sentence) =>
      _cueKeys[sentence]?.currentContext;

  bool _isInView(BuildContext cue) {
    final box = cue.findRenderObject();
    final position = Scrollable.maybeOf(cue)?.position;
    if (box is! RenderBox || position == null) return false;
    final viewport = RenderAbstractViewport.of(box);
    // Both offsets leave out the area under a pinned video.
    final atTop = viewport.getOffsetToReveal(box, 0).offset;
    final atBottom = viewport.getOffsetToReveal(box, 1).offset;
    return position.pixels < atTop + box.size.height &&
        position.pixels > atBottom - box.size.height;
  }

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
        // Every sentence is laid out, so any of them can be scrolled to.
        final list = Column(
          children: [
            const SizedBox(height: 4),
            for (final sentence in cues)
              _buildCue(sentence, range, colors, identical(active, sentence)),
            const SizedBox(height: 4),
          ],
        );
        return widget.scrollable
            ? SingleChildScrollView(primary: false, child: list)
            : list;
      },
    );
  }

  Widget _buildCue(YoutubePracticeSentence sentence, PracticeRange range,
      ColorScheme colors, bool selected) {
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
      key: _cueKeys[sentence] ??= GlobalKey(),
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
          side: selected ? BorderSide(color: colors.primary) : BorderSide.none,
        ),
        onTap: () => widget.practice.playSentence(sentence, range),
      ),
    );
  }
}
