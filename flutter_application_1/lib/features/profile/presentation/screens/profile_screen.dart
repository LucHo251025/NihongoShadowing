import 'dart:async';
import 'dart:convert';
import 'package:flutter_application_1/features/curriculum/presentation/achievement_collection.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/config/api_config.dart';
import 'package:flutter_application_1/core/network/auth_headers.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/features/auth/presentation/screens/auth_gate.dart';
import 'package:flutter_application_1/features/auth/services/auth_service.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_application_1/core/services/user_prefs_service.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _auth = AuthService();
  Future<_ProfileData>? _profileFuture;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _profileFuture = _loadProfileData();
    _refreshTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!mounted) return;
      final future = _loadProfileData();
      setState(() {
        _profileFuture = future;
      });
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<_ProfileData> _loadProfileData() async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Vui lòng đăng nhập để xem thống kê.');
    final targetLevel = await UserPrefsService().getLevel(uid) ?? 'N5';
    final uri = Uri.parse('${ApiConfig.baseUrl}/curriculum/statistics').replace(
      queryParameters: {'offset_minutes': '${DateTime.now().timeZoneOffset.inMinutes}'},
    );
    final response = await http.get(uri, headers: await learnerHeaders());
    if (response.statusCode != 200) throw StateError('Không tải được thống kê.');
    final statistics = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return _ProfileData(
      targetLevel: targetLevel,
      stats: _ProfileStats.fromStatistics(statistics),
    );
  }

  Future<void> _refresh() async {
    setState(() {
      _profileFuture = _loadProfileData();
    });
    await _profileFuture;
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;

    return Scaffold(
      backgroundColor: AppColors.scaffoldBackground(context),
      body: SafeArea(
        bottom: false,
        child: FutureBuilder<_ProfileData>(
          future: _profileFuture,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Không tải được thống kê. Kiểm tra kết nối rồi thử lại.'),
                TextButton(onPressed: _refresh, child: const Text('Thử lại')),
              ]));
            }
            final data = snapshot.data ?? _ProfileData.empty();
            return RefreshIndicator(
              color: AppColors.accent(context),
              onRefresh: _refresh,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                    20, 18, 20, MediaQuery.paddingOf(context).bottom + 24),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: Column(
                      children: [
                        _ProfileHeader(
                          user: user,
                          targetLevel: data.targetLevel,
                        ),
                        const SizedBox(height: 22),
                        _ExperienceCard(stats: data.stats),
                        const SizedBox(height: 14),
                        _StatsGrid(stats: data.stats),
                        AchievementCollection(
                          key: ValueKey(_profileFuture),
                          uid: user?.uid,
                          learnerName: user?.displayName,
                        ),
                        const SizedBox(height: 18),
                        _ActivityHistoryCard(stats: data.stats),
                        const SizedBox(height: 18),
                        _AccountActions(
                          user: user,
                          onEditProfile: () => _showEditProfileSheet(
                            user: user,
                          ),
                          onDeleteAccount: _confirmDeleteAccount,
                          onSignOut: () => _confirmSignOut(context),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _showEditProfileSheet({
    required User? user,
  }) async {
    final nameController = TextEditingController(
      text: user?.displayName?.trim().isNotEmpty == true
          ? user!.displayName!.trim()
          : '',
    );
    var selectedPhotoUrl = user?.photoURL ?? '';
    String? selectedPhotoName;
    var isUploadingAvatar = false;
    final email = user?.email?.trim();
    final phoneNumber = user?.phoneNumber?.trim();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SheetHandle(),
                  const SizedBox(height: 18),
                  Text(
                    'Chỉnh sửa hồ sơ',
                    style: TextStyle(
                      color: AppColors.primaryText(context),
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 18),
                  _ProfileTextField(
                    controller: nameController,
                    label: 'Tên hiển thị',
                    icon: Icons.badge_outlined,
                  ),
                  const SizedBox(height: 16),
                  _ReadOnlyProfileInfoTile(
                    label: 'Email',
                    value: email?.isNotEmpty == true ? email! : 'Chưa có email',
                    icon: Icons.email_outlined,
                  ),
                  if (phoneNumber?.isNotEmpty == true) ...[
                    const SizedBox(height: 12),
                    _ReadOnlyProfileInfoTile(
                      label: 'Số điện thoại',
                      value: phoneNumber!,
                      icon: Icons.phone_outlined,
                    ),
                  ],
                  const SizedBox(height: 16),
                  _AvatarPicker(
                    photoUrl: selectedPhotoUrl,
                    fileName: selectedPhotoName,
                    isUploading: isUploadingAvatar,
                    displayName: nameController.text,
                    onPick: () async {
                      setSheetState(() => isUploadingAvatar = true);
                      try {
                        final uploadedUrl = await _pickAndUploadAvatar();
                        if (!context.mounted) return;
                        if (uploadedUrl == null) {
                          return;
                        }
                        setSheetState(() {
                          selectedPhotoUrl = uploadedUrl.url;
                          selectedPhotoName = uploadedUrl.fileName;
                        });
                      } catch (e) {
                        if (mounted) {
                          _showSnack('Không tải được ảnh đại diện: $e');
                        }
                      } finally {
                        if (context.mounted) {
                          setSheetState(() => isUploadingAvatar = false);
                        }
                      }
                    },
                    onRemove: selectedPhotoUrl.trim().isEmpty
                        ? null
                        : () {
                            setSheetState(() {
                              selectedPhotoUrl = '';
                              selectedPhotoName = null;
                            });
                          },
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.learningAction,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () async {
                        if (nameController.text.trim().isEmpty) {
                          _showSnack('Vui lòng nhập tên hiển thị.');
                          return;
                        }

                        try {
                          await _auth.updateProfile(
                            displayName: nameController.text,
                            photoUrl: selectedPhotoUrl,
                          );
                          if (sheetContext.mounted) {
                            Navigator.of(sheetContext).pop(true);
                          }
                        } on FirebaseAuthException catch (e) {
                          _showSnack(AuthService.getVietnameseError(e));
                        } catch (e) {
                          _showSnack('Không cập nhật được hồ sơ: $e');
                        }
                      },
                      icon: const Icon(Icons.save_outlined),
                      label: const Text('Lưu thay đổi'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    nameController.dispose();

    if (saved == true && mounted) {
      _showSnack('Đã cập nhật hồ sơ.');
      setState(() {});
    }
  }

  Future<_UploadedAvatar?> _pickAndUploadAvatar() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
      withData: kIsWeb,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.single;
    final path = file.path;
    final bytes = file.bytes;
    if ((path == null || path.isEmpty) && (bytes == null || bytes.isEmpty)) {
      throw Exception('Không đọc được ảnh đã chọn.');
    }

    final request = http.MultipartRequest(
      'POST',
      Uri.parse('${ApiConfig.baseUrl}/upload/'),
    );
    if (!kIsWeb && path != null && path.isNotEmpty) {
      request.files.add(
        await http.MultipartFile.fromPath(
          'file',
          path,
          filename: file.name,
        ),
      );
    } else {
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          bytes!,
          filename: file.name,
        ),
      );
    }

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);
    final payload = json.decode(utf8.decode(response.bodyBytes));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final detail = payload is Map<String, dynamic> ? payload['detail'] : null;
      throw Exception(detail ?? 'HTTP ${response.statusCode}');
    }

    final rawUrl = payload['url']?.toString();
    if (rawUrl == null || rawUrl.isEmpty) {
      throw Exception('Máy chủ không trả về đường dẫn ảnh.');
    }

    final absoluteUrl =
        ApiConfig.mediaUrl(rawUrl);
    return _UploadedAvatar(url: absoluteUrl, fileName: file.name);
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xóa tài khoản?'),
        content: const Text(
          'Tài khoản đăng nhập của bạn sẽ bị xóa vĩnh viễn và không thể khôi phục. Có thể bạn cần đăng nhập lại trước khi xóa.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await _auth.deleteAccount();
    } on FirebaseAuthException catch (e) {
      _showSnack(AuthService.getVietnameseError(e));
    } catch (e) {
      _showSnack('Không xóa được tài khoản: $e');
    }
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final shouldSignOut = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text('Bạn sẽ quay về màn hình đăng nhập.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.learningAction,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (shouldSignOut == true && context.mounted) {
      await _auth.signOut();
      if (context.mounted) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AuthGate()),
          (route) => false,
        );
      }
    }
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ProfileData {
  final String targetLevel;
  final _ProfileStats stats;

  const _ProfileData({
    required this.targetLevel,
    required this.stats,
  });

  factory _ProfileData.empty() {
    return _ProfileData(
      targetLevel: 'N5',
      stats: _ProfileStats.empty(),
    );
  }
}

class _UploadedAvatar {
  final String url;
  final String fileName;

  const _UploadedAvatar({
    required this.url,
    required this.fileName,
  });
}

class _ProfileStats {
  final int totalXp;
  final int lessonsDone;
  final int flashcardsDone;
  final int studySeconds;
  final int? averageAccuracy;
  final List<int> xpLast7Days;

  const _ProfileStats({required this.totalXp, required this.lessonsDone,
      required this.flashcardsDone, required this.studySeconds,
      required this.averageAccuracy, required this.xpLast7Days});

  factory _ProfileStats.empty() => const _ProfileStats(
      totalXp: 0, lessonsDone: 0, flashcardsDone: 0, studySeconds: 0,
      averageAccuracy: null, xpLast7Days: [0, 0, 0, 0, 0, 0, 0]);

  factory _ProfileStats.fromStatistics(Map<String, dynamic> data) {
    final answers = (data['answers'] as num?)?.toInt() ?? 0;
    final correct = (data['correct_answers'] as num?)?.toInt() ?? 0;
    return _ProfileStats(
      totalXp: (data['total_xp'] as num?)?.toInt() ?? 0,
      lessonsDone: (data['lessons_done'] as num?)?.toInt() ?? 0,
      flashcardsDone: (data['flashcards_done'] as num?)?.toInt() ?? 0,
      studySeconds: (data['study_seconds'] as num?)?.toInt() ?? 0,
      averageAccuracy: answers == 0 ? null : (100 * correct / answers).round(),
      xpLast7Days: (data['xp_last_7_days'] as List<dynamic>?)
          ?.map((value) => (value as num).toInt()).toList() ?? [0, 0, 0, 0, 0, 0, 0],
    );
  }
}

class _ProfileHeader extends StatelessWidget {
  final User? user;
  final String targetLevel;

  const _ProfileHeader({
    required this.user,
    required this.targetLevel,
  });

  @override
  Widget build(BuildContext context) {
    final displayName = (user?.displayName?.trim().isNotEmpty ?? false)
        ? user!.displayName!.trim()
        : 'Học viên';
    final email = user?.email ?? 'Chưa có email';
    final photoUrl = user?.photoURL;

    return Column(
      children: [
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.bottomCenter,
          children: [
            Container(
              width: 96,
              height: 96,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppColors.surface(context),
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shadow(context, opacity: 0.08),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(22),
                child: _Avatar(photoUrl: photoUrl, displayName: displayName),
              ),
            ),
            Positioned(
              bottom: -8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: user?.emailVerified == true
                      ? AppColors.progressTeal
                      : AppColors.warningYellow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  user?.emailVerified == true ? 'ĐÃ XÁC MINH' : 'CHƯA XÁC MINH',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.primaryText(context),
            fontSize: 26,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.school_outlined,
                color: AppColors.accent(context), size: 14),
            const SizedBox(width: 5),
            Text(
              'Đang học JLPT $targetLevel',
              style: TextStyle(
                color: AppColors.accent(context),
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.tertiaryText(context),
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _Avatar extends StatelessWidget {
  final String? photoUrl;
  final String displayName;

  const _Avatar({
    required this.photoUrl,
    required this.displayName,
  });

  @override
  Widget build(BuildContext context) {
    if (photoUrl != null && photoUrl!.trim().isNotEmpty) {
      return Image.network(
        ApiConfig.mediaUrl(photoUrl!),
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _InitialsAvatar(displayName: displayName),
      );
    }
    return _InitialsAvatar(displayName: displayName);
  }
}

class _InitialsAvatar extends StatelessWidget {
  final String displayName;

  const _InitialsAvatar({required this.displayName});

  @override
  Widget build(BuildContext context) {
    final initials = displayName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part[0].toUpperCase())
        .join();

    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.lightPinkBackground, AppColors.lightTealGreen],
        ),
      ),
      child: Center(
        child: Text(
          initials.isEmpty ? 'U' : initials,
          style: const TextStyle(
            color: AppColors.learningAction,
            fontSize: 28,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}

class _ExperienceCard extends StatelessWidget {
  final _ProfileStats stats;

  const _ExperienceCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(26),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow(context, opacity: 0.06),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: Row(
          children: [
            Container(width: 4, height: 96, color: AppColors.accent(context)),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'TỔNG ĐIỂM KINH NGHIỆM',
                            style: TextStyle(
                              color: AppColors.tertiaryText(context),
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.9,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            '${stats.totalXp} XP',
                            style: TextStyle(
                              color: AppColors.primaryText(context),
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      width: 58,
                      height: 58,
                      decoration: const BoxDecoration(
                        color: AppColors.lightPinkBackground,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.military_tech_rounded,
                        color: AppColors.learningAction,
                        size: 28,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  final _ProfileStats stats;

  const _StatsGrid({required this.stats});

  @override
  Widget build(BuildContext context) {
    return GridView(
      // Without this the grid adds the height of the bottom bar below itself.
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2, crossAxisSpacing: 12, mainAxisSpacing: 12, mainAxisExtent: 110),
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      children: [
        _StatTile(
          icon: Icons.style_outlined,
          label: 'THẺ TỪ ĐÃ HỌC',
          value: '${stats.flashcardsDone}',
          accent: AppColors.accent(context),
        ),
        _StatTile(
          icon: Icons.schedule_rounded,
          label: 'THỜI GIAN HỌC',
          value: _formatStudyTime(stats.studySeconds),
          accent: AppColors.matcha,
        ),
        _StatTile(
          icon: Icons.check_circle_outline_rounded,
          label: 'BÀI ĐÃ HOÀN THÀNH',
          value: '${stats.lessonsDone}',
          accent: AppColors.goldAccent,
        ),
        _StatTile(
          icon: Icons.trending_up_rounded,
          label: 'TỈ LỆ TRẢ LỜI ĐÚNG',
          value: stats.averageAccuracy == null ? '—' : '${stats.averageAccuracy}%',
          accent: AppColors.progressTeal,
        ),
      ],
    );
  }

  static String _formatStudyTime(int seconds) {
    if (seconds < 60) return '$seconds giây';
    final minutes = seconds ~/ 60;
    if (minutes < 60) return '$minutes phút';
    final hours = minutes ~/ 60;
    final remain = minutes % 60;
    return remain == 0 ? '$hours giờ' : '$hours giờ $remain phút';
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;

  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border(context)),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow(context, opacity: 0.04),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: accent, size: 20),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.tertiaryText(context),
              fontSize: 9,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                color: AppColors.primaryText(context),
                fontSize: 18,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityHistoryCard extends StatelessWidget {
  final _ProfileStats stats;

  const _ActivityHistoryCard({required this.stats});

  @override
  Widget build(BuildContext context) {
    final totalWeekXp = stats.xpLast7Days.fold<int>(0, (a, b) => a + b);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: AppColors.border(context)),
        boxShadow: [
          BoxShadow(
            color: AppColors.shadow(context, opacity: 0.05),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lịch sử hoạt động',
                      style: TextStyle(
                        color: AppColors.primaryText(context),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '10 XP mỗi câu đúng · 7 ngày gần đây',
                      style: TextStyle(
                        color: AppColors.tertiaryText(context),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: AppColors.lightPinkBackground,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalWeekXp XP',
                  style: const TextStyle(
                    color: AppColors.learningAction,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 170,
            child: CustomPaint(
              painter: _ActivityChartPainter(
                values: stats.xpLast7Days,
                barColor: AppColors.accent(context),
                mutedColor: AppColors.lightPinkBackground,
                gridColor: AppColors.divider(context),
                textColor: AppColors.tertiaryText(context),
              ),
              child: const SizedBox.expand(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityChartPainter extends CustomPainter {
  final List<int> values;
  final Color barColor;
  final Color mutedColor;
  final Color gridColor;
  final Color textColor;

  const _ActivityChartPainter({
    required this.values,
    required this.barColor,
    required this.mutedColor,
    required this.gridColor,
    required this.textColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final safeValues = values.length == 7 ? values : [0, 0, 0, 0, 0, 0, 0];
    final maxValue = safeValues.fold<int>(0, (a, b) => a > b ? a : b);
    final today = DateTime.now();
    final days = List.generate(7, (index) {
      final day = today.subtract(Duration(days: 6 - index));
      const names = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
      return names[day.weekday - 1];
    });
    const bottomLabelHeight = 24.0;
    final chartHeight = size.height - bottomLabelHeight;
    final slotWidth = size.width / safeValues.length;
    final barWidth = slotWidth * 0.54;
    final radius = Radius.circular(barWidth / 2);

    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.65)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final y = chartHeight * (0.18 + i * 0.22);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (var i = 0; i < safeValues.length; i++) {
      final normalized = maxValue == 0 ? 0.06 : safeValues[i] / maxValue;
      final left = slotWidth * i + (slotWidth - barWidth) / 2;
      final height = chartHeight * normalized.clamp(0.06, 1.0);
      final top = chartHeight - height;
      final rect = Rect.fromLTWH(left, top, barWidth, height);
      final isPeak = safeValues[i] == maxValue && maxValue > 0;
      final paint = Paint()
        ..color = isPeak
            ? barColor
            : Color.lerp(mutedColor, barColor, normalized * 0.35)!
                .withValues(alpha: maxValue == 0 ? 0.28 : 0.58);

      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: radius,
          topRight: radius,
          bottomLeft: const Radius.circular(6),
          bottomRight: const Radius.circular(6),
        ),
        paint,
      );

      final dayPainter = TextPainter(
        text: TextSpan(
          text: days[i],
          style: TextStyle(
            color: isPeak ? barColor : textColor,
            fontSize: 9,
            fontWeight: isPeak ? FontWeight.w900 : FontWeight.w700,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      dayPainter.paint(
        canvas,
        Offset(
          slotWidth * i + (slotWidth - dayPainter.width) / 2,
          chartHeight + 10,
        ),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ActivityChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.barColor != barColor ||
        oldDelegate.mutedColor != mutedColor ||
        oldDelegate.gridColor != gridColor ||
        oldDelegate.textColor != textColor;
  }
}

class _AccountActions extends StatelessWidget {
  final User? user;
  final VoidCallback onEditProfile;
  final VoidCallback onDeleteAccount;
  final VoidCallback onSignOut;

  const _AccountActions({
    required this.user,
    required this.onEditProfile,
    required this.onDeleteAccount,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Column(
        children: [
          _ActionRow(
            icon: Icons.edit_outlined,
            label: 'Chỉnh sửa hồ sơ',
            onTap: onEditProfile,
          ),
          Divider(height: 1, color: AppColors.divider(context)),
          _ActionRow(
            icon: Icons.delete_outline,
            label: 'Xóa tài khoản',
            color: AppColors.errorRed,
            onTap: onDeleteAccount,
          ),
          Divider(height: 1, color: AppColors.divider(context)),
          _ActionRow(
            icon: Icons.logout_rounded,
            label: 'Đăng xuất',
            color: AppColors.accent(context),
            onTap: onSignOut,
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;

  const _ActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = color ?? AppColors.primaryText(context);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
        child: Row(
          children: [
            Icon(icon, color: effectiveColor, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: effectiveColor,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: AppColors.tertiaryText(context),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;

  const _ProfileTextField({
    required this.controller,
    required this.label,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        filled: true,
        fillColor: AppColors.inputFill(context),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: AppColors.border(context)),
        ),
      ),
    );
  }
}

class _ReadOnlyProfileInfoTile extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _ReadOnlyProfileInfoTile({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.inputFill(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.tertiaryText(context)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    color: AppColors.tertiaryText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primaryText(context),
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.lock_outline_rounded,
            color: AppColors.tertiaryText(context),
            size: 18,
          ),
        ],
      ),
    );
  }
}

class _AvatarPicker extends StatelessWidget {
  final String photoUrl;
  final String? fileName;
  final bool isUploading;
  final String displayName;
  final VoidCallback onPick;
  final VoidCallback? onRemove;

  const _AvatarPicker({
    required this.photoUrl,
    required this.fileName,
    required this.isUploading,
    required this.displayName,
    required this.onPick,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.inputFill(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border(context)),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 58,
              height: 58,
              child: _Avatar(
                photoUrl: hasPhoto ? photoUrl : null,
                displayName:
                    displayName.trim().isEmpty ? 'Học viên' : displayName.trim(),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName ??
                      (hasPhoto ? 'Ảnh hiện tại' : 'Chưa chọn ảnh'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.primaryText(context),
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'JPG, PNG hoặc WebP',
                  style: TextStyle(
                    color: AppColors.tertiaryText(context),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (isUploading)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            )
          else ...[
            IconButton(
              tooltip: 'Chọn ảnh',
              onPressed: onPick,
              icon: const Icon(Icons.photo_library_outlined),
            ),
            if (hasPhoto)
              IconButton(
                tooltip: 'Xóa ảnh',
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded),
              ),
          ],
        ],
      ),
    );
  }
}

class _SheetHandle extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 44,
        height: 5,
        decoration: BoxDecoration(
          color: AppColors.divider(context),
          borderRadius: BorderRadius.circular(999),
        ),
      ),
    );
  }
}
