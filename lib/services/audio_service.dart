import 'package:flutter/foundation.dart';
import 'dart:io';

import 'package:just_audio/just_audio.dart';
import 'package:get/get.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:potunes_flutter_2025/utils/error_reporter.dart';
import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/lyric_line.dart';
import '../services/network_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';

// 修改循环模式枚举
enum RepeatMode {
  all, // 列表循环
  single // 单曲循环
}

class AudioService extends GetxService {
  static AudioService get to => Get.find<AudioService>();

  static const String _playlistKey = 'last_playlist';
  static const String _indexKey = 'last_index';

  // 修改 channel 名称以匹配实际的 Bundle ID
  static String channelName = !Platform.isAndroid
      ? 'im.coinchat.treehole/audio_control'
      : 'pink.poche.potunes/audio_control';

  final AudioPlayer _audioPlayer = AudioPlayer();
  final NetworkService _networkService = NetworkService.instance;

  final _currentTrack = Rxn<Map<String, dynamic>>();
  final _nextTrack = Rxn<Map<String, dynamic>>();
  final _currentPlaylist = Rxn<List<Map<String, dynamic>>>();
  final _currentIndex = RxInt(0);
  final _isPlaying = false.obs;
  final _isBuffering = false.obs;
  final _position = Duration.zero.obs;
  final _duration = Duration.zero.obs;
  final _currentPageIndex = 0.obs;
  final _parsedLyrics = Rx<List<LyricLine>?>(null);
  final _currentLineIndex = RxInt(0);
  String? _currentLyricsId;
  String? _currentLyricsNId;
  final _isLoadingLyrics = RxBool(false);

  // 修改循环模式状态，默认为列表循环
  final _repeatMode = Rx<RepeatMode>(RepeatMode.all);
  RepeatMode get repeatMode => _repeatMode.value;

  // 添加 rxPosition getter
  Rx<Duration> get rxPosition => _position;

  // 添加 currentPlaylist 的 getter 和 setter
  List<Map<String, dynamic>> get currentPlaylist =>
      _currentPlaylist.value ?? [];
  set currentPlaylist(List<Map<String, dynamic>> value) {
    _currentPlaylist.value = value;
    _saveLastState();
  }

  // 添加 getter
  int get currentIndex => _currentIndex.value;

  bool get isPlaying => _isPlaying.value;
  bool get isBuffering => _isBuffering.value;
  Map<String, dynamic>? get currentTrack => _currentTrack.value;
  Map<String, dynamic>? get nextTrack => _nextTrack.value;
  Duration get position => _position.value;
  Duration get duration => _duration.value;
  AudioPlayer get player => _audioPlayer;
  int get currentPageIndex => _currentPageIndex.value;
  set currentPageIndex(int value) => _currentPageIndex.value = value;
  List<LyricLine>? get lyrics => _parsedLyrics.value;
  int get currentLineIndex => _currentLineIndex.value;
  bool get isLoadingLyrics => _isLoadingLyrics.value;

  // 添加一个标志来防止重复触发
  bool _isHandlingCompletion = false;

  // 添加防重复调用保护标志 - Requirements: 1.1
  bool _isLoadingFMTrack = false;
  Timer? _retryFMTimer;

  // FM 模式下用于检测上一首按钮的位置跟踪
  Duration _lastKnownPosition = Duration.zero;

  final _isLike = 0.obs;
  bool get isLike => _isLike.value == 1;

  // 保留随机播放状态
  final _isShuffleMode = RxBool(false);
  bool get isShuffleMode => _isShuffleMode.value;

  // 添加原始播放列表存储
  final _originalPlaylist = Rxn<List<Map<String, dynamic>>>();

  // 修改 displayPlaylist getter，根据模式返回对应列表
  // 注意：在 GetX builder 中使用时，需要直接访问 _currentPlaylist.value 来触发响应式更新
  List<Map<String, dynamic>>? get displayPlaylist => _currentPlaylist.value;

  // 添加响应式的播放列表 getter，用于 UI 绑定
  Rxn<List<Map<String, dynamic>>> get rxCurrentPlaylist => _currentPlaylist;

  // 添加响应式的当前索引 getter，用于 UI 绑定
  RxInt get rxCurrentIndex => _currentIndex;

  // 移除 _hasRecordedPlay 变量，改用一个标记
  bool _hasRecordedPlay = false;

  // 添加标志来防止 currentIndexStream 监听器在 playPlaylist 期间覆盖 _currentTrack
  bool _isSettingPlaylist = false;

  // 添加 FM 模式标志
  final _isFMMode = false.obs;
  bool get isFMMode => _isFMMode.value;

  // 添加服务状态标志
  bool _isForegroundServiceRunning = false;

  // 请求序号与源复用标记（防止快速切歌/并发歌词请求互相覆盖）
  int _playbackRequestId = 0;
  int _lyricsRequestId = 0;
  bool _audioSourceMatchesPlaylist = false;

  // 原生媒体信息同步节流状态
  DateTime? _lastNowPlayingSyncAt;
  String? _lastNowPlayingTrackKey;
  bool? _lastNowPlayingPlaying;

  // 统一管理的播放器流订阅
  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<int?>? _currentIndexSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<ProcessingState>? _processingStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<Duration?>? _durationSub;

  @override
  void onInit() {
    super.onInit();

    final platform = MethodChannel(channelName);
    platform.setMethodCallHandler((call) async {
      if (call.method == 'controlCenterEvent') {
        try {
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final action = args['action'] as String;

          switch (action) {
            case 'play':
              await _audioPlayer.play();
              break;
            case 'pause':
              await _audioPlayer.pause();
              break;
            case 'togglePlayPause':
              if (_audioPlayer.playing) {
                await _audioPlayer.pause();
              } else {
                await _audioPlayer.play();
              }
              break;
            case 'next':
              // FM 模式下切歌获取新歌曲
              if (_isFMMode.value) {
                await playFMTrack();
              } else if (_currentPlaylist.value != null) {
                await skipToNext();
              }
              break;
            case 'previous':
              // FM 模式下不支持上一首，直接忽略
              if (!_isFMMode.value && _currentPlaylist.value != null) {
                await previous();
              }
              break;
            case 'seek':
              final position = args['position'] as double;
              // iOS 发送的是秒，需要转换
              if (Platform.isIOS) {
                await _audioPlayer.seek(Duration(seconds: position.round()));
              } else {
                await _audioPlayer
                    .seek(Duration(milliseconds: (position * 1000).round()));
              }
              break;
          }

          // 控制中心交互后立即同步最新状态
          await _updateNowPlaying(force: true);
        } catch (e, stack) {
          ErrorReporter.showError(
              '❌ Error executing control center event: $e\n$stack');
        }
      }
      return null;
    });

    // 设置音频会话
    AudioSession.instance.then((session) async {
      await session.configure(const AudioSessionConfiguration.music());
    });

    _audioPlayer.setLoopMode(LoopMode.all);
    _audioPlayer.setShuffleModeEnabled(false);

    _setupPlayerListeners();
    _loadLastState();
  }

  @override
  void onClose() {
    _retryFMTimer?.cancel();
    _playerStateSub?.cancel();
    _currentIndexSub?.cancel();
    _playingSub?.cancel();
    _processingStateSub?.cancel();
    _positionSub?.cancel();
    _durationSub?.cancel();
    _audioPlayer.dispose();
    super.onClose();
  }

  void _setupPlayerListeners() {
    _playerStateSub = _audioPlayer.playerStateStream.listen((state) {
      _isPlaying.value = state.playing;
      _isBuffering.value = state.processingState == ProcessingState.buffering;
    });

    // 监听当前索引变化
    _currentIndexSub = _audioPlayer.currentIndexStream.listen((index) {
      // 如果正在设置播放列表，跳过此次更新（playPlaylist / skipToQueueItem 会主动同步）
      if (_isSettingPlaylist) return;

      // FM 模式：索引 1 是静音占位符，始终跳过，不更新 _currentTrack / _loadLyrics
      if (_isFMMode.value && index == 1) {
        if (!_isLoadingFMTrack) {
          playFMTrack();
        }
        return;
      }

      if (index != null &&
          _currentPlaylist.value != null &&
          _currentPlaylist.value!.isNotEmpty) {
        final safeIndex = index.clamp(0, _currentPlaylist.value!.length - 1);
        final changed = _currentIndex.value != safeIndex ||
            !isSameSong(_currentTrack.value, _currentPlaylist.value![safeIndex]);
        _currentIndex.value = safeIndex;
        final currentTrack = _currentPlaylist.value![safeIndex];
        _currentTrack.value = currentTrack;

        final nextIndex = (safeIndex + 1) % _currentPlaylist.value!.length;
        _nextTrack.value = _currentPlaylist.value![nextIndex];

        if (changed) {
          _hasRecordedPlay = false;
          unawaited(_loadLyrics(currentTrack));
          unawaited(_updateNowPlaying(force: true));
        }
      }
    });

    // 监听播放状态
    _playingSub = _audioPlayer.playingStream.listen((isPlaying) {
      _isPlaying.value = isPlaying;
      unawaited(_updateNowPlaying(force: true));
    });

    // 监听缓冲状态和播放完成状态
    _processingStateSub = _audioPlayer.processingStateStream.listen((state) {
      _isBuffering.value = state == ProcessingState.loading ||
          state == ProcessingState.buffering;

      // FM 模式下，当播放完成时自动获取下一首
      if (state == ProcessingState.completed &&
          _isFMMode.value &&
          !_isHandlingCompletion) {
        _isHandlingCompletion = true;
        playFMTrack().whenComplete(() {
          _isHandlingCompletion = false;
        });
      }
    });

    // 监听播放进度（单一订阅）
    _positionSub = _audioPlayer.positionStream.listen((position) {
      // FM 模式下检测上一首按钮行为（位置突然跳回开头）
      if (_isFMMode.value &&
          _lastKnownPosition.inSeconds > 3 &&
          position.inMilliseconds < 1000 &&
          !_isHandlingCompletion &&
          !_isLoadingFMTrack) {
        return;
      }

      _lastKnownPosition = position;
      _position.value = position;
      _updateCurrentLine(position);

      if (_audioPlayer.duration != null &&
          !_hasRecordedPlay &&
          position.inSeconds >= 30 &&
          _currentTrack.value != null) {
        _updatePlayCount();
        _hasRecordedPlay = true;
      }

      unawaited(_updateNowPlaying());
    });

    // 监听音频时长
    _durationSub = _audioPlayer.durationStream.listen((duration) {
      if (duration != null) {
        final wasZero = _duration.value == Duration.zero;
        _duration.value = duration;
        if (wasZero && duration > Duration.zero) {
          unawaited(_updateNowPlaying(force: true));
        }
      }
    });
  }

  List<AudioSource> _buildAudioSources(List<Map<String, dynamic>> tracks) {
    return tracks.map((track) {
      return AudioSource.uri(
        Uri.parse(track['url']?.toString() ?? ''),
        tag: MediaItem(
          id: '${track['id']}_${track['nId']}',
          title: track['name']?.toString() ?? '',
          artist: track['artist']?.toString() ?? '',
          album: track['album']?.toString() ?? '',
          duration: Duration(
            milliseconds:
                int.tryParse(track['duration']?.toString() ?? '0') ?? 0,
          ),
          artUri: Uri.parse(track['cover_url']?.toString() ?? ''),
          playable: true,
          displayTitle: track['name']?.toString() ?? '',
          displaySubtitle: track['artist']?.toString() ?? '',
          genre: track['genre']?.toString(),
          artHeaders: const {},
          extras: {
            'type': track['type'],
            'url': track['url'],
            'isLive': false,
            'hasLyrics': true,
          },
        ),
      );
    }).toList();
  }

  Future<void> playPlaylist(List<Map<String, dynamic>> tracks,
      {int initialIndex = 0}) async {
    if (tracks.isEmpty) return;

    final requestId = ++_playbackRequestId;
    final safeIndex = initialIndex.clamp(0, tracks.length - 1);

    try {
      final stopwatch = Stopwatch()..start();
      debugPrint(
          '⏯️ [playPlaylist] 开始, 共 ${tracks.length} 首歌, 起始索引 $safeIndex');
      _hasRecordedPlay = false;

      // 退出 FM 模式
      _isFMMode.value = false;

      // 如果是随机播放模式，先关闭随机播放
      if (_isShuffleMode.value) {
        _isShuffleMode.value = false;
        _originalPlaylist.value = null;
        _audioSourceMatchesPlaylist = false;
      }

      // 确保每个歌曲都有 type 字段
      final processedTracks = tracks.map((track) {
        if (track['type'] == null) {
          return {
            ...track,
            'type': 'potunes',
          };
        }
        return track;
      }).toList();

      final targetTrack = processedTracks[safeIndex];
      final nextTrack =
          processedTracks[(safeIndex + 1) % processedTracks.length];

      // 同一队列内切歌：直接 seek 到对应索引，避免重建整个播放列表
      if (_audioSourceMatchesPlaylist &&
          _audioPlayer.audioSource != null &&
          isSamePlaylist(_currentPlaylist.value, processedTracks) &&
          processedTracks.length == _currentPlaylist.value?.length) {
        _currentIndex.value = safeIndex;
        _currentTrack.value = targetTrack;
        _nextTrack.value = nextTrack;

        unawaited(_loadLyrics(targetTrack));
        unawaited(_updateNowPlaying(force: true));

        await _audioPlayer.seek(Duration.zero, index: safeIndex);
        if (requestId != _playbackRequestId) return;

        await _audioPlayer.play();
        if (requestId != _playbackRequestId) return;

        await _saveLastState();
        debugPrint(
            '⏯️ [playPlaylist] 复用队列播放启动 (${stopwatch.elapsedMilliseconds}ms)');
        return;
      }

      _isSettingPlaylist = true;
      _audioSourceMatchesPlaylist = false;

      // 立即更新界面状态并异步拉取歌词，不阻塞音频源加载
      _currentPlaylist.value = processedTracks;
      _currentIndex.value = safeIndex;
      _currentTrack.value = targetTrack;
      _nextTrack.value = nextTrack;

      unawaited(_loadLyrics(targetTrack));
      unawaited(_updateNowPlaying(force: true));

      // 让出主线程一帧，让列表高亮更新完成
      await Future<void>.delayed(Duration.zero);
      if (requestId != _playbackRequestId) return;

      final playlistSource = ConcatenatingAudioSource(
        useLazyPreparation: true,
        shuffleOrder: DefaultShuffleOrder(),
        children: _buildAudioSources(processedTracks),
      );

      // 设置音频源
      debugPrint('⏯️ [playPlaylist] 开始设置音频源...');
      await _audioPlayer.setAudioSource(
        playlistSource,
        initialIndex: safeIndex,
        preload: false,
      );
      if (requestId != _playbackRequestId) return;
      debugPrint(
          '⏯️ [playPlaylist] 音频源设置完成 (${stopwatch.elapsedMilliseconds}ms)');

      _audioSourceMatchesPlaylist = true;
      _isSettingPlaylist = false;

      // 设置循环模式
      if (_repeatMode.value == RepeatMode.single) {
        await _audioPlayer.setLoopMode(LoopMode.one);
      } else {
        await _audioPlayer.setLoopMode(LoopMode.all);
      }
      if (requestId != _playbackRequestId) return;

      // 开始播放
      debugPrint('⏯️ [playPlaylist] 开始播放...');
      await _audioPlayer.play();
      debugPrint('⏯️ [playPlaylist] 播放已启动');

      // 保存状态
      await _saveLastState();
    } catch (e) {
      debugPrint('⏯️ [playPlaylist] 异常: $e');
      if (requestId == _playbackRequestId) {
        _isSettingPlaylist = false;
      }
      ErrorReporter.showError('Error playing playlist: $e');
    }
  }

  Future<void> playTrack(Map<String, dynamic> track,
      {bool autoPlay = true}) async {
    try {
      _currentTrack.value = track;
      _audioPlayer.pause();
      // 声明 audioSource 变量
      late final AudioSource audioSource;

      // 创建 MediaItem（iOS 和 Android 都需要，just_audio_background 要求）
      final mediaItem = MediaItem(
        id: '${track['id']}_${track['nId']}',
        title: track['name']?.toString() ?? '',
        artist: track['artist']?.toString() ?? '',
        album: track['album']?.toString() ?? '',
        duration: Duration(
            milliseconds:
                int.tryParse(track['duration']?.toString() ?? '0') ?? 0),
        artUri: Uri.parse(track['cover_url']?.toString() ?? ''),
        playable: true,
        displayTitle: track['name']?.toString() ?? '',
        displaySubtitle: track['artist']?.toString() ?? '',
        extras: {
          'type': track['type'] ?? 'potunes',
          'url': track['url'],
          'isLive': false,
          'hasLyrics': true,
        },
      );

      if (Platform.isIOS) {
        // iOS 使用 MediaItem
        audioSource = AudioSource.uri(
          Uri.parse(track['url']?.toString() ?? ''),
          tag: mediaItem,
        );
      } else {
        // Android 也需要使用 MediaItem（just_audio_background 要求）
        audioSource = AudioSource.uri(
          Uri.parse(track['url']?.toString() ?? ''),
          tag: mediaItem,
        );
      }

      if (autoPlay) {
        await _audioPlayer.play();

        // just_audio_background 会自动处理前台服务
      }

      // 更新控制中心信息
      await _updateNowPlaying();

      await _saveLastState();
    } catch (e) {
      ErrorReporter.showError('Error playing track: $e');
      rethrow;
    }
  }

  Future<void> togglePlayPause() async {
    try {
      if (_audioPlayer.playing) {
        await _audioPlayer.pause();
        // 更新灵动岛状态
        // await LiveActivitiesService.to.updateMusicActivity(isPlaying: false);
      } else {
        await _audioPlayer.play();
        // 更新灵动岛状态
        // await LiveActivitiesService.to.updateMusicActivity(isPlaying: true);
      }
    } catch (e) {
      ErrorReporter.showError('Error toggling play/pause: $e');
    }
  }

  Future<void> previous() async {
    if (_isFMMode.value) {
      return; // FM 模式下禁用上一首
    }
    try {
      if (_currentPlaylist.value == null) return;

      if (_repeatMode.value == RepeatMode.single) {
        // 单曲循环时重新播放当前歌曲
        await _audioPlayer.seek(Duration.zero);
        await _audioPlayer.play();
      } else {
        // 检查当前播放时间
        if (_position.value.inSeconds > 3) {
          // 如果播放超过3秒，重新播放当前歌曲
          await _audioPlayer.seek(Duration.zero);
          await _audioPlayer.play();
        } else {
          // 计算上一首歌的索引
          final currentIndex = _currentIndex.value;
          final previousIndex = currentIndex > 0
              ? currentIndex - 1
              : _currentPlaylist.value!.length - 1;

          // 直接调用 skipToQueueItem，而不是 seekToPrevious
          await skipToQueueItem(previousIndex);
        }
      }
    } catch (e) {
      ErrorReporter.showError('Error playing previous track: $e');
    }
  }

  Future<void> next() async {
    try {
      // 检查是否为 FM 模式
      if (_isFMMode.value) {
        await playFMTrack(); // 直接播放新的 FM 歌曲
        return;
      }

      // 非 FM 模式的原有逻辑
      if (_currentPlaylist.value == null || _currentPlaylist.value!.isEmpty) {
        return;
      }

      final nextIndex =
          (_currentIndex.value + 1) % _currentPlaylist.value!.length;
      await skipToQueueItem(nextIndex);
    } catch (e) {
      ErrorReporter.showError('Error in next: $e');
    }
  }

  Future<void> _saveLastState() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      // 清理或保存当前歌曲
      if (_currentTrack.value != null) {
        await prefs.setString('current_track', jsonEncode(_currentTrack.value));
      } else {
        await prefs.remove('current_track');
      }

      await prefs.setBool('was_fm_mode', _isFMMode.value);

      // 清理或保存播放列表
      if (_currentPlaylist.value != null &&
          _currentPlaylist.value!.isNotEmpty) {
        await prefs.setString(_playlistKey, jsonEncode(_currentPlaylist.value));
        await prefs.setInt(_indexKey, _currentIndex.value);
        await prefs.setBool('shuffle_mode', _isShuffleMode.value);
        if (_originalPlaylist.value != null) {
          await prefs.setString(
              'original_playlist', jsonEncode(_originalPlaylist.value));
        } else {
          await prefs.remove('original_playlist');
        }
      } else {
        await prefs.remove(_playlistKey);
        await prefs.remove(_indexKey);
        await prefs.remove('shuffle_mode');
        await prefs.remove('original_playlist');
      }
    } catch (e) {
      ErrorReporter.showError('Error saving last state: $e');
    }
  }

  Future<void> _loadLastState() async {
    // 记录进入恢复时的请求号：恢复是异步 fire-and-forget，
    // 若期间用户已点歌/切歌，绝不能让旧恢复流程覆盖或清空新选择
    final requestId = _playbackRequestId;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (requestId != _playbackRequestId) return;

      // 冷启动始终重置 FM 模式，不持久化
      _isFMMode.value = false;

      final wasFMMode = prefs.getBool('was_fm_mode') ?? false;
      final currentTrackJson = prefs.getString('current_track');
      if (wasFMMode) {
        _currentTrack.value = null;
        _currentPlaylist.value = null;
        _currentIndex.value = 0;
        await prefs.remove('was_fm_mode');
        await prefs.remove('current_track');
        await prefs.remove(_playlistKey);
        await prefs.remove(_indexKey);
        await prefs.remove('shuffle_mode');
        await prefs.remove('original_playlist');
      } else if (currentTrackJson != null) {
        _currentTrack.value =
            Map<String, dynamic>.from(jsonDecode(currentTrackJson));
      }

      // 非 FM 模式的正常加载逻辑
      final playlistJson = prefs.getString(_playlistKey);
      final originalPlaylistJson = prefs.getString('original_playlist');
      final index = prefs.getInt(_indexKey);
      final isShuffleMode = prefs.getBool('shuffle_mode') ?? false;

      if (playlistJson != null && index != null) {
        final playlist = List<Map<String, dynamic>>.from(
            jsonDecode(playlistJson).map((x) => Map<String, dynamic>.from(x)));

        if (playlist.isNotEmpty && index < playlist.length) {
          // 设置随机播放状态
          _isShuffleMode.value = isShuffleMode;

          // 加载播放列表
          _currentPlaylist.value = playlist;
          if (isShuffleMode && originalPlaylistJson != null) {
            _originalPlaylist.value = List<Map<String, dynamic>>.from(
                jsonDecode(originalPlaylistJson)
                    .map((x) => Map<String, dynamic>.from(x)));
          }

          // 设置当前索引和曲目
          _currentIndex.value = index;
          _currentTrack.value = playlist[index];

          // 异步加载歌词
          unawaited(_loadLyrics(playlist[index]));

          final playlistSource = ConcatenatingAudioSource(
            useLazyPreparation: true,
            shuffleOrder: DefaultShuffleOrder(),
            children: _buildAudioSources(playlist),
          );

          // 设置音频源
          await _audioPlayer.setAudioSource(
            playlistSource,
            initialIndex: index,
            preload: false,
          );
          // 等待音频源期间用户可能已经点歌，不能让旧恢复流程覆盖队列复用标记
          if (requestId != _playbackRequestId) return;
          _audioSourceMatchesPlaylist = !isShuffleMode;
        }
      }
    } catch (e) {
      ErrorReporter.showError('Error loading last state: $e');
      // 用户已发起新的播放请求时，恢复失败不再清空刚选中的曲目，
      // 否则迷你播放器会误判为无曲目而隐藏
      if (requestId != _playbackRequestId) return;
      _currentPlaylist.value = null;
      _currentTrack.value = null;
      _currentIndex.value = 0;
      _isFMMode.value = false; // 重置 FM 模式
    }
  }

  Future<void> _loadLyrics(Map<String, dynamic> track) async {
    final tid = track['id']?.toString() ?? '';
    final nid = track['nId']?.toString() ?? '';

    // 同一首歌且已有歌词时跳过重复请求
    if (_currentLyricsId == tid &&
        _currentLyricsNId == nid &&
        _parsedLyrics.value != null) {
      return;
    }

    final reqId = ++_lyricsRequestId;
    _currentLyricsId = tid;
    _currentLyricsNId = nid;
    _parsedLyrics.value = null;
    _currentLineIndex.value = 0;
    _isLoadingLyrics.value = true;

    try {
      final lyricStopwatch = Stopwatch()..start();
      debugPrint('📝 [loadLyrics] 开始加载歌词, trackId=$tid');

      final response = await _networkService.getLyrics(tid, nid);
      if (reqId != _lyricsRequestId) return;

      debugPrint(
          '📝 [loadLyrics] API 返回 (${lyricStopwatch.elapsedMilliseconds}ms)');

      // 更新喜欢状态
      if (response['isLike'] != null) {
        _isLike.value = response['isLike'] as int;
      }

      // 格式化歌词
      _parsedLyrics.value = _formatLyrics(response);
    } catch (e) {
      if (reqId != _lyricsRequestId) return;
      debugPrint('📝 [loadLyrics] 歌词不可用: $e');
      _parsedLyrics.value = null;
    } finally {
      if (reqId == _lyricsRequestId) {
        _isLoadingLyrics.value = false;
      }
    }
  }

  void _updateCurrentLine(Duration position) {
    if (_parsedLyrics.value == null) return;

    int index = _parsedLyrics.value!.indexWhere((line) => line.time > position);
    if (index == -1) {
      index = _parsedLyrics.value!.length;
    }
    index = (index - 1).clamp(0, _parsedLyrics.value!.length - 1);

    if (index != _currentLineIndex.value) {
      _currentLineIndex.value = index;
    }
  }

  List<LyricLine>? _formatLyrics(Map<String, dynamic> response) {
    try {
      final original = response['lrc'] as String?;
      final translated = response['lrc_cn'] as String?;

      if (original == null) return null;

      final List<LyricLine> lyrics = [];
      final Map<Duration, String> translationMap = {};

      // 解析翻译歌词
      if (translated != null) {
        final translatedLines = translated.split('\n');
        for (final line in translatedLines) {
          final match =
              RegExp(r'^\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)$').firstMatch(line);
          if (match != null) {
            final minutes = int.parse(match.group(1)!);
            final seconds = int.parse(match.group(2)!);
            final milliseconds = int.parse(match.group(3)!.padRight(3, '0'));
            final text = match.group(4)!.trim();

            // 只添加非空的翻译
            if (text.isNotEmpty) {
              final time = Duration(
                minutes: minutes,
                seconds: seconds,
                milliseconds: milliseconds,
              );
              translationMap[time] = text;
            }
          }
        }
      }

      // 解析原文歌词
      final originalLines = original.split('\n');
      for (final line in originalLines) {
        final match =
            RegExp(r'^\[(\d{2}):(\d{2})\.(\d{2,3})\](.*)$').firstMatch(line);
        if (match != null) {
          final minutes = int.parse(match.group(1)!);
          final seconds = int.parse(match.group(2)!);
          final milliseconds = int.parse(match.group(3)!.padRight(3, '0'));
          final text = match.group(4)!.trim();

          // 只添加非空的原文
          if (text.isNotEmpty) {
            final time = Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: milliseconds,
            );

            // 如果有对应的翻译，添加翻译；如果没有，只添加原文
            final translation = translationMap[time];
            if (translation?.isNotEmpty == true || text.isNotEmpty) {
              lyrics.add(LyricLine(
                time: time,
                original: text,
                translation: translation,
              ));
            }
          }
        }
      }

      // 按时间排序并过滤掉完全空白的行
      lyrics.sort((a, b) => a.time.compareTo(b.time));
      final filteredLyrics = lyrics
          .where((line) =>
              line.original.isNotEmpty ||
              (line.translation?.isNotEmpty ?? false))
          .toList();

      return filteredLyrics.isNotEmpty ? filteredLyrics : null;
    } catch (e) {
      ErrorReporter.showError('Error formatting lyrics: $e');
      return null;
    }
  }

  // 修改切换循环模式的方法
  void toggleRepeatMode() {
    switch (_repeatMode.value) {
      case RepeatMode.all:
        _repeatMode.value = RepeatMode.single;
        _audioPlayer.setLoopMode(LoopMode.one);
        break;
      case RepeatMode.single:
        _repeatMode.value = RepeatMode.all;
        _audioPlayer.setLoopMode(LoopMode.all);
        break;
    }
  }

  bool isSamePlaylist(
      List<Map<String, dynamic>>? list1, List<Map<String, dynamic>>? list2) {
    if (list1 == null || list2 == null) return false;
    if (list1.length != list2.length) return false;

    // 比较第一首歌的 id、nId 和 source
    if (list1.isNotEmpty && list2.isNotEmpty) {
      final song1 = list1[0];
      final song2 = list2[0];
      return song1['id'] == song2['id'] &&
          song1['nId'] == song2['nId'] &&
          song1['source'] == song2['source'];
    }

    return false;
  }

  // 添加一个方法来比较单个歌曲
  bool isSameSong(Map<String, dynamic>? song1, Map<String, dynamic>? song2) {
    if (song1 == null || song2 == null) return false;
    return song1['id'] == song2['id'] && song1['nId'] == song2['nId'];
  }

  // 修改 currentPlaylist 的 getter
  bool isCurrentPlaylist(List<Map<String, dynamic>> playlist) {
    return isSamePlaylist(
        _currentPlaylist.value?.cast<Map<String, dynamic>>(), playlist);
  }

  // 添加喜欢/取消喜欢的方法
  Future<void> toggleLike() async {
    if (_currentTrack.value == null) return;

    try {
      // 确保所有必要字段都存在
      final track = {
        'id': _currentTrack.value!['id'],
        'nId': _currentTrack.value!['nId'],
        'name': _currentTrack.value!['name'],
        'artist': _currentTrack.value!['artist'],
        'album': _currentTrack.value!['album'],
        'duration': _currentTrack.value!['duration'],
        'cover_url': _currentTrack.value!['cover_url'],
        'url': _currentTrack.value!['url'],
        'type': _currentTrack.value!['type'] ?? 'potunes',
        'playlist_id': _currentTrack.value!['playlist_id'] ?? 0,
        'ar': _currentTrack.value!['ar'] ?? [],
        'original_album': _currentTrack.value!['original_album'] ?? '',
        'original_album_id': _currentTrack.value!['original_album_id'] ?? 0,
        'mv': _currentTrack.value!['mv'] ?? 0,
      };

      final success = await _networkService.likeTrack(track);

      if (success) {
        // 更新本地状态
        _isLike.value = _isLike.value == 1 ? 0 : 1;
      }
    } catch (e) {
      ErrorReporter.showError('Error toggling like: $e');
    }
  }

  // 由 WsSyncService 调用 — 来自其他设备的实时同步
  void updateLikeFromSync(bool liked) {
    _isLike.value = liked ? 1 : 0;
  }

  // 修改 skipToQueueItem 方法
  Future<void> skipToQueueItem(int index) async {
    if (_currentPlaylist.value == null ||
        index < 0 ||
        index >= _currentPlaylist.value!.length) {
      return;
    }

    final requestId = ++_playbackRequestId;
    final playlist = _currentPlaylist.value!;
    final targetTrack = playlist[index];
    final nextTrack = playlist[(index + 1) % playlist.length];

    try {
      _hasRecordedPlay = false;

      // 立即更新状态并异步加载歌词，不阻塞音频切换
      _currentIndex.value = index;
      _currentTrack.value = targetTrack;
      _nextTrack.value = nextTrack;
      unawaited(_loadLyrics(targetTrack));
      unawaited(_updateNowPlaying(force: true));

      if (_audioSourceMatchesPlaylist &&
          !_isFMMode.value &&
          _audioPlayer.audioSource != null) {
        await _audioPlayer.seek(Duration.zero, index: index);
        if (requestId != _playbackRequestId) return;
        await _audioPlayer.play();
        if (requestId != _playbackRequestId) return;
        await _saveLastState();
        return;
      }

      _isSettingPlaylist = true;
      final playlistSource = ConcatenatingAudioSource(
        useLazyPreparation: true,
        shuffleOrder: DefaultShuffleOrder(),
        children: _buildAudioSources(playlist),
      );

      await _audioPlayer.setAudioSource(
        playlistSource,
        initialIndex: index,
        preload: false,
      );
      if (requestId != _playbackRequestId) return;

      _audioSourceMatchesPlaylist = true;
      _isSettingPlaylist = false;

      await _audioPlayer.play();
      if (requestId != _playbackRequestId) return;

      await _saveLastState();
    } catch (e) {
      if (requestId == _playbackRequestId) {
        _isSettingPlaylist = false;
      }
      ErrorReporter.showError('Error in skipToQueueItem: $e');
    }
  }

  // 修改 toggleShuffle 方法
  Future<void> toggleShuffle() async {
    try {
      _isShuffleMode.value = !_isShuffleMode.value;
      _audioSourceMatchesPlaylist = false;

      if (_isShuffleMode.value) {
        // 启用随机播放时
        if (_currentPlaylist.value != null) {
          // 保存原始播放列表
          _originalPlaylist.value ??= List.from(_currentPlaylist.value!);

          // 保存当前播放的歌曲
          final currentTrack = _currentTrack.value;

          // 创建随机播放列表
          final List<Map<String, dynamic>> shuffled =
              List.from(_currentPlaylist.value!);
          shuffled.remove(currentTrack);
          shuffled.shuffle();
          shuffled.insert(0, currentTrack!);

          // 更新当前播放列表和索引
          _currentPlaylist.value = shuffled;
          _currentIndex.value = 0;
        }
      } else {
        // 关闭随机播放时，恢复原始列表
        if (_originalPlaylist.value != null) {
          // 找到当前歌曲在原始列表中的位置
          final currentTrack = _currentTrack.value;

          final originalIndex = _originalPlaylist.value!.indexWhere((t) =>
              t['id'] == currentTrack!['id'] &&
              t['nId'] == currentTrack['nId']);

          if (originalIndex != -1) {
            // 恢复原始播放列表和正确的索引
            _currentPlaylist.value = _originalPlaylist.value;
            _currentIndex.value = originalIndex;
          }
        }
      }

      // 保存状态
      await _saveLastState();
    } catch (e) {
      ErrorReporter.showError('Error toggling shuffle: $e');
    }
  }

  // 停止播放
  Future<void> stop() async {
    try {
      _hasRecordedPlay = false; // 重置记录状态
      await _audioPlayer.stop();
      _isPlaying.value = false;

      // 在 Android 上停止前台服务
      if (Platform.isAndroid) {
        await _stopForegroundService();
      }
    } catch (e) {
      ErrorReporter.showError('Error stopping playback: $e');
    }
  }

  // 修改 skipToNext 方法
  Future<void> skipToNext() async {
    if (_isFMMode.value) {
      await playFMTrack();
      return;
    }

    try {
      if (_currentPlaylist.value == null || _currentPlaylist.value!.isEmpty) {
        return;
      }

      final nextIndex =
          (_currentIndex.value + 1) % _currentPlaylist.value!.length;
      await skipToQueueItem(nextIndex);
    } catch (e) {
      ErrorReporter.showError('AudioService: Error skipping to next: $e');
    }
  }

  // 修改播放次数更新方法
  Future<void> _updatePlayCount() async {
    try {
      final track = _currentTrack.value;
      if (track == null) return;
      await NetworkService.instance.updateTrackPlayCount(track);
    } catch (e) {
      // 静默处理 - 播放计数是次要功能，不弹 snackbar
      debugPrint('updateTrackPlayCount failed (silent): $e');
    }
  }

  bool isCurrentTrack(Map<String, dynamic> track) {
    final currentTrack = _currentTrack.value;
    if (currentTrack == null) return false;

    final currentNId = int.tryParse(currentTrack['nId']?.toString() ?? '') ?? 0;
    final trackNId = int.tryParse(track['nId']?.toString() ?? '') ?? 0;

    // 网易歌曲：按 nId 比较（id 在不同上下文含义不同）
    if (currentNId > 0 && trackNId > 0) {
      return currentNId == trackNId;
    }

    // 本地歌曲：按 track_id 比较（收藏页 id 被后端覆写为 track_id）
    final currentId = currentTrack['track_id'] ?? currentTrack['id'];
    final trackId = track['track_id'] ?? track['id'];
    return currentId?.toString() == trackId?.toString();
  }

  // FM 模式切歌 - 修复版：移除占位符，统一单曲源，修复错误时标志位泄漏
  Future<void> playFMTrack() async {
    if (_isLoadingFMTrack) return;

    final requestId = ++_playbackRequestId;
    _retryFMTimer?.cancel();
    _isLoadingFMTrack = true;
    _audioSourceMatchesPlaylist = false;
    _lastKnownPosition = Duration.zero;

    try {
      await _audioPlayer.pause();
      final track = await NetworkService.instance.getRadioTrack();
      if (requestId != _playbackRequestId) {
        _isLoadingFMTrack = false;
        return;
      }

      _isFMMode.value = true;

      // FM 模式用 2 元素播放列表：索引 0 是真实曲目，索引 1 是静音占位符
      // 占位符使通知栏显示下一首按钮，点击后由 currentIndexStream 拦截切歌
      _currentPlaylist.value = [track, {}];
      _currentIndex.value = 0;
      _currentTrack.value = track;
      _nextTrack.value = null;

      unawaited(_loadLyrics(track));
      unawaited(_updateNowPlaying(force: true));

      final mediaItem = MediaItem(
        id: '${track['id']}_${track['nId']}',
        title: track['name']?.toString() ?? '',
        artist: track['artist']?.toString() ?? '',
        album: track['album']?.toString() ?? '',
        duration: Duration(
            milliseconds:
                int.tryParse(track['duration']?.toString() ?? '0') ?? 0),
        artUri: Uri.parse(track['cover_url']?.toString() ?? ''),
        playable: true,
        displayTitle: track['name']?.toString() ?? '',
        displaySubtitle: track['artist']?.toString() ?? '',
        extras: {
          'type': track['type'] ?? 'potunes',
          'url': track['url'],
          'isLive': false,
          'hasLyrics': true,
        },
      );

      // 极小静音 WAV（~0.02ms），用作占位符让通知栏显示"下一首"按钮
      // 当用户点下一首走到索引 1 时，currentIndexStream 立即拦截并加载新 FM 曲目
      const silentWavDataUri =
          'data:audio/wav;base64,UklGRiQAAABXQVZFZm10IBAAAAABAAEARKwAAIhYAQACABAAZGF0YQAAAAA=';

      final source = ConcatenatingAudioSource(
        useLazyPreparation: true,
        children: [
          AudioSource.uri(Uri.parse(track['url']?.toString() ?? ''),
              tag: mediaItem),
          AudioSource.uri(
            Uri.parse(silentWavDataUri),
            tag: MediaItem(
              id: '__fm_placeholder__',
              title: '',
              duration: Duration.zero,
            ),
          ),
        ],
      );

      await _audioPlayer.setAudioSource(source, initialIndex: 0);
      await _audioPlayer.setLoopMode(LoopMode.off);

      _isLoadingFMTrack = false;
      _isHandlingCompletion = false;
      _audioPlayer.play();
      await _saveLastState();
    } catch (e) {
      _isLoadingFMTrack = false;
      _isHandlingCompletion = false;

      // 已是 FM 模式（自动切歌失败），5 秒后重试
      if (_isFMMode.value) {
        _retryFMTimer = Timer(const Duration(seconds: 5), playFMTrack);
      }
    }
  }

  // 退出 FM 模式
  Future<void> exitFMMode() async {
    _retryFMTimer?.cancel();
    try {
      _isFMMode.value = false;
      _audioSourceMatchesPlaylist = false;
      _isHandlingCompletion = true;
      await _audioPlayer.pause();
      await _audioPlayer.stop();
      _currentTrack.value = null;
      _currentPlaylist.value = null;
      _currentIndex.value = 0;
      _parsedLyrics.value = null;
      _hasRecordedPlay = false;
      await _saveLastState();
      _isHandlingCompletion = false;
    } catch (e) {
      ErrorReporter.showError('退出 FM 模式失败: $e');
    }
  }

  // 更新控制中心信息（普通进度回调默认节流，状态/曲目/跳播变更立即同步）
  Future<void> _updateNowPlaying({bool force = false}) async {
    final track = _currentTrack.value;
    if (track == null) return;

    final trackKey = '${track['id']}_${track['nId']}';
    final isPlayingNow = _isPlaying.value;
    final now = DateTime.now();

    if (!force &&
        _lastNowPlayingTrackKey == trackKey &&
        _lastNowPlayingPlaying == isPlayingNow &&
        _lastNowPlayingSyncAt != null &&
        now.difference(_lastNowPlayingSyncAt!) < const Duration(seconds: 2)) {
      return;
    }

    _lastNowPlayingSyncAt = now;
    _lastNowPlayingTrackKey = trackKey;
    _lastNowPlayingPlaying = isPlayingNow;

    try {
      var platform = MethodChannel(channelName);
      if (Platform.isAndroid) {
        // Android 发送完整信息（毫秒）
        await platform.invokeMethod('updateNowPlaying', {
          'title': track['name'] ?? '',
          'artist': track['artist'] ?? '',
          'duration': _duration.value.inMilliseconds.toDouble(),
          'currentTime': _position.value.inMilliseconds.toDouble(),
          'isPlaying': isPlayingNow,
          'coverUrl': track['cover_url'] ?? '',
        });
      } else {
        // iOS 发送完整信息（秒）
        await platform.invokeMethod('updateNowPlaying', {
          'title': track['name'] ?? '',
          'artist': track['artist'] ?? '',
          'duration': _duration.value.inSeconds.toDouble(),
          'currentTime': _position.value.inSeconds.toDouble(),
          'isPlaying': isPlayingNow,
          'coverUrl': track['cover_url'] ?? '',
        });
      }
    } catch (e) {
      ErrorReporter.showError('Error updating now playing info: $e');
    }
  }

  Future<void> play() async {
    await _audioPlayer.play();
  }

  Future<void> pause() async {
    await _audioPlayer.pause();
  }

  Future<void> seek(Duration position) async {
    _position.value = position;
    await _audioPlayer.seek(position);
    await _updateNowPlaying(force: true);
  }

  // 添加启动前台服务的方法
  Future<void> _startForegroundService() async {
    if (Platform.isAndroid && !_isForegroundServiceRunning) {
      try {
        const platform = MethodChannel('pink.poche.potunes/audio_control');
        await platform.invokeMethod('startService');
        _isForegroundServiceRunning = true;
        // 启动后立即更新通知信息
        await _updateNowPlaying();
      } catch (e) {
        // 优雅降级：记录错误但继续播放
        ErrorReporter.showError('Failed to start foreground service: $e');
      }
    }
  }

  // 添加停止前台服务的方法
  Future<void> _stopForegroundService() async {
    if (Platform.isAndroid && _isForegroundServiceRunning) {
      try {
        const platform = MethodChannel('pink.poche.potunes/audio_control');
        await platform.invokeMethod('stopService');
        _isForegroundServiceRunning = false;
      } catch (e) {
        // 优雅降级：记录错误但继续
        ErrorReporter.showError('Failed to stop foreground service: $e');
      }
    }
  }

  // 请求电池优化豁免
  Future<bool> requestBatteryOptimization() async {
    if (!Platform.isAndroid) return true;

    try {
      const platform = MethodChannel('pink.poche.potunes/audio_control');
      final result =
          await platform.invokeMethod<bool>('requestBatteryOptimization');
      return result ?? false;
    } catch (e) {
      // 优雅降级：记录错误但继续
      ErrorReporter.showError('Failed to request battery optimization: $e');
      return false;
    }
  }

  // 检查电池优化豁免状态
  Future<bool> checkBatteryOptimization() async {
    if (!Platform.isAndroid) return true;

    try {
      const platform = MethodChannel('pink.poche.potunes/audio_control');
      final result =
          await platform.invokeMethod<bool>('checkBatteryOptimization');
      return result ?? false;
    } catch (e) {
      // 优雅降级：记录错误但返回 false
      ErrorReporter.showError('Failed to check battery optimization: $e');
      return false;
    }
  }

  // 初始化时检查电池优化状态（可在应用启动时调用）
  Future<void> initBatteryOptimization() async {
    if (!Platform.isAndroid) return;

    final isIgnoring = await checkBatteryOptimization();
    if (!isIgnoring) {
      // 如果未豁免，请求豁免
      await requestBatteryOptimization();
    }
  }
}
