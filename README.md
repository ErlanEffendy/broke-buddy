# Broke Buddy

A local-first expense app for people who think in quick, chat-style notes.

Broke Buddy replaces messy monthly notes with **periodic expense groups**, optional per-period budgets, a **deterministic chat-style parser**, a regular form, a flexible date-range summary, and a simple per-person debt ledger. Everything is stored on-device in SQLite. There is no account, no analytics, no LLM, and no network dependency.

## What is in the app

- **Chat capture** — type expenses like `25rb food lunch`; every line is parsed into an editable draft card and nothing saves until you confirm.
- **Format sheet (i button)** — shows the supported grammar, amount/date formats, real examples generated from your groups, and aliases.
- **Form capture** — the exact-date path with native keypad amount input, group picker, date picker, note, type selector, and “Save & add another”.
- **Expense groups** — each group has its own schedule:
  - **Repeat monthly** — pick one cycle start date and the end date is derived automatically as the day before the next monthly occurrence (so 1 Dec gives 1–31 Dec, and 25 Nov gives 25 Nov–24 Dec). Dates 29–31 follow the end of shorter months. New monthly periods copy the previous period's budget. The cycle can be changed later from the period sheet or group detail: an empty first period is re-dated immediately, while groups with history keep existing periods unchanged and insert a transition period before the new cycle starts.
  - **One-time only** — explicit start and end dates (for trips, projects, events). You can add more non-overlapping periods to the same group later.
- **Optional budgets** — set a budget on any group period, or leave it without one. Past periods keep their own budget snapshot. No rollover in v1.
- **Expense-linked debts** — an expense can be marked as a debt in two directions: **I owe** someone or **owed to me**. The expense still counts once in expenses and group budgets, while a linked debt entry appears on the Debts page. Expense rows in Group detail and Summary show live status pills — Unpaid, Partly paid with the remaining amount, or Paid — as payments are recorded. Payments are allocated oldest-first (FIFO) per person + direction. On the edit form, an unpaid linked expense syncs its debt entry; once payments exist, the debt link, person, amount, and date lock until those payments are removed.
- **Summary** — arbitrary date range with presets or a custom range; income, expenses, net flow, spending by group, entries, and current debt totals.
- **Debts** — track money you owe and money owed to you per person, partial repayments, and history with safe deletion rules. The Debts page can be filtered by direction (All / I owe / Owed to me) and status (Active / Paid / All); settled debts stay viewable with a Paid pill and their full history.
- **Bilingual UI** — Bahasa Indonesia and English, following the device or overridden in Settings. Parser commands/aliases accept both languages.
- **Backup** — share a JSON backup (full restore; format v3, accepts v2 backups too), share CSV entries, or restore from a JSON file. Files are generated on-device and only leave through the OS share sheet you choose.
- **Design** — Hallmark redesign in the **Hum** theme: pear-yellow field figures, cream grained paper, torn sheet edges and tape, card-stock controls that press down, blue links, mint growth, a custom cut-paper character logo, and Chillax type throughout. The logo appears in the Chat header, Settings, Android launcher/adaptive icons, Windows app icon, the Android launch screen, and the in-app splash with the **Broke Buddy** wordmark.

### Visual system (Hallmark · Hum)

- **Tokens:** `lib/ui/hum_tokens.dart` (paper, card, ink, rule, edge, fringe, pear, pearDeep, blue, coral, mint, mintSoft, sand, sugar, danger, amber). No screen declares a raw colour.
- **Type:** bundled `Chillax` Medium (500) and SemiBold (600) in `assets/fonts/` via Fontshare; labels are sentence case and untracked, code snippets alone use monospace.
- **Surfaces:** `lib/ui/hum.dart` supplies the grained backdrop, torn-edge clipper, taped sheets, card-stock pressable buttons, selected ink pills, and the paper-group list. Sheets open as torn-top paper; chat receipts end in torn-bottom paper.
- **Icons:** no emoji in the UI. Groups and people are letter tiles in Hum paper stocks; empty states are typographic paper slips. The database `emoji` column remains only so older backups still restore; stored colours map onto Hum paper stocks.

## Chat grammar (no LLM)

```text
[optional date] <amount> <group name or alias> [description]
```

Expense examples:

```text
25rb food lunch
kemarin 500rb kos
1,5jt holiday tickets
5/12 75k packet
```

Other supported lines:

```text
+500rb monthly allowance       → income
pinjam cici 200rb              → I owe Cici Rp200,000
bayar utang cici 100rb         → repay Cici Rp100,000
utang cici 50rb food lunch     → Food expense Rp50,000 + I owe Cici
piutang cici 50rb food lunch   → Food expense Rp50,000 + Cici owes me
terima cici 50rb               → Cici repays me Rp50,000
```

English keywords `owe`, `owed`, `collect`, `borrow`, and `repay` work too.

Rules:

- Optional date prefix only at the start of the line: `hari ini`, `kemarin`, `besok`, `today`, `yesterday`, `tomorrow`, `5/12`, `5 dec`, `2026-12-05`.
- Amounts: `25k`, `25rb`, `25ribu`, `25.000`, `Rp 25.000`, `1,5jt`, `1,5juta`, `25 rb` (space allowed).
- One line = one record. Multi-line messages become a batch of draft cards; bad lines are reported without discarding good ones.
- A missing group keeps the amount and shows a group picker. Ambiguous input is rejected with an explanation, never guessed.
- Borrowing money and spending it are two lines:

  ```text
  pinjam cici 200rb
  200rb food
  ```

## Tech stack

- Flutter 3.41.5 / Dart 3.11.3 (stable)
- `flutter_riverpod` 2.6.1 for state
- `drift` 2.33.0 + SQLite for the local database and reactive streams
- `intl` + Flutter localizations for formatting and Material widgets
- `share_plus`, `file_picker`, `path_provider` for export/restore
- `uuid` for stable IDs
- Bundled **Chillax** typeface (Fontshare, free license) under `assets/fonts/`

The parser (`lib/domain/parser.dart`), period math, and debt math are pure Dart with unit tests. All writes go through `LedgerService` (`lib/data/ledger_service.dart`).

## Project layout

```text
lib/
  main.dart                 app bootstrap, DB seeding, locale data
  app.dart                  MaterialApp, theme, locale override
  core/                     date keys, money/date formatters
  data/
    database.dart           Drift tables + queries (+ database.g.dart)
    ledger_service.dart     seeding, periods, validation, savings, backup
  domain/
    models.dart             entry drafts, validation issues, receipts
    parser.dart             deterministic chat grammar
    chat_payload.dart       chat draft/receipt/error JSON payloads
    period_math.dart        monthly cycle, range and overlap helpers
  l10n/strings.dart         typed Indonesian + English strings
  state/providers.dart      Riverpod providers
  ui/
    hum_tokens.dart         Hum palette, Hallmark stamp and paper stocks
    hum.dart                grain, torn edges, tape, pressable card stock, pills
    theme.dart              Material theme built from Hum tokens + Chillax
    widgets.dart            header, cards, group monogram marks, Date buttons, sheets
    splash_screen.dart      branded splash with logo + Broke Buddy wordmark
    expense_debt.dart       live linked-debt status pills and lookup helpers
    ...                     screens and feature sheets
assets/
  branding/app_logo.png     cropped cut-paper logo used in-app and for icons
  fonts/                    Chillax-Medium.ttf, Chillax-Semibold.ttf
  broke-buddy-logo.png      original source logo artwork
test/
  parser_test.dart          parser grammar and formats
  ledger_service_test.dart  periods, budgets, debts, backup, CSV
  widget_test.dart          end-to-end UI flows at a 390x844 viewport
```

Design notes and the Hallmark pre-flight/log live in `.hallmark/`.

## Running

```bash
flutter pub get
dart run build_runner build   # only needed after changing Drift tables
flutter test
flutter run -d windows        # fast desktop preview, phone-sized window
```

Android (the production target):

```bash
flutter doctor --android-licenses   # one-time on this machine
flutter devices                     # connect a phone with USB debugging, or start an emulator
flutter build apk --release         # signed with the template debug key for personal sideloading
flutter build apk --debug           # debug APK if needed
```

The release APK is written to `build/app/outputs/flutter-apk/`. The template signs release builds with the debug keystore so the APK can be sideloaded onto a personal phone. For Play Store distribution, configure a proper upload keystore and signing config in `android/app/build.gradle.kts`.

The Windows preview uses a phone-sized window and is intended only for fast UI iteration. The release Android app needs no runtime permissions and its main manifest does not request internet access; debug builds include Flutter's normal debug tooling permissions.

## Data, privacy, and limits

- Database file: the app support directory on the device (`broke_buddy.sqlite`).
- No cloud sync, login, bank integration, OCR, or AI/LLM support.
- Groups with entries are archived instead of deleted; periods with entries cannot be deleted; ledger entries are soft-deleted.
- JSON backup is the complete restore format (groups, periods, entries, people, debts, chat history, settings). CSV exports income/expense entries only.
- Amounts are stored as integer rupiah; no decimals or multi-currency.
- Budgets are evaluated per group period, not prorated across arbitrary report ranges.
- iOS is not generated yet because this machine is Windows; the Flutter code is platform-neutral but plugins need an iOS build on macOS.
- Chat understanding is intentionally a documented grammar, not free-form prose. Use the **(i) Typing format** sheet inside the app as the source of truth.
