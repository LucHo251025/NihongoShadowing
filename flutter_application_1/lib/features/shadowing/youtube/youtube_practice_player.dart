import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import 'youtube_practice_range.dart';

class YoutubePracticePlayer extends ChangeNotifier {
  YoutubePracticePlayer({bool assessment = false}) {
    controller = YoutubePlayerController(
      params: assessment
          ? const YoutubePlayerParams(
              showControls: false, enableKeyboard: false)
          : const YoutubePlayerParams(
              showControls: true, showFullscreenButton: true),
      onWebResourceError: (error) {
        if (isFatalWebError(error,
            playerReady: _state != PlayerState.unknown)) {
          _setError('Không tải được player YouTube.');
        }
      },
    );
  }

  /// Once the player works, a failed ad, image or tracker request must not
  /// replace it with an error.
  @visibleForTesting
  static bool isFatalWebError(
    YoutubeWebResourceError error, {
    required bool playerReady,
  }) =>
      !playerReady || (error.isForMainFrame ?? true);

  static const _durationRetryInterval = Duration(seconds: 1);

  late final YoutubePlayerController controller;
  StreamSubscription<YoutubePlayerValue>? _playerEvents;
  StreamSubscription<YoutubeVideoState>? _positions;
  DateTime? _lastDurationCheck;
  bool _readingDuration = false;
  bool _requestedCuedRates = false;
  bool _requestedPlayingRates = false;
  bool _disposed = false;
  PlayerState _state = PlayerState.unknown;
  double _playbackRate = 1;
  List<double> _availableRates = const [];
  double? _duration;
  String? _error;

  PlayerState get state => _state;
  double get playbackRate => _playbackRate;
  List<double> get availableRates => _availableRates;
  double? get duration => _duration;
  String? get error => _error;
  String get title => controller.value.metaData.title.trim();
  String get author => controller.value.metaData.author.trim();
  Future<double> get currentTime => controller.currentTime;

  bool get _active => !_disposed && _error == null;

  void open(
    String videoId, {
    required void Function(double position, {required bool playing}) onPosition,
    required VoidCallback onEnded,
    PracticeRange? initialRange,
  }) {
    _playerEvents = controller.listen((value) {
      _onPlayerState(value);
      if (_active && value.playerState == PlayerState.ended) onEnded();
    });
    _positions = controller.videoStateStream.listen((value) {
      if (!_active) return;
      final playing = controller.value.playerState == PlayerState.playing;
      if (playing && _duration == null) unawaited(_readDuration());
      onPosition(
        value.position.inMilliseconds / Duration.millisecondsPerSecond,
        playing: playing,
      );
    });
    unawaited(_cue(videoId, initialRange));
  }

  Future<void> seek(double seconds) {
    if (kIsWeb) {
      // The iframe bridge can decode one JSON argument per player call.
      return controller.webViewController
          .runJavaScript('player.seekTo($seconds)');
    }
    return controller.seekTo(seconds: seconds, allowSeekAhead: true);
  }

  Future<void> play() => controller.playVideo();

  Future<void> pause() => controller.pauseVideo();

  Future<void> setPlaybackRate(double rate) => controller.setPlaybackRate(rate);

  void reportControlError() => _setError('Không điều khiển được video.');

  Future<void> _cue(String videoId, PracticeRange? range) async {
    try {
      await controller.cueVideoById(
        videoId: videoId,
        startSeconds: range?.start,
        endSeconds: range?.end,
      );
    } catch (_) {
      _setError('Không mở được video YouTube.');
    }
  }

  void _onPlayerState(YoutubePlayerValue value) {
    if (!_active) return;
    if (value.hasError) {
      final message = switch (value.error) {
        YoutubeError.notEmbeddable ||
        YoutubeError.sameAsNotEmbeddable ||
        YoutubeError.sameAsNotEmbeddable2 =>
          'Chủ sở hữu video không cho phép phát nhúng.',
        YoutubeError.videoNotFound ||
        YoutubeError.cannotFindVideo =>
          'Không tìm thấy video hoặc video đang ở chế độ riêng tư.',
        _ => 'YouTube không phát được video này.',
      };
      _setError(message);
      return;
    }

    final state = value.playerState;
    if (state == PlayerState.cued || state == PlayerState.playing) {
      unawaited(_readDuration());
      unawaited(_readAvailableRates(playing: state == PlayerState.playing));
    }
    if (_state != state || _playbackRate != value.playbackRate) {
      _state = state;
      _playbackRate = value.playbackRate;
      notifyListeners();
    }
  }

  Future<void> _readAvailableRates({required bool playing}) async {
    if (_requestedPlayingRates || (!playing && _requestedCuedRates)) return;
    if (playing) {
      _requestedPlayingRates = true;
    } else {
      _requestedCuedRates = true;
    }
    try {
      final rates = await controller.availablePlaybackRates;
      if (!_active || rates.isEmpty) return;
      if (playing || !_requestedPlayingRates || _availableRates.isEmpty) {
        final ordered = rates.toSet().toList()..sort();
        if (listEquals(ordered, _availableRates)) return;
        _availableRates = List.unmodifiable(ordered);
        notifyListeners();
      }
    } catch (_) {
      // The player may not provide rates until playback begins.
    }
  }

  Future<void> _readDuration() async {
    if (!_active || _duration != null || _readingDuration) return;
    final now = DateTime.now();
    final lastCheck = _lastDurationCheck;
    if (lastCheck != null &&
        now.difference(lastCheck) < _durationRetryInterval) {
      return;
    }
    _lastDurationCheck = now;
    _readingDuration = true;
    try {
      // Metadata can still contain the zero reported at cue time.
      final duration = await controller.duration;
      if (!_active || !duration.isFinite || duration <= 0) return;
      _duration = duration;
      notifyListeners();
    } catch (_) {
      // Retry on the next playback update after the cooldown.
    } finally {
      _readingDuration = false;
    }
  }

  void _setError(String message) {
    if (!_active) return;
    _error = message;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_positions?.cancel());
    unawaited(_playerEvents?.cancel());
    unawaited(controller.close());
    super.dispose();
  }
}
