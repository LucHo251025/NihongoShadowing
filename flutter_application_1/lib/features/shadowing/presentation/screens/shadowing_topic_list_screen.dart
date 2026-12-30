import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/shadowing/presentation/components/topic_cover.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/pronunciation_profile_screen.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_screen.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'dart:convert';
import 'package:flutter_application_1/core/network/app_http_client.dart'
    as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_application_1/core/services/user_prefs_service.dart';
import 'package:flutter_application_1/features/shadowing/youtube/youtube_practice_library.dart';

const _kBg = AppColors.learningBackground;
const _kSurface = Colors.white;
const _kOnSurface = Color(0xFF2D3142);
const _kSubtext = Color(0xFF9098A9);
const _kPrimary = AppColors.learningAction;

class ShadowingTopicListScreen extends StatefulWidget {
  const ShadowingTopicListScreen({super.key});

  @override
  State<ShadowingTopicListScreen> createState() =>
      _ShadowingTopicListScreenState();
}

class _ShadowingTopicListScreenState extends State<ShadowingTopicListScreen> {
  bool _isLoading = true;
  String? _error;

  String _userLevel = 'N5';

  List<Map<String, dynamic>> _topics = [];

  List<String> _categoryNames = ['Tất cả'];

  String _selectedCategory = 'Tất cả';
  bool _showYoutube = false;

  @override
  void initState() {
    super.initState();
    _loadLevelAndData();
  }

  Future<void> _loadLevelAndData() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      final level = await UserPrefsService().getLevel(uid);
      if (mounted && level != null) {
        setState(() => _userLevel = level);
      }
    }
    await _fetchData();
  }

  String get _base => ApiConfig.baseUrl;

  Future<void> _fetchData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        http.get(Uri.parse('$_base/segment-topics/')),
        http.get(Uri.parse('$_base/categories/')),
      ]);

      final topicRes = results[0];
      final catRes = results[1];

      if (topicRes.statusCode != 200) {
        throw Exception('Lỗi tải topics: HTTP ${topicRes.statusCode}');
      }
      if (catRes.statusCode != 200) {
        throw Exception('Lỗi tải categories: HTTP ${catRes.statusCode}');
      }

      final List<dynamic> rawTopics =
          json.decode(utf8.decode(topicRes.bodyBytes));
      final List<dynamic> rawCats = json.decode(utf8.decode(catRes.bodyBytes));

      final topics =
          rawTopics.map((e) => Map<String, dynamic>.from(e as Map)).toList();

      final catNames = rawCats
          .map((c) => (c as Map)['name']?.toString() ?? '')
          .where((n) => n.isNotEmpty)
          .toList();

      if (mounted) {
        setState(() {
          _topics = topics;
          _categoryNames = ['Tất cả', ...catNames];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Không kết nối được tới server: $e';
          _isLoading = false;
        });
      }
    }
  }

  List<Map<String, dynamic>> get _filteredTopics {
    final byLevel = _topics.where((topic) {
      final topicLevel = (topic['level'] ?? '').toString();

      return topicLevel.isEmpty || topicLevel == _userLevel;
    }).toList();

    if (_selectedCategory == 'Tất cả') return byLevel;
    return byLevel.where((topic) {
      final cats = (topic['categories'] as List?) ?? [];
      return cats
          .any((c) => (c as Map)['name']?.toString() == _selectedCategory);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        bottom: false,
        // Keep the practice view in this tab so the main navigation stays visible.
        // The width limit belongs to the topic page, which is built separately.
        child: YoutubePracticeLibrary(
          selected: _showYoutube,
          homeBuilder: _buildTopicPage,
        ),
      ),
    );
  }

  Widget _buildTopBar() {
    Color levelColor;
    switch (_userLevel) {
      case 'N4':
        levelColor = const Color(0xFF2196F3);
        break;
      case 'N3':
        levelColor = const Color(0xFFFF9800);
        break;
      case 'N2':
        levelColor = const Color(0xFF9C27B0);
        break;
      case 'N1':
        levelColor = const Color(0xFFE91E63);
        break;
      default:
        levelColor = const Color(0xFF4CAF50);
    }

    return Container(
      // Beside the floating sidebar a white bar would look cut off.
      decoration: MediaQuery.sizeOf(context).width >= 760
          ? null
          : BoxDecoration(
        color: _kSurface,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: _kPrimary, width: 2),
                  color: Colors.white,
                ),
                child: const Icon(Icons.record_voice_over_rounded,
                    color: _kPrimary, size: 22),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Shadowing',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: _kPrimary,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: levelColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                      border:
                          Border.all(color: levelColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      'Cấp độ: $_userLevel',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: levelColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.tune_rounded, color: _kPrimary, size: 20),
              onPressed: _loadLevelAndData,
              tooltip: 'Tải lại',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopicPage(Widget? youtubeContent) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildTopBar(),
              Expanded(child: _buildTopicContent(youtubeContent)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTopicContent(Widget? youtubeContent) {
    final tabs = <String?>[..._categoryNames]..insert(1, null);

    return ListView(
      padding: EdgeInsets.fromLTRB(
          20, 0, 20, MediaQuery.paddingOf(context).bottom + 24),
      children: [
        const SizedBox(height: 20),
        const Text(
          'Shadowing',
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            color: _kOnSurface,
            letterSpacing: -0.5,
            height: 1.2,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Chủ đề luyện tập cấp độ $_userLevel — chọn bài bạn muốn luyện hôm nay.',
          style: const TextStyle(
            fontSize: 14,
            color: _kSubtext,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 16),
        _buildProfileLink(),
        const SizedBox(height: 20),
        SizedBox(
          height: 42,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tabs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final cat = tabs[index];
              if (cat == null) {
                return YoutubePracticeTabChip(
                  selected: _showYoutube,
                  accentColor: _kPrimary,
                  surfaceColor: _kSurface,
                  onSelected: (selected) =>
                      setState(() => _showYoutube = selected),
                );
              }
              final selected = !_showYoutube && _selectedCategory == cat;
              return GestureDetector(
                onTap: () => setState(() {
                  _selectedCategory = cat;
                  _showYoutube = false;
                }),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeInOut,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected ? _kPrimary : _kSurface,
                    borderRadius: BorderRadius.circular(21),
                    border: Border.all(
                      color: selected ? _kPrimary : const Color(0xFFE2E8F0),
                      width: 1.5,
                    ),
                    boxShadow: selected
                        ? [
                            BoxShadow(
                              color: _kPrimary.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            )
                          ]
                        : [],
                  ),
                  child: Text(
                    cat,
                    style: TextStyle(
                      color: selected ? Colors.white : _kSubtext,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
        if (youtubeContent != null)
          youtubeContent
        else
          ..._buildTopicResults(),
      ],
    );
  }

  Widget _buildProfileLink() {
    return Material(
      color: _kSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.insights_rounded, color: _kPrimary),
        title: const Text(
          'Hồ sơ phát âm',
          style: TextStyle(fontWeight: FontWeight.w700, color: _kOnSurface),
        ),
        subtitle: const Text(
          'Từ bạn hay đọc sai và điểm theo tuần',
          style: TextStyle(color: AppColors.slate500),
        ),
        trailing:
            const Icon(Icons.chevron_right_rounded, color: AppColors.slate500),
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const PronunciationProfileScreen()),
        ),
      ),
    );
  }

  List<Widget> _buildTopicResults() {
    if (_isLoading) {
      return [
        const Center(child: CircularProgressIndicator(color: _kPrimary)),
      ];
    }
    if (_error != null) return [_buildError()];

    final filtered = _filteredTopics;
    if (filtered.isEmpty) {
      return [
        const Padding(
          padding: EdgeInsets.only(top: 60),
          child: Center(
            child: Text('Không có nội dung nào',
                style: TextStyle(color: _kSubtext)),
          ),
        ),
      ];
    }
    return filtered.map(_buildTopicCard).toList();
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.wifi_off_rounded, size: 56, color: _kSubtext),
            const SizedBox(height: 16),
            Text(
              _error ?? 'Lỗi không xác định',
              textAlign: TextAlign.center,
              style: const TextStyle(color: _kSubtext, fontSize: 14),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: _kPrimary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _fetchData,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Thử lại'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopicCard(Map<String, dynamic> topic) {
    final title = (topic['title'] ?? '').toString().trim();
    final description = (topic['description'] ?? '').toString();
    final segmentsCount = (topic['segments'] as List?)?.length ?? 0;

    final cats = (topic['categories'] as List?) ?? [];
    final catNames =
        cats.map((c) => (c as Map)['name']?.toString() ?? '').toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ShadowingScreen(
              segmentTopicId: topic['id'] as int,
            ),
          ),
        ),
        child: Container(
          decoration: BoxDecoration(
            color: _kSurface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 16,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 100,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (topic['image_url'] != null &&
                        topic['image_url'].toString().isNotEmpty)
                      Image.network(
                        ApiConfig.mediaUrl(topic['image_url'].toString()),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) =>
                            TopicCover(title: title),
                      )
                    else
                      TopicCover(title: title),
                    Positioned(
                      top: 12,
                      left: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: _kBg.withValues(alpha: 0.85),
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: const [
                            BoxShadow(color: Colors.black12, blurRadius: 4)
                          ],
                        ),
                        child: Text(
                          '$segmentsCount câu',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _kSubtext,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 14,
                      bottom: 12,
                      child: Container(
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(color: Colors.black12, blurRadius: 6)
                          ],
                        ),
                        child: const Icon(Icons.play_circle_filled_rounded,
                            color: _kPrimary, size: 32),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title.isNotEmpty ? title : 'Chưa có tiêu đề',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: _kOnSurface,
                        height: 1.3,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (description.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        description,
                        style: const TextStyle(
                          fontSize: 13,
                          color: _kSubtext,
                          fontWeight: FontWeight.w500,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (catNames.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: catNames.map((name) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: _kPrimary.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              name,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _kPrimary,
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
