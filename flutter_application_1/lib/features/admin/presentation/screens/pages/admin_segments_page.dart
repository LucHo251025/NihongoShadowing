import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';


class AdminSegmentsPage extends StatefulWidget {
  const AdminSegmentsPage({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminSegmentsPage> createState() => _AdminSegmentsPageState();
}

class _AdminSegmentsPageState extends State<AdminSegmentsPage>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AdminSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AdminSectionHeader(
            title: 'Phân đoạn & Danh mục',
            subtitle: 'Câu Shadowing độc lập (không thuộc chủ đề) và danh mục phân loại.',
          ),
          const SizedBox(height: 8),
          TabBar(
            controller: _tabController,
            labelColor: AdminPalette.sidebarSelectedForeground,
            unselectedLabelColor: AdminPalette.textMuted,
            indicatorColor: AdminPalette.sidebarSelectedForeground,
            tabs: const [
              Tab(text: 'Câu Shadowing', icon: Icon(Icons.view_list_rounded, size: 18)),
              Tab(text: 'Danh mục', icon: Icon(Icons.label_rounded, size: 18)),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _SegmentsTab(api: widget.api),
                _CategoriesTab(api: widget.api),
              ],
            ),
          ),
        ],
      ),
    );
  }
}





class _SegmentsTab extends StatefulWidget {
  const _SegmentsTab({required this.api});
  final AdminApiService api;

  @override
  State<_SegmentsTab> createState() => _SegmentsTabState();
}

class _SegmentsTabState extends State<_SegmentsTab> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _segments = [];
  List<Map<String, dynamic>> _segmentTopics = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final results = await Future.wait([
        widget.api.fetchAllSegments(),
        widget.api.fetchSegmentTopics(),
      ]);
      if (!mounted) return;
      setState(() {
        _segments = (results[0] as List<Map<String, dynamic>>)
          ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
        _segmentTopics = results[1] as List<Map<String, dynamic>>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Future<void> _openSegmentDialog([Map<String, dynamic>? seg]) async {
    final isEditing = seg != null;
    final titleCtrl = TextEditingController(text: (seg?['title'] ?? '').toString());
    final kanjiCtrl = TextEditingController(text: (seg?['kanji_content'] ?? '').toString());
    final furiganaCtrl = TextEditingController(text: (seg?['furigana'] ?? '').toString());
    final transCtrl = TextEditingController(text: (seg?['translation_vi'] ?? '').toString());
    int? selectedTopicId = seg?['segment_topic_id'] as int?;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDS) {
          return AlertDialog(
            title: Text(
              isEditing ? 'Chỉnh sửa câu Shadowing' : 'Thêm câu Shadowing mới',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: SizedBox(
              width: 680,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [

                    TextFormField(
                      controller: titleCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tiêu đề câu',
                        hintText: 'VD: Chào hỏi cơ bản',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.title_rounded),
                      ),
                    ),
                    const SizedBox(height: 16),


                    DropdownButtonFormField<int>(
                      value: selectedTopicId,
                      decoration: const InputDecoration(
                        labelText: 'Gắn vào chủ đề Shadowing (Tùy chọn)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.topic_outlined),
                      ),
                      items: [
                        const DropdownMenuItem<int>(
                          value: null,
                          child: Text('— Không gắn chủ đề —'),
                        ),
                        ..._segmentTopics.map(
                          (t) => DropdownMenuItem<int>(
                            value: t['id'] as int,
                            child: Text(t['title']?.toString() ?? ''),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDS(() => selectedTopicId = v),
                    ),
                    const SizedBox(height: 20),


                    const Text(
                      'Nội dung câu Shadowing',
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: kanjiCtrl,
                      decoration: const InputDecoration(
                        labelText: '漢字 — Câu gốc (có Kanji)',
                        hintText: 'VD: 日本語を勉強しています',
                        border: OutlineInputBorder(),
                      ),
                      style: const TextStyle(fontSize: 16),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: furiganaCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Furigana — Phiên âm Hiragana',
                        hintText: 'VD: にほんごをべんきょうしています',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: transCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dịch nghĩa tiếng Việt',
                        hintText: 'VD: Tôi đang học tiếng Nhật.',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Hủy'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                child: const Text('Lưu'),
              ),
            ],
          );
        },
      ),
    );

    if (saved != true || !mounted) return;

    final payload = {
      'title': titleCtrl.text.trim().isEmpty ? null : titleCtrl.text.trim(),
      'order_index': 1,
      'start_time': null,
      'end_time': null,
      'kanji_content': kanjiCtrl.text.trim().isEmpty ? null : kanjiCtrl.text.trim(),
      'furigana': furiganaCtrl.text.trim().isEmpty ? null : furiganaCtrl.text.trim(),
      'romaji': null,
      'sino_vietnamese': null,
      'translation_vi': transCtrl.text.trim().isEmpty ? null : transCtrl.text.trim(),
      'image_url': null,
      'segment_topic_id': selectedTopicId,
    };

    try {
      Map<String, dynamic> savedSeg;
      if (isEditing) {
        savedSeg = await widget.api.updateSegment(seg['id'] as int, payload);
      } else {
        savedSeg = await widget.api.createSegment(payload);
      }
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã lưu câu Shadowing!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }





  Future<void> _openBulkDialog() async {

    final rows = <Map<String, TextEditingController>>[
      _newBulkRow(),
    ];
    int? bulkSelectedTopicId;


    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDS) {
          return AlertDialog(
            title: const Text(
              'Thêm nhiều câu Shadowing cùng lúc',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
            ),
            content: SizedBox(
              width: 900,
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [

                  SizedBox(
                    width: 300,
                    child: DropdownButtonFormField<int>(
                      value: bulkSelectedTopicId,
                      decoration: const InputDecoration(
                        labelText: 'Gắn tất cả vào chủ đề Shadowing (Tùy chọn)',
                        border: OutlineInputBorder(),
                        prefixIcon: Icon(Icons.topic_outlined),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<int>(
                          value: null,
                          child: Text('— Không gắn chủ đề —'),
                        ),
                        ..._segmentTopics.map(
                          (t) => DropdownMenuItem<int>(
                            value: t['id'] as int,
                            child: Text(t['title']?.toString() ?? ''),
                          ),
                        ),
                      ],
                      onChanged: (v) => setDS(() => bulkSelectedTopicId = v),
                    ),
                  ),
                  const SizedBox(height: 12),


                  Container(
                    decoration: BoxDecoration(
                      color: AdminPalette.sidebarSelectedBackground.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: const [
                        SizedBox(width: 32),
                        SizedBox(width: 8),
                        Expanded(flex: 3, child: Text('漢字 (Câu gốc)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        SizedBox(width: 8),
                        Expanded(flex: 3, child: Text('Furigana', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        SizedBox(width: 8),
                        Expanded(flex: 4, child: Text('Dịch nghĩa (Việt)', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        SizedBox(width: 8),
                        Expanded(flex: 2, child: Text('Tiêu đề', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12))),
                        SizedBox(width: 40),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),

                  Expanded(
                    child: ListView.separated(
                      itemCount: rows.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final row = rows[i];
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [

                            Container(
                              width: 32,
                              height: 32,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AdminPalette.surfaceMuted,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AdminPalette.textMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),

                            Expanded(
                              flex: 3,
                              child: _compactField(
                                row['kanji']!,
                                hint: 'VD: 日本語',
                              ),
                            ),
                            const SizedBox(width: 8),

                            Expanded(
                              flex: 3,
                              child: _compactField(
                                row['furigana']!,
                                hint: 'にほんご',
                              ),
                            ),
                            const SizedBox(width: 8),

                            Expanded(
                              flex: 4,
                              child: _compactField(
                                row['trans']!,
                                hint: 'Tiếng Nhật',
                              ),
                            ),
                            const SizedBox(width: 8),

                            Expanded(
                              flex: 2,
                              child: _compactField(
                                row['title']!,
                                hint: 'Tiêu đề',
                              ),
                            ),

                            IconButton(
                              tooltip: 'Xóa dòng này',
                              onPressed: rows.length > 1
                                  ? () => setDS(() {
                                        rows.removeAt(i);
                                      })
                                  : null,
                              icon: Icon(
                                Icons.remove_circle_outline,
                                size: 18,
                                color: rows.length > 1
                                    ? Colors.redAccent
                                    : Colors.grey,
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),

                  TextButton.icon(
                    onPressed: () => setDS(() {
                      rows.add(_newBulkRow());
                    }),
                    icon: const Icon(Icons.add_circle_outline, size: 18),
                    label: const Text('Thêm dòng mới'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: const Text('Hủy'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(ctx).pop(true),
                icon: const Icon(Icons.save_rounded, size: 18),
                label: Text('Lưu ${rows.length} câu'),
              ),
            ],
          );
        },
      ),
    );

    if (saved != true || !mounted) return;


    final payloads = rows
        .map((r) => {
              'title': r['title']!.text.trim().isEmpty ? null : r['title']!.text.trim(),
              'order_index': 1,
              'start_time': null,
              'end_time': null,
              'kanji_content': r['kanji']!.text.trim().isEmpty ? null : r['kanji']!.text.trim(),
              'furigana': r['furigana']!.text.trim().isEmpty ? null : r['furigana']!.text.trim(),
              'romaji': null,
              'sino_vietnamese': null,
              'translation_vi': r['trans']!.text.trim().isEmpty ? null : r['trans']!.text.trim(),
              'image_url': null,
              'segment_topic_id': bulkSelectedTopicId,
            })
        .where((p) =>
            (p['kanji_content'] ?? '').toString().isNotEmpty ||
            (p['translation_vi'] ?? '').toString().isNotEmpty)
        .toList();

    if (payloads.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa có dòng nào hợp lệ để lưu.')),
      );
      return;
    }

    try {
      await widget.api.createSegmentsBulk(payloads);
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã thêm ${payloads.length} câu Shadowing!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }


    for (final r in rows) {
      for (final c in r.values) {
        c.dispose();
      }
    }
  }

  Map<String, TextEditingController> _newBulkRow() => {
        'kanji': TextEditingController(),
        'furigana': TextEditingController(),
        'trans': TextEditingController(),
        'title': TextEditingController(),
      };

  Widget _compactField(TextEditingController ctrl, {String hint = ''}) =>
      TextField(
        controller: ctrl,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(fontSize: 12, color: Colors.grey),
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        ),
      );

  Future<void> _deleteSegment(Map<String, dynamic> seg) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa câu Shadowing?'),
        content: Text(
            'Câu Shadowing "${seg['kanji_content'] ?? 'ID ${seg['id']}'}" sẽ bị xóa vĩnh viễn.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AdminPalette.errorRed),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteSegment(seg['id'] as int);
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Không thể xóa: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
          child: Text(_error!, style: const TextStyle(color: AdminPalette.errorRed)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('${_segments.length} câu Shadowing',
                style: const TextStyle(color: AdminPalette.textMuted)),
            const Spacer(),

            OutlinedButton.icon(
              onPressed: _openBulkDialog,
              icon: const Icon(Icons.playlist_add_rounded, size: 18),
              label: const Text('Thêm nhiều câu'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AdminPalette.sidebarSelectedForeground,
                side: BorderSide(
                  color: AdminPalette.sidebarSelectedForeground.withValues(alpha: 0.6),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(width: 10),
            AdminPrimaryButton(
              label: 'Thêm 1 câu',
              onPressed: _openSegmentDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_segments.isEmpty)
          const Expanded(
            child: AdminEmptyState(
              title: 'Chưa có câu Shadowing nào',
              subtitle: 'Thêm câu Shadowing mới để luyện nghe nói.',
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: _segments.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final seg = _segments[i];

                final imgUrl = (seg['image_url'] ?? '').toString();
                final fullImgUrl = ApiConfig.mediaUrl(imgUrl);

                return Container(
                  decoration: BoxDecoration(
                    color: AdminPalette.surfaceMuted,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AdminPalette.borderSoft),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [

                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: fullImgUrl.isNotEmpty
                            ? Image.network(
                                fullImgUrl,
                                width: 80,
                                height: 80,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => _noImageBox(),
                              )
                            : _noImageBox(),
                      ),
                      const SizedBox(width: 16),


                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (seg['segment_topic_id'] != null) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                margin: const EdgeInsets.only(bottom: 6),
                                decoration: BoxDecoration(
                                  color: AdminPalette.sidebarSelectedBackground,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'Topic: ${_segmentTopics.firstWhere((t) => t['id'] == seg['segment_topic_id'], orElse: () => {'title': 'N/A'})['title']}',
                                  style: const TextStyle(
                                    fontSize: 10,
                                    color: AdminPalette.sidebarSelectedForeground,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],

                            Text(
                              (seg['kanji_content'] ?? '—').toString(),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: AdminPalette.textPrimary,
                              ),
                            ),
                            if ((seg['furigana'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                seg['furigana'].toString(),
                                style: const TextStyle(
                                    color: AdminPalette.textSecondary, fontSize: 13),
                              ),
                            ],
                            if ((seg['translation_vi'] ?? '').toString().isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                seg['translation_vi'].toString(),
                                style: const TextStyle(
                                    color: AdminPalette.textMuted, fontSize: 13),
                              ),
                            ],
                          ],
                        ),
                      ),


                      Column(
                        children: [
                          IconButton(
                            tooltip: 'Chỉnh sửa',
                            onPressed: () => _openSegmentDialog(seg),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Xóa',
                            onPressed: () => _deleteSegment(seg),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: Colors.redAccent),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _noImageBox() => Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: AdminPalette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AdminPalette.borderSoft),
        ),
        child: const Icon(Icons.image_outlined, color: Colors.grey),
      );
}





class _CategoriesTab extends StatefulWidget {
  const _CategoriesTab({required this.api});
  final AdminApiService api;

  @override
  State<_CategoriesTab> createState() => _CategoriesTabState();
}

class _CategoriesTabState extends State<_CategoriesTab> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _categories = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final data = await widget.api.fetchCategories();
      if (!mounted) return;
      setState(() {
        _categories = data..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Future<void> _openCategoryDialog([Map<String, dynamic>? cat]) async {
    final isEditing = cat != null;
    final nameCtrl = TextEditingController(text: (cat?['name'] ?? '').toString());
    final descCtrl = TextEditingController(text: (cat?['description'] ?? '').toString());

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isEditing ? 'Chỉnh sửa danh mục' : 'Thêm danh mục mới'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                    labelText: 'Tên danh mục (vd: Giao tiếp)',
                    border: OutlineInputBorder()),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                    labelText: 'Mô tả (tùy chọn)',
                    border: OutlineInputBorder()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Lưu')),
        ],
      ),
    );

    if (saved != true || !mounted) return;

    final payload = {
      'name': nameCtrl.text.trim(),
      'description': descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
    };

    try {
      if (isEditing) {
        await widget.api.updateCategory(cat['id'] as int, payload);
      } else {
        await widget.api.createCategory(payload);
      }
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã lưu danh mục!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  Future<void> _deleteCategory(Map<String, dynamic> cat) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa danh mục?'),
        content: Text('Danh mục "${cat['name']}" sẽ bị xóa khỏi tất cả segment topics liên quan.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AdminPalette.errorRed),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Xóa')),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteCategory(cat['id'] as int);
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Không thể xóa: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
          child: Text(_error!, style: const TextStyle(color: AdminPalette.errorRed)));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text('${_categories.length} danh mục',
                style: const TextStyle(color: AdminPalette.textMuted)),
            const Spacer(),
            AdminPrimaryButton(
              label: 'Thêm danh mục',
              onPressed: _openCategoryDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_categories.isEmpty)
          const Expanded(
            child: AdminEmptyState(
              title: 'Chưa có danh mục nào',
              subtitle: 'Thêm các danh mục như Giao tiếp, Du lịch, Công việc để phân loại nội dung.',
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, i) {
                final cat = _categories[i];
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(
                    color: AdminPalette.surfaceMuted,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AdminPalette.borderSoft),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: AdminPalette.sidebarSelectedBackground,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.label_rounded,
                            color: AdminPalette.sidebarSelectedForeground),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              (cat['name'] ?? 'Không tên').toString(),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AdminPalette.textPrimary,
                                  fontSize: 15),
                            ),
                            if ((cat['description'] ?? '').toString().isNotEmpty)
                              Text(
                                cat['description'].toString(),
                                style: const TextStyle(
                                    color: AdminPalette.textMuted, fontSize: 12),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        'ID: ${cat['id']}',
                        style: const TextStyle(
                            color: AdminPalette.textSecondary, fontSize: 12),
                      ),
                      const SizedBox(width: 12),
                      IconButton(
                        tooltip: 'Chỉnh sửa',
                        onPressed: () => _openCategoryDialog(cat),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Xóa',
                        onPressed: () => _deleteCategory(cat),
                        icon: const Icon(Icons.delete_outline_rounded,
                            size: 18, color: Colors.redAccent),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
