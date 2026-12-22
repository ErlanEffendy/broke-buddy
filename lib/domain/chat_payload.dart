import 'dart:convert';

import 'models.dart';

class ChatDraftPayload {
  final List<EntryDraft> drafts;
  final List<ParseFailure> errors;

  const ChatDraftPayload({required this.drafts, this.errors = const []});

  Map<String, dynamic> toJson() => {
        'drafts': drafts.map((d) => d.toJson()).toList(),
        'errors': errors.map((e) => e.toJson()).toList(),
      };

  String encode() => jsonEncode(toJson());

  static ChatDraftPayload decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const ChatDraftPayload(drafts: []);
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return const ChatDraftPayload(drafts: []);
      final drafts = <EntryDraft>[];
      final errors = <ParseFailure>[];
      final rawDrafts = map['drafts'];
      if (rawDrafts is List) {
        for (final item in rawDrafts) {
          if (item is Map) {
            drafts.add(EntryDraft.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      final rawErrors = map['errors'];
      if (rawErrors is List) {
        for (final item in rawErrors) {
          if (item is Map) {
            errors.add(ParseFailure.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      return ChatDraftPayload(drafts: drafts, errors: errors);
    } catch (_) {
      return const ChatDraftPayload(drafts: []);
    }
  }
}

class ChatReceiptPayload {
  final List<ReceiptItem> items;
  final List<ParseFailure> errors;

  const ChatReceiptPayload({required this.items, this.errors = const []});

  Map<String, dynamic> toJson() => {
        'items': items.map((i) => i.toJson()).toList(),
        'errors': errors.map((e) => e.toJson()).toList(),
      };

  String encode() => jsonEncode(toJson());

  static ChatReceiptPayload decode(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const ChatReceiptPayload(items: []);
    }
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return const ChatReceiptPayload(items: []);
      final items = <ReceiptItem>[];
      final errors = <ParseFailure>[];
      final rawItems = map['items'];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map) {
            items.add(ReceiptItem.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      final rawErrors = map['errors'];
      if (rawErrors is List) {
        for (final item in rawErrors) {
          if (item is Map) {
            errors.add(ParseFailure.fromJson(Map<String, dynamic>.from(item)));
          }
        }
      }
      return ChatReceiptPayload(items: items, errors: errors);
    } catch (_) {
      return const ChatReceiptPayload(items: []);
    }
  }
}

class ParseErrorPayload {
  final List<ParseFailure> errors;
  const ParseErrorPayload(this.errors);

  String encode() => jsonEncode({
        'errors': errors.map((e) => e.toJson()).toList(),
      });

  static ParseErrorPayload decode(String? raw) {
    if (raw == null || raw.isEmpty) return const ParseErrorPayload([]);
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return const ParseErrorPayload([]);
      final rawErrors = map['errors'];
      if (rawErrors is! List) return const ParseErrorPayload([]);
      return ParseErrorPayload([
        for (final item in rawErrors)
          if (item is Map)
            ParseFailure.fromJson(Map<String, dynamic>.from(item)),
      ]);
    } catch (_) {
      return const ParseErrorPayload([]);
    }
  }
}
