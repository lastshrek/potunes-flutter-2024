import 'package:flutter/material.dart';

import '../models/lyric_line.dart';

/// 原歌词页和横屏播控共用的换句动画。
class AnimatedLyricLine extends StatelessWidget {
  const AnimatedLyricLine({
    super.key,
    required this.line,
    required this.active,
    this.textAlign = TextAlign.left,
    this.fontSize = 16,
  });

  final LyricLine line;
  final bool active;
  final TextAlign textAlign;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 1.0, end: active ? 1.2 : 1.0),
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      builder: (context, scale, child) => Transform.scale(
        scale: scale,
        alignment: textAlign == TextAlign.center
            ? Alignment.center
            : Alignment.centerLeft,
        child: child,
      ),
      child: Text(
        line.toString(),
        textAlign: textAlign,
        softWrap: true,
        style: TextStyle(
          color: active ? Colors.white : Colors.white54,
          fontSize: fontSize,
          height: 1.5,
          letterSpacing: .5,
          fontWeight: active ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }
}
