import 'package:flutter/material.dart';
import '../theme/app_theme.dart';
import 'deck_list_screen.dart';
import 'settings_screen.dart';
import 'stats_screen.dart';

/// The app's three top-level places, switched from the bottom bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

const _kRailWidth = 104.0;

const _destinations = [
  (icon: Icons.style_outlined, selectedIcon: Icons.style, label: 'Decks'),
  (icon: Icons.bar_chart_rounded, selectedIcon: Icons.bar_chart_rounded, label: 'Stats'),
  (icon: Icons.settings_outlined, selectedIcon: Icons.settings, label: 'Settings'),
];

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _select(int index) => setState(() => _index = index);

  @override
  Widget build(BuildContext context) {
    // Only the open tab is built, so each one shows fresh numbers.
    final page = switch (_index) {
      1 => const StatsScreen(),
      2 => const SettingsScreen(),
      _ => const DeckListScreen(),
    };

    return PopScope(
      // Android's back button returns to the decks before leaving the app.
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _select(0);
      },
      child: isWide(context) ? _buildWithRail(page) : _buildWithBottomBar(page),
    );
  }

  Widget _buildWithBottomBar(Widget page) {
    return Scaffold(
      body: page,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: [
          for (final d in _destinations)
            NavigationDestination(
              icon: Icon(d.icon),
              selectedIcon: Icon(d.selectedIcon),
              label: d.label,
            ),
        ],
      ),
    );
  }

  /// Tablets get the menu down the side, leaving the full height for content.
  Widget _buildWithRail(Widget page) {
    final media = MediaQuery.of(context);
    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: _kRailWidth,
            child: NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _select,
              labelType: NavigationRailLabelType.all,
              groupAlignment: -0.9,
              scrollable: true,
              destinations: [
                for (final d in _destinations)
                  NavigationRailDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: Text(d.label),
                    padding: const EdgeInsets.symmetric(vertical: 4),
                  ),
              ],
            ),
          ),
          Expanded(
            // The page sizes itself from the space it really has.
            child: MediaQuery(
              data: media.copyWith(size: Size(media.size.width - _kRailWidth, media.size.height)),
              child: page,
            ),
          ),
        ],
      ),
    );
  }
}
