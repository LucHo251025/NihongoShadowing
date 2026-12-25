import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_player.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

YoutubeWebResourceError _error({bool? mainFrame}) => YoutubeWebResourceError(
      errorCode: -2,
      description: 'failed',
      isForMainFrame: mainFrame,
    );

void main() {
  bool fatal(bool? mainFrame, {required bool ready}) =>
      YoutubePracticePlayer.isFatalWebError(
        _error(mainFrame: mainFrame),
        playerReady: ready,
      );

  test('a failed sub-resource does not stop a working player', () {
    expect(fatal(false, ready: true), isFalse);
  });

  test('page failures and failures before the player is ready are reported', () {
    expect(fatal(true, ready: true), isTrue);
    expect(fatal(null, ready: true), isTrue);
    expect(fatal(false, ready: false), isTrue);
  });
}
