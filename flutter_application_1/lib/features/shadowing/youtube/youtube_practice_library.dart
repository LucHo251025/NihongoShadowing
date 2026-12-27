import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'youtube_demo_lesson.dart';
import 'youtube_history_api.dart';
import 'youtube_notebook.dart';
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
  final _saved = <YoutubePracticeHistoryEntry>[];
  late final StreamSubscription<User?> _authChanges;
  User? _historyUser;
  bool _loadingHistory = false;
  bool _historyError = false;
  int? _nextOffset;
  int _historyRequest = 0;
  ({String videoId, YoutubePracticeHistoryEntry? entry})? _activeVideo;
  String? _lastOpenedVideoId;

  @override
  void initState() {
    super.initState();
    _historyUser = FirebaseAuth.instance.currentUser;
    _authChanges = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (_historyUser?.uid == user?.uid) return;
      setState(() {
        _historyUser = user;
        _activeVideo = null;
        _lastOpenedVideoId = null;
        _recent.clear();
        _saved.clear();
        _historyRequest++;
        _loadingHistory = false;
        _historyError = false;
        _nextOffset = null;
      });
      if (widget.selected) unawaited(_loadHistory());
    });
    if (widget.selected) unawaited(_loadHistory());
  }

  @override
  void didUpdateWidget(covariant YoutubePracticeLibrary oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selected && !oldWidget.selected) unawaited(_loadHistory());
  }

  @override
  void dispose() {
    unawaited(_authChanges.cancel());
    super.dispose();
  }

  Future<void> _loadHistory({int offset = 0}) async {
    final user = _historyUser;
    if (user == null) return;
    final request = ++_historyRequest;
    setState(() {
      _loadingHistory = true;
      _historyError = false;
    });
    try {
      final token = await user.getIdToken();
      if (token == null) throw StateError('Missing Firebase ID token');
      if (!mounted || request != _historyRequest) return;
      final page = await loadYoutubeHistory(token: token, offset: offset);
      if (!mounted || request != _historyRequest) return;
      setState(() {
        if (offset == 0) _saved.clear();
        _saved.addAll(page.entries);
        _nextOffset = page.nextOffset;
        _loadingHistory = false;
      });
    } catch (_) {
      if (!mounted || request != _historyRequest) return;
      setState(() {
        _loadingHistory = false;
        _historyError = true;
      });
    }
  }

  void _openVideo(String videoId, {YoutubePracticeHistoryEntry? entry}) {
    setState(() {
      _activeVideo = (videoId: videoId, entry: entry);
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
      return SafeArea(
        // The player and controls fill the view, so keep them above the bar.
        top: false,
        child: YoutubePracticeScreen(
          videoId: active.videoId,
          demoLesson: _demo,
          initialHistory: active.entry,
          historyUser: _historyUser,
          onBack: () {
            setState(() => _activeVideo = null);
            unawaited(_loadHistory());
          },
          onRangeConfirmed: _saveRange,
        ),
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
        final clips = _saved.map((entry) => entry.clipKey).toSet();
        final history = [
          ..._saved,
          for (final entry in _recent)
            if (clips.add(entry.clipKey)) entry,
          if (demo != null)
            for (final entry in demo.history)
              if (clips.add(entry.clipKey)) entry,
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
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => openYoutubeNotebook(context),
                    icon: const Icon(Icons.bookmarks_outlined),
                    label: const Text('Sổ tay từ vựng'),
                  ),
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
                if (_historyError)
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      const Text('Không tải được lịch sử tài khoản.'),
                      TextButton(
                        onPressed: _loadHistory,
                        child: const Text('Thử tải lại'),
                      ),
                    ],
                  ),
                for (final entry in history)
                  _HistoryTile(
                      entry: entry,
                      onOpen: () => _openVideo(entry.videoId, entry: entry)),
                if (_loadingHistory)
                  const LinearProgressIndicator()
                else if (_nextOffset case final nextOffset?)
                  TextButton(
                    onPressed: () => _loadHistory(offset: nextOffset),
                    child: const Text('Xem thêm'),
                  ),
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
    final score = entry.score;
    final status = score != null
        ? 'Mức khớp lời đọc $score/100'
        : entry.assessment
            ? 'Mức khớp lời đọc —'
            : 'Đang luyện';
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
                    Text(
                        'Đoạn luyện ${formatPracticeRange(entry.range, precise: entry.assessment)}'),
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
