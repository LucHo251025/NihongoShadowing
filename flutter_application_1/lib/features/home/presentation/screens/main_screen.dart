import 'package:flutter/material.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_bottom_nav_bar.dart';
import 'package:flutter_application_1/features/home/presentation/components/main_side_navigation.dart';
import 'package:flutter_application_1/features/home/presentation/screens/home_screen.dart';
import 'package:flutter_application_1/features/roadmap/presentation/screens/roadmap_screen.dart';
import 'package:flutter_application_1/features/shadowing/presentation/screens/shadowing_topic_list_screen.dart';
import 'package:flutter_application_1/features/profile/presentation/screens/profile_screen.dart';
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

  final _homeScreen = const HomeScreen();
  final _shadowingScreen = const ShadowingTopicListScreen();
  final _chatScreen = const ScenarioSelectionScreen();
  final _profileScreen = const ProfileScreen();

  void _forceRefreshRoadmap() {
    setState(() {
      _currentIndex = 1;
      _roadmapRefreshKey++;
    });
  }

  Widget _buildCurrentScreen() {
    switch (_currentIndex) {
      case 0:
        return _homeScreen;
      case 1:
        return RoadmapScreen(key: ValueKey('roadmap_$_roadmapRefreshKey'));
      case 2:
        return _shadowingScreen;
      case 3:
        return _chatScreen;
      case 4:
        return _profileScreen;
      default:
        return _homeScreen;
    }
  }

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useSidebar = constraints.maxWidth >= 760;
        final sidebarExpanded = _railExpanded ?? constraints.maxWidth >= 1200;
        final page = AnimatedSwitcher(
          key: _pageKey,
          duration: const Duration(milliseconds: 280),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: KeyedSubtree(
            key: ValueKey('${_currentIndex}_$_roadmapRefreshKey'),
            child: _buildCurrentScreen(),
          ),
        );

        if (!useSidebar) {
          return Scaffold(
            body: page,
            bottomNavigationBar: MainBottomNavBar(
              currentIndex: _currentIndex,
              onTap: _onTabTapped,
            ),
          );
        }

        return Scaffold(
          body: SafeArea(
            child: Row(
              children: [
                MainSideNavigation(
                  currentIndex: _currentIndex,
                  expanded: sidebarExpanded,
                  onTap: _onTabTapped,
                  onToggle: () => setState(
                    () => _railExpanded = !sidebarExpanded,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1600),
                      child: page,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
