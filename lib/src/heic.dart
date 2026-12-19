part of 'image_tools.dart';

// ---- HEIC 判定・ファイル名操作 ----

/// 先頭が HEIC / HEIF のコンテナ（ISO BMFF の ftyp ブランド）かどうかを判定する。
///
/// JPEG / PNG / WebP / GIF のマジックバイトは即座に `false` とする。
/// マジックバイトで判別できない場合のみ [fileName] の拡張子にフォールバックする。
bool isHeicBytes(Uint8List bytes, {String? fileName}) {
  if (_hasPrefix(bytes, _jpegMagic) ||
      _hasPrefix(bytes, _pngMagic) ||
      _hasPrefix(bytes, const [0x47, 0x49, 0x46, 0x38]) ||
      _isWebp(bytes)) {
    return false;
  }
  final ftypResult = _isHeicFtyp(bytes);
  if (ftypResult != null) return ftypResult;
  if (fileName == null) return false;
  final lower = fileName.toLowerCase();
  return _heicExtensions.any(lower.endsWith);
}

/// ファイル名の末尾の拡張子を `.jpg` に置き換える。拡張子が無ければ付与する。
String replaceExtensionWithJpg(String fileName) {
  final slash = fileName.lastIndexOf(RegExp(r'[/\\]'));
  final dot = fileName.lastIndexOf('.');
  if (dot <= slash + 1) return '$fileName.jpg';
  return '${fileName.substring(0, dot)}.jpg';
}
