import 'dart:async';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart' show AudioPlayer, BytesSource;
import 'package:flutter/material.dart';
import 'package:record/record.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'youtube_check_take.dart';
import 'youtube_practice_player.dart';
import 'youtube_practice_range.dart';

class YoutubeCheckDialog extends StatefulWidget {
  const YoutubeCheckDialog({
    super.key,
    required this.videoId,
    required this.range,
  });

  final String videoId;
  final PracticeRange range;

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
    if (_take != null || _listening) return;
    final take = YoutubeCheckTake(widget.range);
    setState(() {
      _recording = null;
      _error = null;
      _openingMic = true;
      _take = take;
    });
    _recordingTask = _capture(take);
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
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(working ? 'Hủy' : 'Đóng'),
        ),
        if (!working && _recording != null)
          OutlinedButton(
            onPressed: _listening ? null : _listenBack,
            child: Text(_listening ? 'Đang nghe…' : 'Nghe lại'),
          ),
        if (!working)
          FilledButton(
            onPressed: ready && !_listening ? _start : null,
            child: Text(_recording == null ? 'Bắt đầu thu' : 'Thu lại'),
          ),
      ],
    );
  }
}
