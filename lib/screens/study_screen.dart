import 'dart:io';
import 'dart:math' as math;

import 'package:audioplayers/audioplayers.dart';
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart' hide Card;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:provider/provider.dart';
import '../cloze/cloze_parser.dart';
import '../database/database.dart';
import '../gamification/daily_goal.dart';
import '../gamification/xp_tracker.dart';
import '../scheduler/fsrs.dart';
import '../scheduler/sm2.dart';
import '../streak/streak_tracker.dart';
import '../theme/app_theme.dart';
import 'edit_deck_screen.dart';

/// Minimum fling velocity (px/s) along the dominant axis before a swipe
/// counts as a rating gesture, rather than an accidental drag.
const _kSwipeVelocityThreshold = 250.0;

/// The widest the study card gets.
const _kStudyWidth = 640.0;

/// Everything needed to put a card back exactly how it was before its most
/// recent rating - a single-level undo, not a full history stack.
class _LastRating {
  final int cardId;
  final double easeFactor;
  final int interval;
  final int repetitions;
  final DateTime nextReview;
  final double? stability;
  final double? difficulty;
  final int quality;
  final int reviewLogId;

  const _LastRating({
    required this.cardId,
    required this.easeFactor,
    required this.interval,
    required this.repetitions,
    required this.nextReview,
    this.stability,
    this.difficulty,
    required this.quality,
    required this.reviewLogId,
  });
}

class StudyScreen extends StatefulWidget {
  /// The deck to study. Null means "study every due card across every
  /// deck" - the cross-deck Focus Mode queue from the deck list's home screen.
  final Deck? deck;

  /// Studying a specific set of cards (a Smart Collection) instead of a
  /// deck. Takes priority over [deck] when both are somehow set.
  final List<int>? cardIds;

  /// Overrides the AppBar title - used by Smart Collections, since there's
  /// no deck name to fall back on.
  final String? title;

  /// Smart Collections other than "Due Today" deliberately study cards
  /// regardless of whether they're due yet - that's the point of e.g.
  /// practicing "Difficult Cards" ahead of schedule.
  final bool ignoreDueDate;

  const StudyScreen({
    super.key,
    this.deck,
    this.cardIds,
    this.title,
    this.ignoreDueDate = false,
  });

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;
  final _streakTracker = StreakTracker();
  final _xpTracker = XpTracker();
  final _dailyGoalTracker = DailyGoalTracker();
  final _audioPlayer = AudioPlayer();
  bool isFront = true;
  int _studiedCount = 0;
  final Map<int, int> _ratingCounts = {0: 0, 2: 0, 3: 0, 4: 0};
  _LastRating? _lastRating;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 500), vsync: this);
    _animation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _playAudio(String path) async {
    await _audioPlayer.play(DeviceFileSource(path));
  }

  void _flip() {
    if (_controller.isAnimating) return;
    HapticFeedback.selectionClick();
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (isFront) {
      reduceMotion ? _controller.value = 1 : _controller.forward();
    } else {
      reduceMotion ? _controller.value = 0 : _controller.reverse();
    }
    setState(() => isFront = !isFront);
  }

  /// Swipe-to-rate: only active once the answer is showing, so a swipe on
  /// the question side can't be mistaken for a rating. Buttons stay as the
  /// accessible, always-visible fallback for the same actions.
  void _handleSwipe(DragEndDetails details, Card card) {
    if (isFront) return;
    final velocity = details.velocity.pixelsPerSecond;
    if (velocity.dx.abs() > velocity.dy.abs()) {
      if (velocity.dx > _kSwipeVelocityThreshold) {
        _rateCard(card, 3); // right = Good
      } else if (velocity.dx < -_kSwipeVelocityThreshold) {
        _rateCard(card, 0); // left = Again
      }
    } else {
      if (velocity.dy < -_kSwipeVelocityThreshold) {
        _rateCard(card, 4); // up = Easy
      } else if (velocity.dy > _kSwipeVelocityThreshold) {
        _rateCard(card, 2); // down = Hard
      }
    }
  }

  Future<void> _rateCard(Card card, int quality) async {
    if (quality >= 3) {
      HapticFeedback.lightImpact();
    } else {
      HapticFeedback.mediumImpact();
    }

    // Record today's streak once per session, on the first card rated.
    // Awaited (not fire-and-forget) so the write can't race a screen
    // transition back to a caller that immediately reads the streak.
    if (_studiedCount == 0) {
      await _streakTracker.recordStudySession();
      if (!mounted) return;
    }

    final db = Provider.of<AppDatabase>(context, listen: false);

    // SM-2 bookkeeping (easeFactor/repetitions) always runs alongside FSRS -
    // Smart Collections and Deck Health key off those fields, not off the
    // scheduling interval, so they need it regardless of which algorithm
    // is authoritative for the actual next-review date.
    final sm2Result = sm2Schedule(
      easeFactor: card.easeFactor,
      interval: card.interval,
      repetitions: card.repetitions,
      quality: quality,
    );

    final fsrsResult = fsrsSchedule(
      stability: card.stability,
      difficulty: card.difficulty,
      quality: quality,
    );

    await (db.update(db.cards)..where((c) => c.id.equals(card.id))).write(
      CardsCompanion(
        easeFactor: drift.Value(sm2Result.easeFactor),
        interval: drift.Value(fsrsResult.interval),
        repetitions: drift.Value(sm2Result.repetitions),
        nextReview: drift.Value(DateTime.now().add(Duration(days: fsrsResult.interval))),
        stability: drift.Value(fsrsResult.stability),
        difficulty: drift.Value(fsrsResult.difficulty),
      ),
    );
    final reviewLogId = await db.logReview(card.id, quality, DateTime.now());

    // XP/daily-goal deliberately aren't reverted by undo (below) - undo
    // exists to fix a scheduling mistake, not to erase that the user engaged
    // with the card, and there's no competitive stakes here that would make
    // "gaming" a rate-then-undo loop worth guarding against.
    final xpBefore = await _xpTracker.totalXp();
    final xpAfter = await _xpTracker.addXp(xpForRating(quality));
    await _dailyGoalTracker.recordReview();
    if (mounted && levelForXp(xpBefore) != levelForXp(xpAfter)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Level up! You reached level ${levelForXp(xpAfter)}.')),
      );
    }

    if (!mounted) return;
    setState(() {
      _lastRating = _LastRating(
        cardId: card.id,
        easeFactor: card.easeFactor,
        interval: card.interval,
        repetitions: card.repetitions,
        nextReview: card.nextReview,
        stability: card.stability,
        difficulty: card.difficulty,
        quality: quality,
        reviewLogId: reviewLogId,
      );
      _studiedCount++;
      _ratingCounts[quality] = (_ratingCounts[quality] ?? 0) + 1;
      isFront = true;
      _controller.reset();
    });
  }

  /// Puts the most recently rated card back exactly how it was - a single
  /// step, not a full undo history. Rating another card replaces this.
  Future<void> _undoLastRating() async {
    final last = _lastRating;
    if (last == null) return;

    final db = Provider.of<AppDatabase>(context, listen: false);
    await (db.update(db.cards)..where((c) => c.id.equals(last.cardId))).write(
      CardsCompanion(
        easeFactor: drift.Value(last.easeFactor),
        interval: drift.Value(last.interval),
        repetitions: drift.Value(last.repetitions),
        nextReview: drift.Value(last.nextReview),
        stability: drift.Value(last.stability),
        difficulty: drift.Value(last.difficulty),
      ),
    );
    await db.deleteReviewLog(last.reviewLogId);

    setState(() {
      _studiedCount--;
      _ratingCounts[last.quality] = (_ratingCounts[last.quality] ?? 0) - 1;
      _lastRating = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<AppDatabase>(context);
    final colorScheme = Theme.of(context).colorScheme;

    final deck = widget.deck;
    final cardIds = widget.cardIds;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title ?? deck?.name ?? 'Today'),
        actions: [
          if (_lastRating != null)
            IconButton(
              key: const ValueKey('undo-rating'),
              icon: const Icon(Icons.undo),
              tooltip: 'Undo last rating',
              onPressed: _undoLastRating,
            ),
          if (deck != null && cardIds == null)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit Deck',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => EditDeckScreen(deck: deck)),
              ),
            ),
        ],
      ),
      body: StreamBuilder<List<Card>>(
        stream: (cardIds != null
                ? (db.select(db.cards)..where((c) => c.id.isIn(cardIds)))
                : deck != null
                    ? (db.select(db.cards)..where((c) => c.deckId.equals(deck.id)))
                    : db.select(db.cards))
            .watch(),
        builder: (context, snapshot) {
          // Still loading: don't flash "No cards yet" at a deck that has some.
          if (!snapshot.hasData) return const SizedBox.shrink();
          final allCards = snapshot.data!;
          final now = DateTime.now();
          final dueCards = widget.ignoreDueDate
              ? allCards
              : allCards.where((c) => !c.nextReview.isAfter(now)).toList();

          if (_studiedCount > 0 && dueCards.isEmpty) {
            return _buildSummary();
          }
          if (dueCards.isEmpty) {
            return _buildNoDueCards(allCards.length);
          }

          final card = dueCards.first;
          final remaining = dueCards.length;
          final total = _studiedCount + remaining;
          final progressValue = total == 0 ? 0.0 : _studiedCount / total;
          final questionText = card.isCloze ? maskCloze(card.front) : card.front;
          final answerText = card.isCloze ? revealCloze(card.front) : card.back;

          final margin = pageMargin(context, maxWidth: _kStudyWidth);
          final height = MediaQuery.sizeOf(context).height;
          // On a tablet the card keeps a card's shape in the middle of the
          // screen instead of stretching to fill it.
          final cardShaped = isWide(context) && height > 700;
          return Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Session progress bar
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 4, margin, 0),
                child: LinearProgressIndicator(
                  value: progressValue,
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(4),
                  backgroundColor: colorScheme.surfaceContainerHighest,
                  color: colorScheme.primary,
                ),
              ),
              // Counter row
              Padding(
                padding: EdgeInsets.fromLTRB(margin, 10, margin, 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${_studiedCount + 1} / $total',
                      style: TextStyle(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                      ),
                    ),
                    Flexible(
                      child: Text(
                        '$remaining to go',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
              // Flip card
              Flexible(
                fit: cardShaped ? FlexFit.loose : FlexFit.tight,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: cardShaped ? _kStudyWidth * 0.75 : double.infinity,
                  ),
                  child: Semantics(
                  label: isFront
                      ? 'Flashcard question: $questionText. Tap or swipe up to flip.'
                      : 'Flashcard answer: $answerText. Swipe to rate, or use the buttons below.',
                  button: true,
                  child: GestureDetector(
                    key: const ValueKey('flip-card'),
                    onTap: _flip,
                    onPanEnd: (details) => _handleSwipe(details, card),
                    child: AnimatedBuilder(
                      animation: _animation,
                      builder: (context, child) {
                        final angle = _animation.value * 3.14159;
                        final showBack = angle >= 1.5708;
                        return Transform(
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.001)
                            ..rotateY(angle),
                          alignment: Alignment.center,
                          child: showBack && !isFront
                              ? Transform(
                                  transform: Matrix4.rotationY(3.14159),
                                  alignment: Alignment.center,
                                  child: _buildCardFace(
                                    text: answerText,
                                    isAnswer: true,
                                    label: 'Answer',
                                    question: card.isCloze ? null : questionText,
                                    clozeTemplate: card.isCloze ? card.front : null,
                                    hasMore: remaining > 1,
                                    imagePath: card.backImagePath,
                                    audioPath: card.backAudioPath,
                                  ),
                                )
                              : _buildCardFace(
                                  text: questionText,
                                  isAnswer: false,
                                  label: card.isCloze ? 'Fill in the blank' : 'Question',
                                  hasMore: remaining > 1,
                                  imagePath: card.frontImagePath,
                                  audioPath: card.frontAudioPath,
                                ),
                        );
                      },
                    ),
                  ),
                ),
                ),
              ),
              // Rating buttons or flip button
              SafeArea(
                top: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(margin, 16, margin, 20),
                  child: isFront
                      ? SizedBox(
                          width: cardShaped ? 320 : double.infinity,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 18),
                            ),
                            onPressed: _flip,
                            child: const Text('Show answer'),
                          ),
                        )
                      : _buildRatingButtons(card),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildCardFace({
    required String text,
    required bool isAnswer,
    required String label,
    required bool hasMore,
    String? question,
    String? clozeTemplate,
    String? imagePath,
    String? audioPath,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    final colors = context.appColors;
    final background = isAnswer ? colors.accent : colorScheme.surfaceContainer;
    final textColor = isAnswer ? colors.onAccent : colorScheme.onSurface;
    final mutedColor = isAnswer ? colors.onAccentMuted : colorScheme.onSurfaceVariant;
    final margin = pageMargin(context, maxWidth: _kStudyWidth);
    // A phone on its side, or with very large text, has no height to spare
    // for the label.
    final isShort =
        MediaQuery.sizeOf(context).height < MediaQuery.textScalerOf(context).scale(480);

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: margin),
      child: Stack(
        children: [
          // The next card, peeking out from underneath.
          if (hasMore)
            Positioned.fill(
              left: 16,
              right: 16,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(32),
                ),
              ),
            ),
          Container(
            width: double.infinity,
            margin: EdgeInsets.only(bottom: hasMore ? 12 : 0),
            padding: isShort
                ? const EdgeInsets.symmetric(horizontal: 24, vertical: 12)
                : const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!isShort) ...[
                  Text(
                    label,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: mutedColor),
                  ),
                  const SizedBox(height: 12),
                ],
                Expanded(
                  // Centered while it fits, scrolls when it doesn't.
                  child: LayoutBuilder(
                    builder: (context, constraints) => SingleChildScrollView(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: constraints.maxHeight,
                          minWidth: constraints.maxWidth,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (question != null) ...[
                              Text(
                                question,
                                style: TextStyle(fontSize: 17, height: 1.35, color: mutedColor),
                              ),
                              const SizedBox(height: 12),
                            ],
                            if (imagePath != null) ...[
                              ClipRRect(
                                borderRadius: BorderRadius.circular(16),
                                child: Image.file(File(imagePath), height: 160, fit: BoxFit.contain),
                              ),
                              const SizedBox(height: 16),
                            ],
                            Text.rich(
                              TextSpan(
                                children: clozeTemplate == null
                                    ? [TextSpan(text: text)]
                                    : [
                                        for (final part in splitCloze(clozeTemplate))
                                          TextSpan(
                                            text: part.text,
                                            style: part.isAnswer
                                                ? const TextStyle(fontWeight: FontWeight.w800)
                                                : TextStyle(
                                                    fontWeight: FontWeight.w500,
                                                    color: mutedColor,
                                                  ),
                                          ),
                                      ],
                              ),
                              style: TextStyle(
                                fontSize: _cardFontSize(text, constraints.maxWidth),
                                fontWeight: FontWeight.w700,
                                color: textColor,
                                height: 1.25,
                                letterSpacing: -0.6,
                              ),
                            ),
                            if (audioPath != null) ...[
                              const SizedBox(height: 12),
                              IconButton(
                                icon: Icon(Icons.play_circle_fill, size: 44, color: textColor),
                                tooltip: 'Play audio',
                                onPressed: () => _playAudio(audioPath),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// A single word fills the card and a paragraph still reads comfortably,
  /// but never so large that a long word has to break across two lines.
  double _cardFontSize(String text, double maxWidth) {
    final base = switch (text.length) { < 24 => 40.0, < 90 => 30.0, _ => 22.0 };
    final longestWord =
        text.split(RegExp(r'\s+')).reduce((a, b) => b.length > a.length ? b : a);
    final painter = TextPainter(
      text: TextSpan(
        text: longestWord,
        style: DefaultTextStyle.of(context)
            .style
            .copyWith(fontSize: base, fontWeight: FontWeight.w800, letterSpacing: 0),
      ),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width <= maxWidth ? base : math.max(14, base * maxWidth / width * 0.98);
  }

  Widget _buildRatingButtons(Card card) {
    final colors = context.appColors;
    final buttons = [
      _rateButton('Again', card, 0, colors.ratingAgain),
      _rateButton('Hard', card, 2, colors.ratingHard),
      _rateButton('Good', card, 3, colors.ratingGood),
      _rateButton('Easy', card, 4, colors.ratingEasy),
    ];
    // Two rows of two when large text would not fit four across.
    final width = MediaQuery.sizeOf(context).width - 2 * pageMargin(context, maxWidth: _kStudyWidth);
    if (width / 4 < MediaQuery.textScalerOf(context).scale(68)) {
      return Column(
        spacing: 8,
        children: [
          Row(spacing: 8, children: buttons.sublist(0, 2)),
          Row(spacing: 8, children: buttons.sublist(2)),
        ],
      );
    }
    return Row(spacing: 8, children: buttons);
  }

  Widget _rateButton(String label, Card card, int quality, Color color) {
    final days = fsrsSchedule(
      stability: card.stability,
      difficulty: card.difficulty,
      quality: quality,
    ).interval;
    final surface = Theme.of(context).colorScheme.surface;

    return Expanded(
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Color.alphaBlend(color.withValues(alpha: 0.14), surface),
          foregroundColor: color,
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          elevation: 0,
        ),
        onPressed: () => _rateCard(card, quality),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            // When this card would come back.
            Text(
              reviewGapLabel(days),
              maxLines: 1,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNoDueCards(int totalCards) {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;

    if (totalCards == 0) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 104,
              height: 104,
              decoration: BoxDecoration(
                color: colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Icon(Icons.add_card_outlined,
                  size: 44, color: colorScheme.onPrimaryContainer),
            ),
            const SizedBox(height: 20),
            Text('No cards yet',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: colorScheme.onSurface,
                )),
            const SizedBox(height: 8),
            Text('Tap the pencil above to add some',
                textAlign: TextAlign.center,
                style: TextStyle(color: colorScheme.onSurfaceVariant)),
          ],
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              color: appColors.successBackground,
              borderRadius: BorderRadius.circular(32),
            ),
            child: Icon(Icons.check_circle_outline,
                size: 44, color: appColors.successForeground),
          ),
          const SizedBox(height: 20),
          Text('All caught up!',
                textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: colorScheme.onSurface,
              )),
          const SizedBox(height: 8),
          Text(
            '$totalCards card${totalCards == 1 ? '' : 's'} · no reviews due',
            style: TextStyle(color: colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 4),
          Text('Come back tomorrow',
                textAlign: TextAlign.center,
              style: TextStyle(color: colorScheme.onSurfaceVariant, fontSize: 13)),
        ],
        ),
      ),
    );
  }

  Widget _buildSummary() {
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    final remembered =
        (_ratingCounts[3] ?? 0) + (_ratingCounts[4] ?? 0);
    final ratio =
        _studiedCount == 0 ? 0.0 : remembered / _studiedCount;

    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(horizontal: pageMargin(context, maxWidth: 480), vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: appColors.accent,
                borderRadius: BorderRadius.circular(32),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Session Complete!',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: appColors.onAccent,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '${(ratio * 100).round()}%',
                      style: TextStyle(
                        fontSize: 80,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -3,
                        color: appColors.onAccent,
                      ),
                    ),
                  ),
                  Text(
                    'recalled',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: appColors.onAccent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'You reviewed $_studiedCount card${_studiedCount == 1 ? '' : 's'}',
                    style: TextStyle(fontSize: 16, color: appColors.onAccentMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(
                children: [
                  _summaryCount('Again', _ratingCounts[0] ?? 0, appColors.ratingAgain),
                  _summaryCount('Hard', _ratingCounts[2] ?? 0, appColors.ratingHard),
                  _summaryCount('Good', _ratingCounts[3] ?? 0, appColors.ratingGood),
                  _summaryCount('Easy', _ratingCounts[4] ?? 0, appColors.ratingEasy),
                ],
              ),
            ),
            const SizedBox(height: 24),
            FilledButton(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 18)),
              onPressed: () => Navigator.pop(context),
              child: const Text('Back to Decks'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summaryCount(String label, int count, Color color) {
    final colorScheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              color: count == 0 ? colorScheme.onSurfaceVariant : color,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, style: TextStyle(fontSize: 14, color: colorScheme.onSurfaceVariant)),
          ),
        ],
      ),
    );
  }
}
