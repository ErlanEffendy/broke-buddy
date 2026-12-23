import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/date_keys.dart';
import '../core/formatters.dart';
import '../data/attachment_processor.dart';
import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../domain/recurring_payload.dart';
import '../l10n/strings.dart';
import '../l10n/strings_templates.dart';
import '../state/providers.dart';
import 'chat_cards.dart';
import 'entry_form_sheet.dart';
import 'expense_debt.dart';
import 'format_sheet.dart';
import 'group_helpers.dart';
import 'hum.dart';
import 'insights_widgets.dart';
import 'recurring_widgets.dart';
import 'settings_screen.dart';
import 'template_widgets.dart';
import 'theme.dart';
import 'widgets.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  static const int _pageSize = 50;

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  bool _sending = false;
  int _window = _pageSize;
  List<ChatMessage> _lastMessages = const [];
  String? _lastNewestId;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    // The chat list is reversed, so offset 0 is the newest message.
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _loadEarlier() {
    setState(() => _window += _pageSize);
  }

  Future<void> _send() async {
    final raw = _controller.text.trim();
    if (raw.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      final service = ref.read(ledgerServiceProvider);
      await service.appendUserMessage(raw);
      _controller.clear();

      final List<ExpenseGroup> groups = ref.read(groupsProvider).valueOrNull ??
          await ref.read(groupsProvider.future) ??
          const [];
      final List<GroupAlias> aliases =
          ref.read(groupAliasesProvider).valueOrNull ??
              await ref.read(groupAliasesProvider.future) ??
              const [];

      final outcomes = parseChatMessage(
        raw,
        today: service.now,
        groups: parserGroupsFrom(groups, aliases),
      );
      final drafts = <EntryDraft>[];
      final errors = <ParseFailure>[];
      for (final outcome in outcomes) {
        if (outcome is ParsedLine) {
          drafts.add(outcome.draft);
        } else if (outcome is FailedLine) {
          errors.add(outcome.failure);
        }
      }

      if (drafts.isNotEmpty) {
        await service.appendBuddyMessage(
          kind: chatKindDraft,
          payload: ChatDraftPayload(drafts: drafts, errors: errors).encode(),
        );
      } else if (errors.isNotEmpty) {
        await service.appendBuddyMessage(
          kind: chatKindParseError,
          payload: ParseErrorPayload(errors).encode(),
        );
      }
      _focusNode.requestFocus();
    } catch (_) {
      if (mounted) {
        showAppSnack(context, context.s.chatSendFailed);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _openForm({
    List<AttachmentInfo> attachments = const [],
  }) async {
    var keepGoing = true;
    var pendingAttachments = attachments;
    while (keepGoing && mounted) {
      final result = await showEntryFormSheet(
        context,
        initialAttachments: pendingAttachments,
        allowAddAnother: true,
      );
      pendingAttachments = const [];
      if (result?.draft == null) break;
      try {
        await ref.read(ledgerServiceProvider).saveDrafts([result!.draft!]);
        if (!mounted) break;
        showAppSnack(context, context.s.chatReceiptSaved);
      } on LedgerException catch (error) {
        if (mounted) {
          showAppSnack(
            context,
            context.s.ledgerError(error.code, error.detail),
          );
        }
        break;
      } catch (_) {
        if (mounted) showAppSnack(context, context.s.genericError);
        break;
      }
      keepGoing = result.addAnother;
    }
  }

  Future<void> _openAttachmentFlow() async {
    final s = context.s;
    final imageOnly = await showAppSheet<bool>(
      context: context,
      builder: (sheetContext) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: s.formAttachmentsLabel),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                HumPressButton(
                  key: const Key('attach_photo_option'),
                  kind: HumButtonKind.secondary,
                  label: s.formAttachmentAddPhoto,
                  icon: Icons.photo_camera_outlined,
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                  expand: true,
                ),
                const SizedBox(height: 10),
                HumPressButton(
                  key: const Key('attach_file_option'),
                  kind: HumButtonKind.secondary,
                  label: s.formAttachmentAddFile,
                  icon: Icons.attach_file_rounded,
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                  expand: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (imageOnly == null || !mounted) return;
    try {
      final picked = await pickAttachment(
        ref.read(attachmentStoreProvider),
        imageOnly: imageOnly,
      );
      if (picked == null || !mounted) return;
      await _openForm(attachments: [picked]);
    } on LedgerException catch (error) {
      if (mounted) {
        showAppSnack(context, s.ledgerError(error.code, error.detail));
      }
    } catch (_) {
      if (mounted) showAppSnack(context, s.genericError);
    }
  }

  Future<void> _openFormat() async {
    final List<ExpenseGroup> groups = ref.read(groupsProvider).valueOrNull ??
        await ref.read(groupsProvider.future) ??
        const [];
    final List<GroupAlias> aliases =
        ref.read(groupAliasesProvider).valueOrNull ??
            await ref.read(groupAliasesProvider.future) ??
            const [];
    if (!mounted) return;
    await showFormatSheet(
      context,
      groups: groups,
      aliases: aliases,
      onInsert: (text) {
        _controller.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        _focusNode.requestFocus();
      },
    );
  }

  void _fillComposer(String text) {
    _controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focusNode.requestFocus();
  }

  void _openSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final locale = context.localeCode;
    final messagesAsync = ref.watch(chatMessagesProvider(_window));
    final messages = messagesAsync.valueOrNull ?? _lastMessages;
    if (messagesAsync.hasValue) {
      _lastMessages = messagesAsync.value!;
    }
    final groups = ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final aliases =
        ref.watch(groupAliasesProvider).valueOrNull ?? const <GroupAlias>[];
    final debtStatuses = watchExpenseDebtStatuses(ref);
    final allLedgerEntries =
        ref.watch(allLedgerEntriesProvider).valueOrNull ?? const <LedgerEntry>[];
    final deletedEntries = [
      for (final entry in allLedgerEntries)
        if (entry.deletedAt != null) entry,
    ];
    final deletedEntryIds = {for (final entry in deletedEntries) entry.id};

    if (messages.isNotEmpty && messages.last.id != _lastNewestId) {
      _lastNewestId = messages.last.id;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }

    final activeGroups =
        groups.where((g) => g.archivedAt == null).toList()
          ..sort((a, b) => b.sortOrder.compareTo(a.sortOrder));
    final firstGroup = activeGroups.isEmpty ? null : activeGroups.first;
    final examples = <String>[
      if (firstGroup != null)
        s.chatExampleExpense(chatTermForGroup(firstGroup, aliases)),
      s.chatExampleIncome,
      s.chatExampleBorrow,
    ];

    final today = dateOnly(ref.read(ledgerServiceProvider).now);
    final todayKey = dateKey(today);
    final yesterdayKey = dateKey(addDays(today, -1));
    final rows = <_ChatRow>[];
    String? lastDay;
    for (final message in messages) {
      final day = dateKey(message.createdAt);
      if (day != lastDay) {
        lastDay = day;
        final label = day == todayKey
            ? s.chatToday
            : day == yesterdayKey
                ? s.chatYesterday
                : formatDateLong(day, locale);
        rows.add(_DateRow(label));
      }
      rows.add(_MessageRow(message));
    }
    final displayRows = rows.reversed.toList(growable: true);
    if (messages.length >= _window) {
      displayRows.add(const _LoadEarlierRow());
    }

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: 'Broke Buddy',
            subtitle: s.chatSubtitle,
            leading: const BrandMark(),
            actions: [
              CircleIconButton(
                key: const Key('chat_recurring_button'),
                icon: Icons.event_repeat_rounded,
                tooltip: context.tS.recurringManagerTooltip,
                onTap: () => showRecurringManagerSheet(context),
              ),
              CircleIconButton(
                icon: Icons.settings_outlined,
                tooltip: s.settingsTitle,
                onTap: _openSettings,
              ),
            ],
          ),
          const SafeToSpendStrip(),
          const WeeklyRecapBanner(),
          Expanded(
            child: messagesAsync.isLoading && messages.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : messages.isEmpty
                    ? _ChatEmptyState(
                        title: s.chatEmptyTitle,
                        body: s.chatEmptyBody,
                        examplesTitle: s.chatExamplesTitle,
                        examples: examples,
                        onExampleTap: _fillComposer,
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        reverse: true,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: displayRows.length,
                        itemBuilder: (context, index) {
                          final row = displayRows[index];
                          return switch (row) {
                            _DateRow(:final label) =>
                              _DateSeparator(label: label),
                            _LoadEarlierRow() => _LoadEarlierButton(
                                onTap: _loadEarlier,
                              ),
                            _MessageRow(:final message) => Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: _MessageView(
                                  message: message,
                                  onShowFormat: _openFormat,
                                  debtStatuses: debtStatuses,
                                  deletedEntryIds: deletedEntryIds,
                                  deletedEntries: deletedEntries,
                                ),
                              ),
                          };
                        },
                      ),
          ),
          const TemplateChipsRow(),
          _Composer(
            controller: _controller,
            focusNode: _focusNode,
            sending: _sending,
            onSend: _send,
            onOpenForm: _openForm,
            onOpenFormat: _openFormat,
            onAttach: _openAttachmentFlow,
          ),
        ],
      ),
    );
  }
}

sealed class _ChatRow {
  const _ChatRow();
}

class _DateRow extends _ChatRow {
  final String label;
  const _DateRow(this.label);
}

class _MessageRow extends _ChatRow {
  final ChatMessage message;
  const _MessageRow(this.message);
}

class _LoadEarlierRow extends _ChatRow {
  const _LoadEarlierRow();
}

class _DateSeparator extends StatelessWidget {
  final String label;
  const _DateSeparator({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: AppColors.paper2,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.ink2,
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadEarlierButton extends StatelessWidget {
  final VoidCallback onTap;
  const _LoadEarlierButton({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Center(
        child: HumPressButton(
          key: const Key('chat_load_earlier'),
          kind: HumButtonKind.secondary,
          label: s.chatLoadEarlier,
          icon: Icons.history_rounded,
          onPressed: onTap,
        ),
      ),
    );
  }
}

class _ChatEmptyState extends StatelessWidget {
  final String title;
  final String body;
  final String examplesTitle;
  final List<String> examples;
  final ValueChanged<String> onExampleTap;

  const _ChatEmptyState({
    required this.title,
    required this.body,
    required this.examplesTitle,
    required this.examples,
    required this.onExampleTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: HumEmptyArt(glyph: 'Rp', field: AppColors.pear),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 8),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: Text(
                body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.muted,
                  height: 1.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Padding(
            padding: const EdgeInsets.only(left: 2, bottom: 8),
            child: Text(examplesTitle, style: theme.textTheme.titleSmall),
          ),
          for (final example in examples) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: HumPressable(
                onTap: () => onExampleTap(example),
                fill: AppColors.card,
                edgeColor: AppColors.edge,
                borderRadius: BorderRadius.circular(14),
                edgeHeight: 3,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        example,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: AppColors.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.north_west_rounded,
                        size: 17, color: AppColors.muted),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1.5),
                child: Icon(Icons.info_outline_rounded,
                    size: 15, color: AppColors.muted),
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  s.formatTapToUse,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MessageView extends StatefulWidget {
  final ChatMessage message;
  final VoidCallback onShowFormat;
  final Map<String, ExpenseDebtStatus> debtStatuses;
  final Set<String> deletedEntryIds;
  final List<LedgerEntry> deletedEntries;

  const _MessageView({
    required this.message,
    required this.onShowFormat,
    this.debtStatuses = const {},
    this.deletedEntryIds = const {},
    this.deletedEntries = const [],
  });

  @override
  State<_MessageView> createState() => _MessageViewState();
}

class _MessageViewState extends State<_MessageView> {
  Object? _decoded;
  String? _decodedPayload;
  String? _decodedKind;

  T _decodedPayloadAs<T>(T Function() decode) {
    final message = widget.message;
    if (_decodedPayload != message.payload || _decodedKind != message.kind) {
      _decoded = decode();
      _decodedPayload = message.payload;
      _decodedKind = message.kind;
    }
    return _decoded as T;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final message = widget.message;
    if (message.role == chatRoleUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: MediaQuery.sizeOf(context).width * 0.82,
          ),
          child: PaperSurface(
            color: AppColors.ink,
            seed: 17,
            grain: 0.8,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(18),
              topRight: Radius.circular(18),
              bottomLeft: Radius.circular(18),
              bottomRight: Radius.circular(6),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
              child: Text(
                message.body,
                style: const TextStyle(
                  color: AppColors.paper,
                  fontSize: 15.5,
                  height: 1.4,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      );
    }

    switch (message.kind) {
      case chatKindDraft:
        return DraftBatchCard(
          key: ValueKey(message.id),
          message: message,
          payload: _decodedPayloadAs(
            () => ChatDraftPayload.decode(message.payload),
          ),
          onShowFormat: widget.onShowFormat,
        );
      case chatKindReceipt:
        return ReceiptBatchCard(
          key: ValueKey(message.id),
          messageId: message.id,
          payload: _decodedPayloadAs(
            () => ChatReceiptPayload.decode(message.payload),
          ),
          onShowFormat: widget.onShowFormat,
          debtStatuses: widget.debtStatuses,
          deletedEntryIds: widget.deletedEntryIds,
          deletedEntries: widget.deletedEntries,
        );
      case chatKindParseError:
        return ParseErrorView(
          key: ValueKey(message.id),
          title: s.chatErrorTitle,
          errors: _decodedPayloadAs(
            () => ParseErrorPayload.decode(message.payload),
          ).errors,
          onShowFormat: widget.onShowFormat,
        );
      case chatKindRecurringDue:
        return RecurringDueCard(
          key: ValueKey(message.id),
          message: message,
        );
      default:
        return Align(
          alignment: Alignment.centerLeft,
          child: BuddyTextBubble(text: message.body),
        );
    }
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onOpenForm;
  final VoidCallback onOpenFormat;
  final VoidCallback onAttach;

  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
    required this.onOpenForm,
    required this.onOpenFormat,
    required this.onAttach,
  });

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.paper,
        border: Border(top: BorderSide(color: AppColors.rule)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  _ComposerAction(
                    key: const Key('chat_form_button'),
                    icon: Icons.list_alt_rounded,
                    label: s.chatFormButton,
                    onTap: onOpenForm,
                  ),
                  const Spacer(),
                  _ComposerAction(
                    key: const Key('chat_format_button'),
                    icon: Icons.info_outline_rounded,
                    label: s.chatFormatTooltip,
                    onTap: onOpenFormat,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  HumPressable(
                    key: const Key('chat_attach_button'),
                    onTap: onAttach,
                    fill: AppColors.card,
                    edgeColor: AppColors.edge,
                    borderRadius: BorderRadius.circular(14),
                    edgeHeight: 3,
                    grain: 0.5,
                    padding: EdgeInsets.zero,
                    semanticLabel: s.chatAttachTooltip,
                    child: const SizedBox(
                      width: 44,
                      height: 48,
                      child: Center(
                        child: Icon(
                          Icons.attach_file_rounded,
                          color: AppColors.ink2,
                          size: 21,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      key: const Key('chat_input'),
                      controller: controller,
                      focusNode: focusNode,
                      minLines: 1,
                      maxLines: 4,
                      textCapitalization: TextCapitalization.sentences,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(
                        fontFamily: 'Chillax',
                        fontSize: 15.5,
                        height: 1.35,
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink,
                      ),
                      decoration: InputDecoration(
                        hintText: s.chatInputHint,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 13,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (context, value, _) {
                      final canSend = value.text.trim().isNotEmpty && !sending;
                      return HumPressable(
                        key: const Key('chat_send'),
                        onTap: canSend ? onSend : null,
                        fill: AppColors.pear,
                        edgeColor: AppColors.pearDeep,
                        borderRadius: BorderRadius.circular(16),
                        edgeHeight: 4,
                        grain: 1,
                        padding: EdgeInsets.zero,
                        semanticLabel: s.chatSendTooltip,
                        child: SizedBox(
                          width: 48,
                          height: 48,
                          child: Center(
                            child: sending
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.ink,
                                    ),
                                  )
                                : const Icon(
                                    Icons.arrow_upward_rounded,
                                    color: AppColors.ink,
                                    size: 22,
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ComposerAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ComposerAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return HumPressable(
      onTap: onTap,
      fill: AppColors.card,
      edgeColor: AppColors.edge,
      borderRadius: BorderRadius.circular(12),
      edgeHeight: 3,
      grain: 0.5,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.ink2),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Chillax',
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.ink2,
            ),
          ),
        ],
      ),
    );
  }
}
