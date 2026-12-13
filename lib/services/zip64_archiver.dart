import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

class Zip64Archiver {
  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      var c = i;
      for (var j = 0; j < 8; j++) {
        c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
      }
      table[i] = c;
    }
    return table;
  }

  static int _updateCrc32(int crc, List<int> chunk) {
    var c = crc ^ 0xFFFFFFFF;
    for (var i = 0; i < chunk.length; i++) {
      c = _crcTable[(c ^ chunk[i]) & 0xFF] ^ (c >>> 8);
    }
    return c ^ 0xFFFFFFFF;
  }

  static Future<int> _computeFileCrc32(File file) async {
    var crc = 0;
    await for (final chunk in file.openRead()) {
      crc = _updateCrc32(crc, chunk);
    }
    return crc;
  }

  /// Streams [sourceDir] into a Store-mode (uncompressed) ZIP/ZIP64 archive at [zipPath].
  /// Supports files and archives larger than 4 GB with minimal RAM usage.
  static Future<File> archiveDirectoryStore(
    Directory sourceDir,
    String zipPath, {
    void Function(int doneFiles, int totalFiles)? onProgress,
  }) async {
    final allFiles = <File>[];
    await for (final entity in sourceDir.list(recursive: true, followLinks: false)) {
      if (entity is File && !entity.path.endsWith('.part') && !entity.path.endsWith('.zip')) {
        allFiles.add(entity);
      }
    }
    allFiles.sort((a, b) => a.path.compareTo(b.path));

    final outFile = File(zipPath);
    final tmpFile = File('$zipPath.tmp');
    if (await tmpFile.exists()) await tmpFile.delete();
    final sink = tmpFile.openWrite();

    final centralRecords = <_CentralEntry>[];
    var offset = 0;
    final baseLen = sourceDir.path.endsWith(Platform.pathSeparator)
        ? sourceDir.path.length
        : sourceDir.path.length + 1;

    try {
      for (var i = 0; i < allFiles.length; i++) {
        final file = allFiles[i];
        final relName = file.path.substring(baseLen).replaceAll('\\', '/');
        final nameBytes = utf8.encode(relName);
        final size = await file.length();
        final crc = await _computeFileCrc32(file);
        final needsZip64 = size >= 0xFFFFFFFF || offset >= 0xFFFFFFFF;

        final localHeader = _buildLocalHeader(nameBytes, crc, size, needsZip64);
        sink.add(localHeader);
        final entryOffset = offset;
        offset += localHeader.length;

        await for (final chunk in file.openRead()) {
          sink.add(chunk);
          offset += chunk.length;
        }

        centralRecords.add(
          _CentralEntry(
            nameBytes: nameBytes,
            crc32: crc,
            size: size,
            localHeaderOffset: entryOffset,
            needsZip64: needsZip64,
          ),
        );
        onProgress?.call(i + 1, allFiles.length);
      }

      final cdOffset = offset;
      var cdSize = 0;
      for (final rec in centralRecords) {
        final cd = _buildCentralHeader(rec);
        sink.add(cd);
        cdSize += cd.length;
      }

      final needsZip64Eocd =
          centralRecords.length >= 0xFFFF || cdSize >= 0xFFFFFFFF || cdOffset >= 0xFFFFFFFF;

      if (needsZip64Eocd) {
        final zip64EocdOffset = cdOffset + cdSize;
        sink.add(_buildZip64Eocd(centralRecords.length, cdSize, cdOffset));
        sink.add(_buildZip64Locator(zip64EocdOffset));
      }

      sink.add(_buildEocd(centralRecords.length, cdSize, cdOffset, needsZip64Eocd));
      await sink.flush();
      await sink.close();

      if (await outFile.exists()) await outFile.delete();
      await tmpFile.rename(outFile.path);
      return outFile;
    } catch (e) {
      await sink.close();
      if (await tmpFile.exists()) await tmpFile.delete();
      rethrow;
    }
  }

  static Uint8List _buildLocalHeader(List<int> nameBytes, int crc, int size, bool zip64) {
    final extraLen = zip64 ? 20 : 0;
    final bd = ByteData(30 + nameBytes.length + extraLen);
    bd.setUint32(0, 0x04034B50, Endian.little);
    bd.setUint16(4, zip64 ? 45 : 20, Endian.little);
    bd.setUint16(6, 0x0800, Endian.little); // UTF-8 flag
    bd.setUint16(8, 0, Endian.little); // Store method
    bd.setUint16(10, 0, Endian.little);
    bd.setUint16(12, 0x5421, Endian.little);
    bd.setUint32(14, crc, Endian.little);
    bd.setUint32(18, zip64 ? 0xFFFFFFFF : size, Endian.little);
    bd.setUint32(22, zip64 ? 0xFFFFFFFF : size, Endian.little);
    bd.setUint16(26, nameBytes.length, Endian.little);
    bd.setUint16(28, extraLen, Endian.little);

    final bytes = bd.buffer.asUint8List();
    bytes.setRange(30, 30 + nameBytes.length, nameBytes);

    if (zip64) {
      final exOff = 30 + nameBytes.length;
      bd.setUint16(exOff, 0x0001, Endian.little);
      bd.setUint16(exOff + 2, 16, Endian.little);
      bd.setUint64(exOff + 4, size, Endian.little);
      bd.setUint64(exOff + 12, size, Endian.little);
    }
    return bytes;
  }

  static Uint8List _buildCentralHeader(_CentralEntry rec) {
    final zip64 = rec.needsZip64;
    final extraLen = zip64 ? 28 : 0;
    final bd = ByteData(46 + rec.nameBytes.length + extraLen);
    bd.setUint32(0, 0x02014B50, Endian.little);
    bd.setUint16(4, 45, Endian.little);
    bd.setUint16(6, zip64 ? 45 : 20, Endian.little);
    bd.setUint16(8, 0x0800, Endian.little);
    bd.setUint16(10, 0, Endian.little);
    bd.setUint16(12, 0, Endian.little);
    bd.setUint16(14, 0x5421, Endian.little);
    bd.setUint32(16, rec.crc32, Endian.little);
    bd.setUint32(20, rec.size >= 0xFFFFFFFF ? 0xFFFFFFFF : rec.size, Endian.little);
    bd.setUint32(24, rec.size >= 0xFFFFFFFF ? 0xFFFFFFFF : rec.size, Endian.little);
    bd.setUint16(28, rec.nameBytes.length, Endian.little);
    bd.setUint16(30, extraLen, Endian.little);
    bd.setUint16(32, 0, Endian.little);
    bd.setUint16(34, 0, Endian.little);
    bd.setUint16(36, 0, Endian.little);
    bd.setUint32(38, 0, Endian.little);
    bd.setUint32(42, rec.localHeaderOffset >= 0xFFFFFFFF ? 0xFFFFFFFF : rec.localHeaderOffset, Endian.little);

    final bytes = bd.buffer.asUint8List();
    bytes.setRange(46, 46 + rec.nameBytes.length, rec.nameBytes);

    if (zip64) {
      final exOff = 46 + rec.nameBytes.length;
      bd.setUint16(exOff, 0x0001, Endian.little);
      bd.setUint16(exOff + 2, 24, Endian.little);
      bd.setUint64(exOff + 4, rec.size, Endian.little);
      bd.setUint64(exOff + 12, rec.size, Endian.little);
      bd.setUint64(exOff + 20, rec.localHeaderOffset, Endian.little);
    }
    return bytes;
  }

  static Uint8List _buildZip64Eocd(int count, int cdSize, int cdOffset) {
    final bd = ByteData(56);
    bd.setUint32(0, 0x06064B50, Endian.little);
    bd.setUint64(4, 44, Endian.little);
    bd.setUint16(12, 45, Endian.little);
    bd.setUint16(14, 45, Endian.little);
    bd.setUint32(16, 0, Endian.little);
    bd.setUint32(20, 0, Endian.little);
    bd.setUint64(24, count, Endian.little);
    bd.setUint64(32, count, Endian.little);
    bd.setUint64(40, cdSize, Endian.little);
    bd.setUint64(48, cdOffset, Endian.little);
    return bd.buffer.asUint8List();
  }

  static Uint8List _buildZip64Locator(int zip64EocdOffset) {
    final bd = ByteData(20);
    bd.setUint32(0, 0x07064B50, Endian.little);
    bd.setUint32(4, 0, Endian.little);
    bd.setUint64(8, zip64EocdOffset, Endian.little);
    bd.setUint32(16, 1, Endian.little);
    return bd.buffer.asUint8List();
  }

  static Uint8List _buildEocd(int count, int cdSize, int cdOffset, bool zip64) {
    final bd = ByteData(22);
    bd.setUint32(0, 0x06054B50, Endian.little);
    bd.setUint16(4, 0, Endian.little);
    bd.setUint16(6, 0, Endian.little);
    bd.setUint16(8, zip64 ? 0xFFFF : count, Endian.little);
    bd.setUint16(10, zip64 ? 0xFFFF : count, Endian.little);
    bd.setUint32(12, zip64 ? 0xFFFFFFFF : cdSize, Endian.little);
    bd.setUint32(16, zip64 ? 0xFFFFFFFF : cdOffset, Endian.little);
    bd.setUint16(20, 0, Endian.little);
    return bd.buffer.asUint8List();
  }
}

class _CentralEntry {
  const _CentralEntry({
    required this.nameBytes,
    required this.crc32,
    required this.size,
    required this.localHeaderOffset,
    required this.needsZip64,
  });

  final List<int> nameBytes;
  final int crc32;
  final int size;
  final int localHeaderOffset;
  final bool needsZip64;
}
