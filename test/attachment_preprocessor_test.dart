// prepareAttachments の前処理（HEIC 変換・メタデータ除去・未変換 HEIC 確認）のテスト。

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sardry_image_tools/sardry_image_tools.dart';

Uint8List _fixture(String name) =>
    File('test/fixtures/$name').readAsBytesSync();

bool _startsWith(List<int> bytes, List<int> prefix) {
  if (bytes.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (bytes[i] != prefix[i]) return false;
  }
  return true;
}

class _ConfirmCall {
  _ConfirmCall(this.names, this.hasOtherFiles);

  final List<String> names;
  final bool hasOtherFiles;
}

class _Warning {
  _Warning(this.message, this.error, this.stackTrace);

  final String message;
  final Object? error;
  final StackTrace? stackTrace;
}

void main() {
  late Uint8List jpeg;
  late Uint8List png;
  late Uint8List webp;
  late Uint8List heic;

  setUpAll(() {
    jpeg = _fixture('sample_exif_gps_orient6.jpg');
    png = _fixture('sample_exif_orient3.png');
    webp = _fixture('sample_exif_orient8.webp');
    heic = _fixture('sample_with_gps.heic');
  });

  test('非 HEIC の画像をサニタイズし順序を維持する', () async {
    final confirmCalls = <_ConfirmCall>[];
    final prepared = await prepareAttachments(
      [
        RawAttachment('a.jpg', jpeg),
        RawAttachment('b.png', png),
        RawAttachment('c.webp', webp),
      ],
      heicConverter: (bytes, {int quality = 90}) async => null,
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return false;
      },
    );

    expect(prepared.map((f) => f.name), ['a.jpg', 'b.png', 'c.webp']);
    expect(confirmCalls, isEmpty);

    final jpgExif = img.decodeJpgExif(prepared[0].bytes);
    expect(jpgExif?.imageIfd.orientation, 6);
    expect(jpgExif?.hasTag(0x8825), isFalse);
    expect(
      latin1.decode(prepared[0].bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
    expect(img.decodePng(prepared[1].bytes), isNotNull);
    expect(
      latin1.decode(prepared[1].bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
    expect(img.decodeWebP(prepared[2].bytes), isNotNull);
    expect(
      latin1.decode(prepared[2].bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  test('HEIC 変換成功時は確認なしで .jpg にリネームし EXIF を除去する', () async {
    var confirmCalls = 0;
    Uint8List? receivedBytes;
    int? receivedQuality;
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async {
        receivedBytes = bytes;
        receivedQuality = quality;
        return jpeg;
      },
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls++;
        return false;
      },
    );

    expect(confirmCalls, 0);
    expect(receivedBytes, heic);
    expect(receivedQuality, 90);
    expect(prepared, hasLength(1));
    expect(prepared.single.name, 'photo.jpg');
    final exif = img.decodeJpgExif(prepared.single.bytes);
    expect(exif?.imageIfd.orientation, 6);
    expect(exif?.hasTag(0x8825), isFalse);
    expect(
      latin1.decode(prepared.single.bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  test('HEIC 変換不可時は確認を 1 回呼び、false で除外する', () async {
    final confirmCalls = <_ConfirmCall>[];
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async => null,
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return false;
      },
    );

    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['photo.heic']);
    expect(confirmCalls.single.hasOtherFiles, isFalse);
    expect(prepared, isEmpty);
  });

  test('HEIC 変換不可時に確認が true なら元の HEIC のまま返す', () async {
    final confirmCalls = <_ConfirmCall>[];
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async => null,
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return true;
      },
    );

    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['photo.heic']);
    expect(confirmCalls.single.hasOtherFiles, isFalse);
    expect(prepared, hasLength(1));
    expect(prepared.single.name, 'photo.heic');
    expect(prepared.single.bytes, heic);
  });

  test('複数ファイル（JPEG + HEIC ×2）で確認は 1 回だけ呼ばれる', () async {
    final confirmCalls = <_ConfirmCall>[];
    Future<bool> confirm(
      List<String> names, {
      required bool hasOtherFiles,
    }) async {
      confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
      return false;
    }

    final excluded = await prepareAttachments(
      [
        RawAttachment('a.heic', heic),
        RawAttachment('b.jpg', jpeg),
        RawAttachment('c.heif', heic),
      ],
      heicConverter: (bytes, {int quality = 90}) async => null,
      confirmUnconvertedHeic: confirm,
    );
    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['a.heic', 'c.heif']);
    expect(confirmCalls.single.hasOtherFiles, isTrue);
    expect(excluded.map((f) => f.name), ['b.jpg']);
    expect(
      latin1.decode(excluded.single.bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );

    confirmCalls.clear();
    final all = await prepareAttachments(
      [
        RawAttachment('a.heic', heic),
        RawAttachment('b.jpg', jpeg),
        RawAttachment('c.heif', heic),
      ],
      heicConverter: (bytes, {int quality = 90}) async => null,
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return true;
      },
    );
    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['a.heic', 'c.heif']);
    expect(confirmCalls.single.hasOtherFiles, isTrue);
    expect(all.map((f) => f.name), ['a.heic', 'b.jpg', 'c.heif']);
    expect(all[0].bytes, heic);
    expect(all[2].bytes, heic);
    expect(img.decodeJpgExif(all[1].bytes)?.imageIfd.orientation, 6);
    expect(
      latin1.decode(all[1].bytes, allowInvalid: true),
      isNot(contains('SardryCam')),
    );
  });

  test('converter が非 JPEG を返す場合は未変換扱いにして警告する', () async {
    final warnings = <_Warning>[];
    final confirmCalls = <_ConfirmCall>[];
    final pngBytes = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 1, 2, 3]);
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async => pngBytes,
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return false;
      },
      onWarning: (message, [error, stackTrace]) {
        warnings.add(_Warning(message, error, stackTrace));
      },
    );

    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['photo.heic']);
    expect(prepared, isEmpty);
    expect(warnings, hasLength(1));
    expect(warnings.single.message, contains('HEIC 変換結果が JPEG ではありません'));
    expect(warnings.single.message, contains('photo.heic'));
    expect(warnings.single.error, isNull);
  });

  test('converter が例外を投げる場合は未変換扱いにして警告する', () async {
    final warnings = <_Warning>[];
    final confirmCalls = <_ConfirmCall>[];
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async {
        throw StateError('conversion failed');
      },
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return true;
      },
      onWarning: (message, [error, stackTrace]) {
        warnings.add(_Warning(message, error, stackTrace));
      },
    );

    expect(confirmCalls, hasLength(1));
    expect(prepared, hasLength(1));
    expect(prepared.single.name, 'photo.heic');
    expect(prepared.single.bytes, heic);
    expect(warnings, hasLength(1));
    expect(warnings.single.message, contains('HEIC の変換に失敗しました'));
    expect(warnings.single.message, contains('photo.heic'));
    expect(warnings.single.error, isA<StateError>());
    expect(warnings.single.stackTrace, isNotNull);
  });

  test('converter が空バイト列を返す場合は未変換扱いにして警告する', () async {
    final warnings = <_Warning>[];
    final confirmCalls = <_ConfirmCall>[];
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async => Uint8List(0),
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls.add(_ConfirmCall(names, hasOtherFiles));
        return false;
      },
      onWarning: (message, [error, stackTrace]) {
        warnings.add(_Warning(message, error, stackTrace));
      },
    );

    expect(confirmCalls, hasLength(1));
    expect(confirmCalls.single.names, ['photo.heic']);
    expect(prepared, isEmpty);
    expect(warnings, hasLength(1));
    expect(warnings.single.message, contains('HEIC 変換結果が JPEG ではありません'));
  });

  test('空リストでは確認コールバックを呼ばず空を返す', () async {
    var confirmCalls = 0;
    final prepared = await prepareAttachments(
      const [],
      heicConverter: (bytes, {int quality = 90}) async {
        fail('converter should not be called');
      },
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async {
        confirmCalls++;
        return true;
      },
    );

    expect(prepared, isEmpty);
    expect(confirmCalls, 0);
  });

  test('HEIC 変換結果が JPEG マジックを持つ場合だけ変換成功とする', () async {
    final prepared = await prepareAttachments(
      [RawAttachment('photo.heic', heic)],
      heicConverter: (bytes, {int quality = 90}) async =>
          Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0]),
      confirmUnconvertedHeic: (names, {required hasOtherFiles}) async => false,
    );

    expect(prepared, hasLength(1));
    expect(prepared.single.name, 'photo.jpg');
    expect(_startsWith(prepared.single.bytes, [0xFF, 0xD8, 0xFF]), isTrue);
  });
}
