import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';

import '../controllers/navigation_controller.dart';
import '../screens/pages/home_page.dart';
import '../screens/pages/library_page.dart';
import '../screens/pages/now_playing_page.dart';
import '../screens/pages/search_page.dart';
import '../screens/pages/top_charts_page.dart';
import '../services/audio_service.dart';
import '../services/user_service.dart';
import '../utils/cover_palette.dart';
import '../utils/image_headers.dart';
import 'player_controls.dart';
import 'home_tabs.dart';
import 'animated_lyric_line.dart';
import '../models/lyric_line.dart';
import 'scrolling_text.dart';
import 'song_options_sheet.dart';

/// 横屏三段式骨架：最左导航轨 + 次左常驻播控舱 + 右侧展示幕。
/// 只作用于横屏；按钮、图标、进度条和曲目组件全部沿用原样式。
class LandscapeDeckShell extends StatefulWidget {
  final List<Widget> pages;
  final NavigationController navigationController;
  final ValueChanged<int> onTabTapped;
  final Widget drawer;

  const LandscapeDeckShell({
    super.key,
    required this.pages,
    required this.navigationController,
    required this.onTabTapped,
    required this.drawer,
  });

  @override
  State<LandscapeDeckShell> createState() => _LandscapeDeckShellState();
}

class _LandscapeDeckShellState extends State<LandscapeDeckShell> {
  final scaffoldKey = GlobalKey<ScaffoldState>();
  final showLyrics = false.obs;
  final ScrollController _lyricsScrollController = ScrollController();
  int _lastLyricsLine = -1;
  final ValueNotifier<Color> _dominantColor =
      ValueNotifier<Color>(Colors.black);
  String? _lastCoverUrl;

  double get railWidth =>
      (MediaQuery.sizeOf(context).width * 0.075).clamp(72.0, 96.0);
  double get deckWidth =>
      (MediaQuery.sizeOf(context).width * 0.28).clamp(280.0, 420.0);

  @override
  void dispose() {
    _lyricsScrollController.dispose();
    _dominantColor.dispose();
    super.dispose();
  }

  Future<void> _updateColor(String coverUrl) async {
    if (_lastCoverUrl == coverUrl) return;
    _lastCoverUrl = coverUrl;
    if (coverUrl.isEmpty) {
      _dominantColor.value = Colors.black;
      return;
    }
    try {
      final provider = ResizeImage(
        CachedNetworkImageProvider(coverUrl,
            headers: getImageHeaders(coverUrl)),
        width: 64,
        height: 64,
      );
      final palette = await extractCoverColors(
        provider,
        targetSize: const Size(64, 64),
      );
      if (!mounted || _lastCoverUrl != coverUrl) return;
      _dominantColor.value = palette.preferredBackground ?? Colors.black;
    } catch (_) {
      if (mounted && _lastCoverUrl == coverUrl) {
        _dominantColor.value = Colors.black;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: scaffoldKey,
      drawer: widget.drawer,
      backgroundColor: const Color(0xFF08080A),
      body: SafeArea(
        child: Row(
          children: [
            SizedBox(width: railWidth, child: _buildRail()),
            SizedBox(
              width: deckWidth,
              child: Container(
                color: const Color(0xFF08080A),
                child: _buildDeck(),
              ),
            ),
            Expanded(child: _buildStage()),
          ],
        ),
      ),
    );
  }

  Widget _buildRail() {
    return Obx(() {
      final audio = AudioService.to;
      final index = widget.navigationController.currentPage;
      final shortScreen = MediaQuery.sizeOf(context).height < 600;
      return Container(
        decoration: const BoxDecoration(
          color: Color(0xFF08080A),
          border: Border(right: BorderSide(color: Color(0x14FFFFFF))),
        ),
        child: Column(
          children: [
            _railButton(
              icon: Icons.menu,
              label: '破破',
              active: false,
              onTap: () => scaffoldKey.currentState?.openDrawer(),
            ),
            SizedBox(height: shortScreen ? 4 : 12),
            HomeTabs(
              vertical: true,
              currentIndex: audio.isFMMode ? -1 : index,
              onTap: (index) {
                showLyrics.value = false;
                widget.onTabTapped(index);
              },
            ),
            _railButton(
              icon: Icons.search,
              label: '搜索',
              active: false,
              onTap: () => Get.to(() => const SearchPage()),
            ),
            const Spacer(),
            _railButton(
              icon: Icons.radio,
              label: 'FM',
              active: audio.isFMMode,
              onTap: () {
                if (audio.isFMMode) {
                  audio.exitFMMode();
                  showLyrics.value = false;
                } else {
                  audio.playFMTrack();
                  showLyrics.value = true;
                }
              },
            ),
            SizedBox(height: shortScreen ? 4 : 12),
          ],
        ),
      );
    });
  }

  /// 沿用 SalomonBottomBar 的选中语言：白色图标 + 15% 透明白胶囊，未选中 50% 白。
  Widget _railButton({
    required IconData icon,
    IconData? activeIcon,
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    final shortScreen = MediaQuery.sizeOf(context).height < 600;
    final width = railWidth - (shortScreen ? 28 : 12);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: shortScreen ? 2 : 4),
      child: SizedBox(
        width: width,
        height: width,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            decoration: BoxDecoration(
              color: active ? Colors.white.withOpacity(0.12) : null,
              borderRadius: BorderRadius.circular(12),
              border: active
                  ? Border.all(color: Colors.white.withOpacity(0.12))
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  active && activeIcon != null ? activeIcon : icon,
                  size: 20,
                  color: active ? Colors.white : Colors.white.withOpacity(0.5),
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color:
                        active ? Colors.white : Colors.white.withOpacity(0.5),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDeck() {
    return Obx(() {
      final audio = AudioService.to;
      final track = audio.currentTrack;
      final isFm = audio.isFMMode;
      // 必须在 Obx 顶层读取，ValueListenableBuilder 内部不在 GetX 追踪范围
      final isLyricsShowing = showLyrics.value;
      final coverUrl = track?['cover_url']?.toString() ?? '';
      final lyrics = audio.lyrics ?? const <LyricLine>[];
      final currentLine = audio.currentLineIndex;
      if (coverUrl != _lastCoverUrl) {
        _lastLyricsLine = -1;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _updateColor(coverUrl);
        });
      }
      // 矮横屏（如 1280×720 中控）收紧封面，避免播控舱底部溢出
      final shortScreen = MediaQuery.sizeOf(context).height < 600;
      final coverSize =
          shortScreen ? 48.0 : (deckWidth - 32).clamp(160.0, 300.0);

      return ValueListenableBuilder<Color>(
        valueListenable: _dominantColor,
        builder: (context, dominant, _) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: EdgeInsets.all(shortScreen ? 4 : 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  dominant.withValues(alpha: .95),
                  dominant.withValues(alpha: .7),
                  Colors.black,
                ],
                stops: const [0.0, 0.5, 1.0],
              ),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.35),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            padding: EdgeInsets.symmetric(
                horizontal: shortScreen ? 12 : 16,
                vertical: shortScreen ? 4 : 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isFm
                            ? const Color(0xFFDA5597)
                            : const Color(0xFF9BC98E),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isFm ? 'ON AIR · FM' : 'NOW PLAYING',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.8,
                        color: Colors.white.withOpacity(0.6),
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () {
                        if (isFm) {
                          audio.exitFMMode();
                          showLyrics.value = false;
                        } else {
                          showLyrics.value = !showLyrics.value;
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          isFm ? '退出 FM' : (isLyricsShowing ? '收起歌词' : '歌词'),
                          style: const TextStyle(
                            fontSize: 10,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (!isFm && track != null)
                      IconButton(
                        tooltip: '播放列表',
                        icon: const Icon(Icons.queue_music, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: () =>
                            NowPlayingPage.showPlaybackQueue(context),
                      ),
                    IconButton(
                      icon: const Icon(Icons.open_in_new, size: 15),
                      color: Colors.white.withOpacity(0.6),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      onPressed: () => Get.to(() => const NowPlayingPage()),
                    ),
                  ],
                ),
                SizedBox(height: shortScreen ? 4 : 8),
                Center(
                  child: GestureDetector(
                    onTap: () => Get.to(() => const NowPlayingPage()),
                    child: Container(
                      width: coverSize,
                      height: coverSize,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border:
                            Border.all(color: Colors.white.withOpacity(0.14)),
                        color: const Color(0xFF161616),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.45),
                            blurRadius: 16,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: coverUrl.isEmpty
                            ? const Center(
                                child: Icon(Icons.music_note,
                                    color: Colors.white54))
                            : CachedNetworkImage(
                                imageUrl: coverUrl,
                                httpHeaders: getImageHeaders(coverUrl),
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => const Icon(
                                    Icons.music_note,
                                    color: Colors.white54),
                              ),
                      ),
                    ),
                  ),
                ),
                SizedBox(height: shortScreen ? 4 : 10),
                Row(
                  children: [
                    Expanded(
                      child: ScrollingText(
                        title: track?['name']?.toString() ?? '未在播放',
                        subtitle: track == null
                            ? ''
                            : '${track['artist'] ?? ''} · ${track['album'] ?? ''}',
                        titleStyle: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        subtitleStyle: TextStyle(
                          color: Colors.white.withOpacity(0.7),
                          fontSize: 12,
                        ),
                        width:
                            deckWidth - (UserService.to.isLoggedIn ? 88 : 48),
                        textAlign: TextAlign.left,
                        crossAxisAlignment: CrossAxisAlignment.start,
                      ),
                    ),
                    if (UserService.to.isLoggedIn)
                      IconButton(
                        icon: FaIcon(
                          audio.isLike
                              ? FontAwesomeIcons.solidHeart
                              : FontAwesomeIcons.heart,
                          color: audio.isLike
                              ? const Color(0xFFFF69B4)
                              : Colors.white,
                          size: 20,
                        ),
                        onPressed: audio.toggleLike,
                      ),
                    if (track != null)
                      IconButton(
                        icon: const Icon(Icons.more_horiz, size: 20),
                        color: Colors.white.withOpacity(0.6),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        onPressed: () => SongOptionsSheet.show(
                          context: context,
                          track: track,
                        ),
                      ),
                  ],
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (currentLine < 0 || currentLine >= lyrics.length) {
                        return const SizedBox.shrink();
                      }
                      final showAdjacent = constraints.maxHeight >= 120;
                      return Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (final offset in showAdjacent
                                  ? const [-1, 0, 1]
                                  : const [0])
                                if (currentLine + offset >= 0 &&
                                    currentLine + offset < lyrics.length)
                                  Padding(
                                    key: ValueKey(currentLine + offset),
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 5),
                                    child: AnimatedLyricLine(
                                      line: lyrics[currentLine + offset],
                                      active: offset == 0,
                                      textAlign: TextAlign.center,
                                      fontSize: shortScreen ? 12 : 15,
                                    ),
                                  ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const PlayerProgressBar(),
                // 窄横屏用等比缩放保留原按钮样式，避免 IconButton 挤压溢出
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: SizedBox(
                    width: shortScreen ? 340.0 : 360.0,
                    child: PlayerControlButtons(
                      dominantColor: dominant,
                      isFMMode: isFm,
                      solidPrimary: true,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      );
    });
  }

  Widget _buildStage() {
    return Obx(() {
      final index = widget.navigationController.currentPage;
      if (showLyrics.value || AudioService.to.isFMMode) {
        return _buildLyricsStage();
      }
      // 横屏左轨已经是唯一菜单/搜索入口，右幕页面不再重复显示自己的页头
      switch (index) {
        case 0:
          return const HomePage(showHeader: false);
        case 1:
          return const TopChartsPage(showHeader: false);
        case 2:
          return const LibraryPage(showHeader: false);
        default:
          return widget.pages[index];
      }
    });
  }

  Widget _buildLyricsStage() {
    final audio = AudioService.to;
    return Obx(() {
      final lyrics = audio.lyrics ?? const <LyricLine>[];
      final current = audio.currentLineIndex;
      if (current != _lastLyricsLine && current < lyrics.length) {
        _lastLyricsLine = current;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_lyricsScrollController.hasClients) return;
          final target = (current * 52.0).clamp(
            0.0,
            _lyricsScrollController.position.maxScrollExtent,
          );
          _lyricsScrollController.animateTo(
            target,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        });
      }
      return Container(
        color: const Color(0xFF0B0B0E),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                GestureDetector(
                  onTap: () {
                    showLyrics.value = false;
                    // 只在 FM 模式才需要退出；普通播放时调用会清空曲目并停播
                    if (audio.isFMMode) audio.exitFMMode();
                  },
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '← 返回浏览',
                      style: const TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: lyrics.isEmpty
                  ? const Center(
                      child: Text('暂无歌词',
                          style:
                              TextStyle(color: Colors.white54, fontSize: 14)))
                  : ListView.builder(
                      controller: _lyricsScrollController,
                      itemCount: lyrics.length,
                      itemBuilder: (context, i) {
                        final active = i == current;
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 10),
                          child: AnimatedLyricLine(
                            line: lyrics[i],
                            active: active,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      );
    });
  }
}
