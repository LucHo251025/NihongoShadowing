import 'package:flutter/material.dart';

import 'youtube_demo_lesson.dart';
import 'youtube_practice_range.dart';
import 'youtube_practice_screen.dart';

class YoutubePracticeLibrary extends StatefulWidget {
  const YoutubePracticeLibrary({
    super.key,
    required this.selected,
    required this.homeBuilder,
  });

  final bool selected;
  final Widget Function(Widget? youtubeContent) homeBuilder;

  @override
  State<YoutubePracticeLibrary> createState() => _YoutubePracticeLibraryState();
}

class _YoutubePracticeLibraryState extends State<YoutubePracticeLibrary> {
  late Future<YoutubeDemoLesson> _demo = YoutubeDemoLesson.load();
  final _recent = <YoutubePracticeHistoryEntry>[];
  ({String videoId, PracticeRange? range})? _activeVideo;
  String? _lastOpenedVideoId;

  void _openVideo(String videoId, {PracticeRange? range}) {
    setState(() {
      _activeVideo = (videoId: videoId, range: range);
      _lastOpenedVideoId = videoId;
    });
  }

  void _saveRange(String videoId, String title, PracticeRange range) {
    final entry = YoutubePracticeHistoryEntry(videoId, title, range);
    setState(() {
      _recent.removeWhere((recent) => recent.clipKey == entry.clipKey);
      _recent.insert(0, entry);
    });
  }

  @override
  Widget build(BuildContext context) {
    final active = _activeVideo;
    if (active != null) {
      return YoutubePracticeScreen(
        videoId: active.videoId,
        demoLesson: _demo,
        initialRange: active.range,
        onBack: () => setState(() => _activeVideo = null),
        onRangeConfirmed: _saveRange,
      );
    }

    return widget.homeBuilder(widget.selected ? _buildHistory() : null);
  }

  Widget _buildHistory() {
    return FutureBuilder<YoutubeDemoLesson>(
      future: _demo,
      builder: (context, snapshot) {
        final theme = Theme.of(context);
        final demo = snapshot.data;
        final history = [
          ..._recent,
          if (demo != null)
            for (final entry in demo.history)
              if (!_recent.any((recent) => recent.clipKey == entry.clipKey))
                entry,
        ];

        return Material(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                YoutubeVideoForm(
                  initialVideoId: _lastOpenedVideoId,
                  demoVideoId: demo?.videoId,
                  onOpen: _openVideo,
                ),
                if (snapshot.connectionState == ConnectionState.done &&
                    snapshot.hasError)
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Không tải được dữ liệu video mẫu.'),
                      TextButton(
                        onPressed: () => setState(() {
                          _demo = YoutubeDemoLesson.load();
                        }),
                        child: const Text('Thử tải lại'),
                      ),
                    ],
                  ),
                const SizedBox(height: 24),
                Text('Lịch sử', style: theme.textTheme.titleLarge),
                const SizedBox(height: 12),
                for (final entry in history)
                  _HistoryTile(
                      entry: entry,
                      onOpen: () =>
                          _openVideo(entry.videoId, range: entry.range)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class YoutubePracticeTabChip extends StatelessWidget {
  const YoutubePracticeTabChip({
    super.key,
    required this.selected,
    required this.accentColor,
    required this.surfaceColor,
    required this.onSelected,
  });

  final bool selected;
  final Color accentColor;
  final Color surfaceColor;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : accentColor;
    return ChoiceChip(
      avatar: Icon(Icons.ondemand_video_rounded, color: color),
      label: Text('YouTube', style: TextStyle(color: color)),
      selected: selected,
      selectedColor: accentColor,
      showCheckmark: false,
      backgroundColor: surfaceColor,
      shape: const StadiumBorder(),
      onSelected: onSelected,
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.entry, required this.onOpen});

  final YoutubePracticeHistoryEntry entry;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final duration =
        Duration(seconds: (entry.range.end - entry.range.start).round());
    final minutes = duration.inMinutes;
    final length =
        minutes == 0 ? '${duration.inSeconds} giây' : '$minutes phút';
    final status =
        entry.score == null ? 'Đang luyện' : 'Đánh giá ${entry.score}/100';
    final radius = BorderRadius.circular(12);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: radius,
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(
                width: 112,
                height: 63,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: radius,
                ),
                child: const Icon(Icons.ondemand_video_outlined),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(entry.title, style: theme.textTheme.titleSmall),
                    const SizedBox(height: 4),
                    Text('Đoạn luyện ${formatPracticeRange(entry.range)}'),
                    Text('$length · $status${entry.sample ? ' · Mẫu' : ''}',
                        style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
