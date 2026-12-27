import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'youtube_practice_range.dart';

class YoutubeCheckException implements Exception {
  const YoutubeCheckException(this.message);

  final String message;
}

/// How loud 16-bit [pcm] is, from 0 (silence) to 1 (a voice close to the mic).
double microphoneLevel(Uint8List pcm) {
  final samples = pcm.length ~/ 2;
  if (samples == 0) return 0;
  final data = ByteData.sublistView(pcm);
  var sum = 0.0;
  for (var i = 0; i < samples; i++) {
    final sample = data.getInt16(i * 2, Endian.little) / 32768;
    sum += sample * sample;
  }
  if (sum == 0) return 0;
  final decibels = 10 * log(sum / samples) / ln10;
  return ((decibels + 50) / 40).clamp(0.0, 1.0);
}

class YoutubeCheckTake {
  YoutubeCheckTake(this.range);

  static const sampleRate = 16000;
  static const _startupTimeout = Duration(seconds: 15);
  static const _maxPcmBytes = sampleRate * 2 * (maxYoutubePracticeSeconds + 45);

  final PracticeRange range;
  final _end = Completer<String?>();
  Timer? _deadline;
  bool _started = false;

  Future<Uint8List> record({
    required Future<Stream<Uint8List>> Function() startMic,
    required Future<void> Function() stopMic,
    required Future<void> Function() playClip,
  }) async {
    final pcm = BytesBuilder();
    final input = await startMic();
    StreamSubscription<Uint8List>? subscription;
    try {
      subscription = input.listen((bytes) {
        if (_end.isCompleted) return;
        if (pcm.length + bytes.length > _maxPcmBytes) {
          finish('Bản thu vượt quá thời gian cho phép. Hãy thử lại.');
          return;
        }
        pcm.add(bytes);
      }, onError: (Object error) {
        finish('Micro bị gián đoạn. Hãy thử lại.');
      }, onDone: () {
        finish('Micro dừng trước khi hết đoạn kiểm tra. Hãy thử lại.');
      });
      if (!_end.isCompleted) {
        _deadline = Timer(_startupTimeout,
            () => finish('Video chưa bắt đầu phát. Hãy thử lại.'));
        await Future.any<void>([
          playClip().then((_) => _end.future),
          _end.future,
        ]);
      }
      final error = await _end.future;
      if (error != null) throw YoutubeCheckException(error);
    } finally {
      _deadline?.cancel();
      try {
        await stopMic();
      } finally {
        await subscription?.cancel();
      }
    }
    if (pcm.isEmpty) {
      throw const YoutubeCheckException('Bản thu rỗng. Hãy thử lại.');
    }
    return _wav(pcm.takeBytes());
  }

  void onPosition(double seconds,
      {required bool playing, required double rate}) {
    if (!playing) return;
    onPlaying(rate);
    if (_started && seconds >= range.end) finish();
  }

  void onPlaying(double rate) {
    if (_deadline == null || _end.isCompleted) return;
    if (rate != 1) {
      finish('Video kiểm tra cần phát ở 1×. Hãy thử lại.');
      return;
    }
    if (!_started) {
      _started = true;
      _deadline?.cancel();
      _deadline = Timer(
          Duration(seconds: (range.end - range.start).ceil() + 30),
          () => finish('Video bị gián đoạn trước khi hết đoạn luyện.'));
    }
  }

  void onEnded() {
    if (_started) finish();
  }

  void finish([String? error]) {
    if (!_end.isCompleted) _end.complete(error);
  }

  static Uint8List _wav(Uint8List pcm) {
    final bytes = Uint8List(44 + pcm.length);
    final header = ByteData.sublistView(bytes);
    bytes.setRange(0, 4, 'RIFF'.codeUnits);
    header.setUint32(4, bytes.length - 8, Endian.little);
    bytes.setRange(8, 16, 'WAVEfmt '.codeUnits);
    header.setUint32(16, 16, Endian.little);
    header.setUint16(20, 1, Endian.little);
    header.setUint16(22, 1, Endian.little);
    header.setUint32(24, sampleRate, Endian.little);
    header.setUint32(28, sampleRate * 2, Endian.little);
    header.setUint16(32, 2, Endian.little);
    header.setUint16(34, 16, Endian.little);
    bytes.setRange(36, 40, 'data'.codeUnits);
    header.setUint32(40, pcm.length, Endian.little);
    bytes.setRange(44, bytes.length, pcm);
    return bytes;
  }
}
