import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_application_1/core/theme/app_colors.dart';
import 'package:flutter_application_1/features/curriculum/presentation/study_theme.dart';
import 'package:flutter_application_1/features/home/models/user_model.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_bottom_nav_bar.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_side_navigation.dart';
import 'package:flutter_application_1/features/home/presentation/screens/home_screen.dart';
import 'package:flutter_application_1/features/roadmap/presentation/screens/roadmap_screen.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_topic_list_screen.dart';
import 'package:flutter_application_1/features/profile/presentation/screens/profile_screen.dart';
import 'package:flutter_application_1/features/roleplay/roleplay_theme.dart';
import 'package:flutter_application_1/features/roleplay/screens/scenario_selection_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  static void refreshRoadmap(BuildContext context) {
    final state = context.findAncestorStateOfType<_MainScreenState>();
    state?._forceRefreshRoadmap();
  }

  static void switchTab(BuildContext context, int index) {
    final state = context.findAncestorStateOfType<_MainScreenState>();
    if (state != null) {
      state._onTabTapped(index);
    }
  }

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  bool? _railExpanded;

  int _roadmapRefreshKey = 0;

  // Keeps the open page alive when rotation swaps the bottom bar and sidebar.
  final _pageKey = GlobalKey();

  final _userChanges = FirebaseAuth.instance.userChanges();
  String? _progress;

  final _shadowingScreen = const ShadowingTopicListScreen();
  final _chatScreen = const ScenarioSelectionScreen();
  final _profileScreen = const ProfileScreen();

  void _forceRefreshRoadmap() {
    setState(() {
      _currentIndex = 1;
      _roadmapRefreshKey++;
    });
  }

  Widget _buildHomeScreen(bool showHeader, double leftInset) => HomeScreen(
        showHeader: showHeader,
        leftInset: leftInset,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
      );

  Widget _buildCurrentScreen({
    required bool showHomeHeader,
    required double leftInset,
  }) {
    // The home scenery runs behind the sidebar; other pages sit beside it.
    if (_currentIndex == 0) return _buildHomeScreen(showHomeHeader, leftInset);
    final page = _buildOtherScreen();
    if (leftInset == 0) return page;
    return ColoredBox(
      color: _pageBackground,
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(left: leftInset),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1600),
              child: page,
            ),
          ),
        ),
      ),
    );
  }

  /// The open page's own background, for the space around it.
  Color get _pageBackground => switch (_currentIndex) {
        1 => studyTheme(context).scaffoldBackgroundColor,
        2 => AppColors.learningBackground,
        3 => RoleplayTheme.canvas(context),
        _ => AppColors.scaffoldBackground(context),
      };

  Widget _buildOtherScreen() {
    switch (_currentIndex) {
      case 1:
        return RoadmapScreen(key: ValueKey('roadmap_$_roadmapRefreshKey'));
      case 2:
        return _shadowingScreen;
      case 3:
        return _chatScreen;
      default:
        return _profileScreen;
    }
  }

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Sideways, a bottom bar would take the height that pages need.
        final useSidebar = constraints.maxWidth >= 760 ||
            (constraints.maxWidth >= 560 &&
                constraints.maxWidth > constraints.maxHeight);
        final sidebarExpanded = _railExpanded ?? constraints.maxWidth >= 1200;
        // A phone held sideways has no room for the logo and account card.
        final showBrand = useSidebar && constraints.maxHeight >= 580;
        final margin = constraints.maxHeight >= 420 ? 12.0 : 4.0;
        Widget page(double leftInset) => AnimatedSwitcher(
              key: _pageKey,
              duration: const Duration(milliseconds: 220),
              // The old page leaves at once, so the two never overlap.
              reverseDuration: Duration.zero,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              child: KeyedSubtree(
                key: ValueKey('${_currentIndex}_$_roadmapRefreshKey'),
                child: _buildCurrentScreen(
                  showHomeHeader: !showBrand,
                  leftInset: leftInset,
                ),
              ),
            );

        if (!useSidebar) {
          return Scaffold(
            // Pages run behind the floating bar instead of being cut above it.
            // Each one adds the bar's height to its bottom padding.
            extendBody: true,
            backgroundColor: _pageBackground,
            body: page(0),
            bottomNavigationBar: MainBottomNavBar(
              currentIndex: _currentIndex,
              // The home scenery stays visible around the bar; on other pages
              // the content fades out before it could show below the bar.
              fadeColor: _currentIndex == 0 ? null : _pageBackground,
              onTap: _onTabTapped,
            ),
          );
        }

        return Scaffold(
          backgroundColor: _pageBackground,
          body: SidebarOverlay(
            expanded: sidebarExpanded,
            verticalMargin: margin,
            pageBuilder: page,
            sidebar: StreamBuilder<User?>(
              stream: _userChanges,
              initialData: FirebaseAuth.instance.currentUser,
              builder: (context, snapshot) {
                final user = snapshot.data;
                return MainSideNavigation(
                  currentIndex: _currentIndex,
                  expanded: sidebarExpanded,
                  showBrand: showBrand,
                  user: UserModel(
                    name: user?.displayName ?? user?.email ?? 'Người học',
                    avatarUrl: user?.photoURL ?? '',
                    streakDays: 0,
                    balanceYen: 0,
                  ),
                  progress: _progress,
                  onTap: _onTabTapped,
                  onToggle: () => setState(
                    () => _railExpanded = !sidebarExpanded,
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}
