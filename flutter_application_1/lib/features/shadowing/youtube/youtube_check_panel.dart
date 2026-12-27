import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'youtube_check_api.dart';
import 'youtube_check_marks.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_practice_range.dart';

enum YoutubeCheckStage { idle, openingMic, recording, scoring, recorded }

/// What the shadowing check looks like at each stage.
class YoutubeCheckPanel extends StatelessWidget {
  const YoutubeCheckPanel({
    super.key,
    required this.video,
    required this.range,
    required this.sentences,
    required this.stage,
    required this.position,
    required this.levels,
    required this.ready,
    required this.canScore,
    required this.listening,
    required this.onStart,
    required this.onStop,
    required this.onListen,
    required this.onScore,
    required this.onClose,
    this.result,
    this.error,
  });

  static const barCount = 15;
  static const _wideWidth = 680.0;

  final Widget video;
  final PracticeRange range;
  final List<YoutubePracticeSentence> sentences;
  final YoutubeCheckStage stage;

  /// Where the video is while recording, in seconds.
  final ValueListenable<double?> position;

  /// How loud the microphone was lately, each from 0 to 1.
  final ValueListenable<List<double>> levels;
  final bool ready;
  final bool canScore;
  final bool listening;
  final VoidCallback onStart;
  final VoidCallback onStop;
  final VoidCallback onListen;
  final VoidCallback onScore;
  final VoidCallback onClose;
  final YoutubeCheckResult? result;
  final String? error;

  bool get _hasRecording =>
      stage == YoutubeCheckStage.recorded || stage == YoutubeCheckStage.scoring;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final wide = screen.width >= _wideWidth;
    return Dialog(
      insetPadding: EdgeInsets.all(wide ? 24 : 12),
      backgroundColor: Theme.of(context).colorScheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: wide ? 920 : 520,
          maxHeight: wide ? 480 : 780,
        ),
        child: Column(
          children: [
            _buildHeader(context),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    wide ? 20 : 14, 0, wide ? 20 : 14, wide ? 20 : 14),
                child: LayoutBuilder(
                  builder: (context, box) => _buildBody(context, box, wide),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Kiểm tra Shadowing',
                      style:
                          TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  Text('Đoạn ${formatPracticeRange(range)}',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Đóng',
              onPressed: onClose,
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
      );

  Widget _buildBody(BuildContext context, BoxConstraints box, bool wide) {
    // A phone on its side has no room for buttons under the video.
    final buttonsUnderVideo = wide && box.maxHeight >= 330;
    final widest =
        wide ? box.maxWidth * (_hasRecording ? .36 : .52) : box.maxWidth;
    final tallest = wide
        ? box.maxHeight - (_hasRecording && buttonsUnderVideo ? 170 : 0)
        : box.maxHeight * (_hasRecording ? .2 : .32);
    final fitted = tallest.clamp(70.0, double.infinity) * 16 / 9;
    final videoWidth = fitted < widest ? fitted : widest;
    // The same tree for both layouts: moving the player would reload it.
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      crossAxisAlignment:
          wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: videoWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: AspectRatio(aspectRatio: 16 / 9, child: video),
              ),
              if (buttonsUnderVideo && _hasRecording) ...[
                const SizedBox(height: 12),
                ..._recordingButtons(stacked: true),
              ],
            ],
          ),
        ),
        const SizedBox(width: 20, height: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _buildMain(context)),
              if (error case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(message,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ),
              if (!_hasRecording)
                _buildRecorder(context, wide)
              else if (!buttonsUnderVideo) ...[
                const SizedBox(height: 12),
                Row(children: _recordingButtons(stacked: false)),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMain(BuildContext context) {
    if (stage == YoutubeCheckStage.scoring) {
      return const Center(
        child: SingleChildScrollView(
          child: Column(
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Đang chấm bài đọc…',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              SizedBox(height: 4),
              Text('Đoạn càng dài thì chấm càng lâu.'),
            ],
          ),
        ),
      );
    }
    final scored = result;
    if (stage == YoutubeCheckStage.recorded && scored?.score != null) {
      return SingleChildScrollView(child: _Score(result: scored!));
    }
    final notice = stage != YoutubeCheckStage.recorded
        ? null
        : scored?.error ??
            (canScore
                ? 'Bạn đã dừng trước khi hết đoạn. Chấm luôn thì những câu chưa đọc bị tính là sai.'
                : null);
    return _Lines(
      // Back to the top, so that a new notice is seen.
      key: ValueKey(notice),
      sentences: sentences,
      position: position,
      above: [
        if (notice != null) _Notice(notice),
        if (!canScore)
          const _Notice(
              'Đoạn này cắt ngang một câu nên chỉ thu và nghe lại được. Muốn chấm điểm, hãy chọn đoạn bao trọn các câu phụ đề.'),
        Text('ĐỌC THEO LỜI NÀY',
            style: TextStyle(
              fontSize: 12,
              letterSpacing: 1,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            )),
        const SizedBox(height: 6),
      ],
    );
  }

  Widget _buildRecorder(BuildContext context, bool wide) {
    final recording = stage == YoutubeCheckStage.recording;
    final idle = stage == YoutubeCheckStage.idle;
    final total = range.end - range.start;
    final button = SizedBox.square(
      dimension: 64,
      child: IconButton.filled(
        tooltip: recording ? 'Dừng thu' : 'Bắt đầu thu',
        iconSize: 30,
        onPressed: recording
            ? onStop
            : idle && ready
                ? onStart
                : null,
        icon: Icon(recording ? Icons.stop_rounded : Icons.mic_rounded),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          button,
          const SizedBox(width: 16),
          Expanded(
            child: recording
                ? ValueListenableBuilder(
                    valueListenable: position,
                    builder: (context, at, _) {
                      final done =
                          ((at ?? range.start) - range.start).clamp(0.0, total);
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 14,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Đang thu ${formatPracticeTime(done)} / ${formatPracticeTime(total)}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700),
                              ),
                              _Levels(levels: levels),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: total > 0 ? done / total : 0,
                            minHeight: 7,
                            borderRadius: BorderRadius.circular(9),
                          ),
                        ],
                      );
                    },
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        !idle
                            ? 'Đang mở micro…'
                            : ready
                                ? 'Bấm micro để bắt đầu'
                                : 'Đang tải video…',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Đeo tai nghe để tiếng video không lọt vào micro.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _recordingButtons({required bool stacked}) {
    final scoring = stage == YoutubeCheckStage.scoring;
    final needsScore = canScore && !scoring && result?.score == null;
    final start = ready && !listening && !scoring ? onStart : null;
    const again = Text('Thu lại');
    final buttons = <Widget>[
      if (needsScore)
        FilledButton(
          onPressed: onScore,
          child: Text(result?.error == null ? 'Chấm luôn' : 'Thử chấm lại'),
        ),
      OutlinedButton.icon(
        onPressed: onListen,
        icon: Icon(listening ? Icons.stop_rounded : Icons.play_arrow_rounded),
        label: Text(listening ? 'Dừng nghe' : 'Nghe lại'),
      ),
      if (needsScore)
        OutlinedButton(onPressed: start, child: again)
      else
        FilledButton(onPressed: start, child: again),
    ];
    return [
      for (final (index, button) in buttons.indexed) ...[
        if (index > 0) const SizedBox(width: 8, height: 8),
        if (stacked) button else Expanded(child: button),
      ],
    ];
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text),
    );
  }
}

/// The sentences to read; the one being spoken stands out and stays in view.
class _Lines extends StatefulWidget {
  const _Lines({
    super.key,
    required this.sentences,
    required this.position,
    required this.above,
  });

  final List<YoutubePracticeSentence> sentences;
  final ValueListenable<double?> position;
  final List<Widget> above;

  @override
  State<_Lines> createState() => _LinesState();
}

class _LinesState extends State<_Lines> {
  late final _keys = [for (final _ in widget.sentences) GlobalKey()];
  int? _active;

  @override
  void initState() {
    super.initState();
    widget.position.addListener(_follow);
  }

  @override
  void dispose() {
    widget.position.removeListener(_follow);
    super.dispose();
  }

  void _follow() {
    final at = widget.position.value;
    final index = at == null
        ? -1
        : widget.sentences
            .indexWhere((line) => at >= line.startTime && at < line.endTime);
    // Between two sentences the last one stays marked.
    final active = at == null
        ? null
        : index < 0
            ? _active
            : index;
    if (active == _active) return;
    setState(() => _active = active);
    final target = active == null ? null : _keys[active].currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target,
        alignment: .3,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...widget.above,
          for (final (index, line) in widget.sentences.indexed)
            AnimatedContainer(
              key: _keys[index],
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(bottom: 4),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color:
                    colors.primary.withValues(alpha: index == _active ? .1 : 0),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.kanji,
                      style: TextStyle(
                        fontSize: 18,
                        height: 1.45,
                        fontWeight: FontWeight.w600,
                        color: index == _active ? colors.primary : null,
                      )),
                  if (line.meaning.isNotEmpty)
                    Text(line.meaning,
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Levels extends StatelessWidget {
  const _Levels({required this.levels});

  final ValueListenable<List<double>> levels;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
        child: SizedBox(
          height: 26,
          child: ValueListenableBuilder(
            valueListenable: levels,
            builder: (context, values, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final value in values)
                  Container(
                    width: 4,
                    height: 4 + 22 * value,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: .65),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Score extends StatelessWidget {
  const _Score({required this.result});

  final YoutubeCheckResult result;

  @override
  Widget build(BuildContext context) {
    final score = result.score!;
    final colors = Theme.of(context).colorScheme;
    final marks = result.marks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 96,
              height: 96,
              // The ring is drawn half outside its box.
              margin: const EdgeInsets.all(6),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: score / 100,
                    strokeWidth: 10,
                    backgroundColor: colors.primary.withValues(alpha: .14),
                  ),
                  Center(
                    child: Text.rich(
                      TextSpan(
                        text: '$score',
                        style: const TextStyle(
                            fontSize: 28, fontWeight: FontWeight.w800),
                        children: const [
                          TextSpan(
                              text: '/100', style: TextStyle(fontSize: 12)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    score >= 90
                        ? 'Rất tốt!'
                        : score >= 75
                            ? 'Khá tốt!'
                            : score >= 50
                                ? 'Gần được rồi!'
                                : 'Thử lại nhé!',
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  Text('Mức khớp lời đọc',
                      style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (marks != null)
          YoutubeCheckMarksView(marks: marks)
        else if (result.recognized case final recognized?)
          Text('Lời nhận dạng: $recognized'),
      ],
    );
  }
}
