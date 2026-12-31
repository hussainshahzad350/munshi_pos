import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// Writes exported receipt/statement artifacts safely via unique `.tmp` file
/// and rename-backup-first replace (never deleting destination before rename).
class DeviceExportWriter {
  static Future<File> writeBytesAtomic(File destination, Uint8List bytes) async {
    final parent = destination.parent;
    if (!parent.existsSync()) parent.createSync(recursive: true);
    final tmp = File(
      '${destination.path}.${pid}_${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    final prev = File('${destination.path}.prev_bak');
    final hadExisting = destination.existsSync();
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      if (hadExisting) {
        if (prev.existsSync()) prev.deleteSync();
        await destination.rename(prev.path);
      }
      File result;
      try {
        result = await tmp.rename(destination.path);
      } catch (_) {
        if (hadExisting && prev.existsSync() && !destination.existsSync()) {
          try {
            await prev.rename(destination.path);
          } catch (_) {}
        }
        rethrow;
      }
      if (hadExisting && prev.existsSync()) {
        try {
          prev.deleteSync();
        } catch (_) {}
      }
      return result;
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
      writeBytesAtomic(destination, Uint8List.fromList(utf8.encode(text)));
}
