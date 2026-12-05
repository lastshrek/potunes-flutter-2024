import 'dart:async';
import 'package:get/get.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../services/audio_service.dart';
import '../services/user_service.dart';
import '../config/api_config.dart';

class WsSyncService extends GetxService {
  static WsSyncService get to => Get.find();

  io.Socket? _socket;
  Timer? _reconnectTimer;
  // socket_io_client 的 on* 系列返回用于注销监听的清理函数，集中保存以便统一释放
  final List<Function()> _offListeners = <Function()>[];
  final _isConnected = false.obs;
  bool get isConnected => _isConnected.value;

  static final String _wsUrl = ApiConfig.baseUrl;

  void connect() {
    final token = UserService.to.token;
    if (token.isEmpty || _socket?.connected == true) return;

    // 重连时会创建新的 socket，先释放旧 socket 的监听，避免清理函数累积
    _clearListeners();
    _socket?.disconnect();

    _socket = io.io(
      '$_wsUrl/ws/likes',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setQuery({'token': token})
          .disableAutoConnect()
          .build(),
    );

    _offListeners.add(_socket!.onConnect((_) {
      _isConnected.value = true;
    }));

    _offListeners.add(_socket!.on('like-update', (data) {
      if (data is! Map) return;
      final trackId = data['trackId'] as int?;
      final nId = data['nId'] as int?;
      final liked = data['liked'] as bool?;
      if (trackId == null || nId == null || liked == null) return;

      final audio = AudioService.to;
      final current = audio.currentTrack;
      if (current == null) return;

      final currentId = current['id'];
      final currentNid = current['nId'];
      if (currentId == trackId && currentNid == nId) {
        audio.updateLikeFromSync(liked);
      }
    }));

    _offListeners.add(_socket!.onDisconnect((_) {
      _isConnected.value = false;
      _scheduleReconnect();
    }));

    _offListeners.add(_socket!.onConnectError((_) {
      _isConnected.value = false;
      _scheduleReconnect();
    }));

    _socket!.connect();
  }

  void _scheduleReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(seconds: 5), () {
      if (_socket?.connected != true) {
        connect();
      }
    });
  }

  void _clearListeners() {
    for (final off in _offListeners) {
      off();
    }
    _offListeners.clear();
  }

  void disconnect() {
    _reconnectTimer?.cancel();
    _clearListeners();
    _socket?.disconnect();
    _socket = null;
    _isConnected.value = false;
  }

  @override
  void onInit() {
    super.onInit();
    if (UserService.to.isLoggedIn) {
      Future.delayed(Duration.zero, connect);
    }
  }

  @override
  void onClose() {
    disconnect();
    super.onClose();
  }
}
