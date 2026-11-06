import 'dart:math';
import 'package:flutter/material.dart';
import '../services/curriculum_api.dart';
import 'study_theme.dart';

class CurriculumScreen extends StatelessWidget {
  final CurriculumApi api;
  const CurriculumScreen({super.key, required this.api});

  @override
  Widget build(BuildContext context) =>
      Theme(data: studyTheme(context), child: _StudyLesson(api: api));
}

class _StudyLesson extends StatefulWidget {
  final CurriculumApi api;
  const _StudyLesson({required this.api});

  @override
  State<_StudyLesson> createState() => _StudyLessonState();
}

class _StudyLessonState extends State<_StudyLesson> {
  final _answer = TextEditingController();
  Map<String, dynamic> _bundle = {}, _progress = {}, _next = {};
  List<dynamic> _questions = [], _reviews = [], _mistakes = [];
  Map<String, dynamic>? _feedback, _pending;
  bool _loading = true, _busy = false, _flipped = false;
  String? _error;
  int _cardIndex = 0;
  int _questionTotal = 0;
  DateTime _questionShownAt = DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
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
      final next = Map<String, dynamic>.from(progress['next_action']);
      List<dynamic> questions = [];
      var questionTotal = 0;
      if (['vocab_test', 'grammar_test', 'integration']
          .contains(next['action'])) {
        final response = await widget.api.questions(next['stage'] as String);
        final round = response['questions'] as List;
        questionTotal = round.length;
        questions = round.where((q) => q['answered'] != true).toList();
      }
      if (!mounted) return;
      setState(() {
        _bundle = Map<String, dynamic>.from(data[0]);
        _progress = progress;
        _next = next;
        _reviews = data[2] as List;
        _mistakes = data[3] as List;
        _questions = questions;
        _questionTotal = questionTotal;
        _feedback = null;
        _pending = null;
        _loading = false;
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

  Future<void> _act(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) await _load();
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
        (_pending == null && _answer.text.trim().isEmpty)) {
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
      if (mounted) {
        setState(() {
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

  Widget _button(String label, VoidCallback action) => Padding(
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
    final item = items[_cardIndex] as Map;
    final source = item['source'] as Map;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final last = _cardIndex + 1 == items.length;
    final needsKana = _next['action'] == 'complete_prerequisites';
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
      if (vocab)
        Container(
          constraints: const BoxConstraints(minHeight: 242),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: _flipped ? colors.primaryContainer : colors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _flipped ? 'CÁCH ĐỌC VÀ NGHĨA' : 'TỪ TIẾNG NHẬT',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: _flipped
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                  letterSpacing: 1.3,
                ),
              ),
              const SizedBox(height: 14),
              Text('${source['word']}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 54,
                    height: 1.18,
                    fontWeight: FontWeight.w700,
                    color:
                        _flipped ? colors.onPrimaryContainer : colors.onSurface,
                  )),
              const SizedBox(height: 12),
              if (_flipped) ...[
                Text('${source['reading']}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(color: colors.onPrimaryContainer)),
                const SizedBox(height: 6),
                Text('${item['translation_vi']}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge
                        ?.copyWith(color: colors.onPrimaryContainer)),
                if (item['reading_note_vi'] case final String note)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(note,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: colors.onPrimaryContainer)),
                  ),
              ] else
                Text('Thử nhớ cách đọc và nghĩa trước khi lật thẻ.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: colors.onSurfaceVariant)),
            ],
          ),
        )
      else ...[
        Text('${source['pattern']}',
            style: theme.textTheme.headlineLarge
                ?.copyWith(color: colors.primary, fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text('${item['explanation_vi']}', style: theme.textTheme.bodyLarge),
        const SizedBox(height: 16),
        _callout('Cấu trúc: ${source['formation']}'),
        ...((source['examples'] as List?) ?? [])
            .take(2)
            .map((example) => Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${example['ja']}',
                          style: theme.textTheme.titleMedium),
                      Text('${example['vi'] ?? example['en'] ?? ''}',
                          style: theme.textTheme.bodyMedium),
                    ],
                  ),
                )),
      ],
      if (vocab && last && _flipped && needsKana) ...[
        const SizedBox(height: 12),
        const Text(
            'Xác nhận bạn đọc được hiragana và katakana để sang bài kiểm tra.'),
      ],
      if (vocab && !_flipped)
        _button('Lật thẻ', () => setState(() => _flipped = true))
      else
        _button(
            last
                ? (needsKana
                    ? 'Tôi đọc được kana · Sang kiểm tra'
                    : 'Đã học xong • Tiếp tục')
                : 'Tiếp theo', () {
          if (last) {
            _act(() async {
              if (needsKana) await widget.api.confirmKana();
              await widget.api
                  .acknowledge(vocab ? 'flashcards' : 'grammar_lesson');
            });
          } else {
            setState(() {
              _cardIndex++;
              _flipped = false;
            });
          }
        }),
      if (_cardIndex > 0)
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

  Widget _callout(String text) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(text),
    );
  }

  Widget _test() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final question = _question;
    if (question == null) {
      return _panel(
          [const Text('Đang đồng bộ câu hỏi.'), _button('Tải lại', _load)]);
    }
    if (_feedback != null) {
      final score = _feedback!['stage_result'] as Map?;
      final correct = _feedback!['correct'] == true;
      return _panel([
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
        _callout(
            'Đáp án: ${(_feedback!['accepted_answers'] as List).join(' / ')}'),
        const SizedBox(height: 12),
        Text('${_feedback!['explanation_vi']}'),
        if (score != null)
          Text('Đã trả lời ${score['answered']}/${score['total']} câu.'),
        _button('Tiếp tục', _load),
      ]);
    }
    return _panel([
      Text(
          _next['action'] == 'review_due'
              ? 'Ôn tập đến hạn'
              : 'Câu ${_questionTotal - _questions.length + 1}/$_questionTotal · Lượt ${_next['round'] ?? 1}',
          style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
      const SizedBox(height: 16),
      Text('${question['prompt']}', style: const TextStyle(fontSize: 22)),
      const SizedBox(height: 16),
      TextField(
          controller: _answer,
          enabled: !_busy && _pending == null,
          decoration: const InputDecoration(
              labelText: 'Câu trả lời của bạn',
              border: OutlineInputBorder(),
              hintText: 'Nhập đáp án',
              alignLabelWithHint: true),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit()),
      _button(_pending == null ? 'Kiểm tra đáp án' : 'Gửi lại câu trả lời',
          _submit),
    ]);
  }

  Widget _stage() {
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
        final score = ((state['first_attempt_accuracy'] as num) * 100).round();
        return _panel([
          Text('Kết quả: $score% • Cần đạt 80%',
              style: const TextStyle(fontSize: 22)),
          const Text(
              'Xem lại kiến thức bên dưới rồi làm một lượt mới. Lịch sử câu trả lời của bạn đã được lưu.'),
          ...(_bundle['items'] as List)
              .where((i) =>
                  (_next['incorrect_item_ids'] as List).contains(i['item_id']))
              .map((i) => ListTile(
                  title:
                      Text('${i['source']['word'] ?? i['source']['pattern']}'),
                  subtitle:
                      Text('${i['translation_vi'] ?? i['explanation_vi']}'))),
          _button('Làm lại bài kiểm tra',
              () => _act(() => widget.api.retry(stage))),
        ]);
      case 'shadowing_handoff':
        final shadowing = (_bundle['unit'] as Map)['shadowing'] as Map;
        return _panel([
          const Text('Shadowing • Hội thoại giới thiệu',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          _callout('Đọc thành tiếng theo từng vai. Audio chưa sẵn sàng.'),
          ...(shadowing['script'] as List).map((line) => Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _callout(
                  'Vai ${line['speaker']}\n${line['ja']}\n${line['reading']}\n${line['vi']}'))),
          _button('Hoàn tất buổi học với kịch bản',
              () => _act(() => widget.api.acknowledge('shadowing_handoff'))),
        ]);
      case 'session_complete':
        return _panel([
          Icon(Icons.task_alt,
              color: Theme.of(context).colorScheme.primary, size: 56),
          const Text('Đã hoàn tất buổi học',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
          const Text(
              'Từ và ngữ pháp đã được lên lịch ôn. Quay lại để kiểm tra khả năng ghi nhớ sau vài ngày.'),
          _button('Cập nhật lịch ôn', _load),
        ]);
      default:
        return _panel([
          const Text('Chưa xác định được bước học.'),
          _button('Tải lại', _load)
        ]);
    }
  }

  bool _completed(String stage) =>
      ((_progress['state'] as Map?)?[stage] as Map?)?['completed'] == true;

  String? get _activeStage => _next['action'] == 'complete_prerequisites'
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
      for (final (index, entry) in studyStages.entries.indexed)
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
    final active = _activeStage;
    final index = studyStages.keys.toList().indexOf(active ?? '');
    final stageLabel = switch (_next['action']) {
      'review_due' => 'Ôn tập đến hạn',
      'session_complete' => 'Đã hoàn thành',
      _ => studyStages[active] ?? 'Bài học',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${unit['level'] ?? 'N5'}  /  UNIT 01',
            style: theme.textTheme.labelLarge?.copyWith(
              color: colors.primary,
              letterSpacing: 1.6,
              fontWeight: FontWeight.w800,
            )),
        const SizedBox(height: 8),
        Text('${unit['title_vi'] ?? 'Giới thiệu bản thân'}',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.15,
            )),
        const SizedBox(height: 8),
        Text('${unit['objective_vi'] ?? ''}',
            style: theme.textTheme.bodyLarge
                ?.copyWith(color: colors.onSurfaceVariant)),
        const SizedBox(height: 18),
        Text(
            index < 0
                ? stageLabel
                : 'Bước ${index + 1}/${studyStages.length} · $stageLabel',
            style: theme.textTheme.labelLarge?.copyWith(color: colors.primary)),
        const SizedBox(height: 8),
        Row(children: [
          for (final stage in studyStages.keys)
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
                      title: Text(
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
              children: [
                if (_mistakes.isEmpty)
                  const ListTile(subtitle: Text('Chưa có lỗi cần xem lại.')),
                for (final mistake in _mistakes)
                  ListTile(
                    title:
                        Text('${mistake['prompt'] ?? 'Câu trả lời của bạn'}'),
                    subtitle: Text(
                        '${mistake['answer']}\n${mistake['explanation_vi'] ?? ''}'),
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
    return Scaffold(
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
    );
  }
}
