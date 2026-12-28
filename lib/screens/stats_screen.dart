import 'package:flutter/material.dart' hide Card;
import 'package:provider/provider.dart';
import '../database/database.dart';
import '../stats/stats_calculations.dart';
import '../streak/streak_tracker.dart';
import '../theme/app_theme.dart';

class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final db = Provider.of<AppDatabase>(context, listen: false);
    final colorScheme = Theme.of(context).colorScheme;
    final appColors = context.appColors;
    final largeText = MediaQuery.textScalerOf(context).scale(10) > 13;

    return Scaffold(
      appBar: AppBar(title: const Text('Stats'), titleSpacing: pageMargin(context, maxWidth: 860)),
      body: FutureBuilder<List<ReviewLog>>(
        future: db.select(db.reviewLogs).get(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const SizedBox.shrink();
          final logs = snapshot.data!;

          if (logs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.query_stats, size: 44, color: colorScheme.primary),
                    const SizedBox(height: 16),
                    Text(
                      'No reviews yet',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Study a few cards and your stats will show up here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            );
          }

          final retention = retentionRate(logs.map((l) => l.quality).toList());
          final byDay = bucketReviewsByDay(logs.map((l) => l.reviewedAt).toList());
          final days = lastNDays(35, DateTime.now());

          final tiles = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              FutureBuilder<int>(
                future: StreakTracker().currentStreak(),
                builder: (context, streakSnap) => _StatTile(
                  label: 'Day streak',
                  value: '${streakSnap.data ?? 0}',
                  background: appColors.heroBackground,
                  foreground: appColors.accent,
                  labelColor: appColors.heroForeground,
                  valueSize: 64,
                ),
              ),
              // Side by side, or stacked when large text needs the width.
              Flex(
                direction: largeText ? Axis.vertical : Axis.horizontal,
                crossAxisAlignment:
                    largeText ? CrossAxisAlignment.stretch : CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  for (final tile in [
                    _StatTile(
                      label: 'Total reviews',
                      value: '${logs.length}',
                      background: appColors.deckColors[2],
                      foreground: appColors.tileForeground,
                    ),
                    _StatTile(
                      label: 'Retention',
                      value: '${(retention * 100).round()}%',
                      background: appColors.deckColors[1],
                      foreground: appColors.tileForeground,
                    ),
                  ])
                    largeText ? tile : Expanded(child: tile),
                ],
              ),
            ],
          );
          final calendar = Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Last 5 weeks',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                _StudyCalendar(days: days, byDay: byDay),
              ],
            ),
          );

          final margin = pageMargin(context, maxWidth: 860);
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(margin, 8, margin, 24),
            child: isWide(context)
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [Expanded(child: tiles), Expanded(child: calendar)],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [tiles, calendar],
                  ),
          );
        },
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color background;
  final Color foreground;
  final Color? labelColor;
  final double valueSize;

  const _StatTile({
    required this.label,
    required this.value,
    required this.background,
    required this.foreground,
    this.labelColor,
    this.valueSize = 36,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: valueSize,
                height: 1.1,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.2,
                color: foreground,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: labelColor ?? foreground,
            ),
          ),
        ],
      ),
    );
  }
}

class _StudyCalendar extends StatelessWidget {
  final List<DateTime> days;
  final Map<DateTime, int> byDay;

  const _StudyCalendar({required this.days, required this.byDay});

  int _level(int count) => count <= 0 ? 0 : count <= 2 ? 1 : count <= 5 ? 2 : 3;

  Widget _cell(Color color, {double radius = 10}) => DecoratedBox(
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius)),
      );

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors.calendar;
    final labelStyle = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );

    return Semantics(
      label: 'Study calendar, last ${days.length} days',
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          children: [
            Row(
              children: [
                for (final day in days.take(7))
                  Expanded(
                    child: Text(
                      const ['M', 'T', 'W', 'T', 'F', 'S', 'S'][day.weekday - 1],
                      textAlign: TextAlign.center,
                      style: labelStyle,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            GridView.builder(
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
              ),
              itemCount: days.length,
              itemBuilder: (context, i) {
                final day = days[i];
                final count = byDay[day] ?? 0;
                return Tooltip(
                  message:
                      '${day.year}-${day.month}-${day.day}: $count review${count == 1 ? '' : 's'}',
                  child: _cell(colors[_level(count)]),
                );
              },
            ),
            const SizedBox(height: 14),
            Row(
              spacing: 6,
              children: [
                Text('Fewer', style: labelStyle),
                for (final color in colors)
                  SizedBox(width: 14, height: 14, child: _cell(color, radius: 4)),
                Text('More', style: labelStyle),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
