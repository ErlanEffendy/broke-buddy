import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/strings.dart';
import '../state/providers.dart';
import 'chat_screen.dart';
import 'debts_screen.dart';
import 'groups_screen.dart';
import 'hum.dart';
import 'summary_screen.dart';
import 'theme.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;

  static const List<Widget> _screens = [
    ChatScreen(),
    GroupsScreen(),
    SummaryScreen(),
    DebtsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref
          .read(ledgerServiceProvider)
          .ensureMonthlyPeriods()
          .catchError((_) {});
    });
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
