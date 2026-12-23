import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../data/attachment_store.dart';
import '../data/database.dart';
import '../domain/models.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'theme.dart';

AttachmentInfo attachmentInfoFromRow(EntryAttachment row) {
  return AttachmentInfo(
    id: row.id,
    fileName: row.fileName,
    relativePath: row.relativePath,
    mimeType: row.mimeType,
    sizeBytes: row.sizeBytes,
    width: row.width,
    height: row.height,
  );
}

List<AttachmentInfo> readAttachmentsForEntry(WidgetRef ref, String entryId) {
  final rows =
      ref.read(entryAttachmentsProvider).valueOrNull ??
      const <EntryAttachment>[];
  return [
    for (final row in rows)
      if (row.entryId == entryId) attachmentInfoFromRow(row),
  ];
}

Map<String, List<AttachmentInfo>> watchAttachmentsByEntry(WidgetRef ref) {
  final rows =
      ref.watch(entryAttachmentsProvider).valueOrNull ??
      const <EntryAttachment>[];
  final result = <String, List<AttachmentInfo>>{};
  for (final row in rows) {
    result.putIfAbsent(row.entryId, () => []).add(attachmentInfoFromRow(row));
  }
  return result;
}

/// Compact grid of attachment thumbnails/file chips with optional remove
/// buttons and full-screen image preview.
class AttachmentStrip extends ConsumerWidget {
  final List<AttachmentInfo> attachments;
  final bool compact;
  final ValueChanged<AttachmentInfo>? onRemove;

  const AttachmentStrip({
    super.key,
    required this.attachments,
    this.compact = false,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (attachments.isEmpty) return const SizedBox.shrink();
    final store = ref.watch(attachmentStoreProvider);
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final attachment in attachments)
          _AttachmentTile(
            attachment: attachment,
            store: store,
            compact: compact,
            onRemove: onRemove == null ? null : () => onRemove!(attachment),
          ),
      ],
    );
  }
}

class _AttachmentTile extends StatelessWidget {
  final AttachmentInfo attachment;
  final AttachmentStore store;
  final bool compact;
  final VoidCallback? onRemove;

  const _AttachmentTile({
    required this.attachment,
    required this.store,
    required this.compact,
    this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.hum;
    final size = compact ? 52.0 : 68.0;
    if (attachment.isImage) {
      final file = store.fileFor(attachment.relativePath);
      return SizedBox(
        width: size,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            GestureDetector(
              onTap: () => showAttachmentViewer(context, store, attachment),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  file,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  cacheWidth: (size * 3).round(),
                  errorBuilder: (_, _, _) => Container(
                    width: size,
                    height: size,
                    color: palette.paper2,
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: palette.muted,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
            if (onRemove != null)
              Positioned(
                top: -6,
                right: -6,
                child: _RemoveButton(onTap: onRemove!),
              ),
          ],
        ),
      );
    }
    return InkWell(
      onTap: () => showAttachmentViewer(context, store, attachment),
      borderRadius: BorderRadius.circular(10),
      child: Container(
        constraints: BoxConstraints(maxWidth: compact ? 170 : 220),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: palette.paper2,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              size: 18,
              color: palette.ink2,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    attachment.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: palette.ink,
                    ),
                  ),
                  Text(
                    formatFileSize(attachment.sizeBytes),
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
            if (onRemove != null) ...[
              const SizedBox(width: 4),
              _RemoveButton(onTap: onRemove!),
            ],
          ],
        ),
      ),
    );
  }
}

class _RemoveButton extends StatelessWidget {
  final VoidCallback onTap;

  const _RemoveButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 20,
        height: 20,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: palette.ink, shape: BoxShape.circle),
        child: Icon(Icons.close_rounded, size: 13, color: palette.paper),
      ),
    );
  }
}

Future<void> showAttachmentViewer(
  BuildContext context,
  AttachmentStore store,
  AttachmentInfo attachment,
) async {
  if (!attachment.isImage) {
    final s = context.s;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(attachment.fileName),
        content: Row(
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              size: 22,
              color: dialogContext.hum.ink2,
            ),
            const SizedBox(width: 10),
            Text(
              formatFileSize(attachment.sizeBytes),
              style: Theme.of(dialogContext).textTheme.bodyMedium,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(s.close),
          ),
        ],
      ),
    );
    return;
  }
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          _ImageAttachmentPage(store: store, attachment: attachment),
    ),
  );
}

class _ImageAttachmentPage extends StatelessWidget {
  final AttachmentStore store;
  final AttachmentInfo attachment;

  const _ImageAttachmentPage({required this.store, required this.attachment});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    final file = store.fileFor(attachment.relativePath);
    return Scaffold(
      backgroundColor: palette.ink,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: context.s.close,
                    icon: const Icon(Icons.close_rounded),
                    color: palette.paper,
                  ),
                  Expanded(
                    child: Text(
                      attachment.fileName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Chillax',
                        color: palette.paper,
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Text(
                      formatFileSize(attachment.sizeBytes),
                      style: TextStyle(
                        fontFamily: 'Chillax',
                        color: palette.paper2,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 5,
                child: Center(
                  child: Image.file(
                    file,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => Icon(
                      Icons.broken_image_outlined,
                      color: palette.paper2,
                      size: 56,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
