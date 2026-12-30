import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../roleplay_service.dart';
import '../roleplay_theme.dart';
import 'grammar_feedback_box.dart';

/// Feedback on a whole conversation: what went well, lines worth saying
/// differently and what to practise next.
class SessionReview extends StatefulWidget {
  /// A review from an earlier visit; when null, [load] asks for one.
  final Map<String, dynamic>? saved;
  final Future<Map<String, dynamic>> Function() load;

  const SessionReview({super.key, this.saved, required this.load});

  @override
  State<SessionReview> createState() => _SessionReviewState();
}

class _SessionReviewState extends State<SessionReview>
    with AutomaticKeepAliveClientMixin {
  late Future<Map<String, dynamic>> _review =
      widget.saved == null ? widget.load() : Future.value(widget.saved);

  // Scrolling away must not ask for the review again.
  @override
  bool get wantKeepAlive => true;

  void _retry() {
    final review = widget.load();
    setState(() {
      _review = review;
    });
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder<Map<String, dynamic>>(
      future: _review,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const _Panel(children: [
            Row(children: [
              SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: RoleplayTheme.accent),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('AI đang đọc lại buổi chat của bạn...')),
            ]),
          ]);
        }
        if (snapshot.hasError) {
          final error = snapshot.error;
          final limit =
              error is RoleplayRequestException ? error.limitMessage : null;
          return _Panel(children: [
            Text(limit ?? 'Chưa nhận xét được buổi chat này.'),
            if (limit == null)
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: RoleplayTheme.accentInk(context),
                  padding: EdgeInsets.zero,
                ),
                onPressed: _retry,
                child: const Text('Thử lại'),
              ),
          ]);
        }

        final review = snapshot.data!;
        final improvements = (review['improvements'] as List<dynamic>? ?? [])
            .cast<Map<String, dynamic>>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Panel(children: [
              const _Label('Bạn làm tốt'),
              Text(review['praise'], style: const TextStyle(height: 1.5)),
              const SizedBox(height: 14),
              const _Label('Lần tới hãy luyện'),
              Text(review['next_step'], style: const TextStyle(height: 1.5)),
            ]),
            if (improvements.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Câu nên nói lại',
                  style: Theme.of(context).textTheme.titleLarge),
              for (final item in improvements)
                GrammarFeedbackBox(
                  error: item['original'],
                  correction: item['better'],
                  explanation: [
                    if ((item['translation'] ?? '').isNotEmpty)
                      'Nghĩa: ${item['translation']}',
                    if ((item['explanation'] ?? '').isNotEmpty)
                      item['explanation'],
                  ].join('\n'),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _Panel extends StatelessWidget {
  final List<Widget> children;
  const _Panel({required this.children});

  @override
  Widget build(BuildContext context) => Card(
        shape: RoleplayTheme.cardShape,
        color: AppColors.surface(context),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: children,
            ),
          ),
        ),
      );
}

class _Label extends StatelessWidget {
  final String text;
  const _Label(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(
          text,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: RoleplayTheme.accentInk(context),
          ),
        ),
      );
}
