import 'package:flutter/material.dart';
import '../widgets/home_tabs.dart';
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
import '../widgets/landscape_deck_shell.dart';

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

  Widget _buildDrawer() {
    return Drawer(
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;

    if (isLandscape) {
      return LandscapeDeckShell(
        pages: _pages,
        navigationController: navigationController,
        onTabTapped: _onTabTapped,
        drawer: _buildDrawer(),
      );
    }

    // 竖屏沿用原有布局

    return Scaffold(
      drawer: _buildDrawer(),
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
        child: Obx(() => HomeTabs(
              currentIndex: navigationController.currentPage,
              onTap: _onTabTapped,
              margin: EdgeInsets.fromLTRB(
                  12, 12, 12, MediaQuery.paddingOf(context).bottom + 12),
            )),
      ),
    );
  }
}
