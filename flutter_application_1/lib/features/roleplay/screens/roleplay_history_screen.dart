import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../roleplay_service.dart';
import '../roleplay_theme.dart';
import '../widgets/roleplay_listen_button.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/grammar_feedback_box.dart';
import '../widgets/session_review.dart';

class RoleplayHistoryScreen extends StatefulWidget {
  const RoleplayHistoryScreen({super.key});

  @override
  State<RoleplayHistoryScreen> createState() => _RoleplayHistoryScreenState();
}

class _RoleplayHistoryScreenState extends State<RoleplayHistoryScreen> {
  final RoleplayService _apiService = RoleplayService();
  late Future<List<Map<String, dynamic>>> _historyFuture;

  @override
  void initState() {
    super.initState();
    _historyFuture = _apiService.getChatHistory();
  }

  Future<void> _refreshHistory() async {
    setState(() {
      _historyFuture = _apiService.getChatHistory();
    });
    await _historyFuture;
  }

  String _formatDate(dynamic rawValue) {
    if (rawValue == null) return '';

    try {
      final date = DateTime.parse(rawValue.toString()).toLocal();
      return DateFormat('dd/MM/yyyy HH:mm').format(date);
    } catch (_) {
      return rawValue.toString();
    }
  }

  String _modeLabel(String? mode) {
    return mode == 'keigo' ? 'Kính ngữ' : 'Plain';
  }

  String _messagePreview(Map<String, dynamic> session) {
    final message = (session['last_message'] ?? '').toString().trim();
    if (message.isEmpty) return 'Chưa có nội dung';

    final role = session['last_role'] == 'user' ? 'Bạn' : 'Sensei';
    return '$role: $message';
  }

  void _openSession(Map<String, dynamic> session) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => RoleplayHistoryDetailScreen(
          sessionId: session['id'] as int,
          fallbackTitle: session['scenario_title']?.toString() ?? 'Roleplay',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RoleplayTheme.canvas(context),
      appBar: AppBar(
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.primaryText(context),
        title: const Text('Lịch sử roleplay'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _historyFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: RoleplayTheme.accent),
            );
          }

          if (snapshot.hasError) {
            return _HistoryStatus(
              icon: Icons.cloud_off_rounded,
              title: 'Không tải được lịch sử',
              message: 'Kiểm tra backend rồi thử lại.',
              actionLabel: 'Thử lại',
              onPressed: _refreshHistory,
            );
          }

          final sessions = snapshot.data ?? [];
          if (sessions.isEmpty) {
            return _HistoryStatus(
              icon: Icons.history_rounded,
              title: 'Chưa có lịch sử chat',
              message:
                  'Sau khi bạn trò chuyện, các phiên roleplay sẽ xuất hiện ở đây.',
              actionLabel: 'Làm mới',
              onPressed: _refreshHistory,
            );
          }

          return RefreshIndicator(
            onRefresh: _refreshHistory,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: sessions.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final session = sessions[index];
                return _HistorySessionTile(
                  title: session['scenario_title']?.toString() ?? 'Roleplay',
                  description: session['scenario_description']?.toString(),
                  mode: _modeLabel(session['mode']?.toString()),
                  date: _formatDate(
                      session['last_message_at'] ?? session['created_at']),
                  messageCount: session['message_count'] as int? ?? 0,
                  preview: _messagePreview(session),
                  onTap: () => _openSession(session),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class RoleplayHistoryDetailScreen extends StatefulWidget {
  final int sessionId;
  final String fallbackTitle;
  final bool showSummary;
  final Duration? duration;
  final List<(String, String, String)> reviewWords;
  final RoleplayService? roleplayService;

  const RoleplayHistoryDetailScreen({
    super.key,
    required this.sessionId,
    required this.fallbackTitle,
    this.showSummary = false,
    this.duration,
    this.reviewWords = const [],
    this.roleplayService,
  });

  @override
  State<RoleplayHistoryDetailScreen> createState() =>
      _RoleplayHistoryDetailScreenState();
}

class _RoleplayHistoryDetailScreenState
    extends State<RoleplayHistoryDetailScreen> {
  late final RoleplayService _apiService =
      widget.roleplayService ?? RoleplayService();
  late Future<Map<String, dynamic>> _detailFuture;

  @override
  void initState() {
    super.initState();
    _detailFuture = _apiService.getChatHistoryDetail(widget.sessionId);
  }

  String _modeLabel(String? mode) {
    return mode == 'keigo' ? 'Lịch sự / Kính ngữ' : 'Thân mật / Plain';
  }

  List<Widget> _buildHistoryItems(List<dynamic> messages) {
    final items = <Widget>[];

    for (final rawMessage in messages) {
      if (rawMessage is! Map<String, dynamic>) continue;

      final isUser = rawMessage['role'] == 'user';
      items.add(ChatBubble(
        text: rawMessage['content']?.toString() ?? '',
        isUser: isUser,
        canListen: !isUser,
        timestamp: DateTime.tryParse(rawMessage['created_at']?.toString() ?? '')
            ?.toLocal(),
      ));

      final feedback = rawMessage['grammar_correction'];
      if (feedback is Map<String, dynamic>) {
        items.add(GrammarFeedbackBox(
          error: feedback['error']?.toString() ?? '',
          correction: feedback['correction']?.toString() ?? '',
          explanation: feedback['explanation']?.toString() ?? '',
        ));
      }
    }

    return items;
  }

  Widget _buildReview(Map<String, dynamic>? saved) => SessionReview(
        saved: saved,
        load: () => _apiService.reviewSession(widget.sessionId),
      );

  Widget _buildSummary(BuildContext context, List<dynamic> messages,
      Map<String, dynamic>? review) {
    final turns = messages.whereType<Map<String, dynamic>>().toList();
    final completed = turns.where((item) => item['role'] == 'assistant').length;
    final feedback = [
      for (final turn in turns)
        if (turn['grammar_correction']
            case final Map<String, dynamic> correction)
          correction,
    ];
    final duration = widget.duration;
    final elapsed = duration == null
        ? null
        : '${duration.inMinutes}:${(duration.inSeconds % 60).toString().padLeft(2, '0')}';
    final headings = Theme.of(context).textTheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              const Icon(Icons.check_circle_outline, color: Color(0xff14623d)),
              const SizedBox(width: 8),
              Flexible(
                  child: Text(completed > 0
                      ? 'Hoàn thành buổi luyện tập'
                      : 'Đã kết thúc phiên')),
            ]),
            const SizedBox(height: 12),
            Text(widget.fallbackTitle, style: headings.headlineMedium),
            const SizedBox(height: 16),
            Card(
              shape: RoleplayTheme.cardShape,
              color: AppColors.surface(context),
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 28,
                  runSpacing: 10,
                  children: [
                    Text('Đối đáp: $completed lượt'),
                    if (elapsed != null) Text('Thời lượng: $elapsed'),
                    Text('Góp ý lúc chat: ${feedback.length}'),
                  ],
                ),
              ),
            ),
            if (completed > 0) ...[
              const SizedBox(height: 20),
              Text('Nhận xét buổi chat', style: headings.titleLarge),
              const SizedBox(height: 8),
              _buildReview(review),
            ],
            if (feedback.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Đã góp ý trong lúc chat', style: headings.titleLarge),
              for (final item in feedback)
                GrammarFeedbackBox(
                  error: item['error']?.toString() ?? '',
                  correction: item['correction']?.toString() ?? '',
                  explanation: item['explanation']?.toString() ?? '',
                ),
            ],
            if (widget.reviewWords.isNotEmpty) ...[
              const SizedBox(height: 20),
              Text('Từ vựng nên xem lại', style: headings.titleLarge),
              const SizedBox(height: 8),
              for (final (word, reading, meaning) in widget.reviewWords)
                Card(
                  shape: RoleplayTheme.cardShape,
                  color: AppColors.surface(context),
                  child: ListTile(
                    title: Text('$word · $reading'),
                    subtitle: Text(meaning),
                    trailing: RoleplayListenButton(text: word, compact: true),
                  ),
                ),
            ],
            if (turns.isNotEmpty)
              ExpansionTile(
                title: const Text('Xem lại hội thoại'),
                children: _buildHistoryItems(messages),
              ),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, constraints) {
              final replay = FilledButton.icon(
                style: RoleplayTheme.primaryButton,
                onPressed: () => Navigator.pop(context, 'replay'),
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Luyện lại'),
              );
              final swap = OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primaryText(context),
                  minimumSize:
                      const Size(0, RoleplayTheme.primaryControlHeight),
                  side: BorderSide(color: AppColors.border(context)),
                  shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.all(Radius.circular(16))),
                ),
                onPressed: () => Navigator.pop(context, 'swap'),
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text('Đổi vai'),
              );
              if (constraints.maxWidth >= 480) {
                return Row(children: [
                  Expanded(child: replay),
                  const SizedBox(width: 12),
                  Expanded(child: swap),
                ]);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [replay, const SizedBox(height: 10), swap],
              );
            }),
            const SizedBox(height: 8),
            Center(
                child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryText(context),
                minimumSize: const Size(0, RoleplayTheme.controlSize),
              ),
              onPressed: () => Navigator.pop(context, 'list'),
              child: const Text('Về danh sách'),
            )),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RoleplayTheme.canvas(context),
      appBar: AppBar(
        backgroundColor: AppColors.surface(context),
        foregroundColor: AppColors.primaryText(context),
        title: Text(
          widget.showSummary ? 'Tổng kết Roleplay' : widget.fallbackTitle,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _detailFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: RoleplayTheme.accent),
            );
          }

          if (snapshot.hasError || !snapshot.hasData) {
            return _HistoryStatus(
              icon: Icons.error_outline_rounded,
              title: 'Không mở được phiên chat',
              message: 'Phiên này có thể đã bị xóa hoặc backend chưa sẵn sàng.',
              actionLabel: 'Quay lại',
              onPressed: () => Navigator.of(context).pop(),
            );
          }

          final detail = snapshot.data!;
          final messages = detail['messages'] as List<dynamic>? ?? [];
          final review = detail['review'] as Map<String, dynamic>?;
          if (widget.showSummary) {
            return _buildSummary(context, messages, review);
          }
          final items = [
            ..._buildHistoryItems(messages),
            if (review != null) _buildReview(review),
          ];

          return Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface(context),
                  border: Border(
                    bottom: BorderSide(color: AppColors.border(context)),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.auto_fix_high,
                      size: 16,
                      color: RoleplayTheme.accent.withValues(alpha: 0.75),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _modeLabel(detail['mode']?.toString()),
                        style: TextStyle(
                          color: RoleplayTheme.accentInk(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: items[index],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HistorySessionTile extends StatelessWidget {
  final String title;
  final String? description;
  final String mode;
  final String date;
  final int messageCount;
  final String preview;
  final VoidCallback onTap;

  const _HistorySessionTile({
    required this.title,
    required this.description,
    required this.mode,
    required this.date,
    required this.messageCount,
    required this.preview,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.softAccentSurface(
                          context, AppColors.toriiRed),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.forum_rounded,
                      color: RoleplayTheme.accentInk(context),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: AppColors.primaryText(context),
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (description != null && description!.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              description!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: AppColors.secondaryText(context),
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.tertiaryText(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                preview,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.primaryText(context),
                  fontSize: 14,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _InfoPill(
                    icon: Icons.translate_rounded,
                    label: mode,
                  ),
                  _InfoPill(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: '$messageCount tin nhắn',
                  ),
                  _InfoPill(
                    icon: Icons.schedule_rounded,
                    label: date,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoPill extends StatelessWidget {
  final IconData icon;
  final String label;

  const _InfoPill({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.inputFill(context),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.secondaryText(context)),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: AppColors.secondaryText(context),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryStatus extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback? onPressed;

  const _HistoryStatus({
    required this.icon,
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.tertiaryText(context)),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.primaryText(context),
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.secondaryText(context),
                fontSize: 14,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: RoleplayTheme.actionBackground,
                foregroundColor: RoleplayTheme.onAction,
              ),
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
