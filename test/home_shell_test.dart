import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flashcard_app/database/database.dart';
import 'package:flashcard_app/screens/home_shell.dart';
import 'package:flashcard_app/theme/app_theme.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({'has_seen_onboarding': true}));

  Future<AppDatabase> pumpShell(WidgetTester tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(
      Provider<AppDatabase>.value(
        value: db,
        child: MaterialApp(theme: buildLightTheme(), home: const HomeShell()),
      ),
    );
    await tester.pumpAndSettle();
    return db;
  }

  testWidgets('the bottom bar opens stats and settings', (tester) async {
    final db = await pumpShell(tester);
    expect(find.text('My Decks'), findsOneWidget);

    await tester.tap(find.text('Stats'));
    await tester.pumpAndSettle();
    expect(find.text('No reviews yet'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Cards per day'), findsOneWidget);

    await db.close();
  });

  testWidgets('the back button returns to the decks before leaving the app', (tester) async {
    final db = await pumpShell(tester);
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('My Decks'), findsOneWidget);

    await db.close();
  });

  testWidgets('a deck can be edited from its three-dot menu', (tester) async {
    final db = await pumpShell(tester);
    await db.into(db.decks).insert(DecksCompanion.insert(name: 'Biology'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Options for Biology'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit Deck'));
    await tester.pumpAndSettle();
    expect(find.text('About this deck'), findsOneWidget);

    await db.close();
  });
}
