import 'package:flutter/widgets.dart';

/// Localized copy for chat aliases management (groups and people/debts).
///
/// Kept in a separate file so alias surfaces can add copy without touching the
/// shared [AppStrings] contract.
class AliasStrings {
  final bool isId;

  const AliasStrings(this.isId);

  // Chat aliases screen
  String get title => isId ? 'Alias chat' : 'Chat aliases';
  String get subtitle => isId
      ? 'Nama lain untuk grup dan orang di Chat.'
      : 'Other names for groups and people in Chat.';
  String get intro => isId
      ? 'Alias membantu Chat mengenali nama lain untuk grup dan orang/utang. Nama asli tetap bisa dipakai.'
      : 'Aliases let Chat understand other names for groups and people/debts. Original names stay valid.';
  String get groupsSection => isId ? 'Grup' : 'Groups';
  String get groupsEmpty => isId ? 'Belum ada grup.' : 'No groups yet.';
  String get peopleSection => isId ? 'Orang & utang' : 'People & debts';
  String get peopleEmpty => isId
      ? 'Orang muncul setelah kamu mencatat utang atau menandai pengeluaran sebagai utang.'
      : 'People appear after you record a debt or mark an expense as a debt.';
  String get nameOnly => isId ? 'Hanya nama' : 'Name only';
  String get editAction => isId ? 'Atur alias' : 'Edit aliases';
  String get editTooltip => isId ? 'Atur alias' : 'Edit aliases';

  // Alias editor sheet
  String get groupEditorSubtitle =>
      isId ? 'Alias chat untuk grup ini' : 'Chat aliases for this group';
  String get personEditorSubtitle =>
      isId ? 'Alias chat untuk orang ini' : 'Chat aliases for this person';
  String get editorLabel => isId ? 'Alias' : 'Aliases';
  String get editorHelper => isId
      ? 'Nama asli selalu bisa dipakai di Chat. Pisahkan alias dengan koma, baris baru, atau titik koma; alias beberapa kata diperbolehkan.'
      : 'The original name always works in Chat. Separate aliases with commas, new lines or semicolons; multi-word aliases are allowed.';
  String get editorPreviewLabel =>
      isId ? 'Pratinjau di Chat' : 'Preview in Chat';
  String get groupHint =>
      isId ? 'cth. makan, food, nasi' : 'e.g. makan, food, lunch';
  String get personHint => isId ? 'cth. budi, bud' : 'e.g. budi, bud';

  // Format sheet people aliases section
  String get formatPeopleTitle =>
      isId ? 'Nama orang untuk utang' : 'People names for debts';
  String get formatPeopleHint => isId
      ? 'Pakai nama atau alias ini di perintah pinjam, utang, bayar utang, atau terima.'
      : 'Use these names or aliases with pinjam, utang, bayar utang, or terima.';
  String get formatPeopleEmpty => isId
      ? 'Belum ada orang. Catat utang untuk menambah nama.'
      : 'No people yet. Record a debt to add a name.';
  String get formatPersonNameOnly =>
      isId ? 'Hanya nama asli' : 'Original name only';

  /// Maps service alias errors to user-facing copy.
  String aliasError(String code, String? detail) => switch (code) {
        'aliasConflict' => isId
            ? 'Kata "${detail ?? ''}" sudah dipakai grup atau orang lain. Pilih alias lain.'
            : '"${detail ?? ''}" is already used by another group or person. Pick another alias.',
        'aliasTooLong' => isId
            ? 'Alias terlalu panjang. Maksimal 60 karakter.'
            : 'Alias is too long. Max 60 characters.',
        'personNotFound' =>
          isId ? 'Orang tidak ditemukan.' : 'Person not found.',
        'groupNotFound' => isId ? 'Grup tidak ditemukan.' : 'Group not found.',
        'nameRequired' => isId ? 'Nama wajib diisi.' : 'Name is required.',
        'invalidDraft' => isId
            ? 'Data belum lengkap. Periksa kembali.'
            : 'Some data is missing. Please check again.',
        _ => isId
            ? 'Terjadi kesalahan. Coba lagi.'
            : 'Something went wrong. Please try again.',
      };
}

extension AliasStringsContext on BuildContext {
  AliasStrings get alS =>
      AliasStrings(Localizations.localeOf(this).languageCode == 'id');
}
