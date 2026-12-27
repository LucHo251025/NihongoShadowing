import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_curriculum_widgets.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';

/// The roadmap that learners follow, for reading only.
class AdminCurriculumPage extends StatelessWidget {
  const AdminCurriculumPage({super.key, required this.api});

  final AdminApiService api;

  @override
  Widget build(BuildContext context) => AdminLoader<Map<String, dynamic>>(
        load: api.fetchCurriculum,
        builder: (context, data) => _Roadmap(
          api: api,
          units: [
            for (final unit in data['units'] as List)
              Map<String, dynamic>.from(unit as Map),
          ],
        ),
      );
}

class _Roadmap extends StatefulWidget {
  const _Roadmap({required this.api, required this.units});

  final AdminApiService api;
  final List<Map<String, dynamic>> units;

  @override
  State<_Roadmap> createState() => _RoadmapState();
}

class _RoadmapState extends State<_Roadmap> {
  String? _level = 'N5';
  String _query = '';
  String? _openUnit;

  @override
  Widget build(BuildContext context) {
    final openUnit = _openUnit;
    if (openUnit != null) {
      return _UnitDetail(
        api: widget.api,
        unitId: openUnit,
        onBack: () => setState(() => _openUnit = null),
      );
    }
    final query = _query.trim().toLowerCase();
    final units = [
      for (final unit in widget.units)
        if ((_level == null || unit['level'] == _level) &&
            ('${unit['title_vi']} ${unit['unit_id']}'
                .toLowerCase()
                .contains(query)))
          unit,
    ];
    final open = units.where((unit) => unit['state'] == 'open').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AdminSectionHeader(
          title: 'Lộ trình bài học',
          subtitle: '${units.length} chặng, $open đang mở cho người học.',
        ),
        const SizedBox(height: 16),
        AdminSearchField(
          hint: 'Tìm theo tên chặng',
          initialValue: _query,
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 12),
        AdminFilterChips(
          options: {
            null: 'Tất cả',
            for (final level in adminLevels) level: level,
          },
          selected: _level,
          onSelected: (value) => setState(() => _level = value),
        ),
        const SizedBox(height: 16),
        Expanded(
          child: units.isEmpty
              ? const SingleChildScrollView(
                  child: Center(
                    child: AdminEmptyState(
                      title: 'Không tìm thấy chặng nào',
                      subtitle: 'Hãy thử từ khác hoặc chọn cấp khác.',
                    ),
                  ),
                )
              : ListView.separated(
                  key: ValueKey('$_level|$query'),
                  itemCount: units.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _UnitTile(
                    unit: units[index],
                    onTap: () => setState(() {
                      _openUnit = '${units[index]['unit_id']}';
                    }),
                  ),
                ),
        ),
      ],
    );
  }
}

class _UnitTile extends StatelessWidget {
  const _UnitTile({required this.unit, required this.onTap});

  final Map<String, dynamic> unit;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AdminPalette.surface,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          onTap: onTap,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          title: Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${unit['title_vi']}',
                style: const TextStyle(
                  color: AdminPalette.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              AdminTag.state('${unit['state']}'),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '${unit['level']} · ${unit['vocab']} từ · ${unit['kanji']} kanji · '
              '${unit['grammar']} ngữ pháp · ${unit['exercises']} câu hỏi',
              style: const TextStyle(color: AdminPalette.textMuted),
            ),
          ),
          trailing: const Icon(Icons.chevron_right_rounded,
              color: AdminPalette.textMuted),
        ),
      );
}

class _UnitDetail extends StatelessWidget {
  const _UnitDetail(
      {required this.api, required this.unitId, required this.onBack});

  final AdminApiService api;
  final String unitId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Về danh sách chặng'),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: AdminLoader<Map<String, dynamic>>(
              load: () => api.fetchCurriculumUnit(unitId),
              builder: (context, data) => _content(data),
            ),
          ),
        ],
      );

  Widget _content(Map<String, dynamic> data) {
    final unit = Map<String, dynamic>.from(data['unit'] as Map);
    List<Map<String, dynamic>> rows(String key) => [
          for (final row in data[key] as List)
            Map<String, dynamic>.from(row as Map),
        ];
    final items = rows('items');
    final exercises = rows('exercises');
    final tabs = <String, List<Widget>>{
      for (final kind in adminKinds.entries)
        kind.value: [
          for (final item in items)
            if (item['kind'] == kind.key) AdminItemTile(item),
        ],
      'Câu hỏi': [for (final question in exercises) _QuestionTile(question)],
    };
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${unit['title_vi']}',
                style: const TextStyle(
                  color: AdminPalette.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              AdminTag.state('${unit['state']}'),
            ],
          ),
          if (unit['objective_vi'] != null) ...[
            const SizedBox(height: 6),
            Text('${unit['objective_vi']}',
                style: const TextStyle(color: AdminPalette.textMuted)),
          ],
          const SizedBox(height: 8),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AdminPalette.sidebarSelectedForeground,
            unselectedLabelColor: AdminPalette.textMuted,
            indicatorColor: AdminPalette.sidebarSelectedForeground,
            dividerColor: AdminPalette.borderSoft,
            tabs: [
              for (final tab in tabs.entries)
                Tab(text: '${tab.key} (${tab.value.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final tab in tabs.entries)
                  tab.value.isEmpty
                      ? SingleChildScrollView(
                          child: Center(
                            child: AdminEmptyState(
                              title:
                                  'Chặng này chưa có ${tab.key.toLowerCase()}',
                              subtitle: 'Bạn xem thử mục khác nhé.',
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          itemCount: tab.value.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, index) => tab.value[index],
                        ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuestionTile extends StatelessWidget {
  const _QuestionTile(this.question);

  static const _stages = {
    'vocab_test': 'Trắc nghiệm từ',
    'grammar_test': 'Ngữ pháp',
    'grammar_review': 'Ôn ngữ pháp',
    'jlpt_practice': 'Luyện dạng JLPT',
    'integration': 'Tổng hợp',
  };

  final Map<String, dynamic> question;

  @override
  Widget build(BuildContext context) {
    final options = (question['options'] as List).map((o) => '$o').toList();
    final answers = (question['answers'] as List).map((a) => '$a').toList();
    return AdminSurface(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              AdminTag(_stages[question['stage']] ?? '${question['stage']}',
                  color: AdminPalette.vocabularyAccent,
                  background: AdminPalette.vocabularySurface),
              if (question['in_use'] != true)
                const AdminTag('Không còn dùng',
                    color: AdminPalette.neutralAccent,
                    background: AdminPalette.neutralSurface),
            ],
          ),
          const SizedBox(height: 8),
          Text('${question['prompt'] ?? ''}',
              style: const TextStyle(
                  color: AdminPalette.textPrimary,
                  fontWeight: FontWeight.w700)),
          if (question['sentence_ja'] != null) ...[
            const SizedBox(height: 4),
            Text('${question['sentence_ja']}',
                style: const TextStyle(
                    color: AdminPalette.textPrimary, fontSize: 16)),
          ],
          if (options.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Lựa chọn: ${options.join('  /  ')}',
                style: const TextStyle(color: AdminPalette.textMuted)),
          ],
          const SizedBox(height: 4),
          Text(
            answers.isEmpty
                ? 'Đáp án: chưa có'
                : 'Đáp án: ${answers.join(' hoặc ')}',
            style: const TextStyle(color: AdminPalette.topicAccent),
          ),
          if (question['explanation_vi'] != null) ...[
            const SizedBox(height: 4),
            Text('${question['explanation_vi']}',
                style: const TextStyle(color: AdminPalette.textMuted)),
          ],
        ],
      ),
    );
  }
}
