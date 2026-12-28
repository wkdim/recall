import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flashcard_app/cloze/cloze_parser.dart';
import 'package:flashcard_app/database/database.dart';
import 'package:flashcard_app/scheduler/fsrs.dart';
import 'package:flashcard_app/screens/study_screen.dart';
import 'package:flashcard_app/theme/app_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('a very long card scrolls on a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final deckId = await db.into(db.decks).insert(DecksCompanion.insert(name: 'Deck'));
    await db.into(db.cards).insert(
          CardsCompanion.insert(
            deckId: deckId,
            front: 'A long question ' * 20,
            back: 'A long answer ' * 40,
          ),
        );
    final deck = await db.select(db.decks).getSingle();
    await tester.pumpWidget(
      Provider<AppDatabase>.value(
        value: db,
        child: MaterialApp(theme: buildLightTheme(), home: StudyScreen(deck: deck)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Show answer'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Dragging up to read on must scroll the card, not rate it "Easy".
    await tester.fling(find.byKey(const ValueKey('flip-card')), const Offset(0, -150), 1000);
    await tester.pumpAndSettle();
    expect(await db.select(db.reviewLogs).get(), isEmpty);

    await tester.tap(find.text('Good'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Session Complete!'), findsOneWidget);

    await db.close();
  });

  test('reviewGapLabel stays short', () {
    expect(reviewGapLabel(1), '1 day');
    expect(reviewGapLabel(12), '12 days');
    expect(reviewGapLabel(90), '3 mo');
    expect(reviewGapLabel(730), '2 yr');
  });

  test('splitCloze joins back to the revealed sentence', () {
    const template = '{{c::Paris}} is the {{c::capital}} of France';
    final parts = splitCloze(template);
    expect(parts.map((p) => p.text).join(), revealCloze(template));
    expect(parts.where((p) => p.isAnswer).map((p) => p.text), ['Paris', 'capital']);
  });
}
