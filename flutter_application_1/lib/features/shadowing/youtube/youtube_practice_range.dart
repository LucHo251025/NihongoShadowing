typedef PracticeRange = ({double start, double end});

const maxYoutubePracticeSeconds = 10 * Duration.secondsPerMinute;

bool isValidYoutubePracticeRange(PracticeRange range, double duration) =>
    range.start >= 0 &&
    range.end > range.start &&
    range.end <= duration &&
    range.end <= range.start + maxYoutubePracticeSeconds;

String formatPracticeTime(double seconds) {
  final time = Duration(seconds: seconds.round());
  final minutes = time.inMinutes.toString().padLeft(2, '0');
  final remainingSeconds = time.inSeconds
      .remainder(Duration.secondsPerMinute)
      .toString()
      .padLeft(2, '0');
  return '$minutes:$remainingSeconds';
}

String formatPracticeRange(PracticeRange range) =>
    '${formatPracticeTime(range.start)}–${formatPracticeTime(range.end)}';
