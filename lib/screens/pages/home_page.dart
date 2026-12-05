import 'package:flutter/material.dart';
import 'package:card_swiper/card_swiper.dart';
import '../../widgets/common/cached_image.dart';
import '../../widgets/skeleton_loading.dart';
import '../../widgets/horizontal_playlist_list.dart';
import '../../screens/pages/playlist_page.dart';
import '../../screens/pages/search_page.dart';
import '../../config/api_config.dart';
import 'package:get/get.dart';
import '../../controllers/home_controller.dart';
import '../../screens/pages/now_playing_page.dart';
import '../../screens/pages/all_playlists_page.dart';
import 'dart:io' show Platform;
import 'package:url_launcher/url_launcher.dart';
import '../../services/audio_service.dart';
import '../../widgets/common/app_header.dart';
import '../../widgets/common/app_drawer.dart';
import 'package:google_fonts/google_fonts.dart';

class HomePage extends StatefulWidget {
  final bool showHeader;

  const HomePage({super.key, this.showHeader = true});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final HomeController controller;
  List<Map<String, dynamic>> get collections => controller.collections;
  final ValueNotifier<int> _swiperIndex = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    controller = Get.find<HomeController>();
  }

  @override
  void dispose() {
    _swiperIndex.dispose();
    super.dispose();
  }

  Future<void> _openSettings() async {
    if (Platform.isIOS) {
      try {
        final settingsUrl = Uri.parse('App-Prefs:root=General');
        if (await canLaunchUrl(settingsUrl)) {
          await launchUrl(settingsUrl, mode: LaunchMode.externalApplication);
        } else {
          final fallbackUrl = Uri.parse('app-settings:');
          if (await canLaunchUrl(fallbackUrl)) {
            await launchUrl(fallbackUrl, mode: LaunchMode.externalApplication);
          }
        }
      } catch (e) {
        Get.snackbar(
          '提示',
          '无法打开设置，请手动前往系统设置允许网络访问',
          snackPosition: SnackPosition.TOP,
          backgroundColor: Colors.red,
          colorText: Colors.white,
          duration: const Duration(seconds: 3),
        );
      }
    }
  }

  TextStyle _getLogoTextStyle() {
    try {
      return GoogleFonts.righteous(
        color: Colors.white,
        fontSize: 24,
        letterSpacing: 1.2,
        shadows: [
          Shadow(
            color: Colors.black.withValues(alpha: 0.3),
            offset: const Offset(2, 2),
            blurRadius: 4,
          ),
        ],
      );
    } catch (e) {
      return TextStyle(
        color: Colors.white,
        fontSize: 24,
        letterSpacing: 1.2,
        fontWeight: FontWeight.bold,
        shadows: [
          Shadow(
            color: Colors.black.withValues(alpha: 0.3),
            offset: const Offset(2, 2),
            blurRadius: 4,
          ),
        ],
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      if (!controller.isNetworkReady) {
        return Scaffold(
          backgroundColor: const Color(0xff161616),
          body: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text(
                  '需要网络权限',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  controller.error.value ?? '请在设置中允许网络访问',
                  style: const TextStyle(
                    color: Colors.grey,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    ElevatedButton(
                      onPressed: _openSettings,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.blue,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('去设置'),
                    ),
                    const SizedBox(width: 16),
                    ElevatedButton(
                      onPressed: controller.retryConnection,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey[800],
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('重试'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }

      return Scaffold(
        backgroundColor: Colors.black,
        drawer: const AppDrawer(),
        body: Obx(() {
          if (controller.collections.isEmpty) {
            return _buildSkeletonList();
          }

          if (controller.error.value != null) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    controller.error.value!,
                    style: const TextStyle(color: Colors.white),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  TextButton(
                    onPressed: controller.retryConnection,
                    child: const Text(
                      '重试',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: controller.refreshData,
            backgroundColor: Colors.black,
            color: Colors.white,
            child: CustomScrollView(
              slivers: [
                if (widget.showHeader)
                  AppHeader(
                    title: '',
                    showSearch: true,
                    onSearchTap: () {
                      Get.to(() => const SearchPage());
                    },
                  ),
                SliverList(
                  delegate: SliverChildListDelegate([
                    _buildCollectionsSection(context),
                    const SizedBox(height: 24),
                    _buildRadioSection(),
                    const SizedBox(height: 24),
                    HorizontalPlaylistList(
                      title: 'Finals',
                      playlists: controller.finals,
                      isLoading: controller.isRefreshing,
                      onTitleTap: () {
                        _navigateToPage(
                          AllPlaylistsPage(
                            title: 'Finals',
                            playlists: controller.finals,
                            apiPath: ApiConfig.allFinals,
                          ),
                        );
                      },
                      onPlaylistTap: _onPlaylistTap,
                    ),
                    const SizedBox(height: 24),
                    _buildAlbumsSection(),
                    const SizedBox(height: 8),
                    HorizontalPlaylistList(
                      title: 'Netease Toplist',
                      playlists: controller.neteaseToplist,
                      isLoading: controller.isRefreshing,
                      onTitleTap: null,
                      onPlaylistTap: _onNeteaseToplistTap,
                    ),
                    const SizedBox(height: 24),
                    HorizontalPlaylistList(
                      title: 'Netease New Albums',
                      playlists: controller.neteaseNewAlbums,
                      isLoading: controller.isRefreshing,
                      onTitleTap: null,
                      onPlaylistTap: _onNeteaseNewAlbumTap,
                    ),
                    SizedBox(
                      height: AudioService.to.currentTrack != null ? 0 : 56,
                    ),
                  ]),
                ),
              ],
            ),
          );
        }),
      );
    });
  }

  Widget _buildSkeletonList() {
    return CustomScrollView(
      slivers: [
        const SliverAppBar(
          pinned: true,
          floating: false,
          leadingWidth: 48,
          leading: SizedBox(width: 48),
          title: SizedBox(
            height: 40,
            child: SkeletonLoading(
              width: double.infinity,
              height: 40,
            ),
          ),
          backgroundColor: Colors.black,
          elevation: 0,
          toolbarHeight: 64,
        ),
        SliverList(
          delegate: SliverChildListDelegate([
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SkeletonLoading(width: 100, height: 20),
                  SkeletonLoading(width: 24, height: 24),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AspectRatio(
                aspectRatio: 32 / 15,
                child: SkeletonLoading(
                  width: double.infinity,
                  height: double.infinity,
                ),
              ),
            ),
            const SizedBox(height: 24),
            _buildSectionSkeleton(),
            const SizedBox(height: 24),
            _buildSectionSkeleton(),
            const SizedBox(height: 24),
            _buildSectionSkeleton(),
            const SizedBox(height: 24),
            _buildSectionSkeleton(),
            const SizedBox(height: 56),
          ]),
        ),
      ],
    );
  }

  Widget _buildSectionSkeleton() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SkeletonLoading(width: 120, height: 20),
              SkeletonLoading(width: 24, height: 24),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 160,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 4,
            itemBuilder: (context, index) {
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonLoading(
                      width: 120,
                      height: 120,
                      borderRadius: 8,
                    ),
                    const SizedBox(height: 8),
                    SkeletonLoading(width: 100, height: 16),
                    const SizedBox(height: 4),
                    SkeletonLoading(width: 80, height: 12),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCollectionsSection(BuildContext context) {
    final collections = controller.collections;
    final showSkeleton = controller.isRefreshing && collections.isEmpty;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              showSkeleton
                  ? const SkeletonLoading(width: 100, height: 18)
                  : const Text(
                      'Collections',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
              SizedBox(
                width: 24,
                height: 24,
                child: showSkeleton
                    ? const SkeletonLoading(width: 24, height: 24)
                    : IconButton(
                        icon: const Icon(
                          Icons.arrow_outward,
                          color: Colors.white,
                          size: 20,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        visualDensity: VisualDensity.compact,
                        onPressed: _onViewAllCollectionsTap,
                      ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (context, constraints) {
            final isLandscape =
                MediaQuery.of(context).orientation == Orientation.landscape;

            if (isLandscape) {
              return SizedBox(
                height: 140,
                child: ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  itemCount: showSkeleton ? 3 : collections.length,
                  itemBuilder: (context, index) {
                    if (showSkeleton) {
                      return Container(
                        width: 298,
                        margin: const EdgeInsets.only(right: 12),
                        child: const SkeletonLoading(),
                      );
                    }
                    final item = collections[index];
                    return _buildLandscapeCollectionItem(item);
                  },
                ),
              );
            } else {
              final screenWidth = MediaQuery.of(context).size.width;
              final cardHeight = screenWidth * 0.45;

              return SizedBox(
                height: cardHeight + 30,
                child: Column(
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: showSkeleton
                            ? const SkeletonLoading()
                            : Swiper(
                                itemBuilder: (context, index) {
                                  final item = collections[index];
                                  return _buildCollectionItem(item);
                                },
                                itemCount: collections.length,
                                autoplay: true,
                                autoplayDelay: 5000,
                                viewportFraction: 0.92,
                                scale: 0.95,
                                onIndexChanged: (index) {
                                  _swiperIndex.value = index;
                                },
                              ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (collections.isNotEmpty)
                      ValueListenableBuilder<int>(
                        valueListenable: _swiperIndex,
                        builder: (context, currentIndex, _) {
                          return Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(
                              collections.length,
                              (index) => AnimatedContainer(
                                duration: const Duration(milliseconds: 300),
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 3),
                                width: currentIndex == index ? 20 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  color: currentIndex == index
                                      ? Colors.white.withValues(alpha: 0.9)
                                      : Colors.white.withValues(alpha: 0.3),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                  ],
                ),
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildLandscapeCollectionItem(Map<String, dynamic> item) {
    return GestureDetector(
      onTap: () => _onCollectionPlaylistTap(item),
      child: Stack(
        children: [
          Container(
            width: 298,
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: CachedImage(
              url: item['cover'] ?? '',
              width: 298,
              height: 140,
            ),
          ),
          Positioned(
            left: 0,
            right: 12,
            bottom: 0,
            top: 0,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.7),
                  ],
                  stops: const [0.5, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 36,
            bottom: 16,
            child: Text(
              item['title']?.toString() ?? '',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
                shadows: [
                  Shadow(
                      offset: Offset(1, 1), blurRadius: 3, color: Colors.black),
                ],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollectionItem(Map<String, dynamic> item) {
    final screenWidth = MediaQuery.of(context).size.width;
    final cardHeight = screenWidth * 0.45;

    return GestureDetector(
      onTap: () => _onCollectionPlaylistTap(item),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CachedImage(
                url: item['cover'] ?? '',
                width: screenWidth - 32,
                height: cardHeight,
              ),
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.6),
                    ],
                    stops: const [0.4, 1.0],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item['title']?.toString() ?? '',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (item['description'] != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        item['description'].toString(),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 12,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              Positioned(
                top: 12,
                right: 12,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.play_circle_filled,
                        color: Colors.white.withValues(alpha: 0.9),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'PLAY',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.9),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRadioSection() {
    return Obx(() {
      final isFM = AudioService.to.isFMMode;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  isFM ? 'FM 播放中' : 'FM',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isFM ? const Color(0xFFDA5597) : Colors.white,
                  ),
                ),
                if (isFM)
                  GestureDetector(
                    onTap: () {
                      AudioService.to.exitFMMode();
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: const Text(
                        '退出',
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              height: 120,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white.withOpacity(0.05),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white.withOpacity(0.05),
                    blurRadius: 10,
                    spreadRadius: -3,
                  ),
                ],
              ),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () async {
                    if (isFM) {
                      AudioService.to.exitFMMode();
                    } else {
                      await AudioService.to.playFMTrack();
                      if (!AudioService.to.isFMMode) return;
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        useSafeArea: true,
                        backgroundColor: Colors.transparent,
                        elevation: 0,
                        enableDrag: false,
                        barrierColor: Colors.black,
                        builder: (_) => Obx(() => PopScope(
                              canPop: !AudioService.to.isFMMode,
                              child: const NowPlayingPage(),
                            )),
                      );
                    }
                  },
                  child: Row(
                    children: [
                      const SizedBox(width: 24),
                      Icon(
                        isFM ? Icons.radio_button_checked : Icons.radio,
                        color: isFM ? const Color(0xFFDA5597) : Colors.white,
                        size: 48,
                      ),
                      const Spacer(),
                      ShaderMask(
                        shaderCallback: (bounds) => LinearGradient(
                          colors: isFM
                              ? [const Color(0xFFDA5597), Colors.white70]
                              : [const Color(0xFFDA5597), Colors.white],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ).createShader(bounds),
                        child: Text(
                          isFM ? '切换歌曲' : 'Just Listen',
                          style: _getLogoTextStyle(),
                        ),
                      ),
                      const Spacer(),
                      const SizedBox(width: 24),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }

  void _onCollectionPlaylistTap(Map<String, dynamic> playlist) {
    _navigateToPage(
      PlaylistPage(
        playlist: playlist,
        playlistId: int.parse(playlist['id'].toString()),
        isFromCollections: true,
      ),
    );
  }

  void _onViewAllCollectionsTap() {
    _navigateToPage(
      AllPlaylistsPage(
        title: 'Collections',
        playlists: controller.collections,
        apiPath: ApiConfig.allCollections,
      ),
    );
  }

  void _onPlaylistTap(Map<String, dynamic> playlist) {
    _navigateToPage(
      PlaylistPage(
        playlist: playlist,
        playlistId: int.parse(playlist['id'].toString()),
        trackCount: playlist['track_count'],
        description: playlist['content'],
        coverUrl: playlist['cover'],
      ),
    );
  }

  Widget _buildAlbumsSection() {
    return HorizontalPlaylistList(
      title: 'Albums',
      playlists: controller.albums,
      isLoading: controller.isRefreshing,
      onTitleTap: () {
        _navigateToPage(
          AllPlaylistsPage(
            title: 'Albums',
            playlists: controller.albums,
            apiPath: ApiConfig.allAlbums,
          ),
        );
      },
      onPlaylistTap: _onPlaylistTap,
    );
  }

  void _onNeteaseToplistTap(Map<String, dynamic> playlist) {
    _navigateToPage(
      PlaylistPage(
        playlist: playlist,
        playlistId: int.parse(playlist['nId'].toString()),
        isFromTopList: true,
      ),
    );
  }

  void _onNeteaseNewAlbumTap(Map<String, dynamic> playlist) {
    _navigateToPage(
      PlaylistPage(
        playlist: playlist,
        playlistId: int.parse(playlist['nId'].toString()),
        isFromNewAlbum: true,
      ),
    );
  }

  void _navigateToPage(Widget page) {
    Get.to(
      () => page,
      duration: const Duration(milliseconds: 300),
    );
  }
}
