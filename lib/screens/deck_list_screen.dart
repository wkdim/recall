import 'package:flutter/material.dart' hide Card;
import 'package:provider/provider.dart';
import '../collections/smart_collections.dart';
import '../database/database.dart';
import '../gamification/daily_goal.dart';
import '../gamification/xp_tracker.dart';
import '../health/deck_health.dart';
import '../onboarding/onboarding_prefs.dart';
import '../streak/streak_tracker.dart';
import '../theme/app_theme.dart';
import 'edit_deck_screen.dart';
import 'study_screen.dart';

/// "Due Today" is deliberately left out here - the Focus Mode card above
/// already covers it, and repeating it as a collection chip would be
/// redundant rather than useful.
const _kCollectionTypes = [
  SmartCollectionType.forgotten,
  SmartCollectionType.difficult,
  SmartCollectionType.recentlyAdded,
  SmartCollectionType.mature,
];

class DeckListScreen extends StatefulWidget {
  const DeckListScreen({super.key});

  @override
  State<DeckListScreen> createState() => _DeckListScreenState();
}

class _DeckListScreenState extends State<DeckListScreen> {
  final _onboardingPrefs = OnboardingPrefs();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeShowOnboarding());
  }

  Future<void> _maybeShowOnboarding() async {
    if (await _onboardingPrefs.hasSeenOnboarding()) return;
    if (!mounted) return;
    await _onboardingPrefs.markSeen();
    if (!mounted) return;

    final colorScheme = Theme.of(context).colorScheme;
    await showModalBottomSheet(
      context: context,
      isDismissible: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome to Recall',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 16),
              _OnboardingTip(
                icon: Icons.bolt,
                text: 'Tap Start on the home card to review everything due, across every deck.',
              ),
              const SizedBox(height: 12),
              _OnboardingTip(
                icon: Icons.touch_app_outlined,
                text: 'Tap a deck to study just that one.',
              ),
              const SizedBox(height: 12),
              _OnboardingTip(
                icon: Icons.more_horiz,
                text: 'Tap the three dots on a deck to edit or delete it.',
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Got it'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<(int, int)> _loadDailyGoalProgress() async {
    final tracker = DailyGoalTracker();
    final goal = await tracker.getGoal();
    final count = await tracker.todayCount();
    return (goal, count);
  }

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<AppDatabase>(context);
    final margin = pageMargin(context, maxWidth: 1040);

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Decks'),
        titleSpacing: margin,
      ),
      // One scroll view for the whole page, so the decks are never squeezed
      // out by the cards above them on a small phone or with large text.
      body: StreamBuilder<List<Card>>(
        stream: db.select(db.cards).watch(),
        builder: (context, cardSnap) {
          final allCards = cardSnap.data ?? [];
          return StreamBuilder<List<Deck>>(
            stream: db.select(db.decks).watch(),
            builder: (context, deckSnap) {
              // Still loading: don't flash "No decks yet".
              if (!deckSnap.hasData) return const SizedBox.shrink();
              final decks = deckSnap.data!;
              return CustomScrollView(
                slivers: [
                  if (allCards.isNotEmpty) ...[
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(margin, 8, margin, 0),
                      sliver: SliverToBoxAdapter(child: _buildFocusCard(allCards)),
                    ),
                    SliverToBoxAdapter(child: _buildSmartCollections(allCards, margin)),
                  ],
                  if (decks.isEmpty)
                    SliverFillRemaining(hasScrollBody: false, child: _buildNoDecks())
                  else
                    SliverPadding(
                      // The bottom gap lets the last deck scroll clear of the button.
                      padding: EdgeInsets.fromLTRB(margin, 20, margin, 96),
                      sliver: SliverGrid.builder(
                        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: MediaQuery.textScalerOf(context).scale(isWide(context) ? 260 : 230),
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          mainAxisExtent: 40 + MediaQuery.textScalerOf(context).scale(132),
                        ),
                        itemCount: decks.length,
                        itemBuilder: (context, index) {
                          final deck = decks[index];
                          return _DeckTile(
                            deck: deck,
                            cards: allCards.where((c) => c.deckId == deck.id).toList(),
                            onOpen: () => Navigator.push(
                              context,
                              MaterialPageRoute(builder: (_) => StudyScreen(deck: deck)),
                            ),
                            onMenu: () => _showDeckMenu(context, db, deck),
                          );
                        },
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
      // With large text the full button would cover the cards behind it.
      floatingActionButton: MediaQuery.textScalerOf(context).scale(10) > 13
          ? FloatingActionButton(
              onPressed: _newDeck,
              tooltip: 'New Deck',
              child: const Icon(Icons.add),
            )
          : FloatingActionButton.extended(
              onPressed: _newDeck,
              icon: const Icon(Icons.add),
              label: const Text('New Deck'),
            ),
    );
  }

  void _newDeck() => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const EditDeckScreen()),
      );

  Widget _buildNoDecks() {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 32, 32, 96),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: context.appColors.accent,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Icon(Icons.style, size: 48, color: context.appColors.onAccent),
          ),
          const SizedBox(height: 24),
          Text(
            'No decks yet',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Make a deck for a subject, then add the questions you want to remember.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, height: 1.4, color: colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  /// Focus Mode: one glanceable card, one button, no deck to pick first.
  Widget _buildFocusCard(List<Card> allCards) {
    final colors = context.appColors;
    final due = allCards.where((c) => !c.nextReview.isAfter(DateTime.now())).length;
    final isDone = due == 0;
    final minutes = (due * 15 / 60).ceil().clamp(1, 999);

    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 14,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              _greeting(),
              style: TextStyle(fontSize: 14, color: colors.heroForegroundMuted),
            ),
            FutureBuilder<int>(
              future: StreakTracker().currentStreak(),
              builder: (context, streakSnap) {
                final streak = streakSnap.data ?? 0;
                if (streak <= 0) return const SizedBox.shrink();
                return Semantics(
                  label: '$streak day study streak',
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.local_fire_department, size: 18, color: colors.accent),
                      const SizedBox(width: 3),
                      Text(
                        '$streak day${streak == 1 ? '' : 's'}',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: colors.accent,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
            FutureBuilder<int>(
              future: XpTracker().totalXp(),
              builder: (context, xpSnap) {
                final level = levelForXp(xpSnap.data ?? 0);
                return Semantics(
                  label: 'Level $level',
                  child: Text(
                    'Lv. $level',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: colors.heroForeground,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          isDone ? 'All caught up' : '$due card${due == 1 ? '' : 's'} due',
          style: TextStyle(
            fontSize: 40,
            height: 1.1,
            fontWeight: FontWeight.w800,
            letterSpacing: -1.2,
            color: colors.heroForeground,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          isDone
              ? 'Come back tomorrow for more'
              : 'About $minutes minute${minutes == 1 ? '' : 's'}',
          style: TextStyle(fontSize: 15, color: colors.heroForegroundMuted),
        ),
      ],
    );
    final action = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<(int, int)>(
          future: _loadDailyGoalProgress(),
          builder: (context, goalSnap) {
            final (goal, count) = goalSnap.data ?? (kDefaultDailyGoal, 0);
            final fraction = goal == 0 ? 0.0 : (count / goal).clamp(0.0, 1.0);
            return Semantics(
              label: '$count of $goal cards toward today\'s goal',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: fraction,
                    minHeight: 8,
                    borderRadius: BorderRadius.circular(4),
                    backgroundColor: colors.heroTrack,
                    color: colors.accent,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '$count / $goal today\'s goal',
                    style: TextStyle(fontSize: 13, color: colors.heroForegroundMuted),
                  ),
                ],
              ),
            );
          },
        ),
        if (!isDone) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: colors.onAccent,
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const StudyScreen()),
              ),
              child: const Text('Start'),
            ),
          ),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(isWide(context) ? 32 : 24),
      decoration: BoxDecoration(
        color: colors.heroBackground,
        borderRadius: BorderRadius.circular(32),
      ),
      child: isWide(context)
          ? Row(
              spacing: 32,
              children: [
                Expanded(child: summary),
                SizedBox(width: 300, child: action),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [summary, const SizedBox(height: 20), action],
            ),
    );
  }

  Widget _buildSmartCollections(List<Card> allCards, double margin) {
    final nonEmpty = _kCollectionTypes
        .map((type) => (type: type, cards: filterCollection(type, allCards)))
        .where((entry) => entry.cards.isNotEmpty)
        .toList();
    if (nonEmpty.isEmpty) return const SizedBox.shrink();

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: EdgeInsets.fromLTRB(margin, 16, margin, 0),
      child: Row(
        spacing: 8,
        children: [
          for (final entry in nonEmpty)
            ActionChip(
              label: Text('${collectionLabel(entry.type)} (${entry.cards.length})'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => StudyScreen(
                    cardIds: entry.cards.map((c) => c.id).toList(),
                    title: collectionLabel(entry.type),
                    ignoreDueDate: true,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  void _showDeckMenu(BuildContext context, AppDatabase db, Deck deck) {
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
              child: Text(
                deck.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(Icons.edit_outlined),
              title: const Text('Edit Deck'),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => EditDeckScreen(deck: deck)),
                );
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_outline, color: colorScheme.error),
              title: Text('Delete Deck', style: TextStyle(color: colorScheme.error)),
              onTap: () {
                Navigator.pop(context);
                _confirmDelete(context, db, deck);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _confirmDelete(BuildContext context, AppDatabase db, Deck deck) {
    final colorScheme = Theme.of(context).colorScheme;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete deck?'),
        content: Text('Permanently delete "${deck.name}" and all its cards?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: colorScheme.error,
              foregroundColor: colorScheme.onError,
            ),
            onPressed: () async {
              await db.deleteDeckWithCards(deck.id);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _DeckTile extends StatelessWidget {
  final Deck deck;
  final List<Card> cards;
  final VoidCallback onOpen;
  final VoidCallback onMenu;

  const _DeckTile({
    required this.deck,
    required this.cards,
    required this.onOpen,
    required this.onMenu,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final total = cards.length;
    final now = DateTime.now();
    final due = cards.where((c) => !c.nextReview.isAfter(now)).length;
    final health = computeDeckHealth(cards);
    final description = deck.description ?? '';
    final totalLabel = '$total card${total == 1 ? '' : 's'}';

    return Material(
      // By id, not position, so a deck keeps its color when another is deleted.
      color: colors.deckColors[(deck.id - 1) % colors.deckColors.length],
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Positioned.fill(
            child: Semantics(
              button: true,
              label: '${deck.name}, $totalLabel, $due due. Double tap to study.',
              child: InkWell(
                onTap: onOpen,
                onLongPress: onMenu,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 18, 12, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 34),
                        child: Text(
                          deck.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 17,
                            height: 1.2,
                            color: colors.tileForeground,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: TextStyle(color: colors.tileForegroundMuted, fontSize: 13),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Text.rich(
                              TextSpan(
                                text: due > 0 ? '$due due' : 'Done',
                                style: TextStyle(
                                  fontSize: 26,
                                  height: 1.1,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.8,
                                  color: colors.tileForeground,
                                ),
                                children: [
                                  TextSpan(
                                    text: '\n$totalLabel',
                                    style: TextStyle(
                                      fontSize: 13,
                                      height: 1.5,
                                      fontWeight: FontWeight.w500,
                                      letterSpacing: 0,
                                      color: colors.tileForegroundMuted,
                                    ),
                                  ),
                                ],
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (health.score < 70)
                            Tooltip(
                              message:
                                  'Deck health: ${health.score}/100. Open the deck to see why.',
                              child: Icon(
                                Icons.health_and_safety_outlined,
                                size: 20,
                                color: colors.tileForegroundMuted,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 4,
            right: 4,
            child: IconButton(
              icon: Icon(Icons.more_vert, color: colors.tileForeground),
              tooltip: 'Options for ${deck.name}',
              onPressed: onMenu,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingTip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _OnboardingTip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 24, color: colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 16, height: 1.4, color: colorScheme.onSurface),
          ),
        ),
      ],
    );
  }
}
