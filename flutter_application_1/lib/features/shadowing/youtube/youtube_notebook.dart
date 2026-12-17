import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../dictionary/models/dictionary_models.dart';
import '../../dictionary/services/dictionary_service.dart';
import 'youtube_demo_lesson.dart';
import 'youtube_notebook_api.dart';

void openYoutubeNotebook(BuildContext context) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => const _NotebookScreen()),
  );
}

void lookupYoutubeSubtitle(
  BuildContext context,
  String videoId,
  YoutubePracticeSentence sentence,
) {
  showDialog<void>(
    context: context,
    builder: (_) => _SubtitleLookup(videoId: videoId, sentence: sentence),
  );
}

class _SubtitleLookup extends StatefulWidget {
  const _SubtitleLookup({required this.videoId, required this.sentence});

  final String videoId;
  final YoutubePracticeSentence sentence;

  @override
  State<_SubtitleLookup> createState() => _SubtitleLookupState();
}

class _SubtitleLookupState extends State<_SubtitleLookup> {
  final _user = FirebaseAuth.instance.currentUser;
  late var _words = YoutubeNotebookApi.words(widget.sentence.kanji, user: _user);
  Future<DictionarySearchResult>? _results;
  SubtitleWord? _selected;
  bool _saving = false;
  String? _message;

  void _search(SubtitleWord word) {
    setState(() {
      _selected = word;
      _message = null;
      _results = _lookup(word.lookup!);
    });
  }

  Future<DictionarySearchResult> _lookup(String word) async =>
      DictionaryService.search(word, token: await _user?.getIdToken());

  Future<void> _save(DictionaryEntry entry, String meaning) async {
    final user = _user;
    if (user == null) return;
    setState(() => _saving = true);
    String message;
    try {
      final saved = await YoutubeNotebookApi.save(user, {
        'word': entry.displayWord,
        'reading': entry.reading,
        'meaning': meaning,
        'sentence': widget.sentence.kanji,
        'translation': widget.sentence.meaning,
        'video_id': widget.videoId,
        'start_ms': (widget.sentence.sourceRange.start * 1000).round(),
      });
      message = saved ? 'Đã lưu vào sổ tay.' : 'Từ này đã có trong sổ tay.';
    } catch (_) {
      message = 'Không lưu được từ. Hãy thử lại.';
    }
    if (!mounted) return;
    setState(() {
      _saving = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Tra từ trong phụ đề'),
        scrollable: true,
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              FutureBuilder(
                future: _words,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator();
                  }
                  final words = snapshot.data;
                  if (words == null) {
                    return TextButton(
                      onPressed: () => setState(() {
                        _words =
                            YoutubeNotebookApi.words(widget.sentence.kanji,
                                user: _user);
                      }),
                      child: const Text('Tách từ thất bại. Thử lại'),
                    );
                  }
                  if (!words.any((word) => word.lookup != null)) {
                    return const Text('Câu này không có từ để tra.');
                  }
                  return Wrap(
                    spacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final word in words)
                        if (word.lookup == null)
                          Text(word.text)
                        else
                          ChoiceChip(
                            label: Text(word.text),
                            selected: _selected == word,
                            onSelected: _saving ? null : (_) => _search(word),
                          ),
                    ],
                  );
                },
              ),
              if (_selected case final selected?)
                FutureBuilder(
                  future: _results,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const LinearProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return TextButton(
                        onPressed: () => _search(selected),
                        child: const Text('Tra từ thất bại. Thử lại'),
                      );
                    }
                    final entries = snapshot.data?.entries ?? const [];
                    final exact = entries.where((entry) =>
                        entry.displayWord == selected.lookup ||
                        entry.reading == selected.lookup ||
                        entry.japanese.any((form) =>
                            form['word'] == selected.lookup ||
                            form['reading'] == selected.lookup));
                    final matches = exact.isEmpty ? entries : exact;
                    if (matches.isEmpty) {
                      return Text('Không tìm thấy nghĩa của ${selected.text}.');
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_user == null)
                          const Text('Đăng nhập để lưu từ vào sổ tay.'),
                        for (final entry in matches.take(5))
                          for (final sense in entry.senses.take(2))
                            if (entry.displayWord.isNotEmpty &&
                                sense.displayDefinitions.isNotEmpty)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(entry.displayWord),
                                subtitle: Text([
                                  if (entry.reading != entry.displayWord)
                                    entry.reading,
                                  sense.displayDefinitions.join(', '),
                                ].where((text) => text.isNotEmpty).join(' · ')),
                                trailing: IconButton(
                                  tooltip: 'Lưu vào sổ tay',
                                  onPressed: _user == null || _saving
                                      ? null
                                      : () => _save(entry,
                                          sense.displayDefinitions.join(', ')),
                                  icon: const Icon(Icons.bookmark_add_outlined),
                                ),
                              ),
                      ],
                    );
                  },
                ),
              if (_message case final message?)
                Semantics(liveRegion: true, child: Text(message)),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Đóng'),
          ),
        ],
      );
}

class _NotebookScreen extends StatelessWidget {
  const _NotebookScreen();

  @override
  Widget build(BuildContext context) {
    final auth = FirebaseAuth.instance;
    return Scaffold(
      appBar: AppBar(title: const Text('Sổ tay từ vựng')),
      body: StreamBuilder(
        stream: auth.authStateChanges(),
        initialData: auth.currentUser,
        builder: (context, snapshot) {
          final user = snapshot.data;
          if (user == null) {
            return const Center(child: Text('Đăng nhập để xem sổ tay.'));
          }
          return _NotebookList(key: ValueKey(user.uid), user: user);
        },
      ),
    );
  }
}

class _NotebookList extends StatefulWidget {
  const _NotebookList({super.key, required this.user});

  final User user;

  @override
  State<_NotebookList> createState() => _NotebookListState();
}

class _NotebookListState extends State<_NotebookList> {
  final _entries = <NotebookEntry>[];
  int? _nextBefore;
  bool _busy = false;
  bool _loadError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({int? before}) async {
    setState(() {
      _busy = true;
      _loadError = false;
    });
    try {
      final page = await YoutubeNotebookApi.load(widget.user, before: before);
      if (!mounted) return;
      setState(() {
        _entries.addAll(page.entries);
        _nextBefore = page.nextBefore;
      });
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(NotebookEntry entry) async {
    setState(() => _busy = true);
    try {
      await YoutubeNotebookApi.remove(widget.user, entry.id);
      if (mounted) setState(() => _entries.remove(entry));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Không xóa được từ. Hãy thử lại.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              for (final entry in _entries)
                ListTile(
                  title: Text([
                    entry.word,
                    if (entry.reading.isNotEmpty && entry.reading != entry.word)
                      entry.reading,
                  ].join(' · ')),
                  subtitle: Text([
                    entry.meaning,
                    entry.sentence,
                    if (entry.translation.isNotEmpty) entry.translation,
                  ].join('\n')),
                  trailing: IconButton(
                    tooltip: 'Xóa ${entry.word} khỏi sổ tay',
                    onPressed: _busy ? null : () => _delete(entry),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              if (_busy)
                const LinearProgressIndicator()
              else if (_loadError || _nextBefore != null)
                TextButton(
                  onPressed: () => _load(before: _nextBefore),
                  child: Text(_loadError ? 'Thử tải lại' : 'Xem thêm'),
                )
              else if (_entries.isEmpty)
                const Center(child: Text('Chưa có từ nào được lưu.')),
            ],
          ),
        ),
      );
}
