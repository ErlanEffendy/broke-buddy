import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/database.dart';
import '../data/ledger_service.dart';
import '../domain/chat_payload.dart';
import '../domain/models.dart';
import '../domain/parser.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'chat_cards.dart';
import 'entry_form_sheet.dart';
import 'format_sheet.dart';
import 'group_helpers.dart';
import 'hum.dart';
import 'settings_screen.dart';
import 'theme.dart';
import 'widgets.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  bool _sending = false;
  int _lastCount = 0;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    if (!_scrollController.hasClients) return;
    _scrollController.animateTo(
      _scrollController.position.maxScrollExtent,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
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

  Future<void> _openForm() async {
    var keepGoing = true;
    while (keepGoing && mounted) {
      final result = await showEntryFormSheet(
        context,
        allowAddAnother: true,
      );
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
    final messagesAsync = ref.watch(chatMessagesProvider);
    final messages = messagesAsync.valueOrNull ?? const <ChatMessage>[];
    final groups = ref.watch(groupsProvider).valueOrNull ?? const <ExpenseGroup>[];
    final aliases =
        ref.watch(groupAliasesProvider).valueOrNull ?? const <GroupAlias>[];

    if (messages.isNotEmpty && messages.length != _lastCount) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToBottom());
    }
    _lastCount = messages.length;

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

    return Scaffold(
      body: Column(
        children: [
          AppScreenHeader(
            title: 'Broke Buddy',
            subtitle: s.chatSubtitle,
            leading: const BrandMark(),
            actions: [
              CircleIconButton(
                icon: Icons.settings_outlined,
                tooltip: s.settingsTitle,
                onTap: _openSettings,
              ),
            ],
          ),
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
                    : ListView.separated(
                        controller: _scrollController,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        itemCount: messages.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, index) => _MessageView(
                          message: messages[index],
                          onShowFormat: _openFormat,
                        ),
                      ),
          ),
          _Composer(
            controller: _controller,
            focusNode: _focusNode,
            sending: _sending,
            onSend: _send,
            onOpenForm: _openForm,
            onOpenFormat: _openFormat,
          ),
        ],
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

class _MessageView extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback onShowFormat;

  const _MessageView({required this.message, required this.onShowFormat});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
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
          payload: ChatDraftPayload.decode(message.payload),
          onShowFormat: onShowFormat,
        );
      case chatKindReceipt:
        return ReceiptBatchCard(
          key: ValueKey(message.id),
          payload: ChatReceiptPayload.decode(message.payload),
          onShowFormat: onShowFormat,
        );
      case chatKindParseError:
        return ParseErrorView(
          key: ValueKey(message.id),
          title: s.chatErrorTitle,
          errors: ParseErrorPayload.decode(message.payload).errors,
          onShowFormat: onShowFormat,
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

  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.sending,
    required this.onSend,
    required this.onOpenForm,
    required this.onOpenFormat,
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
