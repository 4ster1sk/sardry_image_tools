// Android / iOS の OS 機能で HEIC を JPEG に変換するための薄いラッパー。

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'warning_logger.dart';

/// HEIC のバイト列を JPEG に変換する関数の型。
///
/// 変換できない環境（PC や変換失敗時）では `null` を返す。
typedef HeicToJpegConverter = Future<Uint8List?> Function(
  Uint8List bytes, {
  int quality,
});

/// OS 標準の画像デコーダで HEIC を JPEG に変換するコンバータ。
///
/// Android / iOS 以外では即座に `null` を返す。ネイティブ側が未実装の
/// プラットフォームや変換失敗時も警告を通知して `null` にフォールバックする。
class OsHeicToJpegConverter {
  OsHeicToJpegConverter({
    this.channel,
    this.channelName = defaultChannelName,
    this.methodName = defaultMethodName,
    bool Function()? isSupportedPlatform,
    this.onWarning,
  }) : _isSupportedPlatform =
           isSupportedPlatform ?? _defaultIsSupportedPlatform;

  static const defaultChannelName = 'com.tomadoi.app.sardry/image';
  static const defaultMethodName = 'convertHeicToJpeg';

  final String channelName;
  final String methodName;
  final ImageToolsWarningLogger? onWarning;
  final MethodChannel? channel;
  final bool Function() _isSupportedPlatform;

  static bool _defaultIsSupportedPlatform() =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  MethodChannel get _effectiveChannel => channel ?? MethodChannel(channelName);

  /// HEIC のバイト列を JPEG に変換する。
  Future<Uint8List?> convert(Uint8List bytes, {int quality = 90}) async {
    if (!_isSupportedPlatform()) return null;
    try {
      final result = await _effectiveChannel.invokeMethod<Uint8List>(
        methodName,
        {'bytes': bytes, 'quality': quality},
      );
      if (result == null || result.isEmpty) return null;
      return result;
    } on MissingPluginException catch (e, s) {
      onWarning?.call('HEIC 変換プラグインが利用できません', e, s);
      return null;
    } on Object catch (e, s) {
      onWarning?.call('HEIC 変換に失敗しました', e, s);
      return null;
    }
  }

  /// [HeicToJpegConverter] として利用するためのエイリアス。
  Future<Uint8List?> call(Uint8List bytes, {int quality = 90}) =>
      convert(bytes, quality: quality);
}
