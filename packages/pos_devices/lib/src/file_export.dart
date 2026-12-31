import 'dart:io';
import 'dart:typed_data';

/// Writes exported receipt/statement artifacts atomically via `.tmp` + rename.
class DeviceExportWriter {
  static Future<File> writeBytesAtomic(File destination, Uint8List bytes) async {
    final parent = destination.parent;
    if (!parent.existsSync()) parent.createSync(recursive: true);
    final tmp = File('${destination.path}.tmp');
    if (tmp.existsSync()) tmp.deleteSync();
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      if (destination.existsSync()) destination.deleteSync();
      return await tmp.rename(destination.path);
    } catch (_) {
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
      rethrow;
    }
  }

  static Future<File> writeTextAtomic(File destination, String text) =>
      writeBytesAtomic(destination, Uint8List.fromList(text.codeUnits));
}
