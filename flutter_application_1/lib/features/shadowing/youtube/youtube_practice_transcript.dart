import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../core/theme/app_colors.dart';
import '../presentation/components/furigana_text.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_card.dart';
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
    this.waitingForVideo = false,
    this.onLookup,
    this.subtitleMenu,
    this.subtitleStatus,
    this.subtitleSource,
  });

  final PracticeRange? range;
  final List<YoutubePracticeSentence>? sentences;
  final ValueListenable<YoutubePracticeSentence?> activeSentence;
  final YoutubePracticeController practice;
  final bool scrollable;
  final bool hasPlayerError;

  /// The clip can only be shown once YouTube reports the video's length.
  final bool waitingForVideo;
  final ValueChanged<YoutubePracticeSentence>? onLookup;

  /// Rarely needed actions: other versions, files.
  final YoutubeMenuItems Function()? subtitleMenu;

  /// Progress or the result of the last subtitle action.
  final Widget? subtitleStatus;

  /// Ways to get subtitles, shown while the clip has none.
  final Widget? subtitleSource;

  @override
  State<YoutubePracticeTranscript> createState() =>
      _YoutubePracticeTranscriptState();
}

class _YoutubePracticeTranscriptState extends State<YoutubePracticeTranscript>
    with SingleTickerProviderStateMixin {
  static const _kanjiFontSize = 17.0;
  static const _translationChipMinWidth = 400.0;
  _TranscriptMode _mode = _TranscriptMode.japanese;
  bool _showTranslation = true;
  final _cueKeys = Expando<GlobalKey>();
  YoutubePracticeSentence? _lastActive;
  late final _scroll = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 300))
    ..addListener(_scrollStep);
  ({ScrollPosition position, double from, double to})? _scrollPath;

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
    _scroll.dispose();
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
    final box = target.findRenderObject();
    if (!following ||
        position == null ||
        position.isScrollingNotifier.value ||
        box is! RenderBox) {
      return;
    }
    final offset = RenderAbstractViewport.of(box).getOffsetToReveal(box, .3);
    _scrollPath = (
      position: position,
      from: position.pixels,
      to: offset.offset
          .clamp(position.minScrollExtent, position.maxScrollExtent)
          .toDouble(),
    );
    _scroll.forward(from: 0);
  }

  /// Flutter's own scroll animations ignore taps while they run, which would
  /// also block the play buttons pinned above the sentences.
  void _scrollStep() {
    final path = _scrollPath;
    if (path == null) return;
    // The learner started to scroll, or turned the device.
    if (!path.position.hasPixels || path.position.isScrollingNotifier.value) {
      _scrollPath = null;
      _scroll.stop();
      return;
    }
    path.position.jumpTo(path.from +
        (path.to - path.from) * Curves.easeOut.transform(_scroll.value));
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
    final source = widget.subtitleSource;
    final content = showCues
        ? _buildCues(cues, range)
        : Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch ((widget.hasPlayerError, range, sentences)) {
                  (true, _, _) => 'Mở video để luyện theo lời thoại.',
                  (_, null, _) when widget.waitingForVideo =>
                    'Bấm Phát để mở lời thoại.',
                  (_, null, _) => 'Chọn đoạn muốn luyện rồi bấm Xác nhận đoạn.',
                  (_, _, null) => 'Đoạn này chưa có phụ đề.',
                  _ => 'Đoạn đã chọn không có câu để luyện.',
                }),
                if (source != null && range != null) ...[
                  const SizedBox(height: 16),
                  source,
                ],
              ],
            ),
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(showCues),
        if (widget.subtitleStatus case final status?)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: status,
          ),
        if (widget.scrollable)
          Expanded(
            child: showCues
                ? content
                : SingleChildScrollView(primary: false, child: content),
          )
        else
          content,
      ],
    );
  }

  Widget _buildHeader(bool showCues) => LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final chip =
              constraints.maxWidth / textScale >= _translationChipMinWidth;
          final menu = widget.subtitleMenu;
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
            child: Row(children: [
              Expanded(
                child: Text(
                  'Lời thoại',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (showCues) ...[
                ConstrainedBox(
                  // Leaves room for the menu button and part of the title.
                  constraints: BoxConstraints(
                      maxWidth: math.max(
                          0,
                          constraints.maxWidth -
                              (chip ? 120 + 90 * textScale : 120))),
                  child: YoutubeMenuPill(
                    tooltip: 'Kiểu chữ',
                    label: _mode.label,
                    highlighted: _mode != _TranscriptMode.japanese,
                    items: () => [
                      for (final mode in _TranscriptMode.values)
                        youtubeMenuChoice(mode.label,
                            selected: _mode == mode,
                            onSelect: () => setState(() => _mode = mode)),
                      if (!chip) ...[
                        const PopupMenuDivider(),
                        youtubeMenuChoice('Bản dịch tiếng Việt',
                            selected: _showTranslation,
                            onSelect: _toggleTranslation),
                      ],
                    ],
                  ),
                ),
                if (chip) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    tooltip: 'Bản dịch tiếng Việt',
                    label: const Text('Dịch'),
                    shape: const StadiumBorder(),
                    selected: _showTranslation,
                    onSelected: (_) => _toggleTranslation(),
                  ),
                ],
              ],
              if (menu != null)
                PopupMenuButton<VoidCallback>(
                  tooltip: 'Phụ đề',
                  position: PopupMenuPosition.under,
                  onSelected: (action) => action(),
                  itemBuilder: (_) => menu(),
                )
              else
                const SizedBox(width: 8, height: 48),
            ]),
          );
        },
      );

  void _toggleTranslation() =>
      setState(() => _showTranslation = !_showTranslation);

  Widget _buildCues(List<YoutubePracticeSentence> cues, PracticeRange range) {
    return ValueListenableBuilder<YoutubePracticeSentence?>(
      valueListenable: widget.activeSentence,
      builder: (context, active, child) {
        // Every sentence is laid out, so any of them can be scrolled to.
        final list = Column(
          children: [
            const SizedBox(height: 4),
            for (final sentence in cues)
              _buildCue(sentence, range, identical(active, sentence)),
            const SizedBox(height: 4),
          ],
        );
        return widget.scrollable
            ? SingleChildScrollView(primary: false, child: list)
            : list;
      },
    );
  }

  Widget _buildCue(
      YoutubePracticeSentence sentence, PracticeRange range, bool selected) {
    final accent = AppColors.accent(context);
    final textColor = selected ? accent : AppColors.primaryText(context);
    final style = TextStyle(
      fontSize: _kanjiFontSize,
      fontWeight: FontWeight.w600,
      height: 1.4,
      color: textColor,
    );
    final title = switch (_mode) {
      _TranscriptMode.japanese => Text(sentence.kanji, style: style),
      _TranscriptMode.furigana => Align(
          alignment: AlignmentDirectional.centerStart,
          child: FuriganaText(
            text: sentence.kanji,
            furigana: sentence.furiganaHtml,
            kanjiFontSize: _kanjiFontSize,
            furiganaFontSize: _kanjiFontSize / 2,
            kanjiColor: textColor,
            furiganaColor: accent,
          ),
        ),
      _TranscriptMode.kana =>
        Text(sentence.kana ?? sentence.kanji, style: style),
    };
    final secondary = AppColors.secondaryText(context);
    return Padding(
      key: _cueKeys[sentence] ??= GlobalKey(),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: ListTile(
        contentPadding: const EdgeInsets.only(left: 10, right: 2),
        horizontalTitleGap: 12,
        leading: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.play_arrow,
                size: 20, color: selected ? accent : secondary),
            Text(formatPracticeTime(sentence.startTime),
                style: TextStyle(fontSize: 12, color: secondary)),
          ],
        ),
        title: title,
        trailing: widget.onLookup == null
            ? null
            : IconButton(
                tooltip: 'Tra từ trong câu',
                onPressed: () => widget.onLookup!(sentence),
                icon: Icon(Icons.translate, size: 20, color: secondary),
              ),
        subtitle: _showTranslation && sentence.meaning.isNotEmpty
            ? Text(sentence.meaning, style: TextStyle(color: secondary))
            : null,
        selected: selected,
        selectedTileColor: AppColors.softAccentSurface(context, accent),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: () => widget.practice.playSentence(sentence, range),
      ),
    );
  }
}
