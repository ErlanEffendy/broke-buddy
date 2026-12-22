import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../domain/models.dart';
import 'attachment_store.dart';

const Uuid _uuid = Uuid();

const int maxAttachmentsPerEntry = 3;
const int attachmentMaxFileBytes = 10 * 1024 * 1024;
const int attachmentMaxImageInputBytes = 25 * 1024 * 1024;
const int attachmentMaxDimension = 1600;
const int attachmentJpegQuality = 80;

const Set<String> _imageExtensions = {
  '.jpg',
  '.jpeg',
  '.png',
  '.webp',
  '.gif',
  '.bmp',
};

class CompressedImage {
  final Uint8List bytes;
  final int width;
  final int height;

  const CompressedImage({
    required this.bytes,
    required this.width,
    required this.height,
  });
}

/// Decodes, auto-orients, resizes and re-encodes an image as JPEG. Pure Dart
/// so it works on both Android and Windows (call via `compute` from UI code).
CompressedImage compressImageBytes(
  Uint8List input, {
  int maxDimension = attachmentMaxDimension,
  int quality = attachmentJpegQuality,
}) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(input);
  } catch (_) {
    decoded = null;
  }
  if (decoded == null) {
    throw const LedgerException('attachmentCompressFailed');
  }
  var oriented = img.bakeOrientation(decoded);
  final longest = oriented.width > oriented.height
      ? oriented.width
      : oriented.height;
  if (longest > maxDimension) {
    if (oriented.width >= oriented.height) {
      oriented = img.copyResize(
        oriented,
        width: maxDimension,
        interpolation: img.Interpolation.average,
      );
    } else {
      oriented = img.copyResize(
        oriented,
        height: maxDimension,
        interpolation: img.Interpolation.average,
      );
    }
  }
  final encoded = img.encodeJpg(oriented, quality: quality);
  return CompressedImage(
    bytes: encoded,
    width: oriented.width,
    height: oriented.height,
  );
}

String _extensionOf(String fileName) => p.extension(fileName).toLowerCase();

bool _looksLikeImageName(String fileName) =>
    _imageExtensions.contains(_extensionOf(fileName));

String _mimeForExtension(String ext) {
  return switch (ext) {
    '.jpg' || '.jpeg' => 'image/jpeg',
    '.png' => 'image/png',
    '.webp' => 'image/webp',
    '.gif' => 'image/gif',
    '.bmp' => 'image/bmp',
    '.pdf' => 'application/pdf',
    '.txt' => 'text/plain',
    '.csv' => 'text/csv',
    '.json' => 'application/json',
    '.zip' => 'application/zip',
    '.doc' => 'application/msword',
    '.docx' =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    '.xls' => 'application/vnd.ms-excel',
    '.xlsx' =>
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    _ => 'application/octet-stream',
  };
}

String _baseNameWithoutExtension(String fileName) {
  final base = p.basenameWithoutExtension(fileName).trim();
  return base.isEmpty ? 'image' : base;
}

/// Picks a photo or file, compresses images, copies the result into
/// [store], and returns its metadata. Returns null when the user cancels.
Future<AttachmentInfo?> pickAttachment(
  AttachmentStore store, {
  required bool imageOnly,
}) async {
  PlatformFile? picked;
  try {
    picked = await FilePicker.pickFile(
      type: imageOnly ? FileType.image : FileType.any,
    );
  } catch (_) {
    throw const LedgerException('attachmentInvalid');
  }
  if (picked == null) return null;
  final originalName = picked.name;
  Uint8List input;
  try {
    input = await picked.readAsBytes();
  } catch (_) {
    throw const LedgerException('attachmentInvalid');
  }
  if (input.isEmpty) {
    throw const LedgerException('attachmentInvalid');
  }

  final treatAsImage = imageOnly || _looksLikeImageName(originalName);
  final id = _uuid.v4();
  if (treatAsImage) {
    if (input.lengthInBytes > attachmentMaxImageInputBytes) {
      throw const LedgerException('attachmentTooLarge');
    }
    final CompressedImage compressed;
    try {
      compressed = await compute(compressImageBytes, input);
    } on LedgerException {
      rethrow;
    } catch (_) {
      throw const LedgerException('attachmentCompressFailed');
    }
    final relativePath = '${AttachmentStore.folderName}/$id.jpg';
    await store.writeBytes(relativePath, compressed.bytes);
    return AttachmentInfo(
      id: id,
      fileName: '${_baseNameWithoutExtension(originalName)}.jpg',
      relativePath: relativePath,
      mimeType: 'image/jpeg',
      sizeBytes: compressed.bytes.lengthInBytes,
      width: compressed.width,
      height: compressed.height,
    );
  }

  if (input.lengthInBytes > attachmentMaxFileBytes) {
    throw const LedgerException('attachmentTooLarge');
  }
  final ext = _extensionOf(originalName);
  final safeExt = ext.length > 1 && ext.length <= 8 ? ext : '';
  final relativePath = '${AttachmentStore.folderName}/$id$safeExt';
  await store.writeBytes(relativePath, input);
  return AttachmentInfo(
    id: id,
    fileName: originalName,
    relativePath: relativePath,
    mimeType: _mimeForExtension(safeExt),
    sizeBytes: input.lengthInBytes,
  );
}
