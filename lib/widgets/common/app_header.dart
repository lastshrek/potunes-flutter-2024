import 'package:flutter/material.dart';

class AppHeader extends StatelessWidget {
  final String title;
  final bool showDrawer;
  final List<Widget>? actions;
  final bool showSearch;
  final Function(String)? onSearchChanged;
  final VoidCallback? onSearchTap;

  const AppHeader({
    super.key,
    required this.title,
    this.showDrawer = true,
    this.actions,
    this.showSearch = false,
    this.onSearchChanged,
    this.onSearchTap,
  });

  @override
  Widget build(BuildContext context) {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    final searchButton = IconButton(
      icon: const Icon(Icons.search, color: Colors.white),
      onPressed: onSearchTap,
    );

    // 横屏把搜索移到左侧操作区；按钮本身保持原有样式
    final titleWidget = Text(
      title,
      style: const TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.bold,
      ),
    );
    final showsSearchOnLeft = isLandscape && showSearch && onSearchTap != null;

    return SliverAppBar(
      backgroundColor: Colors.transparent,
      elevation: 0,
      floating: true,
      pinned: false,
      centerTitle: false,
      leading: showDrawer
          ? IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () {
                Scaffold.of(context).openDrawer();
              },
            )
          : null,
      title: showsSearchOnLeft
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                searchButton,
                const SizedBox(width: 8),
                titleWidget,
              ],
            )
          : titleWidget,
      actions: [
        if (showSearch && onSearchTap != null && !showsSearchOnLeft)
          searchButton,
        if (actions != null) ...actions!,
      ],
    );
  }
}
