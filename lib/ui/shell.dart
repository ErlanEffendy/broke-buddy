import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/recurring_service.dart';
import '../l10n/strings.dart';
import '../state/providers.dart';
import 'chat_screen.dart';
import 'debts_screen.dart';
import 'groups_screen.dart';
import 'hum.dart';
import 'insights_widgets.dart';
import 'summary_screen.dart';
import 'theme.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  StreamSubscription<String>? _payloadSubscription;
  bool _handlingPayload = false;

  static const List<Widget> _screens = [
    ChatScreen(),
    GroupsScreen(),
    SummaryScreen(),
    DebtsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    final coordinator = ref.read(reminderCoordinatorProvider);
    _payloadSubscription = coordinator.payloads.listen(_handlePayload);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      ref
          .read(ledgerServiceProvider)
          .ensureMonthlyPeriods()
          .catchError((_) {});
      try {
        final payload = await coordinator.takeLaunchPayload();
        if (payload != null && payload.isNotEmpty && mounted) {
          await _handlePayload(payload);
        }
      } catch (_) {
        // Launch payloads are best-effort; the shell still opens normally.
      }
    });
  }

  @override
  void dispose() {
    _payloadSubscription?.cancel();
    super.dispose();
  }

  Future<void> _handlePayload(String payload) async {
    if (_handlingPayload || !mounted) return;
    _handlingPayload = true;
    try {
      try {
        await RecurringService(
          ref.read(databaseProvider),
          ref.read(ledgerServiceProvider),
        ).processDue();
      } catch (_) {
        // Notification taps still navigate if due processing fails.
      }
      if (!mounted) return;
      if (payload == 'chat' || payload.startsWith('recurring:')) {
        setState(() => _index = 0);
      } else if (payload == 'weekly_recap') {
        setState(() => _index = 2);
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          try {
            await showWeeklyRecapSheet(context);
          } catch (_) {
            // The recap sheet is optional; stay on Summary if it fails.
          }
        });
      } else if (payload.startsWith('debt:')) {
        setState(() => _index = 3);
      }
    } finally {
      _handlingPayload = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return Scaffold(
      body: IndexedStack(index: _index, children: _screens),
      bottomNavigationBar: TornPaper(
        tornTop: true,
        amplitude: 4,
        tooth: 12,
        seed: 11,
        color: AppColors.card,
        shadow: false,
        child: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (index) {
            setState(() => _index = index);
            if (index == 1) {
              ref
                  .read(ledgerServiceProvider)
                  .ensureMonthlyPeriods()
                  .catchError((_) {});
            }
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.chat_bubble_outline_rounded),
              selectedIcon: const Icon(Icons.chat_bubble_rounded),
              label: s.navChat,
            ),
            NavigationDestination(
              icon: const Icon(Icons.grid_view_outlined),
              selectedIcon: const Icon(Icons.grid_view_rounded),
              label: s.navGroups,
            ),
            NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights_rounded),
              label: s.navSummary,
            ),
            NavigationDestination(
              icon: const Icon(Icons.handshake_outlined),
              selectedIcon: const Icon(Icons.handshake_rounded),
              label: s.navDebts,
            ),
          ],
        ),
      ),
    );
  }
}
