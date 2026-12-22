import 'dart:io';

import 'package:path/path.dart' as p;

/// Stores copied/compressed entry attachments inside the app support folder.
class AttachmentStore {
  static const String folderName = 'attachments';

  final Directory baseDir;

  const AttachmentStore(this.baseDir);

  Directory get attachmentsDir => Directory(p.join(baseDir.path, folderName));

  File fileFor(String relativePath) => File(p.join(baseDir.path, relativePath));

  Future<File> writeBytes(String relativePath, List<int> bytes) async {
    final file = fileFor(relativePath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  Future<List<int>?> readBytes(String relativePath) async {
    final file = fileFor(relativePath);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  Future<void> delete(String relativePath) async {
    if (relativePath.isEmpty) return;
    final file = fileFor(relativePath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  Future<void> deleteAll(Iterable<String> relativePaths) async {
    for (final path in relativePaths) {
      try {
        await delete(path);
      } catch (_) {
        // Best-effort cleanup; leftovers are harmless.
      }
    }
  }
}
