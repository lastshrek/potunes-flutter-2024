import 'package:get/get.dart';
import '../services/network_service.dart';
import '../utils/http/api_exception.dart';

class MusicSearchController extends GetxController {
  final NetworkService _networkService = NetworkService.instance;

  final keyword = ''.obs;
  final tracks = <Map<String, dynamic>>[].obs;
  final isLoading = false.obs;
  final isLoadingMore = false.obs;
  final hasMore = true.obs;
  final error = RxnString();

  int _page = 1;
  int _requestSerial = 0;
  static const int _limit = 20;

  void search(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      clear();
      return;
    }

    keyword.value = trimmed;
    _page = 1;
    hasMore.value = true;
    _fetchResults(reset: true, targetPage: 1);
  }

  void loadMore() {
    if (isLoading.value ||
        isLoadingMore.value ||
        !hasMore.value ||
        keyword.value.isEmpty) {
      return;
    }
    _fetchResults(reset: false, targetPage: _page + 1);
  }

  Future<void> _fetchResults({
    required bool reset,
    required int targetPage,
  }) async {
    final serial = reset ? ++_requestSerial : _requestSerial;
    final activeKeyword = keyword.value;

    if (reset) {
      isLoading.value = true;
      isLoadingMore.value = false;
    } else {
      isLoadingMore.value = true;
    }
    error.value = null;

    try {
      final data = await _networkService.search(
        activeKeyword,
        page: targetPage,
        limit: _limit,
      );

      // 若在请求期间用户发起了新搜索或清空，丢弃过期响应
      if (serial != _requestSerial) return;

      final List<dynamic> rawTracks =
          data['tracks'] is List ? data['tracks'] as List<dynamic> : [];
      final results = rawTracks.whereType<Map<String, dynamic>>().toList();

      if (reset) {
        tracks.value = results;
      } else {
        tracks.addAll(results);
      }
      _page = targetPage;

      final pagination = data['pagination'] as Map<String, dynamic>?;
      if (pagination != null) {
        final totalPages = pagination['totalPages'] as int? ?? 1;
        hasMore.value = _page < totalPages;
      } else {
        hasMore.value = false;
      }
    } catch (e) {
      if (serial != _requestSerial) return;
      if (reset) tracks.clear();
      error.value = e is ApiException ? e.message : '搜索失败，请重试';
    } finally {
      if (serial == _requestSerial) {
        isLoading.value = false;
        isLoadingMore.value = false;
      }
    }
  }

  void clear() {
    _requestSerial++;
    keyword.value = '';
    tracks.clear();
    error.value = null;
    _page = 1;
    hasMore.value = true;
    isLoading.value = false;
    isLoadingMore.value = false;
  }
}
