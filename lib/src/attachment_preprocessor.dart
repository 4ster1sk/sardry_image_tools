// 添付ファイルの前処理（HEIC 変換・メタデータ除去・未変換 HEIC の確認）。

import 'dart:typed_data';

import 'heic_converter.dart';
import 'image_tools.dart';
import 'warning_logger.dart';

/// 読み込み直後の添付ファイル。
class RawAttachment {
  const RawAttachment(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// 前処理（HEIC 変換・メタデータ除去）済みの添付ファイル。
class PreparedAttachment {
  const PreparedAttachment(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// 添付ファイルを前処理して返す。
///
/// 非 HEIC はメタデータを除去する。HEIC は [heicConverter] で JPEG 変換を試み、
/// 成功すればメタデータ除去 + `.jpg` リネーム、失敗すれば未変換 HEIC として扱う。
/// 未変換 HEIC が 1 件以上ある場合のみ [confirmUnconvertedHeic] を 1 回呼び、
/// 承認なら元の順序で全件、拒否なら未変換 HEIC を除いたリストを返す。
Future<List<PreparedAttachment>> prepareAttachments(
  List<RawAttachment> files, {
  required HeicToJpegConverter heicConverter,
  required Future<bool> Function(
    List<String> heicFileNames, {
    required bool hasOtherFiles,
  })
  confirmUnconvertedHeic,
  ImageToolsWarningLogger? onWarning,
}) async {
  if (files.isEmpty) return const [];
  final prepared = List<PreparedAttachment?>.filled(files.length, null);
  final unconverted = <int, RawAttachment>{};

  for (var i = 0; i < files.length; i++) {
    final file = files[i];
    if (isHeicBytes(file.bytes, fileName: file.name)) {
      final converted = await _convertHeic(file, heicConverter, onWarning);
      if (converted != null) {
        final sanitized = await _sanitizeOrOriginal(
          converted,
          file.name,
          onWarning,
        );
        prepared[i] = PreparedAttachment(
          replaceExtensionWithJpg(file.name),
          sanitized,
        );
      } else {
        unconverted[i] = file;
      }
    } else {
      final sanitized = await _sanitizeOrOriginal(
        file.bytes,
        file.name,
        onWarning,
      );
      prepared[i] = PreparedAttachment(file.name, sanitized);
    }
  }

  if (unconverted.isNotEmpty) {
    final confirmed = await confirmUnconvertedHeic(
      unconverted.values.map((f) => f.name).toList(),
      hasOtherFiles: files.length > unconverted.length,
    );
    if (confirmed) {
      unconverted.forEach((index, file) {
        prepared[index] = PreparedAttachment(file.name, file.bytes);
      });
    }
  }

  return [for (final file in prepared) ?file];
}

Future<Uint8List> _sanitizeOrOriginal(
  Uint8List bytes,
  String name,
  ImageToolsWarningLogger? onWarning,
) async {
  try {
    return await sanitizeImageMetadata(bytes);
  } on Object catch (e, s) {
    onWarning?.call('画像メタデータを除去できませんでした: $name', e, s);
    return bytes;
  }
}

Future<Uint8List?> _convertHeic(
  RawAttachment file,
  HeicToJpegConverter converter,
  ImageToolsWarningLogger? onWarning,
) async {
  try {
    final converted = await converter(file.bytes, quality: 90);
    if (converted == null) return null;
    if (converted.length < 3 ||
        converted[0] != 0xFF ||
        converted[1] != 0xD8 ||
        converted[2] != 0xFF) {
      onWarning?.call('HEIC 変換結果が JPEG ではありません: ${file.name}');
      return null;
    }
    return converted;
  } on Object catch (e, s) {
    onWarning?.call('HEIC の変換に失敗しました: ${file.name}', e, s);
    return null;
  }
}
