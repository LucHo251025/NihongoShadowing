import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/shadowing_model.dart';
import 'youtube_practice_range.dart';

class YoutubePracticeController extends ChangeNotifier {
  YoutubePracticeController({
    required Future<void> Function(double) seek,
    required Future<double> Function() readPosition,
    required Future<void> Function() play,
    required Future<void> Function() pause,
    required VoidCallback onPlaybackError,
    required Duration restDuration,
  })  : _seek = seek,
        _readPosition = readPosition,
        _play = play,
        _pause = pause,
        _onPlaybackError = onPlaybackError,
        _restDuration = restDuration;

  final Future<void> Function(double) _seek;
  final Future<double> Function() _readPosition;
  final Future<void> Function() _play;
  final Future<void> Function() _pause;
  final VoidCallback _onPlaybackError;
  Duration _restDuration;

  Future<void> _commands = Future.value();
  Timer? _restTimer;
  int _generation = 0;
  bool _disposed = false;
  bool _tracking = false;
  bool _reachedStart = false;
  bool _loop = false;
  bool _restBetweenLoops = false;
  bool _resting = false;
  int? _repeatLimit;
  int _completedPlays = 0;
  PracticeRange? _range;
  ShadowingSentenceModel? _sentence;

  bool get loop => _loop;
  bool get restBetweenLoops => _restBetweenLoops;
  bool get resting => _resting;
  bool get hasSelection => _range != null;
  Duration get restDuration => _restDuration;
  int? get repeatLimit => _repeatLimit;
  ShadowingSentenceModel? get sentence => _sentence;

  bool get _repeatingSentence => _loop && _sentence != null;
  double get _start => _sentence?.startTime ?? _range!.start;
  double get _end => _repeatingSentence ? _sentence!.endTime : _range!.end;

  void setLoop(bool enabled) {
    _loop = enabled;
    if (!enabled && _resting) {
      stopPlayback();
      return;
    }
    notifyListeners();
  }

  void setRestBetweenLoops(bool enabled) {
    _restBetweenLoops = enabled;
    if (!enabled && _resting) {
      _startPlayback();
      return;
    }
    notifyListeners();
  }

  void setRestDuration(Duration duration) {
    if (_restDuration == duration) return;
    _restDuration = duration;
    notifyListeners();
  }

  void setRepeatLimit(int? limit) {
    _repeatLimit = limit;
    if (_resting && _repeatLimitReached) {
      stopPlayback();
      return;
    }
    notifyListeners();
  }

  bool get _repeatLimitReached {
    final limit = _repeatLimit;
    return limit != null && _completedPlays >= limit;
  }

  void playRange(PracticeRange range) {
    _range = range;
    _sentence = null;
    _startPlayback();
  }

  void playSentence(ShadowingSentenceModel sentence, PracticeRange range) {
    _range = range;
    _sentence = sentence;
    _completedPlays = 0;
    _startPlayback();
  }

  void skip(
    Duration offset, {
    required double duration,
    required VoidCallback onError,
  }) {
    cancel();
    final generation = _generation;
    _enqueue(generation, () async {
      final position = await _readPosition();
      if (!_isCurrent(generation)) return;
      final seconds = offset.inMilliseconds / Duration.millisecondsPerSecond;
      await _seek((position + seconds).clamp(0.0, duration).toDouble());
    }, onError: onError);
  }

  void onPosition(double position, {required bool playing}) {
    if (!_tracking || !playing) return;

    // The first updates after a seek can still describe the previous position.
    if (!_reachedStart) {
      _reachedStart = position >= _start && position < _end;
      return;
    }
    if (position >= _end) _finishPlayback();
  }

  void onVideoEnded() {
    if (_tracking && _reachedStart) _finishPlayback();
  }

  void cancel() {
    _invalidatePlayback();
    _sentence = null;
    _range = null;
    notifyListeners();
  }

  void _startPlayback() {
    _invalidatePlayback();
    final generation = _generation;
    final start = _start;
    notifyListeners();

    _enqueue(generation, () async {
      await _seek(start);
      if (!_isCurrent(generation)) return;
      _tracking = true;
      await _play();
    });
  }

  void _finishPlayback() {
    if (!_repeatingSentence) {
      stopPlayback();
      return;
    }
    _completedPlays++;
    if (_repeatLimitReached) {
      stopPlayback();
      return;
    }
    if (!_restBetweenLoops) {
      _startPlayback();
      return;
    }

    _tracking = false;
    _resting = true;
    final generation = _generation;
    notifyListeners();
    _enqueue(generation, () async {
      await _pause();
      if (_isCurrent(generation)) {
        _restTimer = Timer(restDuration, _startPlayback);
      }
    });
  }

  Future<void> stopPlayback({VoidCallback? onError}) {
    cancel();
    _enqueue(_generation, _pause, onError: onError);
    return _commands;
  }

  void _enqueue(
    int generation,
    Future<void> Function() command, {
    VoidCallback? onError,
  }) {
    _commands = _commands.then((_) async {
      if (!_isCurrent(generation)) return;
      try {
        await command();
      } catch (_) {
        if (!_isCurrent(generation)) return;
        cancel();
        (onError ?? _onPlaybackError)();
      }
    });
  }

  bool _isCurrent(int generation) => !_disposed && generation == _generation;

  void _invalidatePlayback() {
    _generation++;
    _restTimer?.cancel();
    _restTimer = null;
    _tracking = false;
    _reachedStart = false;
    _resting = false;
  }

  @override
  void dispose() {
    _disposed = true;
    _invalidatePlayback();
    super.dispose();
  }
}
