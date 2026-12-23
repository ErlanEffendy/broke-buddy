import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/models.dart';
import '../domain/parser.dart';
import '../l10n/strings.dart';
import '../l10n/strings_aliases.dart';
import 'hum.dart';
import 'theme.dart';
import 'widgets.dart';

/// Deterministic order for initial aliases in the editor. Longest aliases come
/// first so a pre-filled multi-alias list stays stable regardless of stream
/// tie-breaking on identical timestamps.
List<String> aliasesForEditor(Iterable<String> aliases) {
  final list = aliases.where((alias) => alias.trim().isNotEmpty).toList();
  list.sort((a, b) {
    final byLength = b.length.compareTo(a.length);
    return byLength != 0 ? byLength : a.compareTo(b);
  });
  return list;
}

/// Small card-stock label for an alias term.
class AliasChip extends StatelessWidget {
  final String label;
  final bool highlighted;

  const AliasChip({super.key, required this.label, this.highlighted = false});

  @override
  Widget build(BuildContext context) {
    final palette = context.hum;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: highlighted ? palette.pear : palette.paper2,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
          color: palette.ink,
        ),
      ),
    );
  }
}

/// Opens the shared chat-alias editor for a group or person.
///
/// The editor parses comma/newline/semicolon-separated text and invokes
/// [onSave]. Service errors are shown inline while the sheet stays open; on
/// success the sheet pops with `true`.
Future<bool?> showAliasEditorSheet(
  BuildContext context, {
  required String title,
  String? subtitle,
  required List<String> initialAliases,
  required String hint,
  required Future<void> Function(List<String> aliases) onSave,
}) {
  return showAppSheet<bool>(
    context: context,
    builder: (_) => _AliasEditorSheet(
      title: title,
      subtitle: subtitle,
      initialAliases: initialAliases,
      hint: hint,
      onSave: onSave,
    ),
  );
}

class _AliasEditorSheet extends ConsumerStatefulWidget {
  final String title;
  final String? subtitle;
  final List<String> initialAliases;
  final String hint;
  final Future<void> Function(List<String> aliases) onSave;

  const _AliasEditorSheet({
    required this.title,
    required this.subtitle,
    required this.initialAliases,
    required this.hint,
    required this.onSave,
  });

  @override
  ConsumerState<_AliasEditorSheet> createState() => _AliasEditorSheetState();
}

class _AliasEditorSheetState extends ConsumerState<_AliasEditorSheet> {
  late final TextEditingController _controller;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialAliases.join(', '));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  List<String> _parsedAliases() {
    return _controller.text
        .split(RegExp(r'[,\n;]'))
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
  }

  List<String> _previewAliases() {
    final seen = <String>{};
    final result = <String>[];
    for (final raw in _controller.text.split(RegExp(r'[,\n;]'))) {
      final normalized = normalizeAlias(raw);
      if (normalized.isEmpty) continue;
      if (seen.add(normalized)) result.add(normalized);
    }
    return result;
  }

  Future<void> _save() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSave(_parsedAliases());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on LedgerException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.alS.aliasError(error.code, error.detail);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = context.alS.aliasError('unknown', null);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final alS = context.alS;
    final palette = context.hum;
    final theme = Theme.of(context);
    final preview = _previewAliases();

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: widget.title, subtitle: widget.subtitle),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    alS.editorLabel,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: 14,
                      color: palette.ink2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('alias_editor_field'),
                    controller: _controller,
                    enabled: !_busy,
                    minLines: 2,
                    maxLines: 3,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      hintText: widget.hint,
                      helperText: alS.editorHelper,
                      helperMaxLines: 3,
                    ),
                    onChanged: (_) {
                      setState(() {
                        if (_error != null) _error = null;
                      });
                    },
                  ),
                  if (preview.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      alS.editorPreviewLabel,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: palette.muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final alias in preview) AliasChip(label: alias),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(13),
                      decoration: BoxDecoration(
                        color: palette.dangerSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 18,
                            color: palette.danger,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: palette.danger,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: HumPressButton(
                          key: const Key('alias_editor_cancel'),
                          kind: HumButtonKind.secondary,
                          label: s.cancel,
                          onPressed: _busy
                              ? null
                              : () => Navigator.of(context).pop(false),
                          expand: true,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: HumPressButton(
                          key: const Key('alias_editor_save'),
                          label: s.save,
                          icon: Icons.check_rounded,
                          loading: _busy,
                          onPressed: _busy ? null : _save,
                          expand: true,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
