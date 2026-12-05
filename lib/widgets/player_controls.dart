import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';

import '../services/audio_service.dart';

/// 与 NowPlayingPage 原来完全一致的播控按钮组。
/// 抽成独立组件供全屏播放器与横屏常驻播控舱复用，样式和回调不变。
class PlayerControlButtons extends StatelessWidget {
  const PlayerControlButtons({
    super.key,
    required this.dominantColor,
    required this.isFMMode,
    this.solidPrimary = false,
  });

  final Color dominantColor;
  final bool isFMMode;

  /// 横屏播控舱用白色实心主键；全屏播放器保持原来的半透明取色圆键。
  final bool solidPrimary;

  void _showFMTip(BuildContext context, String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), duration: const Duration(seconds: 1)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = AudioService.to;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: FaIcon(
            FontAwesomeIcons.shuffle,
            size: 20,
            color: isFMMode
                ? Colors.grey.withOpacity(0.4)
                : Colors.white
                    .withOpacity(controller.isShuffleMode ? 1.0 : 0.4),
          ),
          onPressed: isFMMode
              ? () => _showFMTip(context, 'FM 模式下不支持随机播放')
              : controller.toggleShuffle,
        ),
        IconButton(
          icon: FaIcon(
            FontAwesomeIcons.backward,
            size: 24,
            color: isFMMode
                ? Colors.grey.withOpacity(0.4)
                : Colors.white.withOpacity(0.8),
          ),
          onPressed: isFMMode
              ? () => _showFMTip(context, 'FM 模式下不支持上一首')
              : controller.previous,
        ),
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: solidPrimary ? Colors.white : dominantColor.withOpacity(0.2),
            border: solidPrimary
                ? null
                : Border.all(color: Colors.white.withOpacity(0.2), width: 1),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(32),
              onTap: controller.togglePlayPause,
              child: Center(
                child: FaIcon(
                  controller.isPlaying
                      ? FontAwesomeIcons.pause
                      : FontAwesomeIcons.play,
                  size: 24,
                  color: solidPrimary ? const Color(0xFF0B0B0E) : Colors.white,
                ),
              ),
            ),
          ),
        ),
        IconButton(
          icon: FaIcon(
            FontAwesomeIcons.forward,
            size: 24,
            color: Colors.white.withOpacity(0.8),
          ),
          onPressed: controller.next,
        ),
        IconButton(
          icon: isFMMode
              ? FaIcon(
                  FontAwesomeIcons.repeat,
                  size: 20,
                  color: Colors.grey.withOpacity(0.4),
                )
              : Stack(
                  alignment: Alignment.center,
                  children: [
                    const FaIcon(FontAwesomeIcons.repeat,
                        size: 20, color: Colors.white),
                    if (controller.repeatMode == RepeatMode.single)
                      const Positioned(
                        top: 4,
                        child: Text(
                          '1',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
          onPressed: isFMMode
              ? () => _showFMTip(context, 'FM 模式下不支持循环播放')
              : controller.toggleRepeatMode,
        ),
      ],
    );
  }
}

/// 与 NowPlayingPage 原来完全一致的进度条：白色 Slider + 拖动后提交 seek。
class PlayerProgressBar extends StatefulWidget {
  const PlayerProgressBar({super.key});

  @override
  State<PlayerProgressBar> createState() => _PlayerProgressBarState();
}

class _PlayerProgressBarState extends State<PlayerProgressBar> {
  bool _isDragging = false;
  double _dragValueMs = 0.0;

  String _formatDuration(Duration duration) {
    String twoDigits(int n) => n.toString().padLeft(2, '0');
    final minutes = twoDigits(duration.inMinutes.remainder(60));
    final seconds = twoDigits(duration.inSeconds.remainder(60));
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final controller = AudioService.to;
      final duration = controller.duration;
      if (duration <= Duration.zero) return const SizedBox(height: 8);

      final maxMs = duration.inMilliseconds.toDouble();
      final currentMs = _isDragging
          ? _dragValueMs.clamp(0.0, maxMs)
          : controller.position.inMilliseconds.toDouble().clamp(0.0, maxMs);
      final displayPosition = Duration(milliseconds: currentMs.round());

      return Column(
        children: [
          SliderTheme(
            data: const SliderThemeData(
              trackHeight: 2,
              thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
              overlayShape: RoundSliderOverlayShape(overlayRadius: 12),
              activeTrackColor: Colors.white,
              inactiveTrackColor: Colors.white24,
              thumbColor: Colors.white,
              overlayColor: Colors.white24,
            ),
            child: Slider(
              value: currentMs,
              min: 0,
              max: maxMs,
              onChangeStart: (value) {
                setState(() {
                  _isDragging = true;
                  _dragValueMs = value;
                });
              },
              onChanged: (value) {
                setState(() => _dragValueMs = value);
              },
              onChangeEnd: (value) {
                setState(() => _isDragging = false);
                controller.seek(Duration(milliseconds: value.round()));
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(_formatDuration(displayPosition),
                    style: TextStyle(color: Colors.grey[400], fontSize: 12)),
                Text(_formatDuration(duration),
                    style: TextStyle(color: Colors.grey[400], fontSize: 12)),
              ],
            ),
          ),
        ],
      );
    });
  }
}
