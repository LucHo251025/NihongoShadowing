typedef PracticeRange = ({double start, double end});

const maxYoutubePracticeSeconds = 10 * Duration.secondsPerMinute;

bool isValidYoutubePracticeRange(PracticeRange range, double duration) =>
    range.start >= 0 &&
    range.end > range.start &&
    range.end <= duration &&
    range.end <= range.start + maxYoutubePracticeSeconds;

String formatPracticeTime(double seconds, {bool precise = false}) {
  final time = precise
      ? Duration(
          milliseconds: (seconds * Duration.millisecondsPerSecond).round())
      : Duration(seconds: seconds.round());
  final minutes = time.inMinutes.toString().padLeft(2, '0');
  final remainingSeconds = time.inSeconds
      .remainder(Duration.secondsPerMinute)
      .toString()
      .padLeft(2, '0');
  final milliseconds =
      time.inMilliseconds.remainder(Duration.millisecondsPerSecond);
  final fraction =
      milliseconds == 0 ? '' : '.${milliseconds.toString().padLeft(3, '0')}';
  return '$minutes:$remainingSeconds$fraction';
}

String formatPracticeRange(PracticeRange range, {bool precise = false}) =>
    '${formatPracticeTime(range.start, precise: precise)}–'
    '${formatPracticeTime(range.end, precise: precise)}';
