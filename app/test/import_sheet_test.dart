import 'dart:io';
import 'package:codex_culinarium/core/app_settings.dart';
import 'package:codex_culinarium/core/cook_timers.dart';
import 'package:codex_culinarium/core/models.dart';
import 'package:codex_culinarium/core/scope.dart';
import 'package:codex_culinarium/core/session.dart';
import 'package:codex_culinarium/data/kitchen.dart';
import 'package:codex_culinarium/data/storage_io.dart';
import 'package:codex_culinarium/l10n/app_localizations.dart';
import 'package:codex_culinarium/pages/import_sheet.dart';
import 'package:codex_culinarium/pages/recipe_page.dart';
import 'package:codex_culinarium/theme/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Link-Feld: Gibt es ein Rezept von derselben Adresse schon, fragt die App nach.
void main() {
  const saved = 'https://www.chefkoch.de/rezepte/1/kuchen.html';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  Future<Kitchen> kitchen() async {
    final k = await Kitchen.withFiles(
      await LocalFiles.at(Directory('${Directory.systemTemp.path}/rz-dup-${DateTime.now().microsecondsSinceEpoch}')),
    );
    await k.save(null, RecipeDraft(name: 'Kuchen', sourceUrl: saved));
    return k;
  }

  testWidgets('Link-Feld: Abbrechen, Vorhandenes öffnen, trotzdem neu anlegen', (tester) async {
    final k = (await tester.runAsync(kitchen))!;
    final scope = (await tester.runAsync(
      () async => (await Session.load(), await AppSettings.load(), await CookTimers.load()),
    ))!;
    await tester.pumpWidget(
      AppScope(
        session: scope.$1,
        settings: scope.$2,
        kitchen: k,
        timers: scope.$3,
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
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(onPressed: () => showImportSheet(context), child: const Text('öffnen')),
            ),
          ),
        ),
      ),
    );

    Future<void> ask() async {
      await tester.enterText(find.byType(TextField), 'chefkoch.de/rezepte/1/kuchen.html?utm_source=app');
      await tester.tap(find.text('Rezept holen'));
      await tester.pumpAndSettle();
      expect(find.text('Dieses Rezept gibt es schon'), findsOneWidget);
      expect(find.textContaining('„Kuchen“'), findsOneWidget);
    }

    await tester.tap(find.text('öffnen'));
    await tester.pumpAndSettle();

    // Abbrechen: Fenster bleibt, nichts geholt
    await ask();
    await tester.tap(find.text('Abbrechen'));
    await tester.pumpAndSettle();
    expect(find.text('Dieses Rezept gibt es schon'), findsNothing);
    expect(find.text('Rezept holen'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    // Trotzdem neu anlegen: der Import läuft los (im Test ohne Netz, daher mit Fehlermeldung)
    await ask();
    await tester.tap(find.text('Trotzdem neu anlegen'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    expect(find.text('Dieses Rezept gibt es schon'), findsNothing);
    expect(find.text('Rezept holen'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && (w.style?.color == const Color(0xFFC0392B))), findsOneWidget);

    // Vorhandenes öffnen: Fenster zu, Rezeptseite auf
    await ask();
    await tester.tap(find.text('Vorhandenes öffnen'));
    await tester.pumpAndSettle();
    expect(find.text('Rezept holen'), findsNothing);
    expect(find.byType(RecipePage), findsOneWidget);
    expect(k.recipes.length, 1);
  });
}
