import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:palette_generator/palette_generator.dart';

/// 后台 isolate 返回的颜色集合，全部为可跨 isolate 传递的 int。
class CoverPalette {
  const CoverPalette({
    this.dominant,
    this.darkMuted,
    this.darkVibrant,
    this.muted,
    this.vibrant,
  });

  final int? dominant;
  final int? darkMuted;
  final int? darkVibrant;
  final int? muted;
  final int? vibrant;

  Color? get dominantColor =>
      dominant == null ? null : Color(dominant!);
  Color? get darkMutedColor =>
      darkMuted == null ? null : Color(darkMuted!);
  Color? get darkVibrantColor =>
      darkVibrant == null ? null : Color(darkVibrant!);
  Color? get mutedColor => muted == null ? null : Color(muted!);
  Color? get vibrantColor => vibrant == null ? null : Color(vibrant!);

  /// 按原逻辑挑选用于背景的暗色候选。
  Color? get preferredBackground =>
      darkMutedColor ?? dominantColor;

  /// 迷你播放器使用的全部暗色候选。
  List<Color> get backgroundCandidates => [
        darkMutedColor,
        darkVibrantColor,
        mutedColor,
        vibrantColor,
      ].whereType<Color>().toList();
}

class _PaletteArgs {
  const _PaletteArgs(this.bytes, this.width, this.height);

  final Uint8List bytes;
  final int width;
  final int height;
}

/// 在后台 isolate 中完成颜色量化，避免占用 UI isolate。
Future<CoverPalette> _quantizeInBackground(_PaletteArgs args) async {
  final palette = await PaletteGenerator.fromByteData(
    EncodedImage(
      ByteData.sublistView(args.bytes),
      width: args.width,
      height: args.height,
    ),
    maximumColorCount: 8,
  );
  return CoverPalette(
    dominant: palette.dominantColor?.color.toARGB32(),
    darkMuted: palette.darkMutedColor?.color.toARGB32(),
    darkVibrant: palette.darkVibrantColor?.color.toARGB32(),
    muted: palette.mutedColor?.color.toARGB32(),
    vibrant: palette.vibrantColor?.color.toARGB32(),
  );
}

/// 从封面取色。
///
/// 图片在主 isolate 只做异步解码/缩小，真正的量化计算交给 [compute]，
/// 这样即使封面很大也不会阻塞 UI 触发 ANR。
Future<CoverPalette> extractCoverColors(
  ImageProvider provider, {
  Size targetSize = const Size(64, 64),
  Duration timeout = const Duration(seconds: 8),
}) async {
  ImageStream stream;
  try {
    stream = provider.resolve(
      ImageConfiguration(size: targetSize, devicePixelRatio: 1.0),
    );
  } catch (_) {
    return const CoverPalette();
  }

  final completer = Completer<ui.Image>();
  late final ImageStreamListener listener;
  Timer? timeoutTimer;

  void cleanup() {
    timeoutTimer?.cancel();
    stream.removeListener(listener);
  }

  listener = ImageStreamListener(
    (info, _) {
      if (!completer.isCompleted) {
        cleanup();
        completer.complete(info.image);
      }
    },
    onError: (Object error, StackTrace? stackTrace) {
      if (!completer.isCompleted) {
        cleanup();
        completer.completeError(error, stackTrace);
      }
    },
  );

  timeoutTimer = Timer(timeout, () {
    if (!completer.isCompleted) {
      cleanup();
      completer.completeError(TimeoutException('封面取色超时'));
    }
  });
  stream.addListener(listener);

  final image = await completer.future;
  final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  if (byteData == null) return const CoverPalette();

  return compute(
    _quantizeInBackground,
    _PaletteArgs(Uint8List.sublistView(byteData), image.width, image.height),
  );
}
