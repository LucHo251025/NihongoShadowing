import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart' show AudioPlayer, BytesSource;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:record/record.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'youtube_check_api.dart';
import 'youtube_check_marks.dart';
import 'youtube_check_take.dart';
import 'youtube_practice_player.dart';
import 'youtube_practice_range.dart';

class YoutubeCheckDialog extends StatefulWidget {
  const YoutubeCheckDialog({
    super.key,
    required this.videoId,
    required this.range,
    required this.referenceText,
    required this.transcriptVersion,
    required this.title,
    this.historyUser,
  });

  final String videoId;
  final PracticeRange range;
  final String? referenceText;
  final ({String id, int revision})? transcriptVersion;
  final String title;
  final User? historyUser;

  @override
  State<YoutubeCheckDialog> createState() => _YoutubeCheckDialogState();
}

class _YoutubeCheckDialogState extends State<YoutubeCheckDialog> {
  final _video = YoutubePracticePlayer(assessment: true);
  final _recorder = AudioRecorder();
  final _audio = AudioPlayer();
  late final StreamSubscription<void> _audioEnded;
  YoutubeCheckTake? _take;
  Future<void>? _recordingTask;
  Uint8List? _recording;
  String? _error;
  bool _openingMic = false;
  bool _listening = false;
  http.Client? _scoringClient;
  YoutubeCheckResult? _result;

  @override
  void initState() {
    super.initState();
    _video
      ..addListener(_onVideoChanged)
      ..open(
        widget.videoId,
        onPosition: (position, {required playing}) => _take?.onPosition(
          position,
          playing: playing,
          rate: _video.playbackRate,
        ),
        onEnded: () => _take?.onEnded(),
      );
    _audioEnded = _audio.onPlayerComplete.listen((_) {
      if (mounted) setState(() => _listening = false);
    });
  }

  void _onVideoChanged() {
    final error = _video.error;
    if (error != null) _take?.finish(error);
    if (_video.state == PlayerState.playing) {
      _take?.onPlaying(_video.playbackRate);
    }
    setState(() {});
  }

  void _start() {
    if (_take != null || _listening || _scoringClient != null) return;
    final take = YoutubeCheckTake(widget.range);
    setState(() {
      _recording = null;
      _error = null;
      _result = null;
      _openingMic = true;
      _take = take;
    });
    _recordingTask = _capture(take);
  }

  Future<void> _scoreRecording() async {
    final recording = _recording;
    final reference = widget.referenceText;
    if (recording == null || reference == null || _scoringClient != null)
      return;
    final client = http.Client();
    setState(() {
      _scoringClient = client;
      _result = null;
    });
    YoutubeCheckResult result;
    try {
      final user = widget.historyUser;
      final token = await user?.getIdToken();
      if (!mounted) return;
      if (user != null &&
          (token == null ||
              FirebaseAuth.instance.currentUser?.uid != user.uid)) {
        throw const YoutubeCheckException('Hãy đăng nhập lại để lưu lịch sử.');
      }
      final random = Random.secure();
      result = await scoreYoutubeCheck(
        client,
        recording: recording,
        videoId: widget.videoId,
        range: widget.range,
        referenceText: reference,
        transcriptVersion: widget.transcriptVersion,
        history: token == null
            ? null
            : (
                id: List.generate(
                    16,
                    (_) => random
                        .nextInt(256)
                        .toRadixString(16)
                        .padLeft(2, '0')).join(),
                token: token,
                title: widget.title,
              ),
      );
    } catch (error) {
      result = (
        score: null,
        recognized: null,
        marks: null,
        error: error is YoutubeCheckException
            ? error.message
            : 'Chưa chấm được. Hãy kiểm tra kết nối và thử lại.',
      );
    } finally {
      if (mounted) client.close();
    }
    if (!mounted) return;
    setState(() {
      _scoringClient = null;
      _result = result;
    });
  }

  Future<void> _capture(YoutubeCheckTake take) async {
    try {
      _recording = await take.record(
        startMic: () async {
          if (!await _recorder.hasPermission()) {
            throw const YoutubeCheckException('Hãy cấp quyền micro để thu âm.');
          }
          if (!mounted) {
            throw const YoutubeCheckException('Đã đóng màn kiểm tra.');
          }
          return _recorder.startStream(const RecordConfig(
            encoder: AudioEncoder.pcm16bits,
            sampleRate: YoutubeCheckTake.sampleRate,
            numChannels: 1,
            echoCancel: true,
          ));
        },
        stopMic: _recorder.stop,
        playClip: () {
          setState(() => _openingMic = false);
          // Loading a new clip resets YouTube's playback rate to 1×.
          return _video.controller.loadVideoById(
            videoId: widget.videoId,
            startSeconds: widget.range.start,
            endSeconds: widget.range.end,
          );
        },
      );
    } catch (error) {
      _error = error is YoutubeCheckException
          ? error.message
          : 'Không hoàn thành được bản thu. Hãy thử lại.';
    } finally {
      if (mounted) {
        try {
          await _video.pause().timeout(const Duration(seconds: 2));
        } catch (_) {
          _recording = null;
          _error ??= 'Không điều khiển được video. Hãy thử lại.';
        }
      }
      if (mounted) setState(() => _take = null);
    }
  }

  Future<void> _listenBack() async {
    final recording = _recording;
    if (recording == null || _listening) return;
    setState(() {
      _listening = true;
      _error = null;
    });
    try {
      await _audio.play(BytesSource(recording, mimeType: 'audio/wav'));
    } catch (_) {
      if (mounted) {
        setState(() {
          _listening = false;
          _error = 'Không nghe lại được bản thu. Hãy thử lại.';
        });
      }
    }
  }

  @override
  void dispose() {
    _scoringClient?.close();
    _take?.finish('Đã đóng màn kiểm tra.');
    _video.removeListener(_onVideoChanged);
    _video.dispose();
    unawaited(_audioEnded.cancel());
    unawaited(_audio.dispose());
    final pending = _recordingTask ?? Future<void>.value();
    unawaited(pending.whenComplete(_recorder.dispose));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final working = _take != null;
    final scoring = _scoringClient != null;
    final result = _result;
    final error = _error ?? _video.error;
    final ready = _video.error == null && _video.state != PlayerState.unknown;
    return AlertDialog(
      title: const Text('Kiểm tra Shadowing'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              IgnorePointer(
                  child: YoutubePlayer(controller: _video.controller)),
              const SizedBox(height: 12),
              Text(
                  'Đoạn ${formatPracticeRange(widget.range, precise: true)} · Một lượt ở 1×'),
              const SizedBox(height: 8),
              Text(working
                  ? (_openingMic ? 'Đang mở micro…' : 'Đang thu âm…')
                  : _recording != null
                      ? 'Đã thu xong. Bạn có thể nghe lại hoặc thu lại.'
                      : 'Dùng tai nghe để giảm tiếng video lọt vào micro.'),
              if (error != null)
                Text(error,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              if (!working && _recording != null) ...[
                const SizedBox(height: 8),
                Text(
                    'Mức khớp lời đọc: ${result?.score == null ? '—' : '${result!.score}/100'}'),
                if (result?.marks case final marks?) ...[
                  const SizedBox(height: 8),
                  YoutubeCheckMarksView(marks: marks),
                ] else if (result?.recognized case final recognized?)
                  Text('Lời nhận dạng: $recognized'),
                if (result?.error case final scoringError?) Text(scoringError),
                if (widget.referenceText == null)
                  const Text('Chọn đoạn bao trọn các câu phụ đề để chấm.'),
              ],
            ],
          ),
        ),
      ),
      actions: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(working ? 'Hủy' : 'Đóng'),
            ),
            if (!working && _recording != null)
              OutlinedButton(
                onPressed: _listening ? null : _listenBack,
                child: Text(_listening ? 'Đang nghe…' : 'Nghe lại'),
              ),
            if (!working && _recording != null && widget.referenceText != null)
              OutlinedButton(
                onPressed: scoring ? null : _scoreRecording,
                child: Text(scoring
                    ? 'Đang chấm…'
                    : result?.error != null
                        ? 'Thử chấm lại'
                        : 'Chấm bài'),
              ),
            if (!working)
              FilledButton(
                onPressed: ready && !_listening && !scoring ? _start : null,
                child: Text(_recording == null ? 'Bắt đầu thu' : 'Thu lại'),
              ),
          ],
        ),
      ],
    );
  }
}
