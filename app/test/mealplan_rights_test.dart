import 'dart:convert';
import 'dart:io';

import 'package:codex_culinarium/core/app_settings.dart';
import 'package:codex_culinarium/core/cook_timers.dart';
import 'package:codex_culinarium/core/format.dart';
import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/core/scope.dart';
import 'package:codex_culinarium/core/session.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:codex_culinarium/l10n/app_localizations.dart';
import 'package:codex_culinarium/pages/mealplan_page.dart';
import 'package:codex_culinarium/pages/recipe_page.dart';
import 'package:codex_culinarium/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Wochenplan: Ohne Bearbeitungsrecht lässt er sich ansehen, aber nicht ändern.
void main() {
  /// Planseite für ein angemeldetes Konto. Der Server ist nicht erreichbar, es gilt die
  /// gespeicherte Anmeldung (Schlüssel wie in `Session`).
  Future<void> open(WidgetTester tester, {required bool canEdit}) async {
    // Echte Verbindungen statt der Test-Attrappe, die jede Anfrage mit 400 beantwortet
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues({
      'server_url': 'http://127.0.0.1:9',
      'last_user': jsonEncode({'id': 2, 'username': 'oma', 'is_admin': false, 'can_edit': canEdit}),
    });
    FlutterSecureStorage.setMockInitialValues({'refresh_token': 'r', 'access_token': 'a'});
    final (session, settings, timers, k) = (await tester.runAsync(() async {
      final k = await Kitchen.withFiles(
        await LocalFiles.at(Directory('${Directory.systemTemp.path}/rz-plan-${DateTime.now().microsecondsSinceEpoch}')),
      );
      final soup = await k.save(null, RecipeDraft(name: 'Suppe'));
      final monday = dayKey(weekStart(DateTime.now()));
      k
        ..addToPlan(day: monday, meal: Meal.dinner, recipeId: soup.id)
        ..addToPlan(day: monday, meal: Meal.lunch, note: 'Reste');
      return (await Session.load(), await AppSettings.load(), await CookTimers.load(), k);
    }))!;
    expect(session.user?.editor, canEdit);
    await tester.pumpWidget(
      AppScope(
        session: session,
        settings: settings,
        kitchen: k,
        timers: timers,
        child: MaterialApp(
          theme: buildTheme(Palette.light, Brightness.light),
          locale: const Locale('de'),
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [
            L.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const MealPlanPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Nur lesen: kein Hinzufügen, kein Füllen, Tippen öffnet das Rezept', (tester) async {
    await open(tester, canEdit: false);
    expect(find.text('Suppe'), findsOneWidget);
    expect(find.text('Reste'), findsOneWidget);
    expect(find.text('Rezept oder Notiz'), findsNothing);
    expect(find.byIcon(Icons.auto_awesome_outlined), findsNothing);

    // Eine Notiz ist nicht antippbar, ein Rezept öffnet sich ohne Menü
    await tester.tap(find.text('Reste'));
    await tester.pumpAndSettle();
    expect(find.text('Aus dem Plan nehmen'), findsNothing);
    await tester.tap(find.text('Suppe'));
    await tester.pumpAndSettle();
    expect(find.text('Aus dem Plan nehmen'), findsNothing);
    expect(find.byType(RecipePage), findsOneWidget);
  });

  testWidgets('Mit Bearbeitungsrecht: Hinzufügen, Füllen und das Menü sind da', (tester) async {
    await open(tester, canEdit: true);
    expect(find.text('Rezept oder Notiz'), findsWidgets);
    expect(find.byIcon(Icons.auto_awesome_outlined), findsOneWidget);
    await tester.tap(find.text('Suppe'));
    await tester.pumpAndSettle();
    expect(find.text('Aus dem Plan nehmen'), findsOneWidget);
    expect(find.byType(RecipePage), findsNothing);
  });
}
