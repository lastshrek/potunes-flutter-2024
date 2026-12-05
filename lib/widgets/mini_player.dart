import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import '../screens/pages/now_playing_page.dart';
import '../services/audio_service.dart';
import '../services/user_service.dart';
import '../utils/error_reporter.dart';
import '../utils/cover_palette.dart';
import '../utils/image_headers.dart';

class MiniPlayer extends StatefulWidget {
  final bool isAboveBottomBar;

  const MiniPlayer({
    super.key,
    this.isAboveBottomBar = false,
  });

  @override
  State<MiniPlayer> createState() => _MiniPlayerState();
}

class _MiniPlayerState extends State<MiniPlayer> {
  final ValueNotifier<Color> _backgroundColor =
      ValueNotifier<Color>(Colors.black);
  String? _lastCoverUrl;
  late final PageController _pageController;
  bool _isResettingPage = false;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: 1,
      viewportFraction: 1.0,
    );
  }

  @override
  void dispose() {
    _backgroundColor.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _updateBackgroundColor(String imageUrl) async {
    if (imageUrl.isEmpty || _lastCoverUrl == imageUrl) {
      return;
    }
    _lastCoverUrl = imageUrl;

    try {
      final imageProvider = ResizeImage(
        CachedNetworkImageProvider(
          imageUrl,
          headers: getImageHeaders(imageUrl),
        ),
        width: 64,
        height: 64,
      );
      final palette = await extractCoverColors(
        imageProvider,
        targetSize: const Size(64, 64),
      );

      // 若异步提取期间已切换到其他封面，丢弃过期结果
      if (!mounted || _lastCoverUrl != imageUrl) return;

      final colors = palette.backgroundCandidates;

      if (colors.isEmpty) {
        _backgroundColor.value = Colors.black;
        return;
      }

      colors.sort((a, b) {
        final aLightness = HSLColor.fromColor(a).lightness;
        final bLightness = HSLColor.fromColor(b).lightness;
        return aLightness.compareTo(bLightness);
      });

      Color selectedColor = colors.first;
      final hsl = HSLColor.fromColor(selectedColor);

      if (hsl.lightness < 0.1) {
        selectedColor = hsl.withLightness(0.1).toColor();
      } else if (hsl.lightness > 0.3) {
        selectedColor = hsl.withLightness(0.3).toColor();
      }

      _backgroundColor.value = selectedColor;
    } catch (e) {
      if (!mounted || _lastCoverUrl != imageUrl) return;
      ErrorReporter.showError(e);
      _backgroundColor.value = Colors.black;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = AudioService.to;

    return Obx(() {
      final track = controller.currentTrack;
      if (track == null) {
        return const SizedBox.shrink();
      }

      final coverUrl = track['cover_url']?.toString() ?? '';
      if (coverUrl.isNotEmpty && coverUrl != _lastCoverUrl) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _updateBackgroundColor(coverUrl);
          }
        });
      }

      final isFMMode = controller.isFMMode;
      final bottomMargin = widget.isAboveBottomBar ? 90.0 : 0.0;
      // 横屏（车机）把播控收进左侧操作区，竖屏保持原有的整行宽度
      final isLandscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;

      return Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: isLandscape ? 420.0 : double.infinity,
          ),
          child: Container(
            color: Colors.black,
            padding: EdgeInsets.only(bottom: bottomMargin),
            child: SafeArea(
              top: false,
              child: ValueListenableBuilder<Color>(
                valueListenable: _backgroundColor,
                builder: (context, backgroundColor, _) {
                  return _buildContent(
                      controller, track, isFMMode, backgroundColor);
                },
              ),
            ),
          ),
        ),
      );
    });
  }

  Widget _buildContent(
    AudioService controller,
    Map<String, dynamic> track,
    bool isFMMode,
    Color backgroundColor,
  ) {
    return SizedBox(
      height: 66,
      child: PageView.builder(
        controller: _pageController,
        physics: isFMMode
            ? const NeverScrollableScrollPhysics()
            : const BouncingScrollPhysics(),
        onPageChanged: (page) {
          if (_isResettingPage || page == 1) return;
          _isResettingPage = true;
          if (page == 0) {
            controller.previous();
          } else {
            controller.skipToNext();
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _pageController.hasClients) {
              _pageController.jumpToPage(1);
            }
            _isResettingPage = false;
          });
        },
        itemCount: 3,
        itemBuilder: (context, index) {
          final playerTile = _buildPlayerTile(
            controller,
            track,
            isFMMode,
            backgroundColor,
          );
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.only(right: 16),
              child: playerTile,
            );
          }
          if (index == 2) {
            return Padding(
              padding: const EdgeInsets.only(left: 16),
              child: playerTile,
            );
          }
          return playerTile;
        },
      ),
    );
  }

  Widget _buildPlayerTile(
    AudioService controller,
    Map<String, dynamic> track,
    bool isFMMode,
    Color backgroundColor,
  ) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _navigateToNowPlaying,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildPlayerBody(controller, track, isFMMode),
          _buildProgressBar(controller, backgroundColor),
        ],
      ),
    );
  }

  void _navigateToNowPlaying() {
    Navigator.of(context).push(
      PageRouteBuilder(
        settings: const RouteSettings(name: '/now_playing'),
        pageBuilder: (context, animation, secondaryAnimation) {
          return const NowPlayingPage();
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          const begin = Offset(0.0, 1.0);
          const end = Offset.zero;
          const curve = Curves.easeInOut;
          final tween = Tween(begin: begin, end: end).chain(
            CurveTween(curve: curve),
          );
          return SlideTransition(
            position: animation.drive(tween),
            child: child,
          );
        },
      ),
    );
  }

  Widget _buildPlayerBody(
    AudioService controller,
    Map<String, dynamic> track,
    bool isFMMode,
  ) {
    final coverUrl = track['cover_url']?.toString() ?? '';

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.black,
        border: Border(
          top: BorderSide(
            color: Colors.grey[900]!,
            width: 0.5,
          ),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            child: Hero(
              tag: 'player_cover',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: CachedNetworkImage(
                  key: ValueKey(coverUrl),
                  imageUrl: coverUrl,
                  httpHeaders: getImageHeaders(coverUrl),
                  fit: BoxFit.cover,
                  placeholder: (context, url) => Container(
                    color: Colors.grey[800],
                    child: const Icon(
                      Icons.music_note,
                      color: Colors.white54,
                    ),
                  ),
                  errorWidget: (context, url, error) => Container(
                    color: Colors.grey[800],
                    child: const Icon(
                      Icons.music_note,
                      color: Colors.white54,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  track['name']?.toString() ?? '',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  track['artist']?.toString() ?? '',
                  style: TextStyle(
                    color: Colors.grey[400],
                    fontSize: 12,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Obx(() => Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: FaIcon(
                      controller.isPlaying
                          ? FontAwesomeIcons.pause
                          : FontAwesomeIcons.play,
                      color: Colors.white,
                      size: 18,
                    ),
                    onPressed: controller.togglePlayPause,
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                  if (isFMMode)
                    IconButton(
                      icon: const FaIcon(
                        FontAwesomeIcons.forward,
                        color: Colors.white,
                        size: 18,
                      ),
                      onPressed: controller.skipToNext,
                      padding: EdgeInsets.zero,
                      visualDensity: VisualDensity.compact,
                    ),
                  if (UserService.to.isLoggedIn)
                    IconButton(
                      icon: Icon(
                        controller.isLike
                            ? Icons.favorite
                            : Icons.favorite_border,
                        color: controller.isLike
                            ? const Color(0xFFDA5597)
                            : Colors.white,
                      ),
                      onPressed: controller.toggleLike,
                    ),
                ],
              )),
        ],
      ),
    );
  }

  Widget _buildProgressBar(AudioService controller, Color backgroundColor) {
    return Container(
      width: double.infinity,
      height: 2,
      color: backgroundColor.withValues(alpha: 0.95),
      child: Obx(() {
        final position = controller.position;
        final duration = controller.duration;
        final progress = duration.inMilliseconds > 0
            ? position.inMilliseconds / duration.inMilliseconds
            : 0.0;

        return ClipRRect(
          borderRadius: BorderRadius.circular(1),
          child: LinearProgressIndicator(
            value: progress.clamp(0.0, 1.0),
            backgroundColor: Colors.white.withValues(alpha: 0.1),
            valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
            minHeight: 2,
          ),
        );
      }),
    );
  }
}
