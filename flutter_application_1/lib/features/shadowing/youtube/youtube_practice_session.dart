import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'youtube_demo_lesson.dart';
import 'youtube_check_dialog.dart';
import 'youtube_click_shield.dart';
import 'youtube_history_api.dart';
import 'youtube_notebook.dart';
import 'youtube_playback_bar.dart';
import 'youtube_practice_card.dart';
import 'youtube_practice_clip.dart';
import 'youtube_practice_controller.dart';
import 'youtube_practice_layout.dart';
import 'youtube_practice_player.dart';
import 'youtube_practice_range.dart';
import 'youtube_practice_transcript.dart';
import 'youtube_subtitle_import.dart';
import 'youtube_subtitle_wait.dart';

class YoutubePracticeSession extends StatefulWidget {
  const YoutubePracticeSession({
    super.key,
    required this.videoId,
    required this.demo,
    required this.initialRange,
    required this.onRangeConfirmed,
    required this.onBack,
    required this.header,
    required this.onVideoInfo,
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
  final Widget header;
  final void Function(String title, String author) onVideoInfo;

  @override
  State<YoutubePracticeSession> createState() => _YoutubePracticeSessionState();
}

class _YoutubePracticeSessionState extends State<YoutubePracticeSession> {
  static const _playerAspectRatio = 16 / 9;
  static const _minPlayerHeight = 200.0;
  static const _restDuration = Duration(seconds: 2);

  late final YoutubePracticePlayer _player;
  late final YoutubePracticeController _practice;
  late final Widget _playerView;
  final _activeSentence = ValueNotifier<YoutubePracticeSentence?>(null);
  final _position = ValueNotifier<double>(0);
  PracticeRange? _range;
  PracticeRange? _confirmedRange;
  bool _editingRange = false;
  bool _choosingRange = false;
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
    )..setRepeatLimit(YoutubePlaybackBar.repeatLimits.first);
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
            child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: YoutubePlayer(
                    controller: _player.controller,
                    aspectRatio: width / height,
                    // Turning the device re-opens fullscreen after every Back, so
                    // the transcript could not be reached sideways.
                    autoFullScreen: false,
                    enableFullScreenOnVerticalDrag: false,
                    controlsBuilder: (_, __) => const YoutubeClickShield())),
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
    if (_player.title.isNotEmpty) {
      widget.onVideoInfo(_player.title, _player.author);
    }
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
      unawaited(_loadLatestSubtitles(announce: false));
    }
  }

  void _onPosition(double position, {required bool playing}) {
    _practice.onPosition(position, playing: playing);
    _position.value = position;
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
        _range == defaultYoutubePracticeRange(duration)) {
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
    return defaultYoutubePracticeRange(duration);
  }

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
        final message = [
          if (success.isNotEmpty) success,
          if (imported.hasOverlaps) 'Có các câu chồng mốc thời gian.',
          if (imported.hasTimingAdjustments)
            'Một số mốc đã được điều chỉnh hoặc bỏ qua; hãy kiểm tra lại phụ đề.',
        ].join(' ');
        _subtitleMessage = message.isEmpty ? null : message;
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

  static const _generating = 'Gemini đang tạo phụ đề Nhật–Việt…';

  Future<void> _generateSubtitles() => _runSubtitleAction(
        _generating,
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

  Future<void> _loadLatestSubtitles({bool announce = true}) async {
    if (widget.historyUser == null) return;
    await _runSubtitleAction(
      'Đang tìm phụ đề đã lưu…',
      (range, token) =>
          fetchCurrentYoutubeSubtitles(widget.videoId, range, token: token!),
      success: announce ? 'Đã mở bản phụ đề gần nhất.' : '',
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

  bool get _canChangeSubtitles =>
      _confirmedRange != null && _subtitleProgress == null;

  YoutubeMenuItems _subtitleMenu() {
    final transcript = _transcript;
    final editable = transcript?.canEdit ?? false;
    final ready = _canChangeSubtitles;
    PopupMenuEntry<VoidCallback> item(
            IconData icon, String label, VoidCallback action) =>
        PopupMenuItem(
          value: action,
          enabled: ready,
          child: Row(children: [
            Icon(icon, size: 20),
            const SizedBox(width: 12),
            Flexible(child: Text(label)),
          ]),
        );
    return [
      youtubeMenuHeading(editable
          ? 'Phụ đề Nhật–Việt · Bản ${transcript!.transcriptVersion!.revision}'
          : 'Phụ đề'),
      if (editable)
        item(Icons.refresh, 'Mở bản mới nhất', _loadLatestSubtitles)
      else
        item(Icons.auto_awesome_outlined, 'Tạo phụ đề Nhật–Việt',
            _generateSubtitles),
      item(Icons.upload_file, 'Tải file SRT/VTT lên', _importSubtitles),
      if (editable) ...[
        item(Icons.download_outlined, 'Tải JSON về để sửa',
            () => _exportSubtitles(transcript!)),
        item(Icons.upload_outlined, 'Tải bản đã sửa lên',
            () => _importSubtitles(edited: true)),
      ],
    ];
  }

  Widget? _buildSubtitleStatus() {
    final progress = _subtitleProgress;
    final message = _subtitleMessage;
    if (progress == _generating) {
      return const YoutubeSubtitleWait(message: _generating);
    }
    if (progress == null && message == null) return null;
    return Semantics(
      liveRegion: true,
      child: Text(progress ?? message!,
          style: Theme.of(context).textTheme.bodySmall),
    );
  }

  Widget _buildSubtitleSource() {
    final ready = _canChangeSubtitles;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: ready ? _generateSubtitles : null,
          icon: const Icon(Icons.auto_awesome_outlined),
          label: const Text('Tạo phụ đề Nhật–Việt'),
        ),
        OutlinedButton.icon(
          onPressed: ready ? _importSubtitles : null,
          icon: const Icon(Icons.upload_file),
          label: const Text('Tải file SRT/VTT lên'),
        ),
      ],
    );
  }

  void _confirmRange() {
    final range = _range;
    final duration = _player.duration;
    if (range == null ||
        duration == null ||
        !isValidYoutubePracticeRange(range, duration)) {
      return;
    }
    final unchanged = range == _confirmedRange;
    setState(() {
      _confirmedRange = range;
      _choosingRange = false;
    });
    if (unchanged) return;
    final title = _player.title;
    widget.onRangeConfirmed(
        widget.videoId, title.isEmpty ? 'Video YouTube' : title, range);
    unawaited(_loadLatestSubtitles(announce: false));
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
          sentences: [
            for (final cue in transcript.sentences)
              if (cue.isWithin(range)) cue,
          ],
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
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playerError = _player.error;
    final ready = playerError == null && _player.state != PlayerState.unknown;
    final page = YoutubePracticeLayout(
      header: widget.header,
      player: _buildPlayer(),
      playerHasFixedSize: playerError == null,
      playback: playerError != null
          ? const SizedBox.shrink()
          : YoutubePlaybackBar(
              practice: _practice,
              playing: _player.state == PlayerState.playing,
              canPlay: ready && _player.state != PlayerState.buffering,
              onTogglePlayback: _togglePlayback,
              onSeek: ready && _player.duration != null ? _skip : null,
              playbackRate: _player.playbackRate,
              availableRates: _player.availableRates,
              onChangeRate: (rate) =>
                  _runControl(() => _player.setPlaybackRate(rate)),
            ),
      controls: _buildControls(),
      action: _buildCheckButton(),
      transcript: (context, scrollable) => YoutubePracticeTranscript(
        range: _confirmedRange,
        sentences: _transcript?.sentences,
        subtitleMenu: playerError == null ? _subtitleMenu : null,
        subtitleStatus: playerError == null ? _buildSubtitleStatus() : null,
        subtitleSource: playerError == null ? _buildSubtitleSource() : null,
        activeSentence: _activeSentence,
        practice: _practice,
        scrollable: scrollable,
        hasPlayerError: playerError != null,
        waitingForVideo: _range == null,
        onLookup: (sentence) =>
            lookupYoutubeSubtitle(context, widget.videoId, sentence),
      ),
    );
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

  Widget _buildPlayer() {
    if (_player.error case final error?) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('$error Bạn có thể mở link trực tiếp trên YouTube.'),
        ),
      );
    }
    return Column(children: [
      Expanded(child: _playerView),
      SizedBox(
        height: 4,
        child: _player.state == PlayerState.buffering
            ? const LinearProgressIndicator(semanticsLabel: 'Đang tải video')
            : null,
      ),
    ]);
  }

  Widget _buildControls() {
    final range = _range;
    final duration = _player.duration;
    if (_player.error != null) {
      return const Text('Bấm Đổi video để mở video khác.');
    }
    if (range == null || duration == null) {
      return const Text(
          'Bấm Phát để YouTube tải thời lượng và hiện thanh chọn đoạn.');
    }
    final confirmed = _confirmedRange;
    if (confirmed != null && !_choosingRange) {
      return YoutubePracticeClip(
        range: confirmed,
        position: _position,
        practice: _practice,
        onEdit: () => setState(() => _choosingRange = true),
      );
    }
    return YoutubePracticeRangePicker(
      duration: duration,
      range: range,
      onChangeStart: _startRangeEdit,
      onChanged: _updateRange,
      onChangeEnd: () => _editingRange = false,
      onConfirm: _confirmRange,
    );
  }

  Widget _buildCheckButton() => FilledButton.icon(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          textStyle: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        onPressed: _canCheck && !_openingCheck ? _showCheck : null,
        icon: const Icon(Icons.mic),
        label: const Text('Kiểm tra phát âm'),
      );
}
