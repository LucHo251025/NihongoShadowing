import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_curriculum_widgets.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';

/// Finds words, kanji and grammar across the whole roadmap.
class AdminItemsPage extends StatefulWidget {
  const AdminItemsPage({super.key, required this.api});

  static const pageSize = 50;

  final AdminApiService api;

  @override
  State<AdminItemsPage> createState() => _AdminItemsPageState();
}

class _AdminItemsPageState extends State<AdminItemsPage> {
  Timer? _typing;
  String _query = '';
  String? _level;
  String? _kind;
  bool _missingVietnamese = false;
  int _offset = 0;

  void _show(VoidCallback change) => setState(() {
        change();
        _offset = 0;
      });

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AdminSectionHeader(
            title: 'Từ vựng, kanji và ngữ pháp',
            subtitle: 'Tìm trong toàn bộ lộ trình, kể cả các chặng nháp.',
          ),
          const SizedBox(height: 16),
          AdminSearchField(
            hint: 'Tìm theo chữ Nhật, cách đọc hoặc nghĩa',
            onChanged: (value) {
              _typing?.cancel();
              _typing = Timer(const Duration(milliseconds: 350),
                  () => _show(() => _query = value.trim()));
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 24,
            runSpacing: 10,
            children: [
              AdminFilterChips(
                options: {
                  null: 'Mọi cấp',
                  for (final level in adminLevels) level: level,
                },
                selected: _level,
                onSelected: (value) => _show(() => _level = value),
              ),
              AdminFilterChips(
                options: {null: 'Mọi loại', ...adminKinds},
                selected: _kind,
                onSelected: (value) => _show(() => _kind = value),
              ),
              AdminFilterChips(
                options: const {null: 'Tất cả nghĩa', 'vi': 'Thiếu tiếng Việt'},
                selected: _missingVietnamese ? 'vi' : null,
                onSelected: (value) =>
                    _show(() => _missingVietnamese = value != null),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            // A new key drops the previous search, so a late answer cannot
            // replace a newer one.
            child: AdminLoader<Map<String, dynamic>>(
              key: ValueKey(
                  (_query, _level, _kind, _missingVietnamese, _offset)),
              load: () => widget.api.fetchCurriculumItems(
                query: _query,
                level: _level,
                kind: _kind,
                missingVietnamese: _missingVietnamese,
                offset: _offset,
                limit: AdminItemsPage.pageSize,
              ),
              builder: (context, data) => _results(data),
            ),
          ),
        ],
      );

  Widget _results(Map<String, dynamic> data) {
    final total = data['total'] as int;
    final items = data['items'] as List;
    if (items.isEmpty) {
      return const SingleChildScrollView(
        child: Center(
          child: AdminEmptyState(
            title: 'Không tìm thấy mục nào',
            subtitle: 'Hãy thử từ khác hoặc bỏ bớt bộ lọc.',
          ),
        ),
      );
    }
    final end = _offset + items.length;
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text('${_offset + 1}–$end trong $total mục',
                  style: const TextStyle(color: AdminPalette.textMuted)),
            ),
            IconButton(
              tooltip: 'Trang trước',
              onPressed: _offset == 0
                  ? null
                  : () => setState(() => _offset -= AdminItemsPage.pageSize),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            IconButton(
              tooltip: 'Trang sau',
              onPressed: end >= total
                  ? null
                  : () => setState(() => _offset += AdminItemsPage.pageSize),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        Expanded(
          child: ListView.separated(
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) => AdminItemTile(
              Map<String, dynamic>.from(items[index] as Map),
              showUnit: true,
            ),
          ),
        ),
      ],
    );
  }
}
