part of 'image_tools.dart';

// ---- EXIF (TIFF) ----

/// 26 バイト固定の最小 EXIF（Big-Endian、IFD0 に Orientation のみ）。
Uint8List _buildMinimalOrientationTiff(int orientation) {
  final out = Uint8List(26);
  out[0] = 0x4D; // 'M'
  out[1] = 0x4D; // 'M'
  out[2] = 0x00;
  out[3] = 0x2A;
  out[4] = 0x00;
  out[5] = 0x00;
  out[6] = 0x00;
  out[7] = 0x08;
  out[8] = 0x00;
  out[9] = 0x01; // IFD0 のエントリ数 = 1
  out[10] = 0x01; // tag 0x0112 (Orientation)
  out[11] = 0x12;
  out[12] = 0x00;
  out[13] = 0x03; // type SHORT
  out[14] = 0x00;
  out[15] = 0x00;
  out[16] = 0x00;
  out[17] = 0x01; // count = 1
  out[18] = 0x00;
  out[19] = orientation & 0xFF;
  return out;
}

/// TIFF ヘッダから IFD0 の Orientation タグを安全に読み取る。
///
/// Big-Endian (`MM`) / Little-Endian (`II`) の両対応。境界外や不正値は `null`。
int? _readOrientationFromTiff(Uint8List data) {
  if (data.length < 8) return null;
  final bool bigEndian;
  if (data[0] == 0x4D && data[1] == 0x4D) {
    bigEndian = true;
  } else if (data[0] == 0x49 && data[1] == 0x49) {
    bigEndian = false;
  } else {
    return null;
  }
  int u16(int o) => bigEndian ? _readU16BE(data, o) : _readU16LE(data, o);
  int u32(int o) => bigEndian ? _readU32BE(data, o) : _readU32LE(data, o);

  if (u16(2) != 42) return null;
  final ifdOffset = u32(4);
  if (ifdOffset < 0 || ifdOffset + 2 > data.length) return null;
  final count = u16(ifdOffset);
  var entryOffset = ifdOffset + 2;
  for (var i = 0; i < count; i++) {
    if (entryOffset + 12 > data.length) return null;
    final tag = u16(entryOffset);
    if (tag == 0x0112) {
      final type = u16(entryOffset + 2);
      final valueCount = u32(entryOffset + 4);
      if (type != 3 || valueCount < 1) return null;
      return u16(entryOffset + 8);
    }
    entryOffset += 12;
  }
  return null;
}

/// `Exif\0\0` プレフィックスの有無を許容して TIFF 部分から Orientation を読む。
int? _readOrientationFromExifPayload(Uint8List payload) {
  const exifPrefix = [0x45, 0x78, 0x69, 0x66, 0x00, 0x00];
  if (_startsWith(payload, exifPrefix)) {
    if (payload.length <= exifPrefix.length) return null;
    return _readOrientationFromTiff(
      Uint8List.sublistView(payload, exifPrefix.length),
    );
  }
  return _readOrientationFromTiff(payload);
}
