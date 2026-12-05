import 'package:flutter/material.dart';
import 'package:salomon_bottom_bar/salomon_bottom_bar.dart';

class HomeTabs extends StatelessWidget {
  const HomeTabs({
    super.key,
    required this.currentIndex,
    required this.onTap,
    this.vertical = false,
    this.margin = EdgeInsets.zero,
  });

  final int currentIndex;
  final ValueChanged<int> onTap;
  final bool vertical;
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context) {
    Widget icon(IconData data, String label) {
      final widget = Icon(data, semanticLabel: vertical ? label : null);
      return vertical ? RotatedBox(quarterTurns: 3, child: widget) : widget;
    }

    SalomonBottomBarItem tab(String label, IconData normal, IconData active) {
      return SalomonBottomBarItem(
        icon: icon(normal, label),
        activeIcon: icon(active, label),
        title: vertical ? const SizedBox.shrink() : Text(label),
      );
    }

    final bar = SalomonBottomBar(
      items: [
        tab('Home', Icons.home_outlined, Icons.home),
        tab('TopCharts', Icons.trending_up_outlined, Icons.trending_up),
        tab('Library', Icons.library_music_outlined, Icons.library_music),
      ],
      currentIndex: currentIndex,
      onTap: onTap,
      selectedItemColor: Colors.white,
      unselectedItemColor: Colors.white.withValues(alpha: .5),
      selectedColorOpacity: .15,
      margin: margin,
      itemPadding: vertical
          ? const EdgeInsets.symmetric(horizontal: 7, vertical: 10)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    );
    if (!vertical) return bar;
    // 共用原版横排组件并补偿图标旋转，让图标保持直立。
    return SizedBox(
      height: 144,
      child: RotatedBox(quarterTurns: 1, child: bar),
    );
  }
}
