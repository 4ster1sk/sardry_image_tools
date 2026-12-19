// 画像添付時に EXIF / XMP / IPTC / コメント等のメタデータをロスレスで除去する純 Dart モジュール。
//
// 回転情報（EXIF Orientation の 2..8）だけは最小限の EXIF として残し、
// 色再現用の ICC プロファイルやアニメーション用チャンクは保持する。
// Widgets / Material / dart:io には依存しない。

import 'dart:isolate';
import 'dart:typed_data';

part 'bytes.dart';
part 'exif.dart';
part 'heic.dart';
part 'jpeg.dart';
part 'png.dart';
part 'webp.dart';

/// 同期版のメタデータ除去。対応外・破損データは元のバイト列をそのまま返す。
Uint8List stripImageMetadataKeepingOrientation(Uint8List bytes) {
  try {
    if (_hasPrefix(bytes, _jpegMagic)) return _sanitizeJpeg(bytes);
    if (_hasPrefix(bytes, _pngMagic)) return _sanitizePng(bytes);
    if (_isWebp(bytes)) return _sanitizeWebp(bytes);
    return bytes;
  } on Object {
    return bytes;
  }
}

/// 別 isolate でメタデータ除去を実行する非同期ラッパー。
Future<Uint8List> sanitizeImageMetadata(Uint8List bytes) {
  if (!_isSupportedImage(bytes)) return Future.value(bytes);
  return Isolate.run(() => stripImageMetadataKeepingOrientation(bytes));
}

bool _isSupportedImage(Uint8List bytes) =>
    _hasPrefix(bytes, _jpegMagic) ||
    _hasPrefix(bytes, _pngMagic) ||
    _isWebp(bytes);
