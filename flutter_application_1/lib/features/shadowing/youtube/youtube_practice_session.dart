import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'youtube_demo_lesson.dart';
import 'youtube_check_dialog.dart';
import 'youtube_history_api.dart';
import 'youtube_notebook.dart';
import 'youtube_practice_controller.dart';
import 'youtube_practice_controls.dart';
import 'youtube_practice_player.dart';
import 'youtube_practice_range.dart';
import 'youtube_practice_transcript.dart';
import 'youtube_subtitle_import.dart';

class YoutubePracticeSession extends StatefulWidget {
  const YoutubePracticeSession({
    super.key,
    required this.videoId,
    required this.demo,
    required this.initialRange,
    required this.onRangeConfirmed,
    required this.onBack,
    this.historyUser,
    this.initialHistory,
  });

  final String videoId;
  final YoutubeDemoLesson? demo;
  final PracticeRange? initialRange;
  final User? historyUser;
  final YoutubePracticeHistoryEntry? initialHistory;
  final void Function(String videoId, String title, PracticeRange range)
      onRangeConfirmed;
  final VoidCallback onBack;

  @override
  State<YoutubePracticeSession> createState() => _YoutubePracticeSessionState();
}

class _YoutubePracticeSessionState extends State<YoutubePracticeSession> {
  static const _twoColumnMinWidth = 800.0;
  static const _minHeightForPanelScrolling = 540.0;
  static const _panelGap = 24.0;
  static const _playerAspectRatio = 16 / 9;
  static const _minPlayerHeight = 200.0;
  static const _desktopPlayerHeightRatio = 0.48;
  static const _singleColumnPlayerHeightRatio = 0.64;
  static const _restDuration = Duration(seconds: 2);

  late final YoutubePracticePlayer _player;
  late final YoutubePracticeController _practice;
  late final Widget _playerView;
  final _activeSentence = ValueNotifier<YoutubePracticeSentence?>(null);
  PracticeRange? _range;
  PracticeRange? _confirmedRange;
  bool _editingRange = false;
  YoutubeDemoLesson? _importedTranscript;
  String? _subtitleMessage;
  String? _subtitleProgress;
  bool _openingCheck = false;
  int _rangeRevision = 0;

  YoutubeDemoLesson? get _transcript {
    final version =
        _rangeRevision == 0 ? widget.initialHistory?.transcriptVersion : null;
    final demo = widget.demo;
    return _importedTranscript ??
        (version == null || version == demo?.transcriptVersion ? demo : null);
  }

  @override
  void initState() {
    super.initState();
    _player = YoutubePracticePlayer()..addListener(_onPlayerChanged);
    _practice = YoutubePracticeController(
      seek: _player.seek,
      readPosition: () => _player.currentTime,
      play: _player.play,
      pause: _player.pause,
      restDuration: _restDuration,
      onPlaybackError: _player.reportControlError,
    )..setRepeatLimit(YoutubePracticeControls.repeatLimits.first);
    _player.open(
      widget.videoId,
      onPosition: _onPosition,
      onEnded: _practice.onVideoEnded,
      initialRange: widget.initialRange,
    );
    _playerView = LayoutBuilder(
      key: GlobalKey(),
      builder: (_, constraints) {
        final width = math.min(
          constraints.maxWidth,
          constraints.maxHeight * _playerAspectRatio,
        );
        final height = math.max(_minPlayerHeight, width / _playerAspectRatio);
        return Center(
          child: SizedBox(
            width: width,
            // A swipe while scrolling must not open fullscreen by accident; the
            // player's own fullscreen button does that.
            child: YoutubePlayer(
                controller: _player.controller,
                aspectRatio: width / height,
                enableFullScreenOnVerticalDrag: false),
          ),
        );
      },
    );
    final entry = widget.initialHistory;
    final attemptId = entry?.attemptId;
    if (entry != null &&
        attemptId != null &&
        entry.transcriptVersion != null &&
        entry.transcriptVersion != widget.demo?.transcriptVersion) {
      unawaited(_restoreSubtitles(entry, attemptId));
    }
  }

  void _onPlayerChanged() {
    final duration = _player.duration;
    final openingSavedRange = duration != null &&
        _range == null &&
        widget.initialHistory?.attemptId == null;
    if (_player.error != null) {
      if (_practice.hasSelection) _practice.cancel();
      _activeSentence.value = null;
    }
    if (_player.state == PlayerState.ended) _activeSentence.value = null;
    setState(() {
      if (duration != null && _range == null) {
        _range = _initialRange(duration);
        if (_range == widget.initialRange) {
          _confirmedRange = _range;
        } else if (widget.initialRange != null) {
          _importedTranscript = null;
        }
      }
    });
    if (openingSavedRange && _confirmedRange != null) {
      unawaited(_loadLatestSubtitles());
    }
  }

  void _onPosition(double position, {required bool playing}) {
    _practice.onPosition(position, playing: playing);
    final range = _confirmedRange;
    final lesson = _transcript;
    if (!playing || range == null || lesson == null || _practice.resting) {
      return;
    }

    _activeSentence.value = lesson.sentenceAt(position, range);
  }

  @override
  void didUpdateWidget(covariant YoutubePracticeSession oldWidget) {
    super.didUpdateWidget(oldWidget);
    final duration = _player.duration;
    if (duration != null &&
        oldWidget.demo == null &&
        widget.demo != null &&
        _confirmedRange == null &&
        _range == _defaultRange(duration)) {
      _range = _initialRange(duration);
    }
  }

  Future<void> _runControl(Future<void> Function() command) async {
    try {
      await command();
    } catch (_) {
      _showControlError();
    }
  }

  void _showControlError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Không điều khiển được video lúc này.')),
    );
  }

  PracticeRange _initialRange(double duration) {
    final preferredRange = widget.initialRange ?? widget.demo?.range;
    if (preferredRange != null &&
        isValidYoutubePracticeRange(preferredRange, duration)) {
      return preferredRange;
    }
    return _defaultRange(duration);
  }

  PracticeRange _defaultRange(double duration) => (
        start: 0,
        end: math.min(duration, maxYoutubePracticeSeconds.toDouble()),
      );

  void _startRangeEdit() {
    _editingRange = true;
    _practice.stopPlayback(onError: _showControlError);
  }

  void _updateRange(PracticeRange range) {
    // Accessibility actions can update the slider without starting a drag.
    if (!_editingRange) _practice.stopPlayback(onError: _showControlError);
    _activeSentence.value = null;
    setState(() {
      _range = range;
      _confirmedRange = null;
      _rangeRevision++;
      _importedTranscript = null;
      _subtitleMessage = null;
    });
  }

  Future<String?> _historyToken() async {
    final user = widget.historyUser;
    if (user == null) return null;
    final token = await user.getIdToken();
    if (token == null || FirebaseAuth.instance.currentUser?.uid != user.uid) {
      throw const YoutubeSubtitleException(
          'Hãy đăng nhập lại để dùng phụ đề đã lưu.');
    }
    return token;
  }

  Future<void> _restoreSubtitles(
    YoutubePracticeHistoryEntry entry,
    String attemptId,
  ) async {
    _subtitleProgress = 'Đang mở phụ đề của lượt đã lưu…';
    try {
      final token = await _historyToken();
      if (!mounted || token == null || _rangeRevision != 0) return;
      final transcript = await loadHistoryTranscript(
        token: token,
        attemptId: attemptId,
        entry: entry,
      );
      if (!mounted ||
          _rangeRevision != 0 ||
          (_range != null && _range != entry.range)) return;
      setState(() {
        _importedTranscript = transcript;
        if (_transcript == null) {
          _subtitleMessage =
              'Chưa có bản phụ đề của lượt này. Bạn có thể tải lại file.';
        }
      });
    } catch (_) {
      if (!mounted || _rangeRevision != 0) return;
      setState(() => _subtitleMessage =
          'Không tải được phụ đề của lượt này. Hãy mở lại lịch sử để thử lại.');
    } finally {
      if (mounted) setState(() => _subtitleProgress = null);
    }
  }

  Future<void> _runSubtitleAction(
    String progress,
    Future<YoutubeSubtitleImport?> Function(PracticeRange, String?) action, {
    required String success,
  }) async {
    final range = _confirmedRange;
    if (range == null || _subtitleProgress != null) return;
    final revision = _rangeRevision;
    setState(() {
      _subtitleProgress = progress;
      _subtitleMessage = null;
    });
    try {
      final token = await _historyToken();
      if (!mounted || revision != _rangeRevision) return;
      final imported = await action(range, token);
      if (!mounted || revision != _rangeRevision || imported == null) return;
      _practice.stopPlayback(onError: _showControlError);
      _activeSentence.value = null;
      setState(() {
        _importedTranscript = imported.transcript;
        _subtitleMessage = '$success'
            '${imported.hasOverlaps ? ' Có các câu chồng mốc thời gian.' : ''}'
            '${imported.hasTimingAdjustments ? ' Một số mốc đã được điều chỉnh hoặc bỏ qua; hãy kiểm tra lại phụ đề.' : ''}';
      });
    } catch (error) {
      if (!mounted || revision != _rangeRevision) return;
      setState(() {
        _subtitleMessage = error is YoutubeSubtitleException
            ? error.message
            : 'Không xử lý được phụ đề. Hãy kiểm tra kết nối API và thử lại.';
      });
    } finally {
      if (mounted) setState(() => _subtitleProgress = null);
    }
  }

  Future<void> _importSubtitles({bool edited = false}) => _runSubtitleAction(
        edited ? 'Đang lưu bản sửa…' : 'Đang tải phụ đề…',
        (range, token) => importYoutubeSubtitles(widget.videoId, range,
            token: token, edited: edited),
        success: edited ? 'Đã lưu phiên bản phụ đề mới.' : 'Đã tải phụ đề.',
      );

  Future<void> _generateSubtitles() => _runSubtitleAction(
        'Gemini đang tạo phụ đề Nhật–Việt…',
        (range, token) {
          if (token == null) {
            throw const YoutubeSubtitleException(
                'Hãy đăng nhập để tạo phụ đề.');
          }
          return generateYoutubeSubtitles(widget.videoId, range, token: token);
        },
        success:
            'Đã có phụ đề Nhật–Việt. Hãy đối chiếu lời và mốc trước khi chấm.',
      );

  Future<void> _loadLatestSubtitles() async {
    if (widget.historyUser == null) return;
    await _runSubtitleAction(
      'Đang tìm phụ đề đã lưu…',
      (range, token) =>
          fetchCurrentYoutubeSubtitles(widget.videoId, range, token: token!),
      success: 'Đã mở bản phụ đề gần nhất.',
    );
  }

  Future<void> _exportSubtitles(YoutubeDemoLesson transcript) async {
    try {
      await exportYoutubeSubtitles(transcript);
    } catch (_) {
      if (mounted)
        setState(() => _subtitleMessage = 'Không tải xuống được file phụ đề.');
    }
  }

  Widget _buildSubtitleControls() {
    final transcript = _transcript;
    final editable = transcript?.canEdit ?? false;
    final ready = _confirmedRange != null && _subtitleProgress == null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (editable) ...[
            Text(
                'Phụ đề Nhật–Việt · Bản ${transcript!.transcriptVersion!.revision}'),
            OutlinedButton(
              onPressed: ready ? _loadLatestSubtitles : null,
              child: const Text('Mở bản mới nhất'),
            ),
            OutlinedButton(
              onPressed: ready ? () => _exportSubtitles(transcript) : null,
              child: const Text('Tải JSON để sửa'),
            ),
            OutlinedButton(
              onPressed: ready ? () => _importSubtitles(edited: true) : null,
              child: const Text('Tải bản sửa JSON'),
            ),
          ] else
            FilledButton(
              onPressed: ready ? _generateSubtitles : null,
              child: const Text('Tạo phụ đề Nhật–Việt'),
            ),
          OutlinedButton.icon(
            onPressed: ready ? _importSubtitles : null,
            icon: const Icon(Icons.upload_file),
            label: const Text('Tải phụ đề SRT/VTT'),
          ),
          if (_subtitleProgress case final progress?) Text(progress),
          if (_subtitleMessage case final message?) Text(message),
          if (_confirmedRange == null)
            const Text('Xác nhận đoạn luyện trước khi tạo phụ đề.'),
        ],
      ),
    );
  }

  void _confirmRange() {
    final range = _range;
    final duration = _player.duration;
    if (range == null ||
        duration == null ||
        range == _confirmedRange ||
        !isValidYoutubePracticeRange(range, duration)) {
      return;
    }
    setState(() => _confirmedRange = range);
    final title = _player.title;
    widget.onRangeConfirmed(
        widget.videoId, title.isEmpty ? 'Video YouTube' : title, range);
    unawaited(_loadLatestSubtitles());
  }

  bool get _canCheck {
    final range = _confirmedRange;
    return range != null &&
        (_transcript?.sentences.any((cue) => cue.isWithin(range)) ?? false);
  }

  Future<void> _showCheck() async {
    final range = _confirmedRange;
    final transcript = _transcript;
    if (range == null || transcript == null || !_canCheck || _openingCheck) {
      return;
    }
    setState(() => _openingCheck = true);
    try {
      var paused = true;
      await _practice.stopPlayback(onError: () {
        paused = false;
        _showControlError();
      });
      if (!mounted ||
          !paused ||
          _confirmedRange != range ||
          _transcript != transcript) {
        return;
      }
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (context) => YoutubeCheckDialog(
          videoId: widget.videoId,
          range: range,
          referenceText: transcript.assessmentReference(range),
          transcriptVersion: transcript.transcriptVersion,
          title: _player.title,
          historyUser: widget.historyUser,
        ),
      );
    } finally {
      if (mounted) setState(() => _openingCheck = false);
    }
  }

  void _togglePlayback() {
    if (_player.state == PlayerState.playing) {
      unawaited(_runControl(_player.pause));
      return;
    }
    final range = _confirmedRange ?? _range;
    final duration = _player.duration;
    if (range != null &&
        duration != null &&
        !_practice.hasSelection &&
        isValidYoutubePracticeRange(range, duration)) {
      _practice.playRange(range);
    } else {
      unawaited(_runControl(_player.play));
    }
  }

  void _skip(Duration offset) {
    final duration = _player.duration;
    if (duration == null) return;
    _practice.skip(offset, duration: duration, onError: _showControlError);
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayerChanged);
    _practice.dispose();
    _player.dispose();
    _activeSentence.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final range = _range;
    final page = LayoutBuilder(builder: (context, constraints) {
      final sideBySide = constraints.maxWidth >= _twoColumnMinWidth;
      final scrollPanels =
          sideBySide && constraints.maxHeight >= _minHeightForPanelScrolling;
      final playerHeight = math.max(
        _minPlayerHeight,
        math.min(
          constraints.maxWidth / _playerAspectRatio,
          constraints.maxHeight *
              (sideBySide
                  ? _desktopPlayerHeightRatio
                  : _singleColumnPlayerHeightRatio),
        ),
      );
      final video = _buildVideoPane(
        range,
        playerHeight: playerHeight,
        scrollControls: scrollPanels,
      );
      final ready =
          _player.error == null && _player.state != PlayerState.unknown;
      final transcript = YoutubePracticeTranscript(
        range: _confirmedRange,
        sentences: _transcript?.sentences,
        subtitleControls:
            _player.error == null ? _buildSubtitleControls() : null,
        activeSentence: _activeSentence,
        practice: _practice,
        scrollable: scrollPanels,
        hasPlayerError: _player.error != null,
        playing: _player.state == PlayerState.playing,
        canPlay: ready && _player.state != PlayerState.buffering,
        onTogglePlayback: _togglePlayback,
        onSeek: ready && _player.duration != null ? _skip : null,
        onLookup: (sentence) =>
            lookupYoutubeSubtitle(context, widget.videoId, sentence),
      );
      final content = sideBySide
          ? Row(
              crossAxisAlignment: scrollPanels
                  ? CrossAxisAlignment.stretch
                  : CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: video),
                if (scrollPanels)
                  const VerticalDivider(width: _panelGap)
                else
                  const SizedBox(width: _panelGap),
                Expanded(flex: 2, child: transcript),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [video, const SizedBox(height: _panelGap), transcript],
            );
      return scrollPanels ? content : SingleChildScrollView(child: content);
    });
    // This page is not a route, so system Back would otherwise close the app.
    return YoutubeValueBuilder(
      controller: _player.controller,
      buildWhen: (previous, next) =>
          previous.fullScreenOption != next.fullScreenOption,
      builder: (context, value) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          // In fullscreen, the player handles Back by leaving fullscreen.
          if (!didPop && !value.fullScreenOption.enabled) widget.onBack();
        },
        child: page,
      ),
    );
  }

  Widget _buildVideoPane(
    PracticeRange? range, {
    required double playerHeight,
    required bool scrollControls,
  }) {
    final duration = _player.duration;
    final playerError = _player.error;
    final buffering = _player.state == PlayerState.buffering;
    final controls = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (range == null || duration == null)
          const Text(
              'Bấm Phát để YouTube tải thời lượng và hiện thanh chọn đoạn.')
        else
          YoutubePracticeRangePicker(
            duration: duration,
            range: range,
            onChangeStart: _startRangeEdit,
            onChanged: _updateRange,
            onChangeEnd: () => _editingRange = false,
            onConfirm: _confirmRange,
          ),
        const SizedBox(height: 20),
        YoutubePracticeControls(
          practice: _practice,
          playbackRate: _player.playbackRate,
          availableRates: _player.availableRates,
          onChangeRate: (rate) =>
              _runControl(() => _player.setPlaybackRate(rate)),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (playerError != null)
          Card(
              child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Text('$playerError Bạn có thể mở link trực tiếp trên YouTube.'),
          ))
        else ...[
          SizedBox(height: playerHeight, child: _playerView),
          SizedBox(
            height: 4,
            child: buffering
                ? const LinearProgressIndicator(
                    semanticsLabel: 'Đang tải video')
                : null,
          ),
          const SizedBox(height: 16),
          if (scrollControls)
            Expanded(
              child: SingleChildScrollView(primary: false, child: controls),
            )
          else
            controls,
          const SizedBox(height: 16),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: _canCheck && !_openingCheck ? _showCheck : null,
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Kiểm tra'),
            ),
          ),
        ],
      ],
    );
  }
}
