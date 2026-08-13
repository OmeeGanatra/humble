import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/push.dart';
import '../../core/theme.dart';
import '../../data/repos.dart';
import '../deck/deck_screen.dart';
import '../matches/matches_screen.dart';
import '../profile/settings_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // Asked here rather than at first launch: by the time someone reaches
    // the deck they have consented and written a profile, so the prompt
    // arrives when "tell me when we match" actually means something.
    PushRepo.register();
  }

  @override
  Widget build(BuildContext context) {
    final openMatches =
        ref
            .watch(matchesProvider)
            .valueOrNull
            ?.where((m) => m.open && !m.expired)
            .length ??
        0;
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          for (final (i, page) in const [
            DeckScreen(),
            MatchesScreen(),
            SettingsScreen(),
          ].indexed)
            TickerMode(enabled: i == _index, child: page),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        indicatorColor: H.accentSoft,
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.style_outlined),
            selectedIcon: Icon(Icons.style, color: H.accent),
            label: 'Deck',
          ),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: openMatches > 0,
              label: Text('$openMatches'),
              child: const Icon(Icons.favorite_outline),
            ),
            selectedIcon: const Icon(Icons.favorite, color: H.accent),
            label: 'Matches',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: H.accent),
            label: 'You',
          ),
        ],
      ),
    );
  }
}
