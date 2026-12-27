import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';

import '../roleplay_theme.dart';
import '../roleplay_scenario_catalog.dart';
import 'roleplay_chat_screen.dart';
import 'roleplay_history_screen.dart';

class ScenarioSelectionScreen extends StatefulWidget {
  const ScenarioSelectionScreen({super.key});

  @override
  State<ScenarioSelectionScreen> createState() =>
      _ScenarioSelectionScreenState();
}

class _ScenarioSelectionScreenState extends State<ScenarioSelectionScreen> {
  RoleplayScenarioCategory? _category;

  void _openHistory() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const RoleplayHistoryScreen()),
    );
  }

  void _openScenario(RoleplayScenario scenario) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => _ScenarioDetailScreen(scenario: scenario),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = AppColors.primaryText(context);
    final muted = AppColors.secondaryText(context);
    final theme = Theme.of(context).textTheme;
    final visible = roleplayScenarios
        .where(
            (scenario) => _category == null || scenario.category == _category)
        .toList();
    final featured = _category == null
        ? visible.where((scenario) => scenario.study.image != null).toList()
        : const <RoleplayScenario>[];
    final scenarios =
        visible.where((scenario) => !featured.contains(scenario)).toList();

    return Scaffold(
      backgroundColor: RoleplayTheme.canvas(context),
      appBar: AppBar(
        // Beside the floating sidebar a white bar would look cut off.
        backgroundColor: MediaQuery.sizeOf(context).width >= 760
            ? RoleplayTheme.canvas(context)
            : AppColors.surface(context),
        foregroundColor: text,
        title: const Text('Luyện hội thoại'),
        actions: [
          IconButton(
            tooltip: 'Lịch sử luyện tập',
            icon: const Icon(Icons.history_rounded),
            onPressed: _openHistory,
          ),
        ],
      ),
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: LayoutBuilder(builder: (context, constraints) {
              final inset = constraints.maxWidth >= 700 ? 32.0 : 16.0;
              final width = constraints.maxWidth - inset * 2;
              final columns = width >= 940
                  ? 3
                  : width >= 560
                      ? 2
                      : 1;
              return ListView(
                padding: EdgeInsets.fromLTRB(inset, 22, inset,
                    MediaQuery.paddingOf(context).bottom + 24),
                children: [
                  Text('Chọn tình huống',
                      style: theme.headlineMedium
                          ?.copyWith(color: text, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Text('Luyện tiếng Nhật theo bối cảnh và vai bạn chọn.',
                      style: theme.bodyMedium?.copyWith(color: muted)),
                  const SizedBox(height: 18),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final category in [
                        null,
                        ...RoleplayScenarioCategory.values
                      ])
                        FilterChip(
                          label: Text(category?.label ?? 'Tất cả'),
                          selected: _category == category,
                          onSelected: (_) =>
                              setState(() => _category = category),
                          backgroundColor: AppColors.surface(context),
                          selectedColor: RoleplayTheme.inset(context),
                          labelStyle: TextStyle(
                            color: _category == category
                                ? RoleplayTheme.accentInk(context)
                                : text,
                          ),
                          side: BorderSide(
                            color: _category == category
                                ? RoleplayTheme.accent
                                : AppColors.border(context),
                          ),
                          checkmarkColor: RoleplayTheme.accentInk(context),
                        ),
                    ],
                  ),
                  if (featured.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Text('Nổi bật',
                        style: theme.titleLarge?.copyWith(
                            color: text, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    _catalogGrid(featured, width, width >= 560 ? 2 : 1,
                        showImages: true),
                  ],
                  const SizedBox(height: 24),
                  Text(_category?.label ?? 'Khám phá thêm',
                      style: theme.titleLarge
                          ?.copyWith(color: text, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  _catalogGrid(scenarios, width, columns),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _catalogGrid(List<RoleplayScenario> items, double width, int columns,
      {bool showImages = false}) {
    const gap = 14.0;
    final cardWidth = (width - gap * (columns - 1)) / columns;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final scenario in items)
          SizedBox(
            width: cardWidth,
            child: _ScenarioCard(
              scenario: scenario,
              showImage: showImages,
              onTap: () => _openScenario(scenario),
            ),
          ),
      ],
    );
  }
}

class _ScenarioCard extends StatelessWidget {
  const _ScenarioCard(
      {required this.scenario, required this.showImage, required this.onTap});

  final RoleplayScenario scenario;
  final bool showImage;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = AppColors.primaryText(context);
    final muted = AppColors.secondaryText(context);
    final accentInk = RoleplayTheme.accentInk(context);
    final theme = Theme.of(context).textTheme;
    return Material(
      color: AppColors.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.border(context)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showImage && scenario.study.image != null)
              Ink.image(
                image: AssetImage('assets/images/${scenario.study.image}'),
                height: 108,
                fit: BoxFit.cover,
              ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: RoleplayTheme.inset(context),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child:
                              Icon(scenario.icon, color: accentInk, size: 21),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            '${scenario.study.level} · ${scenario.category.label}',
                            style: theme.labelMedium?.copyWith(
                                color: muted, fontWeight: FontWeight.w700)),
                      ),
                      Icon(Icons.arrow_forward_rounded, size: 19, color: muted),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(scenario.title,
                      style: theme.titleMedium
                          ?.copyWith(color: text, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(scenario.subtitle,
                      style:
                          theme.bodySmall?.copyWith(color: muted, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _ChoiceTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final text = AppColors.primaryText(context);
    final muted = AppColors.secondaryText(context);
    return Material(
      color: AppColors.surface(context),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color:
                  selected ? RoleplayTheme.accent : AppColors.border(context),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(icon,
                  color: selected ? RoleplayTheme.accentInk(context) : muted,
                  size: 24),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                            color: text, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(description,
                        style: TextStyle(color: muted, fontSize: 12)),
                  ],
                ),
              ),
              if (selected)
                const Icon(Icons.check_circle_rounded,
                    color: RoleplayTheme.accent),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScenarioDetailScreen extends StatefulWidget {
  const _ScenarioDetailScreen({required this.scenario});

  final RoleplayScenario scenario;

  @override
  State<_ScenarioDetailScreen> createState() => _ScenarioDetailScreenState();
}

class _ScenarioDetailScreenState extends State<_ScenarioDetailScreen> {
  bool _reversed = false;
  bool _showOptions = false;
  bool _starting = false;
  late String _style = widget.scenario.id == 'cafe' ? 'learning' : 'natural';
  late String _mode = widget.scenario.id == 'casual' ? 'plain' : 'keigo';

  RoleplayScenarioStudy get _content => widget.scenario.study;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    try {
      String? nextAction;
      do {
        final content = _content;
        final learner = _reversed ? content.partner : content.learner;
        final partner = _reversed ? content.learner : content.partner;
        nextAction = await Navigator.push<String>(
          context,
          MaterialPageRoute(
            builder: (_) => RoleplayChatScreen(
              title: _reversed ? partner : content.persona,
              scenarioTitle: widget.scenario.title,
              description: widget.scenario.context,
              learnerRole: learner,
              partnerRole: partner,
              coverAsset: content.image,
              avatarAsset: !_reversed && widget.scenario.id == 'interview'
                  ? 'roleplay_yamada.jpg'
                  : null,
              openingLine:
                  content.openingLine(reversed: _reversed, mode: _mode),
              reviewWords: content.words,
              mode: _mode,
              conversationStyle: _style,
            ),
          ),
        );
        if (!mounted) return;
        if (nextAction == 'list') {
          Navigator.pop(context);
          return;
        }
        if (nextAction == 'swap') setState(() => _reversed = !_reversed);
      } while (nextAction == 'replay' || nextAction == 'swap');
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _content;
    final scenario = widget.scenario;
    return Scaffold(
      backgroundColor: RoleplayTheme.canvas(context),
      appBar: AppBar(
          title:
              Text(_showOptions ? 'Chọn cách luyện' : 'Chi tiết tình huống')),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                style: RoleplayTheme.primaryButton,
                onPressed: _starting
                    ? null
                    : _showOptions
                        ? _start
                        : () => setState(() => _showOptions = true),
                icon: const Icon(Icons.arrow_forward_rounded),
                label: Text(_showOptions
                    ? 'Bắt đầu hội thoại'
                    : 'Tiếp tục chọn cách luyện'),
              ),
            ),
          ),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 660),
          child: ListView(
            key: ValueKey(_showOptions),
            padding: const EdgeInsets.all(16),
            children: [
              if (_showOptions) ...[
                Text(scenario.title,
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text('Bạn: ${_reversed ? content.partner : content.learner}'
                    '  ·  AI: ${_reversed ? content.learner : content.partner}'),
                TextButton(
                  onPressed: () => setState(() => _showOptions = false),
                  child: const Text('Quay lại chọn vai'),
                ),
                _ChoiceTile(
                  selected: _style == 'natural',
                  icon: Icons.forum_outlined,
                  title: 'Trò chuyện tự nhiên',
                  description: 'AI nhập vai và tiếp nối cuộc trò chuyện.',
                  onTap: () => setState(() => _style = 'natural'),
                ),
                const SizedBox(height: 10),
                _ChoiceTile(
                  selected: _style == 'learning',
                  icon: Icons.school_outlined,
                  title: 'Vừa trò chuyện vừa học',
                  description: 'Xem gợi ý và nhận sửa lỗi khi cần.',
                  onTap: () => setState(() => _style = 'learning'),
                ),
                const SizedBox(height: 20),
                const Text('Cách xưng hô tiếng Nhật'),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                        label: const Text('Lịch sự · 敬語'),
                        selected: _mode == 'keigo',
                        onSelected: (_) => setState(() => _mode = 'keigo')),
                    ChoiceChip(
                        label: const Text('Thân mật · 普通形'),
                        selected: _mode == 'plain',
                        onSelected: (_) => setState(() => _mode = 'plain')),
                  ],
                ),
              ] else ...[
                Text('${content.level} · ${scenario.category.label}',
                    style: const TextStyle(
                        color: RoleplayTheme.accent,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                Card(
                  shape: RoleplayTheme.cardShape,
                  color: AppColors.surface(context),
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (content.image case final image?)
                        Image.asset('assets/images/$image',
                            height: 165,
                            width: double.infinity,
                            fit: BoxFit.cover),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(content.location),
                            const SizedBox(height: 6),
                            Text(scenario.title,
                                style:
                                    Theme.of(context).textTheme.headlineSmall),
                            const SizedBox(height: 6),
                            Text(scenario.context),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Mục tiêu luyện tập',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                DecoratedBox(
                  decoration: BoxDecoration(
                      color: RoleplayTheme.inset(context),
                      borderRadius: BorderRadius.circular(16)),
                  child: Column(
                    children: [
                      for (final goal in content.objectives)
                        ListTile(
                            leading: const Icon(Icons.check_circle_outline,
                                color: Color(0xff14623d)),
                            title: Text(goal)),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text('Chọn vai của bạn',
                    style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                _ChoiceTile(
                    selected: !_reversed,
                    icon: Icons.badge_outlined,
                    title: content.learner,
                    description: 'AI sẽ đóng vai ${content.partner}.',
                    onTap: () => setState(() => _reversed = false)),
                const SizedBox(height: 8),
                _ChoiceTile(
                    selected: _reversed,
                    icon: Icons.swap_horiz_rounded,
                    title: content.partner,
                    description: 'AI sẽ đóng vai ${content.learner}.',
                    onTap: () => setState(() => _reversed = true)),
                const SizedBox(height: 16),
                Card(
                  shape: RoleplayTheme.cardShape,
                  color: AppColors.surface(context),
                  margin: EdgeInsets.zero,
                  child: ExpansionTile(
                    initiallyExpanded: true,
                    leading: const Icon(Icons.translate_rounded),
                    title: Text('Từ vựng gợi ý (${content.words.length})'),
                    children: [
                      for (final (word, reading, meaning) in content.words)
                        ListTile(
                            title: Text('$word  ·  $reading'),
                            subtitle: Text(meaning)),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Card(
                  shape: RoleplayTheme.cardShape,
                  color: AppColors.surface(context),
                  margin: EdgeInsets.zero,
                  child: ExpansionTile(
                    leading: const Icon(Icons.menu_book_outlined),
                    title: Text('Ngữ pháp cốt lõi (${content.grammar.length})'),
                    children: [
                      for (final (pattern, meaning) in content.grammar)
                        ListTile(title: Text(pattern), subtitle: Text(meaning)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
