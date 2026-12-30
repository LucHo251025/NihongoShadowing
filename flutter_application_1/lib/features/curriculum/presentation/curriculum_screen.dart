import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/ai_limit_message.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:flutter_application_1/core/utils/sample_audio_player.dart';
import '../services/curriculum_api.dart';
import 'study_theme.dart';
import 'exercise_input.dart';
import 'kana_lesson.dart';
import 'japanese_text.dart';
import 'speaking_practice.dart';
import 'flashcard_pronunciation.dart';
import 'vocabulary_flip_card.dart';
import 'vocabulary_reading.dart';
import 'quiz_cheer.dart';
import 'achievement_collection.dart';

const _n5LessonTitles = <String, String>{
  'n5-u001': '自己紹介',
  'n5-25-u001': '自己紹介',
  'n5-25-u002': 'ものと持ち主',
  'n5-25-u003': '家と場所',
  'n5-25-u004': '時間と約束',
  'n5-25-u005': '道と乗り物',
  'n5-25-u006': '毎日の生活',
  'n5-25-u007': 'しないこと',
  'n5-25-u008': 'きのうの出来事',
  'n5-25-u009': '人とものの様子',
  'n5-25-u010': '買い物と選び方',
  'n5-25-u011': '家族と友だち',
  'n5-25-u012': '好きなこととしたいこと',
  'n5-25-u013': '誘いと予定',
  'n5-25-u014': 'お願いと手伝い',
  'n5-25-u015': '許可とルール',
  'n5-25-u016': '今していることと終わったこと',
  'n5-25-u017': '仕事の順番',
  'n5-25-u018': '休みの日',
  'n5-25-u019': '経験を話す',
  'n5-25-u020': '理由を話す',
  'n5-25-u021': '比べて選ぶ',
  'n5-25-u022': '変化と決定',
  'n5-25-u023': '会話のやりとり',
  'n5-25-u024': 'だれと・何で・何回',
  'n5-25-u025': 'N5のまとめ',
};

class CurriculumScreen extends StatelessWidget {
  final CurriculumApi api;
  const CurriculumScreen({super.key, required this.api});

  @override
  Widget build(BuildContext context) =>
      Theme(data: studyTheme(context), child: _StudyTimer(api: api, child: _StudyLesson(api: api)));
}

class _StudyTimer extends StatefulWidget {
  final CurriculumApi api;
  final Widget child;
  const _StudyTimer({required this.api, required this.child});
  @override
  State<_StudyTimer> createState() => _StudyTimerState();
}

class _StudyTimerState extends State<_StudyTimer> with WidgetsBindingObserver {
  Timer? _timer;
  DateTime _lastTick = DateTime.now();
  DateTime _lastInteraction = DateTime.now();
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 15), (_) => _flush());
  }

  void _interact() {
    final now = DateTime.now();
    if (now.difference(_lastInteraction) >= const Duration(seconds: 60)) {
      _flush();
      _lastTick = now;
    }
    _lastInteraction = now;
  }

  void _flush() {
    final now = DateTime.now();
    final deadline = _lastInteraction.add(const Duration(seconds: 60));
    final end = now.isBefore(deadline) ? now : deadline;
    final seconds = _foreground ? end.difference(_lastTick).inSeconds.clamp(0, 30) : 0;
    _lastTick = now;
    if (seconds == 0 || widget.api is! StudyTimeApi) return;
    final random = Random.secure();
    final eventId = '${now.microsecondsSinceEpoch}-${List.generate(12, (_) => random.nextInt(16).toRadixString(16)).join()}';
    (widget.api as StudyTimeApi).recordStudyTime(eventId, seconds).catchError((Object error) {
      debugPrint('[Curriculum] Không lưu được thời gian học: $error');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _flush();
      _foreground = false;
    } else {
      _foreground = true;
      _lastTick = DateTime.now();
      _lastInteraction = _lastTick;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _flush();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => _interact(),
    onPointerMove: (_) => _interact(),
    onPointerSignal: (_) => _interact(),
    child: Focus(onKeyEvent: (node, event) { _interact(); return KeyEventResult.ignored; }, child: widget.child),
  );
}

class _StudyLesson extends StatefulWidget {
  final CurriculumApi api;
  const _StudyLesson({required this.api});

  @override
  State<_StudyLesson> createState() => _StudyLessonState();
}

class _StudyLessonState extends State<_StudyLesson> {
  final _answer = TextEditingController();
  final _audioPlayer = createSampleAudioPlayer();
  Map<String, dynamic> _bundle = {}, _progress = {}, _next = {};
  List<dynamic> _questions = [], _reviews = [], _mistakes = [];
  final Map<String, String> _translatedMeanings = {};
  final Set<String> _meaningRequests = {};
  final Set<String> _meaningLoading = {};
  Map<String, dynamic>? _feedback, _pending;
  Map<String, dynamic> _furiganaTexts = {};
  bool _loading = true, _busy = false, _flipped = false;
  bool _audioPlaying = false;
  final _lessonContinueKey = GlobalKey();
  bool _readingWords = false;
  Set<String> _markedWords = {};
  Set<String> _markedMistakes = {};
  List<String>? _markedRound;
  int _reviewIndex = 0;
  bool _reviewRevealed = false;
  bool _reverseReview = true;
  bool _browseVocabulary = false;
  List<Map>? _speakingCards;
  String? _error;
  int _cardIndex = 0;
  int _questionTotal = 0;
  int _retainedCorrect = 0;
  final _answerStreak = AnswerStreak();
  CheerKind? _cheer;
  DateTime _questionShownAt = DateTime.now();

  bool get _isKana => (_bundle['unit'] as Map?)?['lesson_kind'] == 'kana_foundation';
  Map<String, String> get _studyStages => _isKana
      ? const {'flashcards': 'Bảng chữ cái', 'vocab_test': 'Nhận diện chữ'}
      : (_bundle['unit'] as Map?)?['speaking_practice'] != null
          ? {...studyStages, 'integration': 'Hái sao và hội thoại'}
          : studyStages;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadVietnameseMeaning(String itemId, String word) async {
    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/dictionary/search')
          .replace(queryParameters: {'q': word});
      final response = await http.get(uri, headers: await learnerHeaders());
      if (response.statusCode != 200) {
        throw Exception('Dictionary HTTP ${response.statusCode}');
      }

      final data =
          jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final entries = data['entries'] as List? ?? const [];
      final definitions = <String>[];
      for (final entry in entries) {
        for (final sense in (entry['senses'] as List? ?? const [])) {
          for (final definition
              in (sense['vi_definitions'] as List? ?? const [])) {
            final text = definition.toString().trim();
            if (text.isNotEmpty && !definitions.contains(text)) {
              definitions.add(text);
            }
          }
        }
        if (definitions.isNotEmpty) break;
      }

      if (!mounted) return;
      setState(() {
        if (definitions.isNotEmpty) {
          _translatedMeanings[itemId] = definitions.take(3).join('; ');
        }
        _meaningLoading.remove(itemId);
      });
    } catch (e) {
      debugPrint('[Curriculum] Vietnamese meaning lookup failed: $e');
      if (mounted) {
        setState(() => _meaningLoading.remove(itemId));
      }
    }
  }

  void _requestVietnameseMeaning(String itemId, String word) {
    if (itemId.isEmpty ||
        word.isEmpty ||
        _translatedMeanings.containsKey(itemId) ||
        !_meaningRequests.add(itemId)) {
      return;
    }
    _meaningLoading.add(itemId);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadVietnameseMeaning(itemId, word);
    });
  }

  Future<void> _speakWord(String word) async {
    if (word.trim().isEmpty || _audioPlaying) return;
    setState(() => _audioPlaying = true);
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/tts/sample'),
        headers: await learnerHeaders(json: true),
        body:
            jsonEncode({'text': word, 'speed': 0.9, 'voice_gender': 'female'}),
      );
      final limit = aiLimitMessage(response);
      if (limit != null) {
        if (!mounted) return;
        setState(() => _audioPlaying = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(limit)));
        return;
      }
      if (response.statusCode != 200) {
        throw Exception('TTS HTTP ${response.statusCode}');
      }
      if (!mounted) return;
      await _audioPlayer.play(response.bodyBytes, onComplete: () {
        if (mounted) setState(() => _audioPlaying = false);
      });
    } catch (e) {
      debugPrint('[CurriculumTTS] $e');
      if (mounted) {
        setState(() => _audioPlaying = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Không phát được âm thanh. Thử lại nhé.')),
        );
      }
    }
  }

  Future<void> _load({bool openReading = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await Future.wait<dynamic>([
        widget.api.unit(),
        widget.api.progress(),
        widget.api.reviews(),
        widget.api.mistakes(),
      ]);
      final progress = Map<String, dynamic>.from(data[1]);
      final furiganaTexts = FuriganaScope.collect(data);
      final next = Map<String, dynamic>.from(progress['next_action']);
      List<dynamic> questions = [];
      var questionTotal = 0;
      var retainedCorrect = 0;
      if (['vocab_test', 'grammar_test', 'integration']
          .contains(next['action'])) {
        final response = await widget.api.questions(next['stage'] as String);
        furiganaTexts.addAll(FuriganaScope.collect(response));
        final round = response['questions'] as List;
        questionTotal = round.length;
        retainedCorrect = (response['retained_correct'] as num?)?.toInt() ?? 0;
        questions = round.where((q) => q['answered'] != true).toList();
      }
      if (!mounted) return;
      setState(() {
        _bundle = Map<String, dynamic>.from(data[0]);
        _furiganaTexts = furiganaTexts;
        _progress = progress;
        _markedWords = (((progress['state'] as Map?)?['flashcard_marks'] as List?) ?? [])
            .cast<String>().toSet();
        _markedMistakes = (((progress['state'] as Map?)?['mistake_marks'] as List?) ?? [])
            .cast<String>().toSet();
        _markedRound = null;
        _speakingCards = null;
        if (_next['action'] != next['action'] || _next['round'] != next['round']) {
          _answerStreak.reset();
        }
        _next = next;
        _reviews = data[2] as List;
        _mistakes = data[3] as List;
        _questions = questions;
        _questionTotal = questionTotal;
        _retainedCorrect = retainedCorrect;
        _feedback = null;
        _cheer = null;
        _pending = null;
        _loading = false;
        _readingWords = openReading;
        _cardIndex = 0;
        _flipped = false;
        _answer.clear();
        _questionShownAt = DateTime.now();
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _message(e);
        });
      }
    }
  }

  String _message(Object e) => e is CurriculumApiException
      ? e.message
      : 'Không thể kết nối máy chủ. Kiểm tra kết nối rồi thử lại.';

  Future<void> _markWord(String itemId, bool needsReview, {VoidCallback? onSaved}) async {
    final api = widget.api;
    if (_busy || api is! FlashcardMarkApi) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final marks = await (api as FlashcardMarkApi).setFlashcardMark(itemId, needsReview);
      if (mounted) {
        setState(() {
          _markedWords = marks.toSet();
          onSaved?.call();
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = _message(e));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _markMistake(String exerciseId, bool marked) async {
    final api = widget.api;
    if (_busy || api is! MistakeMarkApi) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final marks = await (api as MistakeMarkApi).setMistakeMark(exerciseId, marked);
      final mistakes = await api.mistakes();
      if (mounted) {
        setState(() {
          _markedMistakes = marks.toSet();
          _mistakes = mistakes;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openMarkedRound({bool browse = false}) {
    final unit = _bundle['unit'] as Map;
    final available = (_bundle['items'] as List).map((item) => item['item_id']).toSet();
    final source = browse ? (unit['vocab_ids'] as List).cast<String>() : _markedWords;
    setState(() {
      _markedRound = source.where(available.contains).toList();
      _browseVocabulary = browse;
      _reverseReview = !browse;
      _reviewIndex = 0;
      _reviewRevealed = false;
    });
  }

  void _openSpeaking(Map practice) {
    final cards = (practice['cards'] as List).cast<Map>();
    setState(() => _speakingCards = [
      ...cards.where((card) => _markedWords.contains(card['item_id'])),
      ...cards.where((card) => !_markedWords.contains(card['item_id'])),
    ]);
  }

  Widget _markedPractice() {
    final round = _markedRound!;
    if (_reviewIndex >= round.length) {
      return _panel([
        const Text('Đã ôn xong lượt này'),
        Text('Còn ${_markedWords.length} từ đánh dấu để ôn lại.'),
        if (_markedWords.isNotEmpty) _button('Ôn lượt mới', _openMarkedRound),
        TextButton(onPressed: () => setState(() => _markedRound = null),
            child: const Text('Về bài học')),
      ]);
    }
    final item = (_bundle['items'] as List).cast<Map>().firstWhere(
        (entry) => entry['item_id'] == round[_reviewIndex]);
    final source = item['source'] as Map;
    final note = item['vocabulary_note'] as Map?;
    final word = source['word'] as String;
    final itemId = item['item_id'] as String;
    final meaning = (item['translation_vi'] as String?) ?? _translatedMeanings[itemId];
    if (meaning == null) _requestVietnameseMeaning(itemId, word);
    final reverse = _reverseReview && meaning != null;
    void next() {
      _reviewIndex++;
      _reviewRevealed = false;
    }
    return _panel([
      Text('${_browseVocabulary ? 'Xem lại thẻ từ' : 'Ôn thẻ đã đánh dấu'} · ${_reviewIndex + 1}/${round.length}'),
      Material(color: Colors.transparent, child: SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Nhìn nghĩa, tự nói từ'),
        value: _reverseReview,
        onChanged: _busy || _audioPlaying ? null : (value) => setState(() {
          _reverseReview = value;
          _reviewRevealed = false;
        }),
      )),
      VocabularyFlipCard(
        key: ValueKey((itemId, reverse)),
        word: reverse ? meaning : word,
        reading: reverse ? word : source['reading'] ?? word,
        meaning: reverse ? source['reading'] ?? '' : meaning ?? 'Chưa có nghĩa tiếng Việt',
        flipped: _reviewRevealed,
        reverse: reverse,
        onFlip: _busy ? null : () => setState(() => _reviewRevealed = !_reviewRevealed),
        onPrevious: _busy || _audioPlaying || _reviewIndex == 0 ? null : () => setState(() {
          _reviewIndex--;
          _reviewRevealed = false;
        }),
        onNext: _busy || _audioPlaying || _reviewIndex + 1 == round.length
            ? null : () => setState(next),
      ),
      if (!reverse || _reviewRevealed)
        TextButton.icon(
          onPressed: _audioPlaying ? null : () => _speakWord(word),
          icon: const Icon(Icons.volume_up_outlined), label: const Text('Nghe từ')),
      if (!reverse || _reviewRevealed)
        _pronunciationButton(word, source['reading']?.toString() ?? '',
            meaning: meaning, example: note?['example'] as Map?),
      if (_reviewRevealed) ...[
        if (note != null) _vocabularyContext(note),
        _button('Đã nhớ', _audioPlaying ? null : () => _markWord(itemId, false, onSaved: next)),
        TextButton(
          onPressed: _busy || _audioPlaying ? null : () {
            if (_browseVocabulary) {
              _markWord(itemId, true, onSaved: next);
            } else {
              setState(next);
            }
          },
          child: Text(_browseVocabulary ? 'Chưa nhớ · đánh dấu' : 'Chưa nhớ · giữ để ôn lại')),
      ],
      TextButton(onPressed: _busy ? null : () => setState(() => _markedRound = null),
          child: const Text('Về bài học')),
    ]);
  }

  Future<void> _act(Future<void> Function() action, {bool openReading = false}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) await _load(openReading: openReading);
    } catch (e) {
      if (mounted) {
        if (e is CurriculumApiException && e.status == 409) {
          await _load();
        } else {
          setState(() => _error = _message(e));
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pronunciationButton(String word, String reading,
      {String? meaning, Map? example}) => TextButton.icon(
        onPressed: _audioPlaying || _busy || word.isEmpty
            ? null
            : () => showFlashcardPronunciation(context, word: word, reading: reading,
                meaning: meaning, example: example?['ja']?.toString(),
                exampleMeaning: example?['vi']?.toString()),
        icon: const Icon(Icons.mic_none),
        label: const Text('Thu âm phát âm'),
      );

  Map<String, dynamic>? get _question {
    if (_next['action'] == 'review_due') {
      final due = _reviews.where((r) => r['due'] == true).toList();
      return due.isEmpty
          ? null
          : Map<String, dynamic>.from(due.first['question']);
    }
    return _questions.isEmpty
        ? null
        : Map<String, dynamic>.from(_questions.first);
  }

  Future<void> _submit() async {
    final question = _question;
    if (_busy ||
        question == null ||
        (_pending == null && !ExerciseInput.ready(question, _answer.text))) {
      return;
    }
    _pending ??= {
      'request_id': List.generate(
          16,
          (_) => Random.secure()
              .nextInt(256)
              .toRadixString(16)
              .padLeft(2, '0')).join(),
      'exercise_id': question['exercise_id'],
      'answer': _answer.text.trim(),
      'hint_used': false,
      'response_ms': min(
          86400000, DateTime.now().difference(_questionShownAt).inMilliseconds),
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final feedback = await widget.api
          .submit(_pending!, review: _next['action'] == 'review_due');
      if (feedback['feedback_deferred'] == true && feedback['round_complete'] != true) {
        _pending = null;
        if (mounted) await _load();
        return;
      }
      if (mounted) {
        setState(() {
          _cheer = null;
          if (feedback['correct'] is bool) {
            _cheer = _answerStreak.add(feedback['correct'] as bool);
          } else if (feedback['feedback_deferred'] == true && feedback['round_results'] is List) {
            // These rounds intentionally reveal correctness only at the end.
            for (final row in feedback['round_results'] as List) {
              if (row is Map && row['correct'] is bool) {
                _cheer = _answerStreak.add(row['correct'] as bool) ?? _cheer;
              }
            }
          }
          _feedback = feedback;
          _pending = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _error = _message(e));
        // Keep the exact payload for network retries. A conflict requires reloading state.
        if (e is CurriculumApiException && e.status == 409) await _load();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _vocabularyContext(Map note) {
    final example = note['example'] as Map?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        JapaneseText('Cách dùng: ${note['usage_vi']}'),
        if (example != null) ...[
          const SizedBox(height: 8),
          JapaneseText('Ví dụ: ${example['ja']}'),
          Text('${example['vi']}'),
          if (example['ja'] case final String sentence)
            TextButton(
              onPressed: _audioPlaying ? null : () => _speakWord(sentence),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              ),
              child: const Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Icon(Icons.volume_up_outlined, size: 18),
                  Text('Nghe ví dụ', textAlign: TextAlign.center),
                ],
              ),
            ),
        ],
      ],
    );
  }

  Widget _vocabularyDetails(Map note) => _calloutWidget(Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          JapaneseText('${note['word']} · ${note['meaning_vi']}',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text('Cách đọc: ${note['reading']} · ${note['romaji']}'),
          const SizedBox(height: 8),
          _vocabularyContext(note),
        ],
      ));

  Widget _calloutWidget(Widget child) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLowest,
          border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      );

  Widget _answerFeedback(String label, String answer, {required bool correct}) {
    final accent = correct ? const Color(0xFF18794E) : const Color(0xFFB42332);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: correct ? const Color(0xFFE8F6ED) : const Color(0xFFFFEBEE),
        border: Border.all(color: accent, width: 2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(correct ? Icons.check_circle : Icons.cancel, color: accent),
          const SizedBox(width: 10),
          Expanded(child: JapaneseText('$label: $answer',
              style: Theme.of(context).textTheme.titleMedium)),
        ],
      ),
    );
  }

  Widget _button(String label, VoidCallback? action, {Key? key}) => Padding(
        key: key,
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton(
            onPressed: _busy ? null : action,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14)),
            ),
            child: Text(_busy ? 'Đang lưu...' : label)),
      );

  Widget _panel(List<Widget> children) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _lesson(bool vocab) {
    final unit = _bundle['unit'] as Map;
    final ids = unit[vocab ? 'vocab_ids' : 'grammar_ids'] as List;
    final byId = {
      for (final item in _bundle['items'] as List) item['item_id']: item
    };
    final items = ids.where(byId.containsKey).map((id) => byId[id]).toList();
    if (items.isEmpty) {
      return _panel(
          [const Text('Chưa tải được nội dung.'), _button('Tải lại', _load)]);
    }
    final needsKana = _next['action'] == 'complete_prerequisites';
    if (vocab && _readingWords) {
      return _panel([
        VocabularyReading(
          items: items.cast<Map>(),
          busy: _busy,
          audioPlaying: _audioPlaying,
          onListen: _speakWord,
          onRecord: (entry) {
            final source = entry['source'] as Map;
            final example = entry['vocabulary_note']?['example'];
            return showFlashcardPronunciation(context,
              word: source['word'] as String,
              reading: source['reading']?.toString() ?? '',
              meaning: entry['translation_vi'] ?? _translatedMeanings[entry['item_id']],
              example: example?['ja'], exampleMeaning: example?['vi']);
          },
          quizNext: _next['action'] == 'vocab_test' && _questions.length == _questionTotal,
          onFinish: () => setState(() {
            _readingWords = false;
            _questionShownAt = DateTime.now();
          }),
        ),
      ]);
    }
    final item = items[_cardIndex] as Map;
    final source = item['source'] as Map;
    final vocabularyNote = item['vocabulary_note'] as Map?;
    final itemId = item['item_id']?.toString() ?? '';
    final authoredMeaning = (item['translation_vi'] as String?)?.trim();
    final vietnameseMeaning =
        authoredMeaning != null && authoredMeaning.isNotEmpty
            ? authoredMeaning
            : _translatedMeanings[itemId];
    if (vocab && vietnameseMeaning == null) {
      _requestVietnameseMeaning(itemId, source['word']?.toString() ?? '');
    }
    final lesson = item['lesson'] as Map?;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final last = _cardIndex + 1 == items.length;
    return _panel([
      Text(
        '${vocab ? 'Thẻ từ' : 'Ngữ pháp'} ${_cardIndex + 1}/${items.length}',
        style: theme.textTheme.labelLarge?.copyWith(color: colors.primary),
      ),
      const SizedBox(height: 10),
      LinearProgressIndicator(
        value: (_cardIndex + 1) / items.length,
        minHeight: 5,
        borderRadius: BorderRadius.circular(6),
      ),
      const SizedBox(height: 18),
      if (vocab) ...[
        VocabularyFlipCard(
          key: ValueKey(itemId),
          word: source['word'] as String,
          reading: (source['reading'] as String?)?.trim().isNotEmpty == true
              ? source['reading'] : source['word'],
          romaji: vocabularyNote?['romaji'] ?? source['romaji'],
          meaning: vietnameseMeaning != null
              ? 'Nghĩa tiếng Việt: $vietnameseMeaning'
              : _meaningLoading.contains(itemId)
                  ? 'Đang tải nghĩa tiếng Việt…' : 'Chưa có nghĩa tiếng Việt',
          flipped: _flipped,
          onFlip: _busy ? null : () => setState(() => _flipped = !_flipped),
          onPrevious: _busy || _audioPlaying || _cardIndex == 0 ? null : () => setState(() {
            _cardIndex--;
            _flipped = false;
          }),
          onNext: _busy || _audioPlaying
              ? null
              : last
                  // The last card has no next card: reveal it and bring the
                  // step's continue button (below the card) into view.
                  ? () {
                      setState(() => _flipped = true);
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        final target = _lessonContinueKey.currentContext;
                        if (target != null && target.mounted) {
                          Scrollable.ensureVisible(target,
                              alignment: 1,
                              duration: const Duration(milliseconds: 300));
                        }
                      });
                    }
                  : () => setState(() {
                        _cardIndex++;
                        _flipped = false;
                      }),
        ),
        Wrap(alignment: WrapAlignment.center, spacing: 12, children: [
          TextButton.icon(
            onPressed: _audioPlaying ? null : () => _speakWord(source['word']),
            icon: const Icon(Icons.volume_up_rounded),
            label: Text(_audioPlaying ? 'Đang đọc' : 'Nghe'),
          ),
        ]),
        if (_flipped) ...[
          if (vietnameseMeaning == null && !_meaningLoading.contains(itemId))
            TextButton(
              onPressed: () => setState(() {
                _meaningRequests.remove(itemId);
                _requestVietnameseMeaning(itemId, source['word']);
              }),
              child: const Text('Thử tải lại nghĩa')),
          if (item['reading_note_vi'] case final String note)
            JapaneseText(note, textAlign: TextAlign.center),
          if (vocabularyNote != null) _vocabularyContext(vocabularyNote),
        ],
      ] else ...[
        JapaneseText('${source['pattern']}',
            style: theme.textTheme.headlineLarge
                ?.copyWith(color: colors.primary, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('${lesson?['meaning_vi'] ?? item['explanation_vi']}',
            style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        _callout('Cấu trúc: ${lesson?['formation_vi'] ?? source['formation']}'),
        if (lesson?['tip_vi'] != null) ...[
          const SizedBox(height: 12),
          _callout('Ghi nhớ\n${lesson!['tip_vi']}'),
        ],
        ...((lesson?['examples'] as List?) ??
                (source['examples'] as List?) ??
                [])
            .take(2)
            .map((example) => Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      JapaneseText('${example['ja']}',
                          style: theme.textTheme.titleMedium),
                      if (example['reading'] != null && unit['level'] != 'N3')
                        Text(example['reading'] as String,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: colors.primary)),
                      Text('${example['vi'] ?? example['en'] ?? ''}',
                          style: theme.textTheme.bodyMedium),
                      if (example['ja'] case final String sentence)
                        TextButton.icon(onPressed: _audioPlaying ? null : () => _speakWord(sentence),
                            icon: const Icon(Icons.volume_up_outlined), label: const Text('Nghe ví dụ')),
                    ],
                  ),
                )),
      ],
      if (last &&
          (!vocab || _flipped) &&
          unit['supporting_notes_vi'] is List) ...[
        const SizedBox(height: 16),
        Text('Cách nói dùng trong bài', style: theme.textTheme.titleSmall),
        for (final note in unit['supporting_notes_vi'] as List)
          Padding(
              padding: const EdgeInsets.only(top: 6), child: Text('• $note')),
      ],
      if (vocab && last && _flipped && needsKana) ...[
        const SizedBox(height: 12),
        const Text(
            'Xác nhận bạn đọc được hiragana và katakana để sang bài kiểm tra.'),
      ],
      if (!vocab || (last && _flipped))
        _button(
          key: vocab ? _lessonContinueKey : null,
          last
              ? vocab
                  ? (needsKana ? 'Tôi đọc được kana · Luyện đọc' : 'Luyện đọc từ vựng')
                  : 'Đã học xong • Tiếp tục'
              : 'Tiếp theo',
          () {
            if (!last) {
              setState(() {
                _cardIndex++;
                _flipped = false;
              });
            } else if (vocab) {
              _act(() async {
                if (needsKana) await widget.api.confirmKana();
                await widget.api.acknowledge('flashcards');
              }, openReading: true);
            } else {
              _act(() => widget.api.acknowledge('grammar_lesson'));
            }
          },
        ),
      if (vocab && _flipped && widget.api is FlashcardMarkApi)
        Wrap(spacing: 12, children: [
          TextButton.icon(
            onPressed: _busy || _markedWords.contains(itemId) ? null : () => _markWord(itemId, true),
            icon: Icon(_markedWords.contains(itemId) ? Icons.bookmark : Icons.bookmark_border),
            label: Text(_markedWords.contains(itemId) ? 'Đã đánh dấu' : 'Chưa nhớ')),
          TextButton.icon(
            onPressed: _busy || !_markedWords.contains(itemId) ? null : () => _markWord(itemId, false),
            icon: const Icon(Icons.check), label: const Text('Đã nhớ')),
        ]),
      if (!vocab && _cardIndex > 0)
        TextButton.icon(
          onPressed: _busy
              ? null
              : () => setState(() {
                    _cardIndex--;
                    _flipped = false;
                  }),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: Text(vocab ? 'Thẻ trước' : 'Mẫu trước'),
        ),
    ]);
  }

  Widget _callout(String text, {TextStyle? style}) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: JapaneseText(text, style: style),
    );
  }

  Widget _test() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Phones: smaller type and padding so a short sentence fits on one line
    // and the answer choices stay closer to the question.
    final compact = MediaQuery.sizeOf(context).width < 480;
    final question = _question;
    final instantVocabulary = !_isKana && _next['action'] == 'vocab_test';
    if (question == null) {
      return _panel(
          [const Text('Đang đồng bộ câu hỏi.'), _button('Tải lại', _load)]);
    }
    if (_feedback != null) {
      final score = _feedback!['stage_result'] as Map?;
      final correct = _feedback!['correct'] == true;
      final hasVocabularySummary = instantVocabulary && _feedback!['round_results'] is List;
      final notes = (_feedback!['vocabulary_notes'] as List? ?? []);
      final answered = score?['answered'] as int? ?? 0;
      return _panel([
        if (_cheer != null)
          QuizCheer(answered: answered, total: (score?['total'] as int?) ?? _questionTotal, kind: _cheer!),
        Icon(
            correct
                ? Icons.check_circle_outline_rounded
                : Icons.lightbulb_outline_rounded,
            color: correct ? colors.primary : colors.tertiary,
            size: 40),
        const SizedBox(height: 10),
        Text(correct ? 'Chính xác' : 'Cùng xem lại',
            textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 16),
        if (instantVocabulary) ...[
          JapaneseText('${question['sentence_ja'] ?? question['prompt']}'),
          const SizedBox(height: 8),
        ],
        if (!correct)
          if (_feedback!['answer_display'] case final String selected)
            _answerFeedback('Bạn đã chọn', selected, correct: false),
        _answerFeedback('Đáp án đúng',
            (_feedback!['accepted_answers'] as List).join(' / '), correct: true),
        if (_feedback!['star_answer'] != null) ...[
          const SizedBox(height: 8),
          _callout('Mảnh ở ô ★: ${_feedback!['star_answer']}'),
        ],
        const SizedBox(height: 12),
        if (instantVocabulary)
          ..._vocabularyExplanation(_feedback!)
        else if (_feedback!['explanation_vi'] case final String explanation)
          JapaneseText(explanation),
        if (instantVocabulary) ...[
          if (question['translation_vi'] case final String translation)
            Text(translation),
          if (notes.isEmpty)
            _callout(question['sentence_ja'] != null
                ? 'Đọc cả câu và xem các từ đứng cạnh chỗ trống để chọn nghĩa phù hợp.'
                : 'Nhớ cả cách đọc và nghĩa của từ, rồi thử tự gọi lại từ trước khi xem đáp án.'),
          if (!correct && widget.api is MistakeMarkApi)
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _markMistake(
                  question['exercise_id'].toString(),
                  !_markedMistakes.contains(question['exercise_id'])),
              icon: Icon(_markedMistakes.contains(question['exercise_id'])
                  ? Icons.bookmark : Icons.bookmark_add_outlined),
              label: Text(_markedMistakes.contains(question['exercise_id'])
                  ? 'Đã lưu lỗi để xem lại' : 'Đánh dấu lỗi để xem lại'),
            ),
        ],
        for (final note in notes) ...[
          const SizedBox(height: 12),
          _vocabularyDetails(note as Map),
        ],
        if (score != null)
          Text('Đã trả lời ${score['answered']}/${score['total']} câu.'),
        if (hasVocabularySummary)
          _button('Xem kết quả lượt này', () => setState(() {
            _feedback = {..._feedback!}..remove('correct');
          }))
        else
          _button(instantVocabulary && _questions.length > 1 ? 'Câu tiếp theo' : 'Tiếp tục', _load),
      ]);
    }
    return _panel([
      Text(
          _next['action'] == 'review_due'
              ? 'Ôn tập đến hạn'
              : 'Câu ${_questionTotal - _questions.length + 1}/$_questionTotal · Lượt ${_next['round'] ?? 1}',
          style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
      if (_retainedCorrect > 0) ...[
        const SizedBox(height: 10),
        _callout(
            'Đã giữ kết quả $_retainedCorrect câu đúng. Lượt này chỉ làm các câu còn sai.'),
      ],
      if (_next['action'] == 'vocab_test') ...[
        const SizedBox(height: 10),
        Text(_isKana
            ? 'Đáp án và kết quả sẽ hiển thị sau khi bạn nộp câu cuối.'
            : 'Kiểm tra từng câu để xem đáp án và cách dùng từ ngay.'),
      ],
      const SizedBox(height: 16),
      Container(
        width: double.infinity,
        padding: compact
            ? const EdgeInsets.fromLTRB(14, 16, 14, 18)
            : const EdgeInsets.fromLTRB(20, 20, 20, 24),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF2F6),
          border: Border.all(color: const Color(0xFFE9A9BE), width: 1.5),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('CÂU HỎI', style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            )),
            const SizedBox(height: 10),
            JapaneseText('${question['prompt']}', style: theme.textTheme.headlineSmall?.copyWith(
              fontSize: compact ? 22 : 28,
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
              height: 1.35,
            )),
            if (question['sentence_ja'] case final String sentence) ...[
              const SizedBox(height: 20),
              Container(
                width: double.infinity,
                padding: compact
                    ? const EdgeInsets.symmetric(horizontal: 14, vertical: 18)
                    : const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: const [
                    BoxShadow(color: Color(0x140D1220), blurRadius: 12, offset: Offset(0, 4)),
                  ],
                ),
                child: JapaneseText(sentence,
                  style: TextStyle(
                    fontSize: compact ? 26 : 32,
                    fontWeight: FontWeight.w700,
                    height: 1.6,
                    color: Color(0xFF271B22),
                  )),
              ),
            ],
          ],
        ),
      ),
      if (question['translation_vi'] != null) ...[
        const SizedBox(height: 10),
        Text(question['translation_vi'] as String,
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: colors.onSurfaceVariant)),
      ],
      const SizedBox(height: 16),
      ExerciseInput(
        question: question,
        controller: _answer,
        enabled: !_busy && _pending == null,
        onChanged: (value) {
          if (_answer.text != value) _answer.text = value;
          setState(() {});
        },
        onSubmit: _submit,
      ),
      _button(
          _pending != null ? 'Gửi lại câu trả lời'
              : _isKana && _next['action'] == 'vocab_test'
                  ? (_questions.length == 1 ? 'Nộp bài' : 'Câu tiếp theo')
                  : 'Kiểm tra đáp án',
          _pending != null || ExerciseInput.ready(question, _answer.text)
              ? _submit
              : null),
    ]);
  }

  Widget _stage() {
    if (_readingWords) return _lesson(true);
    if (_markedRound != null) return _markedPractice();
    if (_speakingCards case final List<Map> cards) {
      final practice = (_bundle['unit'] as Map)['speaking_practice'] as Map;
      return _panel([SpeakingPractice(cards: cards, objective: practice['objective_vi'] as String,
          onSpeak: _speakWord, audioPlaying: _audioPlaying,
          onClose: () => setState(() => _speakingCards = null))]);
    }
    if (_feedback?['round_complete'] == true &&
        _feedback?['round_results'] is List && !_feedback!.containsKey('correct')) {
      return _vocabularyResults(_feedback!);
    }
    if (_isKana && _next['action'] == 'flashcards') {
      return KanaLesson(unit: _bundle['unit'] as Map, busy: _busy,
        onSpeak: _speakWord,
        onComplete: () => _act(() => widget.api.acknowledge('flashcards')));
    }
    switch (_next['action']) {
      case 'complete_prerequisites':
      case 'flashcards':
        return _lesson(true);
      case 'grammar_lesson':
        return _lesson(false);
      case 'vocab_test':
      case 'grammar_test':
      case 'integration':
      case 'review_due':
        return _test();
      case 'remediate':
        final stage = _next['stage'] as String;
        final state = (_progress['state'] as Map)[stage] as Map;
        final score = (((state['round_accuracy'] ??
                    state['first_attempt_accuracy']) as num) *
                100)
            .round();
        return _panel([
          Text('Kết quả: $score% • Cần đạt 80%',
              style: const TextStyle(fontSize: 22)),
          const Text(
              'Xem lại các mục dưới đây rồi sửa những câu còn sai. Các câu đã đúng được giữ kết quả.'),
          ...(_bundle['items'] as List)
              .where((i) =>
                  (_next['incorrect_item_ids'] as List).contains(i['item_id']))
              .map((i) => ListTile(
                  title:
                      JapaneseText('${i['source']['word'] ?? i['source']['pattern']}'),
                  subtitle:
                      Text('${i['translation_vi'] ?? i['explanation_vi']}'))),
          _button(
              'Làm lại các câu sai', () => _act(() => widget.api.retry(stage))),
        ]);
      case 'shadowing_handoff':
      case 'session_complete':
        return _summary();
      default:
        return _panel([
          const Text('Chưa xác định được bước học.'),
          _button('Tải lại', _load)
        ]);
    }
  }

  List<Widget> _vocabularyExplanation(Map feedback) {
    final reason = feedback['vocabulary_reason_vi'] ?? feedback['explanation_vi'];
    final sentence = feedback['completed_sentence_ja'];
    final colors = Theme.of(context).colorScheme;
    return [
      if (reason is String && reason.trim().isNotEmpty) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.tertiaryContainer,
            border: Border.all(color: colors.tertiary, width: 2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.lightbulb, color: colors.tertiary),
                const SizedBox(width: 8),
                Expanded(child: Text('Vì sao chọn đáp án này?',
                    style: Theme.of(context).textTheme.titleMedium)),
              ]),
              const SizedBox(height: 8),
              JapaneseText(reason),
            ],
          ),
        ),
      ],
      if (sentence is String && sentence.isNotEmpty) ...[
        const SizedBox(height: 8),
        _callout('Câu hoàn chỉnh: $sentence'),
      ],
    ];
  }

  Widget _vocabularyResults(Map result) {
    final score = result['stage_result'] as Map;
    final rows = result['round_results'] as List;
    final correct = rows.where((r) => r['correct'] == true).length;
    return _panel([
      if (_cheer != null && result['feedback_deferred'] == true)
        QuizCheer(answered: rows.length, total: (score['total'] as int?) ?? rows.length, kind: _cheer!),
      Text(_isKana ? 'Kết quả nhận diện chữ' : 'Kết quả trắc nghiệm từ vựng', style: Theme.of(context).textTheme.headlineSmall),
      const SizedBox(height: 12),
      Text('Đúng $correct/${rows.length} câu · ${((score['round_accuracy'] as num? ?? 0) * 100).round()}%'),
      if ((score['retained_correct'] as num? ?? 0) > 0)
        Text('Đã giữ kết quả ${score['retained_correct']} câu đúng từ lượt trước.'),
      const SizedBox(height: 12),
      const Text('Xem đáp án và giải thích từng câu bên dưới.'),
      for (var i = 0; i < rows.length; i++)
        Material(
          color: Colors.transparent,
          child: ExpansionTile(
          title: Text('Câu ${i + 1} · ${rows[i]['correct'] == true ? 'Đúng' : 'Chưa đúng'}'),
          childrenPadding: const EdgeInsets.all(12),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            JapaneseText('${rows[i]['question']?['sentence_ja'] ?? rows[i]['question']?['prompt'] ?? ''}'),
            JapaneseText('Bạn chọn: ${rows[i]['answer_display'] ?? rows[i]['answer']}'),
            JapaneseText('Đáp án: ${(rows[i]['accepted_answers'] as List? ?? []).join(' / ')}'),
            const SizedBox(height: 8),
            if (_isKana)
              JapaneseText('${rows[i]['explanation_vi'] ?? ''}')
            else
              ..._vocabularyExplanation(rows[i] as Map),
            for (final note in rows[i]['vocabulary_notes'] as List? ?? []) ...[
              const SizedBox(height: 8),
              _vocabularyDetails(note as Map),
            ],
          ],
          ),
        ),
      _button('Tiếp tục', _load),
    ]);
  }

  Widget _summary() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final state = _progress['state'] as Map? ?? {};
    return _panel([
      Icon(Icons.task_alt, color: colors.primary, size: 56),
      const Text('Đã hoàn tất buổi học',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
      const SizedBox(height: 16),
      Text('Kết quả bài học', style: theme.textTheme.titleMedium),
      if ((_bundle['unit'] as Map?)?['unit_id'] == 'n5-25-u025' &&
          widget.api is HttpCurriculumApi)
        AchievementCollection(uid: (widget.api as HttpCurriculumApi).uid),
      for (final stage in _studyStages.keys.where((s) => s != 'flashcards' && s != 'grammar_lesson'))
        Builder(builder: (context) {
          final result = state[stage] as Map? ?? {};
          final accuracy = result['mastery_accuracy'] ??
              result['round_accuracy'] ??
              result['first_attempt_accuracy'];
          return ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(_studyStages[stage]!),
            subtitle: accuracy is num && result['first_attempt_accuracy'] is num
                ? Text(
                    'Lần đầu: ${((result['first_attempt_accuracy'] as num) * 100).round()}%')
                : null,
            trailing: Text(accuracy is num
                ? '${(accuracy * 100).round()}%'
                : _completed(stage)
                    ? 'Đạt'
                    : 'Chưa có kết quả'),
          );
        }),
      const SizedBox(height: 8),
      Text(_isKana ? 'Các hàng chữ đã được lên lịch ôn. Bạn có thể bắt đầu Unit 01.' : 'Từ và ngữ pháp đã được lên lịch ôn.'),
      const SizedBox(height: 8),
      _button('Quay về lộ trình học', () => Navigator.of(context).pop()),
    ]);
  }

  bool _completed(String stage) =>
      ((_progress['state'] as Map?)?[stage] as Map?)?['completed'] == true;

  String? get _activeStage => _readingWords || _next['action'] == 'complete_prerequisites'
      ? 'flashcards'
      : _next['stage'] as String?;

  Widget _stepList() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _panel([
      Text('Các bước trong bài',
          style: theme.textTheme.titleMedium
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 12),
      if (_progress['vocab_test_results'] is Map && _next['action'] != 'vocab_test')
        TextButton(
          onPressed: () => setState(() => _feedback = Map<String, dynamic>.from(_progress['vocab_test_results'])),
          child: Text(_isKana ? 'Xem kết quả nhận diện chữ' : 'Xem kết quả trắc nghiệm từ vựng'),
        ),
      for (final (index, entry) in _studyStages.entries.indexed)
        Container(
          margin: const EdgeInsets.only(bottom: 4),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: _activeStage == entry.key
                ? colors.primaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor:
                    _activeStage == entry.key || _completed(entry.key)
                        ? colors.primary
                        : colors.surface,
                foregroundColor:
                    _activeStage == entry.key || _completed(entry.key)
                        ? colors.onPrimary
                        : colors.onSurfaceVariant,
                child: _completed(entry.key)
                    ? const Icon(Icons.check_rounded, size: 16)
                    : Text('${index + 1}',
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(entry.value,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: _activeStage == entry.key
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                        fontWeight: _activeStage == entry.key
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ))),
            ],
          ),
        ),
    ]);
  }

  Widget _lessonHeader(Map unit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final number = unit['sequence'] ??
        int.tryParse('${unit['unit_id']}'.split('-u').last) ??
        1;
    final active = _activeStage;
    final index = _studyStages.keys.toList().indexOf(active ?? '');
    final stageLabel = _readingWords ? 'Luyện đọc từ vựng' : switch (_next['action']) {
      'review_due' => 'Ôn tập đến hạn',
      'session_complete' || 'shadowing_handoff' => 'Đã hoàn thành',
      _ => _studyStages[active] ?? 'Bài học',
    };
    final authoredTitle = unit['title_ja']?.toString().trim();
    final title = _isKana
        ? 'ひらがな・カタカナ'
        : authoredTitle != null && authoredTitle.isNotEmpty
            ? authoredTitle
            : _n5LessonTitles[unit['unit_id']] ??
                unit['title_vi']?.toString() ?? '日本語のレッスン';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
            _isKana ? 'N5 · 文字' : '${unit['level'] ?? 'N5'} · ${number.toString().padLeft(2, '0')}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w800,
            )),
        const SizedBox(height: 6),
        JapaneseText(title,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            )),
        const SizedBox(height: 16),
        Text(
            index < 0
                ? stageLabel
                : 'Bước ${index + 1}/${_studyStages.length} · $stageLabel',
            style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
        const SizedBox(height: 8),
        Row(children: [
          for (final stage in _studyStages.keys)
            Expanded(
                child: Container(
              height: 5,
              margin: const EdgeInsets.only(right: 4),
              decoration: BoxDecoration(
                color: _completed(stage) || active == stage
                    ? colors.primary
                    : colors.outlineVariant,
                borderRadius: BorderRadius.circular(4),
              ),
            )),
        ]),
      ],
    );
  }

  Widget _activity(Map unit) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final items = {
      for (final item in _bundle['items'] as List) item['item_id']: item
    };
    final dueCount = _reviews.where((review) => review['due'] == true).length;
    final orderedMistakes = [
      ..._mistakes.where((mistake) => mistake['marked'] == true),
      ..._mistakes.where((mistake) => mistake['marked'] != true),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: colors.outlineVariant)),
          clipBehavior: Clip.antiAlias,
          child: Column(children: [
            ExpansionTile(
              leading: const Icon(Icons.event_repeat_outlined),
              title: Text('Ôn tập · ${_reviews.length}'),
              subtitle: Text(dueCount > 0
                  ? '$dueCount mục đến hạn'
                  : 'Lịch ôn từ và ngữ pháp'),
              children: [
                if (_reviews.isEmpty)
                  const ListTile(
                      subtitle:
                          Text('Lịch ôn sẽ xuất hiện sau khi bạn làm bài.')),
                for (final review in _reviews)
                  Builder(builder: (context) {
                    final item = items[review['item_id']]?['source'] as Map?;
                    final due =
                        DateTime.tryParse('${review['due_at']}')?.toLocal();
                    return ListTile(
                      title: JapaneseText(
                          '${item?['word'] ?? item?['pattern'] ?? review['item_id']}'),
                      subtitle: Text(review['due'] == true
                          ? 'Đến hạn ôn'
                          : due == null
                              ? 'Đã lên lịch'
                              : 'Ôn ngày ${due.day}/${due.month}/${due.year}'),
                    );
                  }),
              ],
            ),
            Divider(height: 1, color: colors.outlineVariant),
            ExpansionTile(
              leading: const Icon(Icons.fact_check_outlined),
              title: Text('Lịch sử lỗi · ${_mistakes.length}'),
              subtitle: _markedMistakes.isEmpty
                  ? null
                  : Text('${_markedMistakes.length} câu đã đánh dấu để xem lại'),
              children: [
                if (_mistakes.isEmpty)
                  const ListTile(subtitle: Text('Chưa có lỗi cần xem lại.')),
                for (final mistake in orderedMistakes)
                  ExpansionTile(
                    key: ValueKey('mistake-${mistake['exercise_id']}-${mistake['timestamp']}'),
                    leading: Icon(mistake['marked'] == true
                        ? Icons.bookmark : Icons.error_outline,
                        color: mistake['marked'] == true ? colors.primary : colors.error),
                    title: JapaneseText('${mistake['sentence_ja'] ?? mistake['prompt'] ?? 'Câu trả lời của bạn'}'),
                    subtitle: Text(mistake['marked'] == true
                        ? 'Đã đánh dấu để xem lại' : 'Chạm để xem cách sửa'),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _answerFeedback('Bạn đã chọn',
                          '${mistake['answer_display'] ?? mistake['answer']}',
                          correct: false),
                      if (mistake['accepted_answers'] is List)
                        _answerFeedback('Đáp án đúng',
                            (mistake['accepted_answers'] as List).join(' / '),
                            correct: true),
                      const SizedBox(height: 12),
                      ..._vocabularyExplanation(mistake as Map),
                      if (widget.api is MistakeMarkApi)
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _markMistake(
                              mistake['exercise_id'].toString(),
                              !_markedMistakes.contains(mistake['exercise_id'])),
                          icon: Icon(_markedMistakes.contains(mistake['exercise_id'])
                              ? Icons.bookmark_remove_outlined
                              : Icons.bookmark_add_outlined),
                          label: Text(_markedMistakes.contains(mistake['exercise_id'])
                              ? 'Bỏ đánh dấu' : 'Đánh dấu để xem lại'),
                        ),
                    ],
                  ),
              ],
            ),
          ]),
        ),
        if (unit['attribution'] != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 0),
            child: Text('${unit['attribution']} · CC BY-SA 4.0',
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colors.onSurfaceVariant)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final unit = _bundle['unit'] as Map?;
    final practice = unit?['speaking_practice'] as Map?;
    return FuriganaScope(texts: {..._furiganaTexts, ...FuriganaScope.collect(_feedback)}, child: Scaffold(
      appBar: AppBar(title: const Text('Bài học'), actions: [
        IconButton(
          onPressed: _loading || _busy || _pending != null ? null : _load,
          icon: const Icon(Icons.refresh_rounded),
          tooltip: 'Tải lại tiến độ',
        ),
        const SizedBox(width: 8),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : LayoutBuilder(builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              return ListView(
                padding:
                    EdgeInsets.fromLTRB(wide ? 32 : 16, 16, wide ? 32 : 16, 32),
                children: [
                  Center(
                      child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1060 : 640),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_error != null) ...[
                            _panel([
                              Text(_error!,
                                  style: TextStyle(color: colors.error)),
                              if (unit == null) _button('Thử lại', _load),
                            ]),
                            const SizedBox(height: 16),
                          ],
                          if (unit != null) ...[
                            _lessonHeader(unit),
                            if (!_readingWords && _markedRound == null && _speakingCards == null)
                              Wrap(spacing: 8, children: [
                                if (!_isKana && _completed('flashcards'))
                                  OutlinedButton.icon(
                                    onPressed: _busy || _audioPlaying || _pending != null
                                        ? null : () => setState(() => _readingWords = true),
                                    icon: const Icon(Icons.mic_none_rounded),
                                    label: const Text('Luyện đọc từ vựng')),
                                if (!_isKana && _completed('flashcards') && widget.api is FlashcardMarkApi)
                                  OutlinedButton.icon(
                                    onPressed: _busy || _pending != null ? null : () => _openMarkedRound(browse: true),
                                    icon: const Icon(Icons.style_outlined),
                                    label: const Text('Xem lại thẻ từ')),
                                if (_markedWords.isNotEmpty)
                                  OutlinedButton.icon(
                                    onPressed: _busy || _pending != null ? null : _openMarkedRound,
                                    icon: const Icon(Icons.bookmarks_outlined),
                                    label: Text('Ôn từ đã đánh dấu (${_markedWords.length})')),
                                if (_completed('grammar_lesson') && practice != null &&
                                    (practice['cards'] as List).isNotEmpty)
                                  OutlinedButton.icon(
                                    onPressed: _busy || _pending != null ? null : () => _openSpeaking(practice),
                                    icon: const Icon(Icons.record_voice_over_outlined),
                                    label: const Text('Luyện nghe–đáp')),
                              ]),
                            const SizedBox(height: 22),
                            if (wide)
                              Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: _stage()),
                                    const SizedBox(width: 20),
                                    SizedBox(
                                        width: 300,
                                        child: Column(children: [
                                          _stepList(),
                                          const SizedBox(height: 16),
                                          _activity(unit),
                                        ])),
                                  ])
                            else ...[
                              _stage(),
                              const SizedBox(height: 16),
                              _activity(unit),
                            ],
                          ],
                        ]),
                  )),
                ],
              );
            }),
    ));
  }
}
