import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_curriculum_widgets.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';

class AdminDashboardPage extends StatelessWidget {
  const AdminDashboardPage({super.key, required this.api});

  final AdminApiService api;

  Future<(List<Map<String, dynamic>>, Map<String, dynamic>, int)>
      _load() async {
    final curriculum = api.fetchCurriculum();
    final overview = api.fetchOverview();
    final topics = api.fetchSegmentTopics();
    // Waiting for all of them keeps the first error readable.
    await Future.wait([curriculum, overview, topics]);
    return (
      [
        for (final level in (await curriculum)['levels'] as List)
          Map<String, dynamic>.from(level as Map),
      ],
      Map<String, dynamic>.from((await overview)['counts'] as Map),
      (await topics).length,
    );
  }

  @override
  Widget build(BuildContext context) => AdminLoader(
        load: _load,
        builder: (context, data) {
          final (levels, counts, topics) = data;
          int sum(String key) =>
              levels.fold(0, (total, level) => total + (level[key] as int));
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AdminSectionHeader(
                  title: 'Tổng quan nội dung',
                  subtitle: 'Nội dung người học đang dùng và các bản nháp.',
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    _StatCard(
                      label: 'Chặng đang mở',
                      value: '${sum('open')} / ${sum('units')}',
                      icon: Icons.menu_book_rounded,
                      color: AdminPalette.lessonAccent,
                      backgroundColor: AdminPalette.lessonSurface,
                    ),
                    _StatCard(
                      label: 'Từ vựng',
                      value: '${sum('vocab')}',
                      icon: Icons.translate_rounded,
                      color: AdminPalette.vocabularyAccent,
                      backgroundColor: AdminPalette.vocabularySurface,
                    ),
                    _StatCard(
                      label: 'Kanji',
                      value: '${sum('kanji')}',
                      icon: Icons.edit_rounded,
                      color: AdminPalette.vocabularyAccent,
                      backgroundColor: AdminPalette.vocabularySurface,
                    ),
                    _StatCard(
                      label: 'Ngữ pháp',
                      value: '${sum('grammar')}',
                      icon: Icons.notes_rounded,
                      color: AdminPalette.vocabularyAccent,
                      backgroundColor: AdminPalette.vocabularySurface,
                    ),
                    _StatCard(
                      label: 'Câu hỏi luyện tập',
                      value: '${sum('exercises')}',
                      icon: Icons.quiz_rounded,
                      color: AdminPalette.lessonAccent,
                      backgroundColor: AdminPalette.lessonSurface,
                    ),
                    _StatCard(
                      label: 'Chủ đề Shadowing',
                      value: '$topics',
                      icon: Icons.graphic_eq_rounded,
                      color: AdminPalette.topicAccent,
                      backgroundColor: AdminPalette.topicSurface,
                    ),
                    _StatCard(
                      label: 'Kịch bản nhập vai',
                      value: '${counts['scenarios'] ?? 0}',
                      icon: Icons.forum_rounded,
                      color: AdminPalette.roleplayAccent,
                      backgroundColor: AdminPalette.roleplaySurface,
                    ),
                    _StatCard(
                      label: 'Lượt trò chuyện',
                      value: '${counts['sessions'] ?? 0}',
                      icon: Icons.history_rounded,
                      color: AdminPalette.neutralAccent,
                      backgroundColor: AdminPalette.neutralSurface,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                AdminSurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Theo cấp độ',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: AdminPalette.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: [
                            for (final label in const [
                              'Cấp',
                              'Chặng đang mở',
                              'Tổng chặng',
                              'Từ vựng',
                              'Kanji',
                              'Ngữ pháp',
                              'Câu hỏi',
                            ])
                              DataColumn(
                                  label: Text(label), numeric: label != 'Cấp'),
                          ],
                          rows: [
                            for (final level in levels)
                              DataRow(cells: [
                                for (final key in const [
                                  'level',
                                  'open',
                                  'units',
                                  'vocab',
                                  'kanji',
                                  'grammar',
                                  'exercises',
                                ])
                                  DataCell(Text('${level[key]}')),
                              ]),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      );
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.backgroundColor,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 200,
      child: AdminSurface(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: color),
            ),
            const SizedBox(height: 18),
            Text(
              value,
              style: const TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.w900,
                color: AdminPalette.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: AdminPalette.textMuted,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

