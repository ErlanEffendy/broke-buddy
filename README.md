# Broke Buddy

A local-first expense app for people who think in quick, chat-style notes.

Broke Buddy replaces messy monthly notes with **periodic expense groups**, optional per-period budgets, a **deterministic chat-style parser**, a regular form, a flexible date-range summary, and a simple per-person debt ledger. Everything is stored on-device in SQLite. There is no account, no analytics, no LLM, and no network dependency.

## What is in the app

- **Chat capture** — type expenses like `25rb food lunch`; every line is parsed into an editable draft card and nothing saves until you confirm.
  - **Date separators** group messages by day: `Today` / `Hari ini`, `Yesterday` / `Kemarin`, then the full localized date (`21 December 2026` / `21 Desember 2026`).
  - **Windowed feed** loads the latest 50 messages first; older messages load in batches from the top so long histories stay smooth.
  - **Attachments** — the paperclip (or the entry form) attaches photos or files to expenses. Images are auto-oriented, resized to max 1600px and re-encoded as JPEG off the UI isolate, with file-size reporting and thumbnail/full-screen previews. Non-image files are copied as-is (up to 10 MB; up to 3 attachments per entry).
- **Format sheet (i button)** — shows the supported grammar, amount/date formats, real examples generated from your groups, and aliases.
- **Form capture** — the exact-date path with native keypad amount input, group picker, date picker, note, type selector, attachments, and “Save & add another”.
- **Expense groups** — each group has its own schedule and identity:
  - **Repeat monthly** — pick one cycle start date and the end date is derived automatically as the day before the next monthly occurrence (so 1 Dec gives 1–31 Dec, and 25 Nov gives 25 Nov–24 Dec). Dates 29–31 follow the end of shorter months. New monthly periods copy the previous period's budget. The cycle can be changed later from the period sheet or group detail: an empty first period is re-dated immediately, while groups with history keep existing periods unchanged and insert a transition period before the new cycle starts. Starter groups and new-group defaults use cycle day **25**; existing untouched day-1 starter groups migrate once to the 25th cycle safely.
  - **One-time only** — explicit start and end dates (for trips, projects, events). You can add more non-overlapping periods to the same group later.
  - **SVG icon + color** — choose from 25 bundled stroke-style SVG icons in the group form; the paper-stock color is still a separate picker. Groups without an icon keep the letter tile.
- **Optional budgets** — set a budget on any group period, or leave it without one. Past periods keep their own budget snapshot. No rollover in v1.
- **Expense-linked debts** — an expense can be marked as a debt in two directions: **I owe** someone or **owed to me**. The expense still counts once in expenses and group budgets, while a linked debt entry appears on the Debts page. Expense rows in Group detail and Summary show live status pills — Unpaid, Partly paid with the remaining amount, or Paid — as payments are recorded. Payments are allocated oldest-first (FIFO) per person + direction. On the edit form, an unpaid linked expense syncs its debt entry; once payments exist, the debt link, person, amount, and date lock until those payments are removed.
- **Summary** — arbitrary date range with presets, all-time, or a custom range; income, expenses, **gross flow** (Arus kotor — only the unpaid portion of debt-linked expenses is excluded, so partial/full payments count in), net flow, spending by group, entries (sortable newest/oldest/largest), and current debt totals. Filters live behind the tune icon in a top-down panel and persist across restarts until changed or reset.
- **Debts** — the main Debts page always shows **active debts only**. Filters behind the tune icon persist across restarts: date range (Today, 7 days, 30 days, This month, Last month, All time, Custom), direction (All / I owe / Owed to me), and sort (largest/smallest balance, newest/oldest activity, name A–Z). Date ranges use **as-of-end balances**: a debt is active when its outstanding balance at the range's end date is above zero. A **History** button in the header opens the complete debt history: active and settled accounts, status filters (All / Active / Paid), direction filters, account/transaction counts, and every borrow/repay/lend/collect transaction with notes and linked-expense origins. Tapping an account in History opens its full all-time detail and actions.
- **Appearance** — Settings > Appearance offers four curated Hum palettes (Hum Pear, Harbor Sky, Matcha Oat, Clay Paper), each defining paper, card, ink, field, link/focus, and semantic success/warning/danger colours with contrast-checked roles. Interface scale supports an automatic default based on the phone's shortest logical side (`0.90` compact below 340dp, `0.95` up to 359dp, `1.00` for 360–429dp, `1.05` up to 599dp, `1.08` above) or manual 85%–120% presets/slider. Scaling zooms the whole interface, not just fonts, while preserving system text scaling, safe areas, and keyboard insets. Both settings apply live and persist across restarts and JSON backups.
- **Chat aliases** — a central Settings > Chat aliases screen edits extra chat names for every group and every person/debt. People aliases are shared across all debt commands (`pinjam`, `bayar utang`, `utang`, `piutang`, `terima`) and linked-debt expenses, and can also be edited directly from the debt detail sheet. Aliases are normalized, unique per namespace (groups vs people), can be multi-word, and never rewrite existing history. Canonical names always keep working; built-in command words remain fixed. The Format sheet lists people and aliases the chat understands.
- **Daily safe-to-spend** — a deterministic daily allowance built from the remaining budget of every active budgeted group, divided by the inclusive days left in that group's current period and rounded down per group. It appears as a compact strip in Chat, on group cards and detail, in Summary, and on the Android widget; tapping any summary opens the per-group breakdown. Overspent groups contribute zero and unbudgeted groups are excluded.
- **Recurring transactions & bill reminders** — create monthly or weekly rules for plain expenses or income. Choose auto-post or review-first: auto rules post an entry dated on the due date and append a `Recurring` receipt to Chat; review rules create a Confirm/Skip card in Chat. Missed dues are caught up idempotently when the app, the widget, or the period check runs, and already-posted entries stay untouched when a rule is edited. Auto-posting is catch-up based, not a background daemon. Rules support an optional end date, pause/resume, and bill reminders with 0/1/3/7-day lead times.
- **Templates & quick repeat** — save an expense or income as a template from the entry form or the template manager in Chat. Templates appear as one-tap chips with Undo; pin up to two templates for the Android widget. Up to two pinned templates sync to the widget and fill type, group, amount, and note before Catat. `Ulangi` on Group detail rows reopens the entry form prefilled for today.
- **Calculator & split expressions** — amounts in Chat and form fields accept deterministic arithmetic with `+`, `-`, `*`/`×`, `/`/`÷` and optional `x`, standard precedence, exact rational intermediates, and half-up rounding once at the end. Examples: `25rb + 10rb food lunch` becomes Rp35.000, `90rb / 3 food lunch` becomes Rp30.000, and `+50rb + 25rb bonus` is income of Rp75.000. Division by zero, negative/zero results, and malformed expressions are rejected. `/` divides the recorded amount; it does not create multiple entries.
- **Savings goals / sinking funds** — track goals with an optional target date, icon, and paper-stock color. Add or withdraw funds (withdrawals cannot exceed the saved balance), see progress, remaining amount, contribution history, and a suggested monthly set-aside based on the target date. Goals are separate from expense envelopes: contributions are transfers and never change expenses, income, budgets, gross/net flow, or safe-to-spend.
- **Undo delete & Trash** — deleting an entry shows an Undo snackbar; deleted entries stay in Settings > Trash for 30 days with Restore and Delete forever (plus Empty trash). Restoring revalidates the group and period; linked-debt expense openings are snapshotted and recreated on restore. Permanently purged entries keep their `Dihapus` / `Deleted` receipt state via a tombstone in the receipt payload. Attachments stay available until permanent deletion.
- **Debt due dates, quick settle & net-debt trend** — debts can have an optional due date, installment amount, and reminder lead time, shown as overdue/today/upcoming badges. Quick settle (`Bayar sisa` / `Terima sisa`) from debt detail, Chat receipts, or linked-debt status settles the remaining balance and records a receipt. For installment plans the due date advances after a full installment or a payment on/after the due date. Summary includes a six-month owed vs receivable net-debt trend with a breakdown sheet.
- **Insights, forecasts & recaps** — current periods show elapsed-pace burn forecasts with projected spend and projected run-out date. Weekly recaps cover the previous Monday–Sunday and are available from Summary, a Monday Chat banner (dismissible for that week), and the weekly reminder notification. Per-group completed-period recaps compare against the previous period with budget adherence, biggest expense, and no-spend days. Recap sheets can share a Hum-styled PNG card.
- **Optional local reminders** — off by default and Android-first. Settings lets you enable notifications (requesting Android 13+ notification permission only on opt-in), choose a bill/debt reminder time, enable a daily check-in reminder that skips today when you have already logged a transaction, and enable a weekly recap reminder on your chosen day and time. Notifications are scheduled locally with inexact alarms, rescheduled after reboot, and localize their copy to Indonesian or English. Tapping a reminder opens Chat, the weekly recap sheet, or Debts.
- **Deleted chat receipts** — soft-deleting an entry marks its chat receipt row with `Dihapus` / `Deleted` (muted strikethrough amount) live; legacy receipts fall back to matching by chat message + snapshot fields. Receipts also show `Widget` and `Recurring` badges and a quick-settle action for live linked debts.
- **Android home-screen widget** — resizable quick-add widget with a single cycling Expense/Income button, `◀ group ▶` selector for active groups, safe-to-spend line, up to two pinned template buttons, pending amount display, `+1k` / `+5k` / `+10k` / `+50k` buttons, Reset, and Catat. Saves through the same `LedgerService` rules via a cached headless Flutter engine, processes due recurring rules first, appends a receipt card to Chat automatically, and shows a `Widget` badge on receipts, Group detail entries, and Summary entries. Safe-to-spend is refreshed after a widget save and hidden when its date is stale. The app syncs active groups, labels, safe-to-spend, and pinned templates over a method channel; open the app once after installing so the widget has groups to choose from.
- **Bilingual UI** — Bahasa Indonesia and English, following the device or overridden in Settings. Parser commands/aliases accept both languages. New features use typed feature string classes with Indonesian and English implementations.
- **Backup** — share a JSON backup (full restore; format v6, accepts v2/v3/v4/v5 backups too), share CSV entries, or restore from a JSON file. v6 adds person aliases; appearance settings travel in the existing settings list. Backups also include templates, recurring rules and occurrences, savings goals and contributions, trash snapshots, and debt plan fields. Attachments are embedded as base64 in JSON backups so restores stay complete. Files are generated on-device and only leave through the OS sheet you choose.
- **Design** — Hallmark redesign in the **Hum** theme: pear-yellow field figures, cream grained paper, torn sheet edges and tape, card-stock controls that press down, blue links, mint growth, a custom cut-paper character logo, and Chillax type throughout. The logo appears in the Chat header, Settings, Android launcher/adaptive icons, Windows app icon, the Android launch screen, and the in-app splash with the **Broke Buddy** wordmark.

### Visual system (Hallmark · Hum)

- **Tokens:** `lib/ui/hum_palette.dart` defines the runtime `HumPalette` `ThemeExtension` and four palettes; `lib/ui/hum_tokens.dart` keeps the fixed group paper-stock data. Screens resolve colors through `context.hum`, never raw literals or static color classes.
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
25rb + 10rb food lunch         → Rp35.000 expense
90rb / 3 food lunch            → Rp30.000 split
```

Other supported lines:

```text
+500rb monthly allowance       → income
+50rb + 25rb bonus             → income expression Rp75.000
pinjam cici 25rb + 5rb         → I owe Cici Rp30.000
bayar utang cici 100rb         → repay Cici Rp100,000
utang cici 90rb / 3 food lunch → Food expense Rp30.000 + I owe Cici
piutang cici 50rb food lunch   → Food expense Rp50,000 + Cici owes me
terima cici 50rb               → Cici repays me Rp50,000
```

English keywords `owe`, `owed`, `collect`, `borrow`, and `repay` work too.

Rules:

- Optional date prefix only at the start of the line: `hari ini`, `kemarin`, `besok`, `today`, `yesterday`, `tomorrow`, `5/12`, `5 dec`, `2026-12-05`.
- Amounts: `25k`, `25rb`, `25ribu`, `25.000`, `Rp 25.000`, `1,5jt`, `1,5juta`, `25 rb` (space allowed). Expressions use `+`, `-`, `*`/`×`, `/`/`÷`, and optional standalone `x` (operators may be spaced or compact), with multiplication/division before addition/subtraction, no parentheses. Entry form, template, recurring, goal, debt, budget, and quick-settle amount fields accept the same expressions; the entry and template/recurring fields show a live result.
- A leading `+` still marks income; after that, the rest can be an expression (`+50rb + 25rb bonus`). A standalone `-` or `+` after an amount followed by text stays in the note (for example `25rb food - promo`).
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
- `share_plus`, `file_picker`, `path_provider` for export/restore and attachments
- `flutter_svg` for bundled group icons; `image` for pure-Dart attachment compression
- `flutter_local_notifications`, `timezone`, and `flutter_timezone` for opt-in local reminders
- `uuid` for stable IDs
- Bundled **Chillax** typeface (Fontshare, free license) under `assets/fonts/`

The parser, amount-expression evaluator, period/recurrence math, debt-plan math, insights/recap calculations, and reminder planner are pure Dart with unit tests. Core ledger writes go through `LedgerService`; feature services (`RecurringService`, `TemplateService`, `SavingsService`, `DebtPlanService`) and `ReminderCoordinator` compose over the same database and validation rules.

## Project layout

```text
lib/
  main.dart                 app bootstrap, DB seeding, widget background entrypoint
  app.dart                  MaterialApp, theme, locale override, widget sync bridge
  core/                     date keys, money/date formatters
  data/
    database.dart           Drift tables + queries, schema v6 (+ database.g.dart)
    ledger_service.dart     seeding, periods, validation, trash/restore, backup
    recurring_service.dart  recurring rule CRUD + idempotent due processing
    template_service.dart   entry templates + one-tap/widget saving
    savings_service.dart    savings goals + contributions
    debt_plan_service.dart  debt due plans + quick settle
    reminder_settings.dart  reminder keys + tolerant settings model
    notification_gateway.dart platform notification boundary + Android implementation
    reminder_coordinator.dart reconcile settings/data with scheduled reminders
    attachment_store.dart   local attachments directory helper
    attachment_processor.dart pick + compress (isolate) + copy attachments
    widget_bridge.dart      syncs groups, labels, safe-to-spend, pinned templates
  domain/
    models.dart             entry drafts, attachments, validation issues, receipts
    parser.dart             deterministic chat grammar with expressions
    amount_expression.dart  tokenizer + exact rational evaluator
    chat_payload.dart       chat draft/receipt/error JSON payloads
    recurring_payload.dart  recurring due card payloads
    period_math.dart        monthly cycle, range and overlap helpers
    recurrence_math.dart    monthly/weekly recurrence + month clamping
    debt_plan_math.dart     debt due status + installment due-date advancement
    insights.dart           safe-to-spend, forecasts, recaps, goals, net-debt trend
    appearance.dart         palette ids, tolerant appearance config, auto/manual scale math
    reminder_plan.dart      pure notification planning + stable ids
    group_icons.dart        bundled SVG group icon catalog
    filter_state.dart       persisted Summary/Debts filter models + JSON
  l10n/strings.dart         core Indonesian + English strings (+ per-feature string classes)
  state/providers.dart      Riverpod providers
  ui/
    hum_palette.dart        runtime HumPalette ThemeExtension + four curated palettes
    hum_tokens.dart         fixed group paper-stock choices and helpers
    ui_scale.dart           whole-interface virtual viewport + FittedBox zoom
    hum.dart                grain, torn edges, tape, pressable card stock, pills
    theme.dart              Material theme built from the active HumPalette + Chillax
    widgets.dart            header, cards, group marks, date buttons, sheets
    appearance_controls.dart palette picker cards + scale controls
    chat_aliases_screen.dart chat alias manager for groups + people
    alias_editor_sheet.dart shared group/person alias editor + chips
    debt_history_screen.dart all debt accounts + transactions incl. settled
    amount_field.dart       expression-capable amount input + live preview
    template_widgets.dart   template chips, picker, manager + editor
    recurring_widgets.dart  recurring due card, manager + rule editor
    insights_widgets.dart   safe-to-spend, forecasts, recaps, net-debt cards
    recap_share_card.dart   shareable recap paper card
    goals_widgets.dart      goals section, summary, detail + forms
    debt_plan_widgets.dart  due badge, plan editor + quick settle sheet
    trash_screen.dart       Trash list, restore, delete forever, empty
    filter_panel.dart       shared top-down filter panel + date range presets
    attachment_view.dart    attachment thumbnails/chips + image preview page
    splash_screen.dart      branded splash with logo + Broke Buddy wordmark
    widget_sync.dart        pushes groups, safe-to-spend, pinned templates
    expense_debt.dart       live linked-debt status pills and lookup helpers
    ...                     screens and feature sheets
android/app/src/main/kotlin/.../
  BrokeBuddyWidgetProvider.kt  RemoteViews widget state + button handlers
  WidgetSaveEngine.kt          cached headless Flutter engine for widget saves
  MainActivity.kt              Flutter activity + widget sync method channel
assets/
  branding/app_logo.png     cropped cut-paper logo used in-app and for icons
  icons/groups/*.svg        bundled group icon set
  fonts/                    Chillax-Medium.ttf, Chillax-Semibold.ttf
  broke-buddy-logo.png      original source logo artwork
test/
  parser_test.dart          chat grammar, expressions, debt commands
  amount_expression_test.dart calculator tokenizer, precedence, rounding, limits
  recurrence_math_test.dart month-end/weekly recurrence behavior
  insights_test.dart        safe-to-spend, forecasts, recaps, goals, net debt
  reminder_plan_test.dart   reminder triggers, ids, localized copy
  reminder_coordinator_test.dart settings, scheduling, skip-today, resync
  appearance_test.dart      appearance config, scale tiers, palette definitions
  ui_scale_test.dart        virtual viewport scaling geometry + hit testing
  palette_contrast_test.dart WCAG contrast checks for every palette
  person_alias_test.dart    person/group aliases, resolution across chat commands
  schema_backup_v5_test.dart v4→v6 migration, backup v2–v6 compatibility
  trash_test.dart           undo/restore, linked-debt snapshots, purge, tombstones
  savings_service_test.dart goals, contributions, validation
  debt_plan_service_test.dart due math, plan editing, quick settle
  template_service_test.dart templates, pin limits, one-tap/widget saving
  recurring_service_test.dart rules, catch-up, review confirm/skip, pause
  ledger_service_test.dart  periods, budgets, debts, attachments, backup, CSV
  attachment_processor_test.dart image resize/JPEG compression checks
  widget_sync_payload_test.dart widget safe-to-spend/template payloads
  feature_*_test.dart       end-to-end UI flows for each new feature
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

The Windows preview uses a phone-sized window and is intended only for fast UI iteration; local reminders are Android-first and are a safe no-op elsewhere. The Android manifest requests `POST_NOTIFICATIONS` (asked only when you opt in to reminders) and `RECEIVE_BOOT_COMPLETED` (to restore scheduled reminders after reboot); reminders use inexact alarms, so no exact-alarm permission is requested. The main manifest does not request internet access; debug builds include Flutter's normal debug tooling permissions.

## Data, privacy, and limits

- Database file: the app support directory on the device (`broke_buddy.sqlite`).
- No cloud sync, login, bank integration, OCR, or AI/LLM support.
- Groups with entries are archived instead of deleted; periods with entries cannot be deleted; ledger entries are soft-deleted and kept in Trash for 30 days before automatic permanent removal.
- JSON backup is the complete restore format (groups, periods, entries, people, person aliases, debts, chat history, settings including appearance, templates, recurring rules/occurrences, savings goals/contributions, trash snapshots). CSV exports income/expense entries only. Backups from v2–v5 restore into schema v6 with empty defaults for new collections.
- The native Android widget keeps its compact fixed Hum look; app palette and UI scale apply to the in-app interface, sheets, dialogs, and generated recap images, not the launcher widget. Built-in chat command keywords and date/amount grammar remain fixed; aliases cover group and person names.
- Amounts are stored as integer rupiah; no decimals or multi-currency. Expression division evaluates with exact fractions and rounds half-up once to whole rupiah.
- Budgets are evaluated per group period, not prorated across arbitrary report ranges. Safe-to-spend rounds down each group's daily allowance; forecast and recap math is deterministic and local.
- Recurring auto-post is catch-up based on app launch/resume, widget save, and period checks; there is no always-on background posting service. Scheduled reminders still fire while the app is closed.
- Savings goal contributions are transfers and are excluded from expense, income, budget, gross/net, and safe-to-spend totals.
- The Android widget and local notifications need a manual device smoke test (widget template/safe refresh, permission prompt, due reminders, tap routing); automated tests cover their planning, payloads, and UI flows.
- iOS is not generated yet because this machine is Windows; the Flutter code is platform-neutral but plugins need an iOS build on macOS.
- Chat understanding is intentionally a documented grammar, not free-form prose. Use the **(i) Typing format** sheet inside the app as the source of truth.
