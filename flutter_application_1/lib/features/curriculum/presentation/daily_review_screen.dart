import 'dart:math';

import 'package:flutter/material.dart';
import '../services/curriculum_api.dart';
import '../services/daily_review_api.dart';
import 'exercise_input.dart';
import 'japanese_text.dart';
import 'study_theme.dart';
import 'study_timer.dart';
import 'study_widgets.dart';

/// Reviews what is due today from every lesson, one short round at a time.
class DailyReviewScreen extends StatelessWidget {
  final DailyReviewApi api;
  final StudyTimeApi? timeApi;

  const DailyReviewScreen({super.key, required this.api, this.timeApi});

  @override
  Widget build(BuildContext context) => Theme(
        data: studyTheme(context),
        child: StudyTimer(api: timeApi, child: _DailyReview(api: api)),
      );
}

class _DailyReview extends StatefulWidget {
  final DailyReviewApi api;
  const _DailyReview({required this.api});

  @override
  State<_DailyReview> createState() => _DailyReviewState();
}

class _DailyReviewState extends State<_DailyReview> {
  final _answer = TextEditingController();
  final _scroll = ScrollController();
  DailyReview? _review;
  int _index = 0;
  int _correct = 0;
  // Answered on another device in the meantime, so they do not count here.
  int _skipped = 0;
  final _missed = <String>[];
  Map<String, dynamic>? _pending, _feedback;
  DateTime _shownAt = DateTime.now();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _answer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _message(Object error) => error is CurriculumApiException
      ? error.message
      : 'Không kết nối được máy chủ. Vui lòng thử lại.';

  Future<void> _load() async {
    setState(() {
      _review = null;
      _error = null;
    });
    try {
      final review = await widget.api.load();
      if (!mounted) return;
      setState(() {
        _review = review;
        _index = _correct = _skipped = 0;
        _missed.clear();
        _show();
      });
    } catch (e) {
      if (mounted) setState(() => _error = _message(e));
    }
  }

  void _show() {
    _pending = _feedback = null;
    _answer.clear();
    _shownAt = DateTime.now();
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _next() => setState(() {
        _index++;
        _error = null;
        _show();
      });

  Future<void> _submit() async {
    final item = _review!.questions[_index];
    if (_busy ||
        (_pending == null &&
            !ExerciseInput.ready(item.question, _answer.text))) {
      return;
    }
    final random = Random.secure();
    // Kept until it is saved, so sending again cannot count twice.
    _pending ??= {
      'request_id': List.generate(16,
              (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'))
          .join(),
      'exercise_id': item.question['exercise_id'],
      'answer': _answer.text.trim(),
      'hint_used': false,
      'response_ms':
          min(86400000, DateTime.now().difference(_shownAt).inMilliseconds),
    };
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final feedback = await widget.api.answer(item.unitId, _pending!);
      if (!mounted) return;
      setState(() {
        _pending = null;
        _feedback = feedback;
        if (feedback['correct'] == true) {
          _correct++;
        } else {
          _missed.add((feedback['accepted_answers'] as List).join(' / '));
        }
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
    } catch (e) {
      if (!mounted) return;
      if (e is CurriculumApiException && e.status == 409) {
        _skipped++;
        _next();
      } else {
        setState(() => _error = _message(e));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    final done = review != null && _index >= review.questions.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Ôn tập hôm nay')),
      body: SafeArea(
        child: review == null && _error == null
            ? const Center(child: CircularProgressIndicator())
            : SingleChildScrollView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: review == null
                        ? _failed()
                        : review.questions.isEmpty
                            ? _nothingDue(review)
                            : done
                                ? _summary(review)
                                : _round(review),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _button(String label, VoidCallback? onPressed) => Padding(
        padding: const EdgeInsets.only(top: 16),
        child: FilledButton(
          onPressed: _busy ? null : onPressed,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(50),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: Text(_busy ? 'Đang lưu...' : label),
        ),
      );

  Widget _errorText() => Text(_error!,
      style: TextStyle(color: Theme.of(context).colorScheme.error));

  Widget _failed() =>
      StudyPanel(children: [_errorText(), _button('Thử lại', _load)]);

  Widget _headline(IconData icon, String title, String text) {
    final theme = Theme.of(context);
    return Column(children: [
      Icon(icon, size: 48, color: theme.colorScheme.primary),
      const SizedBox(height: 10),
      Text(title,
          textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
      const SizedBox(height: 8),
      Text(text, textAlign: TextAlign.center),
    ]);
  }

  Widget _nothingDue(DailyReview review) {
    final next = review.nextDueAt;
    return StudyPanel(children: [
      _headline(
        Icons.task_alt_rounded,
        'Không có câu nào cần ôn',
        next == null
            ? 'Học xong phần trắc nghiệm của một bài, các từ trong bài sẽ được hẹn ôn ở đây.'
            : 'Lần ôn tiếp theo: ${next.day}/${next.month}.',
      ),
      _button('Về trang chủ', () => Navigator.of(context).maybePop()),
    ]);
  }

  Widget _summary(DailyReview review) {
    final answered = review.questions.length - _skipped;
    final left = review.total - review.questions.length;
    return StudyPanel(children: [
      _headline(
        Icons.celebration_outlined,
        'Đã ôn xong!',
        'Bạn trả lời đúng $_correct/$answered câu.',
      ),
      if (_missed.isNotEmpty) ...[
        const SizedBox(height: 20),
        Text('Ngày mai ôn lại',
            style: Theme.of(context).textTheme.titleMedium),
        for (final answer in _missed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('・$answer', style: const TextStyle(fontSize: 18)),
          ),
      ],
      if (left > 0) _button('Ôn tiếp $left câu còn lại', _load),
      if (left > 0)
        TextButton(
            onPressed: () => Navigator.of(context).maybePop(),
            child: const Text('Để sau'))
      else
        _button('Về trang chủ', () => Navigator.of(context).maybePop()),
    ]);
  }

  Widget _round(DailyReview review) {
    final item = review.questions[_index];
    final feedback = _feedback;
    final theme = Theme.of(context);
    final total = review.questions.length;
    return FuriganaScope(
      texts: {...item.furigana, ...FuriganaScope.collect(feedback)},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Expanded(
              child: Text(item.unitTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ),
            const SizedBox(width: 12),
            Text('Câu ${_index + 1}/$total',
                style: theme.textTheme.labelLarge
                    ?.copyWith(color: theme.colorScheme.primary)),
          ]),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (_index + (feedback == null ? 0 : 1)) / total,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
          const SizedBox(height: 16),
          if (feedback == null)
            _questionPanel(item.question)
          else
            _feedbackPanel(item.question, feedback, last: _index + 1 == total),
        ],
      ),
    );
  }

  Widget _questionPanel(Map<String, dynamic> question) => StudyPanel(children: [
        QuestionCard(question),
        if (question['translation_vi'] case final String translation) ...[
          const SizedBox(height: 10),
          Text(translation),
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
        if (_error != null) _errorText(),
        _button(
            _pending != null ? 'Gửi lại câu trả lời' : 'Kiểm tra đáp án',
            _pending != null || ExerciseInput.ready(question, _answer.text)
                ? _submit
                : null),
      ]);

  Widget _feedbackPanel(
      Map<String, dynamic> question, Map<String, dynamic> feedback,
      {required bool last}) {
    final theme = Theme.of(context);
    final correct = feedback['correct'] == true;
    final reason =
        feedback['vocabulary_reason_vi'] ?? feedback['explanation_vi'];
    return StudyPanel(children: [
      Icon(
          correct
              ? Icons.check_circle_outline_rounded
              : Icons.lightbulb_outline_rounded,
          color:
              correct ? theme.colorScheme.primary : theme.colorScheme.tertiary,
          size: 40),
      const SizedBox(height: 10),
      Text(correct ? 'Chính xác' : 'Cùng xem lại',
          textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
      const SizedBox(height: 16),
      JapaneseText(
          '${feedback['completed_sentence_ja'] ?? question['sentence_ja'] ?? question['prompt']}',
          style: theme.textTheme.titleLarge),
      if (!correct)
        if (feedback['answer_display'] case final String selected)
          AnswerResultBox('Bạn đã chọn', selected, correct: false),
      AnswerResultBox(
          'Đáp án đúng', (feedback['accepted_answers'] as List).join(' / '),
          correct: true),
      if (reason is String && reason.trim().isNotEmpty) ...[
        const SizedBox(height: 12),
        JapaneseText(reason),
      ],
      for (final note in (feedback['vocabulary_notes'] as List? ?? const [])
          .cast<Map>()) ...[
        const Divider(height: 28),
        JapaneseText('${note['word']} · ${note['meaning_vi']}',
            style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Cách đọc: ${note['reading']} · ${note['romaji']}'),
        if (note['example'] case final Map example) ...[
          const SizedBox(height: 4),
          JapaneseText('Ví dụ: ${example['ja']}'),
          Text('${example['vi']}'),
        ],
      ],
      if (!correct) ...[
        const SizedBox(height: 12),
        Text('Câu này sẽ được hẹn ôn lại vào ngày mai.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
      ],
      _button(last ? 'Xem kết quả' : 'Câu tiếp theo', _next),
    ]);
  }
}
