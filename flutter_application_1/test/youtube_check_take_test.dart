import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_application_1/features/shadowing/youtube/youtube_check_take.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const range = (start: 12.0, end: 16.0);

  test('starts mic before playing once and stops at the clip end', () async {
    final take = YoutubeCheckTake(range);
    final mic = StreamController<Uint8List>();
    final calls = <String>[];
    final recording = take.record(
      startMic: () async {
        calls.add('mic start');
        return mic.stream;
      },
      playClip: () async => calls.add('play segment'),
      stopMic: () async {
        calls.add('mic stop');
        await mic.close();
      },
    );
    await Future<void>.delayed(Duration.zero);
    mic.add(Uint8List.fromList([1, 0, 2, 0]));
    await Future<void>.delayed(Duration.zero);
    take.onPosition(16, playing: false, rate: 1);
    expect(calls, ['mic start', 'play segment']);
    take.onPosition(12, playing: true, rate: 1);
    take.onPosition(16, playing: true, rate: 1);
    take.onEnded();
    final wav = await recording;
    expect(calls, ['mic start', 'play segment', 'mic stop']);
    expect(String.fromCharCodes(wav.take(4)), 'RIFF');
    expect(wav.sublist(44), [1, 0, 2, 0]);
  });

  test('does not play without mic permission', () async {
    final take = YoutubeCheckTake(range);
    await expectLater(
      take.record(
        startMic: () async => throw const YoutubeCheckException('Từ chối mic'),
        playClip: () async => fail('video started without permission'),
        stopMic: () async => fail('mic was not started'),
      ),
      throwsA(isA<YoutubeCheckException>()),
    );
  });

  test('cancelling while the player command is pending releases the mic',
      () async {
    final take = YoutubeCheckTake(range);
    final mic = StreamController<Uint8List>();
    final playerCommand = Completer<void>();
    var micStopped = false;
    final recording = take.record(
      startMic: () async => mic.stream,
      playClip: () => playerCommand.future,
      stopMic: () async {
        micStopped = true;
        await mic.close();
      },
    );
    final result =
        expectLater(recording, throwsA(isA<YoutubeCheckException>()));
    await Future<void>.delayed(Duration.zero);
    take.finish('Đã hủy.');
    await result;
    expect(micStopped, isTrue);
  });
}
