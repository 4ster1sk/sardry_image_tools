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

/// メタデータを除去できなかった添付ファイルの候補。
class _UnsanitizedAttachment {
  const _UnsanitizedAttachment(this.name, this.bytes);

  final String name;
  final Uint8List bytes;
}

/// 添付ファイルを前処理して返す。
///
/// 非 HEIC はメタデータを除去する。HEIC は [heicConverter] で JPEG 変換を試み、
/// 成功すればメタデータ除去 + `.jpg` リネーム、失敗すれば未変換 HEIC として扱う。
/// 未変換 HEIC が 1 件以上ある場合のみ [confirmUnconvertedHeic] を 1 回呼び、
/// 承認なら未変換 HEIC も含めて元の順序で返し、拒否なら未変換 HEIC を除く。
/// 対応画像のメタデータ除去に失敗したファイルがある場合は
/// [confirmMetadataStripFailed] を 1 回呼び、承認なら未サニタイズのまま含め、
/// 拒否なら除外する。
///
/// 対応画像のメタデータ除去に失敗したファイルが 1 件以上ある場合は
/// [confirmMetadataStripFailed] を 1 回呼び、承認なら未サニタイズのまま
/// 元の順序で含め、拒否なら除外する。
Future<List<PreparedAttachment>> prepareAttachments(
  List<RawAttachment> files, {
  required HeicToJpegConverter heicConverter,
  required Future<bool> Function(
    List<String> heicFileNames, {
    required bool hasOtherFiles,
  })
  confirmUnconvertedHeic,
  required Future<bool> Function(
    List<String> fileNames, {
    required bool hasOtherFiles,
  })
  confirmMetadataStripFailed,
  ImageToolsWarningLogger? onWarning,
}) async {
  if (files.isEmpty) return const [];
  final prepared = List<PreparedAttachment?>.filled(files.length, null);
  final unconverted = <int, RawAttachment>{};
  final unsanitized = <int, _UnsanitizedAttachment>{};

  for (var i = 0; i < files.length; i++) {
    final file = files[i];
    if (isHeicBytes(file.bytes, fileName: file.name)) {
      final converted = await _convertHeic(file, heicConverter, onWarning);
      if (converted != null) {
        final jpgName = replaceExtensionWithJpg(file.name);
        final sanitized = await _sanitize(converted, jpgName, onWarning);
        if (sanitized.failed) {
          unsanitized[i] = _UnsanitizedAttachment(jpgName, converted);
        } else {
          prepared[i] = PreparedAttachment(jpgName, sanitized.bytes);
        }
      } else {
        unconverted[i] = file;
      }
    } else {
      final sanitized = await _sanitize(file.bytes, file.name, onWarning);
      if (sanitized.failed) {
        unsanitized[i] = _UnsanitizedAttachment(file.name, file.bytes);
      } else {
        prepared[i] = PreparedAttachment(file.name, sanitized.bytes);
      }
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

  if (unsanitized.isNotEmpty) {
    final confirmed = await confirmMetadataStripFailed(
      unsanitized.values.map((f) => f.name).toList(),
      hasOtherFiles: prepared.any((f) => f != null),
    );
    if (confirmed) {
      unsanitized.forEach((index, file) {
        prepared[index] = PreparedAttachment(file.name, file.bytes);
      });
    }
  }

  return [for (final file in prepared) ?file];
}

Future<({Uint8List bytes, bool failed})> _sanitize(
  Uint8List bytes,
  String name,
  ImageToolsWarningLogger? onWarning,
) async {
  try {
    final result = await sanitizeImageMetadataWithResult(bytes);
    if (result.failed) {
      onWarning?.call('画像メタデータを除去できませんでした: $name');
    }
    return (bytes: result.bytes, failed: result.failed);
  } on Object catch (e, s) {
    onWarning?.call('画像メタデータを除去できませんでした: $name', e, s);
    return (bytes: bytes, failed: true);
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
