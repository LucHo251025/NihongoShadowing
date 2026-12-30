import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/core/widgets/content_width.dart';
import 'package:flutter_application_1/features/shadowing/presentation/components/weekly_accuracy_chart.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_screen.dart';
import 'package:flutter_application_1/features/shadowing/services/pronunciation_api.dart';

/// The words a learner still misreads, and how their accuracy changes by week.
class PronunciationProfileScreen extends StatefulWidget {
  final Future<PronunciationProfile> Function() loader;
  final Widget Function(int segmentId) practiceBuilder;

  const PronunciationProfileScreen({
    super.key,
    this.loader = loadPronunciationProfile,
    this.practiceBuilder = _practice,
  });

  static Widget _practice(int segmentId) =>
      ShadowingScreen(segmentId: segmentId);

  @override
  State<PronunciationProfileScreen> createState() =>
      _PronunciationProfileScreenState();
}

class _PronunciationProfileScreenState
    extends State<PronunciationProfileScreen> {
  late Future<PronunciationProfile> _profile = widget.loader();

  void _reload() {
    final profile = widget.loader();
    setState(() {
      _profile = profile;
    });
  }

  Future<void> _practise(int segmentId) async {
    await Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => widget.practiceBuilder(segmentId)),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground(context),
      appBar: AppBar(
        title: const Text('Hồ sơ phát âm'),
        backgroundColor: AppColors.scaffoldBackground(context),
        foregroundColor: AppColors.primaryText(context),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      body: SafeArea(
        top: false,
        child: FutureBuilder<PronunciationProfile>(
          future: _profile,
          builder: (context, snapshot) {
            // While reloading, the previous profile stays on screen.
            if (snapshot.connectionState != ConnectionState.done &&
                !snapshot.hasData) {
              return Center(
                child: CircularProgressIndicator(
                    color: AppColors.accent(context)),
              );
            }
            if (snapshot.hasError) {
              return _Message(
                title: 'Chưa tải được hồ sơ phát âm',
                body: 'Kiểm tra kết nối rồi thử lại.',
                action: 'Thử lại',
                onPressed: _reload,
              );
            }
            final profile = snapshot.data!;
            if (profile.attempts == 0) {
              return _Message(
                title: 'Chưa có lần đọc nào',
                body: 'Hãy đọc vài câu Shadowing. Từ bạn đọc sai sẽ hiện ở đây '
                    'để luyện lại.',
                action: 'Chọn bài Shadowing',
                onPressed: () => Navigator.maybePop(context),
              );
            }
            return _content(profile);
          },
        ),
      ),
    );
  }

  Widget _content(PronunciationProfile profile) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: ContentWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _Heading('Độ chính xác theo tuần'),
                  const SizedBox(height: 4),
                  _Note(_trend(profile)),
                  const SizedBox(height: 12),
                  WeeklyAccuracyChart(weeks: profile.weeks),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const _Heading('Từ cần luyện thêm'),
            const SizedBox(height: 4),
            _Note(profile.words.isEmpty
                ? 'Lần đọc gần nhất của mỗi câu đều không còn từ sai.'
                : 'Đọc lại câu đúng thì từ sẽ tự rời danh sách.'),
            const SizedBox(height: 12),
            for (final word in profile.words)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _WordCard(
                  word: word,
                  onPractise: word.segmentId == null
                      ? null
                      : () => _practise(word.segmentId!),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Compares the two most recent weeks with practice.
  String _trend(PronunciationProfile profile) {
    final practiced =
        profile.weeks.where((week) => week.accuracy != null).toList();
    final total = '${profile.attempts} lần đọc trong 8 tuần';
    if (practiced.length < 2) return '$total.';
    final change = practiced.last.accuracy! -
        practiced[practiced.length - 2].accuracy!;
    if (change == 0) return '$total. Điểm giữ nguyên so với tuần luyện trước.';
    return '$total. ${change > 0 ? 'Tăng' : 'Giảm'} ${change.abs()} điểm so với '
        'tuần luyện trước.';
  }
}

class _WordCard extends StatelessWidget {
  final HardWord word;
  final VoidCallback? onPractise;

  const _WordCard({required this.word, required this.onPractise});

  @override
  Widget build(BuildContext context) {
    final primary = AppColors.primaryText(context);
    final secondary = AppColors.secondaryText(context);
    final start = word.sentence.indexOf(word.word);
    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(word.word,
                        style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: primary)),
                    if (word.reading.isNotEmpty && word.reading != word.word)
                      Text(word.reading,
                          style: TextStyle(fontSize: 15, color: secondary)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text('Sai ${word.times} lần',
                    style: TextStyle(fontSize: 13, color: secondary)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 16, height: 1.5, color: primary),
              children: start < 0
                  ? [TextSpan(text: word.sentence)]
                  : [
                      TextSpan(text: word.sentence.substring(0, start)),
                      TextSpan(
                        text: word.word,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.accent(context),
                        ),
                      ),
                      TextSpan(
                          text: word.sentence
                              .substring(start + word.word.length)),
                    ],
            ),
          ),
          if (word.translation.isNotEmpty)
            Text(word.translation,
                style: TextStyle(fontSize: 14, height: 1.5, color: secondary)),
          if (onPractise != null) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.learningAction,
                foregroundColor: Colors.white,
              ),
              onPressed: onPractise,
              icon: const Icon(Icons.mic_rounded, size: 18),
              label: const Text('Luyện lại câu này'),
            ),
          ],
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;
  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.surface(context),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border(context)),
        ),
        child: child,
      );
}

class _Heading extends StatelessWidget {
  final String text;
  const _Heading(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: AppColors.primaryText(context),
        ),
      );
}

class _Note extends StatelessWidget {
  final String text;
  const _Note(this.text);

  @override
  Widget build(BuildContext context) => Text(
        text,
        style: TextStyle(
            fontSize: 14, height: 1.4, color: AppColors.secondaryText(context)),
      );
}

class _Message extends StatelessWidget {
  final String title;
  final String body;
  final String action;
  final VoidCallback onPressed;

  const _Message({
    required this.title,
    required this.body,
    required this.action,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              children: [
                _Heading(title),
                const SizedBox(height: 8),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      height: 1.5, color: AppColors.secondaryText(context)),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.learningAction,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: onPressed,
                  child: Text(action),
                ),
              ],
            ),
          ),
        ),
      );
}
