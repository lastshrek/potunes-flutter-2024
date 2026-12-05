import 'package:flutter/material.dart';
import 'package:salomon_bottom_bar/salomon_bottom_bar.dart';
import 'package:get/get.dart';
import '../controllers/navigation_controller.dart';
import '../utils/dialog_utils.dart';
import 'pages/home_page.dart';
import 'pages/top_charts_page.dart';
import 'pages/library_page.dart';
import '../screens/pages/settings_page.dart';
import '../widgets/mini_player.dart';
import 'pages/login_page.dart';
import '../services/user_service.dart';
import '../controllers/app_controller.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final NavigationController navigationController;

  final List<Widget> _pages = const [
    HomePage(),
    TopChartsPage(),
    LibraryPage(),
  ];

  @override
  void initState() {
    super.initState();
    navigationController = Get.put(NavigationController());
    Get.put(this);
  }

  void _selectTab(int index) {
    navigationController.changePage(index);
    Get.find<AppController>().currentIndex = index;
  }

  void _onTabTapped(int index) {
    if (index == navigationController.currentPage) return;

    if (index == 2 && !UserService.to.isLoggedIn) {
      AppDialogs.showBottomSheet(
        context: context,
        isDismissible: true,
        builder: (ctx) => const LoginPage(),
      ).then((value) {
        if (value == true && mounted) {
          _selectTab(index);
        }
      });
      return;
    }

    _selectTab(index);
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    return Scaffold(
      drawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            const DrawerHeader(
              decoration: BoxDecoration(
                color: Colors.black,
              ),
              child: Text(
                '破破',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('设置'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const SettingsPage()),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.info),
              title: const Text('关于'),
              onTap: () {
                Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: navigationController.pageController,
                physics: const NeverScrollableScrollPhysics(),
                onPageChanged: (index) {
                  navigationController.changePage(index);
                },
                children: _pages,
              ),
            ),
            const MiniPlayer(isAboveBottomBar: false),
          ],
        ),
      ),
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: Colors.black,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Obx(() => SalomonBottomBar(
              currentIndex: navigationController.currentPage,
              onTap: _onTabTapped,
              selectedItemColor: Colors.white,
              unselectedItemColor: Colors.white.withValues(alpha: 0.5),
              selectedColorOpacity: 0.15,
              margin: EdgeInsets.only(
                bottom:
                    MediaQuery.paddingOf(context).bottom + (isLandscape ? 6 : 12),
                top: isLandscape ? 6 : 12,
                left: 12,
                right: 12,
              ),
              items: [
                SalomonBottomBarItem(
                  icon: const Icon(Icons.home_outlined),
                  activeIcon: const Icon(Icons.home),
                  title: const Text('Home'),
                ),
                SalomonBottomBarItem(
                  icon: const Icon(Icons.trending_up_outlined),
                  activeIcon: const Icon(Icons.trending_up),
                  title: const Text('TopCharts'),
                ),
                SalomonBottomBarItem(
                  icon: const Icon(Icons.library_music_outlined),
                  activeIcon: const Icon(Icons.library_music),
                  title: const Text('Library'),
                ),
              ],
            )),
      ),
    );
  }
}
