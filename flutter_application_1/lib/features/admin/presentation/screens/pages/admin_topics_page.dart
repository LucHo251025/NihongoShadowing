import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/features/admin/presentation/widgets/admin_ui.dart';
import 'package:flutter_application_1/features/admin/services/admin_api_service.dart';

/// Edits the topics learners see. They live in `segment_topics`; the older
/// `shadowing_topics` table is not shown to learners.
class AdminTopicsPage extends StatefulWidget {
  const AdminTopicsPage({super.key, required this.api});

  final AdminApiService api;

  @override
  State<AdminTopicsPage> createState() => _AdminTopicsPageState();
}

class _AdminTopicsPageState extends State<AdminTopicsPage> {
  bool _isLoading = true;
  String? _error;
  List<Map<String, dynamic>> _topics = [];
  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _allSegments = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final results = await Future.wait([
        widget.api.fetchSegmentTopics(),
        widget.api.fetchCategories(),
        widget.api.fetchAllSegments(),
      ]);
      if (!mounted) return;
      setState(() {
        _topics = (results[0] as List<Map<String, dynamic>>)
          ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
        _categories = results[1] as List<Map<String, dynamic>>;
        _allSegments = (results[2] as List<Map<String, dynamic>>)
          ..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  Future<void> _openTopicDialog([Map<String, dynamic>? topic]) async {
    final isEditing = topic != null;
    final titleCtrl = TextEditingController(text: (topic?['title'] ?? '').toString());
    final descCtrl  = TextEditingController(text: (topic?['description'] ?? '').toString());
    final imageCtrl = TextEditingController(text: (topic?['image_url'] ?? '').toString());

    final imgState = <String, dynamic>{
      'bytes': null,
      'uploading': false,
    };

    final existingCatIds = ((topic?['categories'] as List?) ?? [])
        .map((c) => (c as Map)['id'] as int)
        .toSet();
    final selectedCatIds = Set<int>.from(existingCatIds);

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDS) => AlertDialog(
          title: Text(
            isEditing ? 'Sửa chủ đề Shadowing' : 'Tạo chủ đề Shadowing mới',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tiêu đề chủ đề *',
                      hintText: 'VD: Giao tiếp hàng ngày',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.folder_copy_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Mô tả (tùy chọn)',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.description_outlined),
                    ),
                  ),
                  const Text(
                    'Ảnh minh hoạ',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () async {
                      final result = await FilePicker.pickFiles(
                        type: FileType.image,
                        withData: true,
                      );
                      if (result == null || result.files.single.bytes == null) return;
                      final bytes = result.files.single.bytes!;
                      final name = result.files.single.name;
                      setDS(() => imgState['uploading'] = true);
                      try {
                        final url = await widget.api.uploadFile(bytes, name);
                        setDS(() {
                          imageCtrl.text = url;
                          imgState['bytes'] = bytes;
                          imgState['uploading'] = false;
                        });
                      } catch (e) {
                        setDS(() => imgState['uploading'] = false);
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(content: Text('Lỗi upload: $e')),
                          );
                        }
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 180,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AdminPalette.sidebarSelectedForeground.withValues(alpha: 0.5),
                          width: 2,
                          strokeAlign: BorderSide.strokeAlignInside,
                        ),
                        color: AdminPalette.surfaceMuted,
                      ),
                      clipBehavior: Clip.hardEdge,
                      child: () {
                        final previewBytes = imgState['bytes'] as Uint8List?;
                        final uploading = imgState['uploading'] as bool;
                        final currentUrl = imageCtrl.text.trim();

                        if (uploading) {
                          return const Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text('Đang tải lên...', style: TextStyle(color: Colors.grey)),
                                ],
                              ),
                            );
                        }
                        if (previewBytes != null) {
                          return Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.memory(previewBytes, fit: BoxFit.cover),
                                _changeOverlay(),
                              ],
                            );
                        }
                        if (currentUrl.isNotEmpty) {
                          return Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.network(
                                  ApiConfig.mediaUrl(currentUrl),
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _dropZonePlaceholder(),
                                ),
                                _changeOverlay(),
                              ],
                            );
                        }
                        return _dropZonePlaceholder();
                      }()
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: imageCtrl,
                    onChanged: (_) => setDS(() => imgState['bytes'] = null),
                    decoration: const InputDecoration(
                      labelText: 'Hoặc nhập URL ảnh trực tiếp',
                      hintText: '/static/uploads/...',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.link_rounded),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Phân loại (Danh mục)',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  if (_categories.isEmpty)
                    const Text(
                      'Chưa có danh mục. Hãy tạo trong mục Phân đoạn & Danh mục.',
                      style: TextStyle(color: Colors.grey),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.map((cat) {
                        final id = cat['id'] as int;
                        final selected = selectedCatIds.contains(id);
                        return FilterChip(
                          label: Text(cat['name']?.toString() ?? ''),
                          selected: selected,
                          onSelected: (v) => setDS(() {
                            if (v) selectedCatIds.add(id);
                            else selectedCatIds.remove(id);
                          }),
                          selectedColor: AdminPalette.sidebarSelectedBackground,
                          checkmarkColor: AdminPalette.sidebarSelectedForeground,
                          labelStyle: TextStyle(
                            color: selected
                                ? AdminPalette.sidebarSelectedForeground
                                : AdminPalette.textPrimary,
                          ),
                        );
                      }).toList(),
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
        ),
      ),
    );

    if (saved != true || !mounted) return;

    final payload = {
      'title': titleCtrl.text.trim(),
      'description': descCtrl.text.trim().isEmpty ? null : descCtrl.text.trim(),
      'image_url': imageCtrl.text.trim().isEmpty ? null : imageCtrl.text.trim(),
    };

    try {
      Map<String, dynamic> result;
      if (isEditing) {
        result = await widget.api.updateSegmentTopic(topic['id'] as int, payload);
      } else {
        result = await widget.api.createSegmentTopic(payload);
      }
      await widget.api.setSegmentTopicCategories(
          result['id'] as int, selectedCatIds.toList());
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Đã lưu chủ đề Shadowing!')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Lỗi: $e')));
    }
  }

  Future<void> _deleteTopic(Map<String, dynamic> topic) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa chủ đề Shadowing?'),
        content: Text(
          '"${topic['title']}" và ${((topic['segments'] as List?) ?? []).length} câu '
          'trong chủ đề sẽ bị xóa hẳn, không khôi phục được.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AdminPalette.errorRed),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.api.deleteSegmentTopic(topic['id'] as int);
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Không thể xóa: $e')));
    }
  }

  Future<void> _openManageSegmentsDialog(Map<String, dynamic> topic) async {
    final topicId = topic['id'] as int;
    final assignedIds = ((topic['segments'] as List?) ?? [])
        .map((s) => (s as Map)['id'] as int)
        .toSet();

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDS) {
          final available = _allSegments.where((s) {
            final stid = s['segment_topic_id'];
            return stid == null || stid == topicId;
          }).toList();

          return AlertDialog(
            title: Row(
              children: [
                const Icon(Icons.manage_search_rounded, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Các câu của: ${topic['title']}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 680,
              height: 500,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${assignedIds.length} câu đang thuộc chủ đề này',
                    style: const TextStyle(color: AdminPalette.textMuted, fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: available.isEmpty
                        ? const Center(
                            child: Text(
                              'Không có câu Shadowing nào để gán.\nTạo câu ở tab Câu Shadowing trước.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.grey),
                            ),
                          )
                        : ListView.separated(
                            itemCount: available.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (_, i) {
                              final seg = available[i];
                              final segId = seg['id'] as int;
                              final isAssigned = assignedIds.contains(segId);
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isAssigned
                                      ? AdminPalette.sidebarSelectedBackground
                                          .withValues(alpha: 0.2)
                                      : AdminPalette.surfaceMuted,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isAssigned
                                        ? AdminPalette.sidebarSelectedForeground
                                            .withValues(alpha: 0.4)
                                        : AdminPalette.borderSoft,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 28,
                                      child: isAssigned
                                          ? const Icon(
                                              Icons.check_circle_rounded,
                                              size: 18,
                                              color: AdminPalette
                                                  .sidebarSelectedForeground)
                                          : null,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            (seg['kanji_content'] ??
                                                    seg['title'] ??
                                                    'Câu $segId')
                                                .toString(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: AdminPalette.textPrimary,
                                            ),
                                          ),
                                          if ((seg['translation_vi'] ?? '')
                                              .toString()
                                              .isNotEmpty)
                                            Text(
                                              seg['translation_vi'].toString(),
                                              style: const TextStyle(
                                                  color: AdminPalette.textMuted,
                                                  fontSize: 12),
                                            ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.tonal(
                                      onPressed: () async {
                                        try {
                                          if (isAssigned) {
                                            await widget.api
                                                .removeSegmentFromTopic(
                                                    topicId, segId);
                                            setDS(() =>
                                                assignedIds.remove(segId));
                                          } else {
                                            await widget.api
                                                .assignSegmentToTopic(
                                                    topicId, segId);
                                            setDS(
                                                () => assignedIds.add(segId));
                                          }
                                        } catch (e) {
                                          if (ctx.mounted) {
                                            ScaffoldMessenger.of(ctx)
                                                .showSnackBar(SnackBar(
                                                    content:
                                                        Text('Lỗi: $e')));
                                          }
                                        }
                                      },
                                      style: FilledButton.styleFrom(
                                        backgroundColor: isAssigned
                                            ? AdminPalette.errorRed
                                                .withValues(alpha: 0.15)
                                            : AdminPalette
                                                .sidebarSelectedBackground,
                                        foregroundColor: isAssigned
                                            ? AdminPalette.errorRed
                                            : AdminPalette
                                                .sidebarSelectedForeground,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 14, vertical: 8),
                                        textStyle:
                                            const TextStyle(fontSize: 12),
                                      ),
                                      child: Text(
                                          isAssigned ? 'Gỡ ra' : 'Gán vào'),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: [
              FilledButton(
                onPressed: () async {
                  Navigator.of(ctx).pop();
                  await _loadData();
                },
                child: const Text('Xong'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AdminSurface(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AdminSectionHeader(
              title: 'Chủ đề Shadowing',
              subtitle: 'Các chủ đề người học đang thấy và những câu trong từng chủ đề.',
            ),
            const SizedBox(height: 12),
            Expanded(child: _buildBody()),
          ],
        ),
      );

  Widget _buildBody() {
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
            Text('${_topics.length} chủ đề',
                style: const TextStyle(color: AdminPalette.textMuted)),
            const Spacer(),
            AdminPrimaryButton(
              label: 'Tạo chủ đề mới',
              onPressed: _openTopicDialog,
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_topics.isEmpty)
          const Expanded(
            child: AdminEmptyState(
              title: 'Chưa có chủ đề Shadowing nào',
              subtitle: 'Tạo chủ đề để nhóm các câu theo chủ đề.\nMỗi chủ đề thuộc nhiều danh mục.',
            ),
          )
        else
          Expanded(
            child: ListView.separated(
              itemCount: _topics.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final topic = _topics[i];
                final cats = (topic['categories'] as List?) ?? [];
                final segs = (topic['segments'] as List?) ?? [];
                final imgUrl = (topic['image_url'] ?? '').toString();
                final fullImg = ApiConfig.mediaUrl(imgUrl);

                return Container(
                  decoration: BoxDecoration(
                    color: AdminPalette.surfaceMuted,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AdminPalette.borderSoft),
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(10),
                            child: fullImg.isNotEmpty
                                ? Image.network(
                                    fullImg,
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => _noImgBox(),
                                  )
                                : _noImgBox(),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  topic['title']?.toString() ?? '(Không tên)',
                                  style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AdminPalette.textPrimary),
                                ),
                                if ((topic['description'] ?? '').toString().isNotEmpty)
                                  Text(
                                    topic['description'].toString(),
                                    style: const TextStyle(
                                        color: AdminPalette.textMuted,
                                        fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  'ID: ${topic['id']}  •  ${segs.length} câu',
                                  style: const TextStyle(
                                      color: AdminPalette.textSecondary,
                                      fontSize: 11),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Quản lý các câu',
                            onPressed: () => _openManageSegmentsDialog(topic),
                            icon: const Icon(
                                Icons.playlist_add_check_rounded,
                                size: 20,
                                color: AdminPalette.sidebarSelectedForeground),
                          ),
                          IconButton(
                            tooltip: 'Chỉnh sửa',
                            onPressed: () => _openTopicDialog(topic),
                            icon: const Icon(Icons.edit_outlined, size: 18),
                          ),
                          IconButton(
                            tooltip: 'Xóa',
                            onPressed: () => _deleteTopic(topic),
                            icon: const Icon(Icons.delete_outline_rounded,
                                size: 18, color: Colors.redAccent),
                          ),
                        ],
                      ),
                      if (cats.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: cats
                              .map((c) => Chip(
                                    label: Text(
                                      (c as Map)['name']?.toString() ?? '',
                                      style: const TextStyle(fontSize: 11),
                                    ),
                                    backgroundColor:
                                        AdminPalette.sidebarSelectedBackground,
                                    labelStyle: const TextStyle(
                                        color: AdminPalette
                                            .sidebarSelectedForeground,
                                        fontWeight: FontWeight.w600),
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    visualDensity: VisualDensity.compact,
                                    padding: EdgeInsets.zero,
                                  ))
                              .toList(),
                        ),
                      ],
                      if (segs.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AdminPalette.surface,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Các câu:',
                                  style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AdminPalette.textSecondary)),
                              const SizedBox(height: 4),
                              ...segs.take(3).map((s) => Padding(
                                    padding: const EdgeInsets.only(top: 3),
                                    child: Row(children: [
                                      const Icon(Icons.chevron_right,
                                          size: 14,
                                          color: AdminPalette.textMuted),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          ((s as Map)['kanji_content'] ??
                                                  s['title'] ??
                                                  'Câu ${s['id']}')
                                              .toString(),
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: AdminPalette.textPrimary),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ]),
                                  )),
                              if (segs.length > 3)
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Text(
                                      '... và ${segs.length - 3} câu khác',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: AdminPalette.textMuted)),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _noImgBox() => Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: AdminPalette.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AdminPalette.borderSoft),
        ),
        child: const Icon(Icons.folder_copy_outlined, color: Colors.grey),
      );

  Widget _dropZonePlaceholder() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.add_photo_alternate_outlined,
            size: 48,
            color: AdminPalette.sidebarSelectedForeground.withValues(alpha: 0.6),
          ),
          const SizedBox(height: 10),
          const Text(
            'Nhấp để chọn ảnh',
            style: TextStyle(
              color: Colors.white70,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'JPG, PNG, WEBP — tối đa 10MB',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
      );

  Widget _changeOverlay() => Positioned(
        bottom: 0, left: 0, right: 0,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          color: Colors.black54,
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh_rounded, size: 14, color: Colors.white70),
              SizedBox(width: 6),
              Text('Nhấp để đổi ảnh', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
        ),
      );
}
