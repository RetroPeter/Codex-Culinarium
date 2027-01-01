import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_de.dart';
import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of L
/// returned by `L.of(context)`.
///
/// Applications need to include `L.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: L.localizationsDelegates,
///   supportedLocales: L.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the L.supportedLocales
/// property.
abstract class L {
  L(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static L of(BuildContext context) {
    return Localizations.of<L>(context, L)!;
  }

  static const LocalizationsDelegate<L> delegate = _LDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('de'),
    Locale('en'),
  ];

  /// No description provided for @decimal.
  ///
  /// In de, this message translates to:
  /// **','**
  String get decimal;

  /// No description provided for @tabRecipes.
  ///
  /// In de, this message translates to:
  /// **'Rezepte'**
  String get tabRecipes;

  /// No description provided for @tabPlan.
  ///
  /// In de, this message translates to:
  /// **'Plan'**
  String get tabPlan;

  /// No description provided for @tabShopping.
  ///
  /// In de, this message translates to:
  /// **'Einkauf'**
  String get tabShopping;

  /// No description provided for @tabSettings.
  ///
  /// In de, this message translates to:
  /// **'Einstellungen'**
  String get tabSettings;

  /// No description provided for @cancel.
  ///
  /// In de, this message translates to:
  /// **'Abbrechen'**
  String get cancel;

  /// No description provided for @save.
  ///
  /// In de, this message translates to:
  /// **'Speichern'**
  String get save;

  /// No description provided for @delete.
  ///
  /// In de, this message translates to:
  /// **'Löschen'**
  String get delete;

  /// No description provided for @edit.
  ///
  /// In de, this message translates to:
  /// **'Bearbeiten'**
  String get edit;

  /// No description provided for @add.
  ///
  /// In de, this message translates to:
  /// **'Hinzufügen'**
  String get add;

  /// No description provided for @apply.
  ///
  /// In de, this message translates to:
  /// **'Übernehmen'**
  String get apply;

  /// No description provided for @remove.
  ///
  /// In de, this message translates to:
  /// **'Entfernen'**
  String get remove;

  /// No description provided for @rename.
  ///
  /// In de, this message translates to:
  /// **'Umbenennen'**
  String get rename;

  /// No description provided for @retry.
  ///
  /// In de, this message translates to:
  /// **'Erneut versuchen'**
  String get retry;

  /// No description provided for @reload.
  ///
  /// In de, this message translates to:
  /// **'Neu laden'**
  String get reload;

  /// No description provided for @close.
  ///
  /// In de, this message translates to:
  /// **'Schließen'**
  String get close;

  /// No description provided for @start.
  ///
  /// In de, this message translates to:
  /// **'Starten'**
  String get start;

  /// No description provided for @back.
  ///
  /// In de, this message translates to:
  /// **'Zurück'**
  String get back;

  /// No description provided for @next.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get next;

  /// No description provided for @done.
  ///
  /// In de, this message translates to:
  /// **'Fertig'**
  String get done;

  /// No description provided for @today.
  ///
  /// In de, this message translates to:
  /// **'HEUTE'**
  String get today;

  /// No description provided for @loadFailed.
  ///
  /// In de, this message translates to:
  /// **'Laden fehlgeschlagen'**
  String get loadFailed;

  /// No description provided for @serverIntro.
  ///
  /// In de, this message translates to:
  /// **'Gib die Adresse deines Codex Culinarium-Servers ein. Ohne http(s):// probiert die App zuerst https, dann http (http nur im Heimnetz und per VPN).'**
  String get serverIntro;

  /// No description provided for @serverAddress.
  ///
  /// In de, this message translates to:
  /// **'Serveradresse'**
  String get serverAddress;

  /// No description provided for @connect.
  ///
  /// In de, this message translates to:
  /// **'Verbinden'**
  String get connect;

  /// No description provided for @setupIntro.
  ///
  /// In de, this message translates to:
  /// **'Willkommen! Lege das erste Konto an. Es wird Administrator.'**
  String get setupIntro;

  /// No description provided for @username.
  ///
  /// In de, this message translates to:
  /// **'Benutzername'**
  String get username;

  /// No description provided for @displayName.
  ///
  /// In de, this message translates to:
  /// **'Anzeigename'**
  String get displayName;

  /// No description provided for @password.
  ///
  /// In de, this message translates to:
  /// **'Passwort'**
  String get password;

  /// No description provided for @passwordRepeat.
  ///
  /// In de, this message translates to:
  /// **'Passwort wiederholen'**
  String get passwordRepeat;

  /// No description provided for @passwordsDiffer.
  ///
  /// In de, this message translates to:
  /// **'Die Passwörter stimmen nicht überein.'**
  String get passwordsDiffer;

  /// No description provided for @createAccount.
  ///
  /// In de, this message translates to:
  /// **'Konto anlegen'**
  String get createAccount;

  /// No description provided for @signIn.
  ///
  /// In de, this message translates to:
  /// **'Anmelden'**
  String get signIn;

  /// No description provided for @signOut.
  ///
  /// In de, this message translates to:
  /// **'Abmelden'**
  String get signOut;

  /// No description provided for @otherServer.
  ///
  /// In de, this message translates to:
  /// **'Anderer Server (jetzt: {url})'**
  String otherServer(String url);

  /// No description provided for @serverUnreachable.
  ///
  /// In de, this message translates to:
  /// **'Der Server ist gerade nicht erreichbar. Bist du im Heimnetz oder per VPN verbunden?'**
  String get serverUnreachable;

  /// No description provided for @appearance.
  ///
  /// In de, this message translates to:
  /// **'Darstellung'**
  String get appearance;

  /// No description provided for @appearanceSystem.
  ///
  /// In de, this message translates to:
  /// **'System'**
  String get appearanceSystem;

  /// No description provided for @appearanceLight.
  ///
  /// In de, this message translates to:
  /// **'Hell'**
  String get appearanceLight;

  /// No description provided for @appearanceDark.
  ///
  /// In de, this message translates to:
  /// **'Dunkel'**
  String get appearanceDark;

  /// No description provided for @language.
  ///
  /// In de, this message translates to:
  /// **'Sprache'**
  String get language;

  /// No description provided for @errNetwork.
  ///
  /// In de, this message translates to:
  /// **'Keine Verbindung zum Server.'**
  String get errNetwork;

  /// No description provided for @errCredentials.
  ///
  /// In de, this message translates to:
  /// **'Benutzername oder Passwort falsch.'**
  String get errCredentials;

  /// No description provided for @errTooMany.
  ///
  /// In de, this message translates to:
  /// **'Zu viele Fehlversuche. Bitte später erneut versuchen.'**
  String get errTooMany;

  /// No description provided for @errPasswordShort.
  ///
  /// In de, this message translates to:
  /// **'Das Passwort braucht mindestens 8 Zeichen.'**
  String get errPasswordShort;

  /// No description provided for @errWrongPassword.
  ///
  /// In de, this message translates to:
  /// **'Das bisherige Passwort stimmt nicht.'**
  String get errWrongPassword;

  /// No description provided for @errPasswordDisabled.
  ///
  /// In de, this message translates to:
  /// **'Für dieses Konto ist das Ändern des Passworts gesperrt.'**
  String get errPasswordDisabled;

  /// No description provided for @errExists.
  ///
  /// In de, this message translates to:
  /// **'Das gibt es schon.'**
  String get errExists;

  /// No description provided for @errForbidden.
  ///
  /// In de, this message translates to:
  /// **'Dafür fehlt dir die Berechtigung.'**
  String get errForbidden;

  /// No description provided for @errInvalidUrl.
  ///
  /// In de, this message translates to:
  /// **'Das ist keine gültige Adresse.'**
  String get errInvalidUrl;

  /// No description provided for @errHttpsRequired.
  ///
  /// In de, this message translates to:
  /// **'Unverschlüsseltes http geht nur im lokalen Netz. Nimm https oder verbinde dich per VPN und nutze die lokale Adresse.'**
  String get errHttpsRequired;

  /// No description provided for @errWrongServer.
  ///
  /// In de, this message translates to:
  /// **'Dies ist kein Codex Culinarium Server.'**
  String get errWrongServer;

  /// No description provided for @errCertificate.
  ///
  /// In de, this message translates to:
  /// **'Das Zertifikat dieses Servers ist nicht vertrauenswürdig. Zur Sicherheit weicht die App dann nicht auf http aus.'**
  String get errCertificate;

  /// No description provided for @errAddressNotAllowed.
  ///
  /// In de, this message translates to:
  /// **'Adressen im Heimnetz kann der Import aus Sicherheitsgründen nicht abrufen.'**
  String get errAddressNotAllowed;

  /// No description provided for @errPageUnreachable.
  ///
  /// In de, this message translates to:
  /// **'Die Seite ließ sich nicht laden.'**
  String get errPageUnreachable;

  /// No description provided for @errNoRecipe.
  ///
  /// In de, this message translates to:
  /// **'Auf dieser Seite wurde kein Rezept gefunden.'**
  String get errNoRecipe;

  /// No description provided for @errTooLarge.
  ///
  /// In de, this message translates to:
  /// **'Die Datei ist zu groß.'**
  String get errTooLarge;

  /// No description provided for @errInvalidImage.
  ///
  /// In de, this message translates to:
  /// **'Das Bild ließ sich nicht lesen.'**
  String get errInvalidImage;

  /// No description provided for @errInvalidFile.
  ///
  /// In de, this message translates to:
  /// **'Die Datei ist keine Rezeptsicherung.'**
  String get errInvalidFile;

  /// No description provided for @errWrongGoodslist.
  ///
  /// In de, this message translates to:
  /// **'Dies ist kein GoodsList Server.'**
  String get errWrongGoodslist;

  /// No description provided for @errGoodslistMissing.
  ///
  /// In de, this message translates to:
  /// **'GoodsList ist noch nicht eingerichtet.'**
  String get errGoodslistMissing;

  /// No description provided for @errGoodslistUnreachable.
  ///
  /// In de, this message translates to:
  /// **'GoodsList ist nicht erreichbar.'**
  String get errGoodslistUnreachable;

  /// No description provided for @errGoodslistList.
  ///
  /// In de, this message translates to:
  /// **'Die GoodsList-Liste wurde nicht gefunden. Stimmt der Listencode?'**
  String get errGoodslistList;

  /// No description provided for @errGoodslistBusy.
  ///
  /// In de, this message translates to:
  /// **'GoodsList ist gerade ausgelastet. Bitte gleich noch einmal.'**
  String get errGoodslistBusy;

  /// No description provided for @errSelf.
  ///
  /// In de, this message translates to:
  /// **'Das geht beim eigenen Konto nicht.'**
  String get errSelf;

  /// No description provided for @errName.
  ///
  /// In de, this message translates to:
  /// **'Der Name ist ungültig.'**
  String get errName;

  /// No description provided for @errNameMissing.
  ///
  /// In de, this message translates to:
  /// **'Bitte einen Namen eingeben.'**
  String get errNameMissing;

  /// No description provided for @errServings.
  ///
  /// In de, this message translates to:
  /// **'Bitte eine gültige Portionenzahl eingeben.'**
  String get errServings;

  /// No description provided for @errAmount.
  ///
  /// In de, this message translates to:
  /// **'„{text}“ ist keine gültige Menge.'**
  String errAmount(String text);

  /// No description provided for @errUnknown.
  ///
  /// In de, this message translates to:
  /// **'Unerwarteter Fehler ({code}).'**
  String errUnknown(String code);

  /// No description provided for @searchHint.
  ///
  /// In de, this message translates to:
  /// **'Rezept oder Zutat suchen'**
  String get searchHint;

  /// No description provided for @filterAll.
  ///
  /// In de, this message translates to:
  /// **'Alle'**
  String get filterAll;

  /// No description provided for @filterFavorites.
  ///
  /// In de, this message translates to:
  /// **'Favoriten'**
  String get filterFavorites;

  /// No description provided for @filterWant.
  ///
  /// In de, this message translates to:
  /// **'Will ich kochen'**
  String get filterWant;

  /// No description provided for @tags.
  ///
  /// In de, this message translates to:
  /// **'Schlagwörter'**
  String get tags;

  /// No description provided for @showGrid.
  ///
  /// In de, this message translates to:
  /// **'Als Raster zeigen'**
  String get showGrid;

  /// No description provided for @showList.
  ///
  /// In de, this message translates to:
  /// **'Als Liste zeigen'**
  String get showList;

  /// No description provided for @uncategorized.
  ///
  /// In de, this message translates to:
  /// **'Ohne Kategorie'**
  String get uncategorized;

  /// No description provided for @noRecipesYet.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Rezepte'**
  String get noRecipesYet;

  /// No description provided for @noRecipesYetHint.
  ///
  /// In de, this message translates to:
  /// **'Lege dein erstes Rezept an oder hole eins aus einem Link, Foto oder Text.'**
  String get noRecipesYetHint;

  /// No description provided for @addRecipe.
  ///
  /// In de, this message translates to:
  /// **'Rezept hinzufügen'**
  String get addRecipe;

  /// No description provided for @nothingFound.
  ///
  /// In de, this message translates to:
  /// **'Nichts gefunden'**
  String get nothingFound;

  /// No description provided for @newRecipe.
  ///
  /// In de, this message translates to:
  /// **'Neues Rezept'**
  String get newRecipe;

  /// No description provided for @newRecipeHint.
  ///
  /// In de, this message translates to:
  /// **'Selbst eintippen'**
  String get newRecipeHint;

  /// No description provided for @importFromLink.
  ///
  /// In de, this message translates to:
  /// **'Aus einem Link'**
  String get importFromLink;

  /// No description provided for @importFromLinkHint.
  ///
  /// In de, this message translates to:
  /// **'Rezeptseite aus dem Internet übernehmen'**
  String get importFromLinkHint;

  /// No description provided for @minutesShort.
  ///
  /// In de, this message translates to:
  /// **'Min.'**
  String get minutesShort;

  /// No description provided for @hoursShort.
  ///
  /// In de, this message translates to:
  /// **'Std.'**
  String get hoursShort;

  /// No description provided for @servingsShort.
  ///
  /// In de, this message translates to:
  /// **'Port.'**
  String get servingsShort;

  /// No description provided for @servings.
  ///
  /// In de, this message translates to:
  /// **'Portionen'**
  String get servings;

  /// No description provided for @ingredients.
  ///
  /// In de, this message translates to:
  /// **'Zutaten'**
  String get ingredients;

  /// No description provided for @preparation.
  ///
  /// In de, this message translates to:
  /// **'Zubereitung'**
  String get preparation;

  /// No description provided for @shop.
  ///
  /// In de, this message translates to:
  /// **'Einkaufen'**
  String get shop;

  /// No description provided for @cook.
  ///
  /// In de, this message translates to:
  /// **'Kochen'**
  String get cook;

  /// No description provided for @prep.
  ///
  /// In de, this message translates to:
  /// **'Vorbereitung'**
  String get prep;

  /// No description provided for @cookTime.
  ///
  /// In de, this message translates to:
  /// **'Kochen'**
  String get cookTime;

  /// No description provided for @cookedTimes.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1-mal gekocht} other{{count}-mal gekocht}}'**
  String cookedTimes(int count);

  /// No description provided for @addToPlan.
  ///
  /// In de, this message translates to:
  /// **'In den Wochenplan'**
  String get addToPlan;

  /// No description provided for @markWant.
  ///
  /// In de, this message translates to:
  /// **'Will ich kochen'**
  String get markWant;

  /// No description provided for @unmarkWant.
  ///
  /// In de, this message translates to:
  /// **'Nicht mehr „Will ich kochen“'**
  String get unmarkWant;

  /// No description provided for @markCooked.
  ///
  /// In de, this message translates to:
  /// **'Als gekocht markieren'**
  String get markCooked;

  /// No description provided for @markedCooked.
  ///
  /// In de, this message translates to:
  /// **'Als gekocht markiert'**
  String get markedCooked;

  /// No description provided for @rate.
  ///
  /// In de, this message translates to:
  /// **'Bewerten'**
  String get rate;

  /// No description provided for @noRating.
  ///
  /// In de, this message translates to:
  /// **'Keine Bewertung'**
  String get noRating;

  /// No description provided for @deleteRecipeQ.
  ///
  /// In de, this message translates to:
  /// **'„{name}“ löschen?'**
  String deleteRecipeQ(String name);

  /// No description provided for @deleteRecipeText.
  ///
  /// In de, this message translates to:
  /// **'Das Rezept verschwindet für alle Benutzer und aus dem Wochenplan.'**
  String get deleteRecipeText;

  /// No description provided for @noIngredients.
  ///
  /// In de, this message translates to:
  /// **'Keine Zutaten eingetragen.'**
  String get noIngredients;

  /// No description provided for @noSteps.
  ///
  /// In de, this message translates to:
  /// **'Keine Arbeitsschritte eingetragen.'**
  String get noSteps;

  /// No description provided for @notes.
  ///
  /// In de, this message translates to:
  /// **'Notizen'**
  String get notes;

  /// No description provided for @sourceFrom.
  ///
  /// In de, this message translates to:
  /// **'Quelle: {name}'**
  String sourceFrom(String name);

  /// No description provided for @addedBy.
  ///
  /// In de, this message translates to:
  /// **'Eingetragen von {name}'**
  String addedBy(String name);

  /// No description provided for @stepOf.
  ///
  /// In de, this message translates to:
  /// **'Schritt {n} von {total}'**
  String stepOf(int n, int total);

  /// No description provided for @newTimer.
  ///
  /// In de, this message translates to:
  /// **'Neuer Timer'**
  String get newTimer;

  /// No description provided for @minutesHint.
  ///
  /// In de, this message translates to:
  /// **'Minuten, z. B. 12'**
  String get minutesHint;

  /// No description provided for @timerLabel.
  ///
  /// In de, this message translates to:
  /// **'{minutes} Min.'**
  String timerLabel(String minutes);

  /// No description provided for @stepTimerLabel.
  ///
  /// In de, this message translates to:
  /// **'Schritt {n}'**
  String stepTimerLabel(int n);

  /// No description provided for @startTimer.
  ///
  /// In de, this message translates to:
  /// **'Timer {time} starten'**
  String startTimer(String time);

  /// No description provided for @timerDone.
  ///
  /// In de, this message translates to:
  /// **'Timer „{label}“ ist abgelaufen.'**
  String timerDone(String label);

  /// No description provided for @timerFinished.
  ///
  /// In de, this message translates to:
  /// **'Fertig!'**
  String get timerFinished;

  /// No description provided for @timerRunning.
  ///
  /// In de, this message translates to:
  /// **'Timer läuft'**
  String get timerRunning;

  /// No description provided for @timerPaused.
  ///
  /// In de, this message translates to:
  /// **'Pausiert'**
  String get timerPaused;

  /// No description provided for @timerExpired.
  ///
  /// In de, this message translates to:
  /// **'Abgelaufen'**
  String get timerExpired;

  /// No description provided for @pauseTimer.
  ///
  /// In de, this message translates to:
  /// **'Pause'**
  String get pauseTimer;

  /// No description provided for @resumeTimer.
  ///
  /// In de, this message translates to:
  /// **'Weiter'**
  String get resumeTimer;

  /// No description provided for @removeTimer.
  ///
  /// In de, this message translates to:
  /// **'Timer entfernen'**
  String get removeTimer;

  /// No description provided for @cookDoneTitle.
  ///
  /// In de, this message translates to:
  /// **'Guten Appetit!'**
  String get cookDoneTitle;

  /// No description provided for @cookDoneText.
  ///
  /// In de, this message translates to:
  /// **'Soll das Rezept als gekocht markiert werden?'**
  String get cookDoneText;

  /// No description provided for @uncheckedHint.
  ///
  /// In de, this message translates to:
  /// **'Nicht angehakt = schon zu Hause'**
  String get uncheckedHint;

  /// No description provided for @goodslistTarget.
  ///
  /// In de, this message translates to:
  /// **'Liste in GoodsList'**
  String get goodslistTarget;

  /// No description provided for @goodslistUnnamed.
  ///
  /// In de, this message translates to:
  /// **'Liste ohne Namen'**
  String get goodslistUnnamed;

  /// No description provided for @goodslistNotSet.
  ///
  /// In de, this message translates to:
  /// **'Noch nicht eingerichtet'**
  String get goodslistNotSet;

  /// No description provided for @sendToGoodslist.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Nichts ausgewählt} =1{1 Zutat an GoodsList} other{{count} Zutaten an GoodsList}}'**
  String sendToGoodslist(int count);

  /// No description provided for @sent.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Zutat auf die Liste gesetzt} other{{count} Zutaten auf die Liste gesetzt}}'**
  String sent(int count);

  /// No description provided for @sentWithSkipped.
  ///
  /// In de, this message translates to:
  /// **'{added} neu auf der Liste, {skipped} standen schon drauf'**
  String sentWithSkipped(int added, int skipped);

  /// No description provided for @thisWeek.
  ///
  /// In de, this message translates to:
  /// **'Diese Woche'**
  String get thisWeek;

  /// No description provided for @nextWeek.
  ///
  /// In de, this message translates to:
  /// **'Nächste Woche'**
  String get nextWeek;

  /// No description provided for @recipesCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =0{Keine Rezepte} =1{1 Rezept} other{{count} Rezepte}}'**
  String recipesCount(int count);

  /// No description provided for @weekRange.
  ///
  /// In de, this message translates to:
  /// **'KW {week} · {from} bis {to}'**
  String weekRange(int week, String from, String to);

  /// No description provided for @nothingToBuy.
  ///
  /// In de, this message translates to:
  /// **'Nichts einzukaufen'**
  String get nothingToBuy;

  /// No description provided for @nothingToBuyWant.
  ///
  /// In de, this message translates to:
  /// **'Markiere Rezepte mit „Will ich kochen“, dann erscheinen ihre Zutaten hier.'**
  String get nothingToBuyWant;

  /// No description provided for @nothingToBuyPlan.
  ///
  /// In de, this message translates to:
  /// **'Für diese Woche ist noch nichts geplant.'**
  String get nothingToBuyPlan;

  /// No description provided for @mealBreakfast.
  ///
  /// In de, this message translates to:
  /// **'Frühstück'**
  String get mealBreakfast;

  /// No description provided for @mealLunch.
  ///
  /// In de, this message translates to:
  /// **'Mittag'**
  String get mealLunch;

  /// No description provided for @mealDinner.
  ///
  /// In de, this message translates to:
  /// **'Abend'**
  String get mealDinner;

  /// No description provided for @mealSnack.
  ///
  /// In de, this message translates to:
  /// **'Zwischendurch'**
  String get mealSnack;

  /// No description provided for @openRecipe.
  ///
  /// In de, this message translates to:
  /// **'Rezept öffnen'**
  String get openRecipe;

  /// No description provided for @moveToDay.
  ///
  /// In de, this message translates to:
  /// **'Auf anderen Tag legen'**
  String get moveToDay;

  /// No description provided for @changeServings.
  ///
  /// In de, this message translates to:
  /// **'Portionen ändern'**
  String get changeServings;

  /// No description provided for @removeFromPlan.
  ///
  /// In de, this message translates to:
  /// **'Aus dem Plan nehmen'**
  String get removeFromPlan;

  /// No description provided for @weekFull.
  ///
  /// In de, this message translates to:
  /// **'Alle Abende dieser Woche sind schon geplant.'**
  String get weekFull;

  /// No description provided for @autofill.
  ///
  /// In de, this message translates to:
  /// **'Woche füllen'**
  String get autofill;

  /// No description provided for @autofillTitle.
  ///
  /// In de, this message translates to:
  /// **'Woche automatisch füllen?'**
  String get autofillTitle;

  /// No description provided for @autofillText.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{Ein freier Abend bekommt ein Rezept.} other{{count} freie Abende bekommen ein Rezept.}} Zuerst „Will ich kochen“, dann Favoriten.'**
  String autofillText(int count);

  /// No description provided for @previousWeek.
  ///
  /// In de, this message translates to:
  /// **'Vorige Woche'**
  String get previousWeek;

  /// No description provided for @nextWeekTip.
  ///
  /// In de, this message translates to:
  /// **'Nächste Woche'**
  String get nextWeekTip;

  /// No description provided for @weekShort.
  ///
  /// In de, this message translates to:
  /// **'KW {week}'**
  String weekShort(int week);

  /// No description provided for @addRecipeOrNote.
  ///
  /// In de, this message translates to:
  /// **'Rezept oder Notiz'**
  String get addRecipeOrNote;

  /// No description provided for @searchRecipe.
  ///
  /// In de, this message translates to:
  /// **'Rezept suchen'**
  String get searchRecipe;

  /// No description provided for @addNote.
  ///
  /// In de, this message translates to:
  /// **'Notiz eintragen'**
  String get addNote;

  /// No description provided for @addNoteHint.
  ///
  /// In de, this message translates to:
  /// **'z. B. „Reste vom Vortag“ oder „Essen gehen“'**
  String get addNoteHint;

  /// No description provided for @addedToPlan.
  ///
  /// In de, this message translates to:
  /// **'Für {day} eingeplant'**
  String addedToPlan(String day);

  /// No description provided for @editRecipe.
  ///
  /// In de, this message translates to:
  /// **'Rezept bearbeiten'**
  String get editRecipe;

  /// No description provided for @takePhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto aufnehmen'**
  String get takePhoto;

  /// No description provided for @choosePhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto auswählen'**
  String get choosePhoto;

  /// No description provided for @removePhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto entfernen'**
  String get removePhoto;

  /// No description provided for @addPhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto hinzufügen'**
  String get addPhoto;

  /// No description provided for @changePhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto ändern'**
  String get changePhoto;

  /// No description provided for @recipeName.
  ///
  /// In de, this message translates to:
  /// **'Name des Rezepts'**
  String get recipeName;

  /// No description provided for @description.
  ///
  /// In de, this message translates to:
  /// **'Kurzbeschreibung'**
  String get description;

  /// No description provided for @category.
  ///
  /// In de, this message translates to:
  /// **'Kategorie'**
  String get category;

  /// No description provided for @noCategory.
  ///
  /// In de, this message translates to:
  /// **'Ohne Kategorie'**
  String get noCategory;

  /// No description provided for @newCategory.
  ///
  /// In de, this message translates to:
  /// **'Neue Kategorie'**
  String get newCategory;

  /// No description provided for @servingsUnit.
  ///
  /// In de, this message translates to:
  /// **'Einheit'**
  String get servingsUnit;

  /// No description provided for @servingsUnitHint.
  ///
  /// In de, this message translates to:
  /// **'Portionen, Stück, Blech …'**
  String get servingsUnitHint;

  /// No description provided for @addIngredient.
  ///
  /// In de, this message translates to:
  /// **'Zutat'**
  String get addIngredient;

  /// No description provided for @addGroup.
  ///
  /// In de, this message translates to:
  /// **'Gruppe'**
  String get addGroup;

  /// No description provided for @addGroupHint.
  ///
  /// In de, this message translates to:
  /// **'z. B. „Für den Teig“'**
  String get addGroupHint;

  /// No description provided for @pasteIngredients.
  ///
  /// In de, this message translates to:
  /// **'Als Text einfügen'**
  String get pasteIngredients;

  /// No description provided for @pasteIngredientsHint.
  ///
  /// In de, this message translates to:
  /// **'Eine Zutat je Zeile, z. B.\n250 g Mehl\n1 Prise Salz\n\nZeilen mit Doppelpunkt am Ende werden zur Gruppe.'**
  String get pasteIngredientsHint;

  /// No description provided for @addStep.
  ///
  /// In de, this message translates to:
  /// **'Schritt'**
  String get addStep;

  /// No description provided for @addTagHint.
  ///
  /// In de, this message translates to:
  /// **'Schlagwort eingeben und Eingabe drücken'**
  String get addTagHint;

  /// No description provided for @notesHint.
  ///
  /// In de, this message translates to:
  /// **'Tipps, Abwandlungen, was beim letzten Mal anders war …'**
  String get notesHint;

  /// No description provided for @sourceUrl.
  ///
  /// In de, this message translates to:
  /// **'Quelle (Link)'**
  String get sourceUrl;

  /// No description provided for @group.
  ///
  /// In de, this message translates to:
  /// **'Gruppe'**
  String get group;

  /// No description provided for @amount.
  ///
  /// In de, this message translates to:
  /// **'Menge'**
  String get amount;

  /// No description provided for @unit.
  ///
  /// In de, this message translates to:
  /// **'Einheit'**
  String get unit;

  /// No description provided for @ingredient.
  ///
  /// In de, this message translates to:
  /// **'Zutat'**
  String get ingredient;

  /// No description provided for @ingredientNote.
  ///
  /// In de, this message translates to:
  /// **'Hinweis, z. B. „fein gehackt“'**
  String get ingredientNote;

  /// No description provided for @stepHint.
  ///
  /// In de, this message translates to:
  /// **'Was ist zu tun?'**
  String get stepHint;

  /// No description provided for @timerMinutes.
  ///
  /// In de, this message translates to:
  /// **'Timer (Min.)'**
  String get timerMinutes;

  /// No description provided for @discardTitle.
  ///
  /// In de, this message translates to:
  /// **'Änderungen verwerfen?'**
  String get discardTitle;

  /// No description provided for @discardText.
  ///
  /// In de, this message translates to:
  /// **'Das Rezept ist noch nicht gespeichert.'**
  String get discardText;

  /// No description provided for @discard.
  ///
  /// In de, this message translates to:
  /// **'Verwerfen'**
  String get discard;

  /// No description provided for @importExplain.
  ///
  /// In de, this message translates to:
  /// **'Füge den Link einer Rezeptseite ein. Der Server liest Zutaten, Schritte und Foto aus; du prüfst alles vor dem Speichern.'**
  String get importExplain;

  /// No description provided for @importButton.
  ///
  /// In de, this message translates to:
  /// **'Rezept holen'**
  String get importButton;

  /// No description provided for @importIncomplete.
  ///
  /// In de, this message translates to:
  /// **'Nicht alles gefunden – bitte Zutaten und Schritte prüfen.'**
  String get importIncomplete;

  /// No description provided for @recipeSaved.
  ///
  /// In de, this message translates to:
  /// **'Rezept gespeichert'**
  String get recipeSaved;

  /// No description provided for @groupPersonal.
  ///
  /// In de, this message translates to:
  /// **'Persönlich'**
  String get groupPersonal;

  /// No description provided for @groupRecipes.
  ///
  /// In de, this message translates to:
  /// **'Rezepte'**
  String get groupRecipes;

  /// No description provided for @groupServer.
  ///
  /// In de, this message translates to:
  /// **'Server'**
  String get groupServer;

  /// No description provided for @groupAbout.
  ///
  /// In de, this message translates to:
  /// **'Über'**
  String get groupAbout;

  /// No description provided for @signedInAs.
  ///
  /// In de, this message translates to:
  /// **'{user} · {server}'**
  String signedInAs(String user, String server);

  /// No description provided for @showMealplan.
  ///
  /// In de, this message translates to:
  /// **'Wochenplan'**
  String get showMealplan;

  /// No description provided for @showShopping.
  ///
  /// In de, this message translates to:
  /// **'Einkauf'**
  String get showShopping;

  /// No description provided for @allow.
  ///
  /// In de, this message translates to:
  /// **'Erlauben'**
  String get allow;

  /// No description provided for @exactAlarmTitle.
  ///
  /// In de, this message translates to:
  /// **'Timer pünktlich melden'**
  String get exactAlarmTitle;

  /// No description provided for @exactAlarmText.
  ///
  /// In de, this message translates to:
  /// **'Damit ein Timer auch bei gesperrtem Handy pünktlich meldet, braucht die App die Erlaubnis „Wecker und Erinnerungen“. Ohne sie kommt die Meldung unter Umständen einige Minuten später.'**
  String get exactAlarmText;

  /// No description provided for @showShoppingHint.
  ///
  /// In de, this message translates to:
  /// **'Reiter „Einkauf“ anzeigen'**
  String get showShoppingHint;

  /// No description provided for @showMealplanHint.
  ///
  /// In de, this message translates to:
  /// **'Reiter „Plan“ und Wocheneinkauf anzeigen'**
  String get showMealplanHint;

  /// No description provided for @keepScreenOn.
  ///
  /// In de, this message translates to:
  /// **'Bildschirm beim Kochen anlassen'**
  String get keepScreenOn;

  /// No description provided for @keepScreenOnHint.
  ///
  /// In de, this message translates to:
  /// **'Im Kochmodus geht das Display nicht aus'**
  String get keepScreenOnHint;

  /// No description provided for @changePassword.
  ///
  /// In de, this message translates to:
  /// **'Passwort ändern'**
  String get changePassword;

  /// No description provided for @currentPassword.
  ///
  /// In de, this message translates to:
  /// **'Bisheriges Passwort'**
  String get currentPassword;

  /// No description provided for @newPassword.
  ///
  /// In de, this message translates to:
  /// **'Neues Passwort'**
  String get newPassword;

  /// No description provided for @passwordChanged.
  ///
  /// In de, this message translates to:
  /// **'Passwort geändert. Andere Geräte müssen sich neu anmelden.'**
  String get passwordChanged;

  /// No description provided for @manageCategories.
  ///
  /// In de, this message translates to:
  /// **'Kategorien'**
  String get manageCategories;

  /// No description provided for @manageTags.
  ///
  /// In de, this message translates to:
  /// **'Schlagwörter'**
  String get manageTags;

  /// No description provided for @exportImport.
  ///
  /// In de, this message translates to:
  /// **'Sichern und einlesen'**
  String get exportImport;

  /// No description provided for @exportImportHint.
  ///
  /// In de, this message translates to:
  /// **'Alle Rezepte als Datei'**
  String get exportImportHint;

  /// No description provided for @users.
  ///
  /// In de, this message translates to:
  /// **'Benutzer'**
  String get users;

  /// No description provided for @backups.
  ///
  /// In de, this message translates to:
  /// **'Sicherungen'**
  String get backups;

  /// No description provided for @about.
  ///
  /// In de, this message translates to:
  /// **'Über Codex Culinarium'**
  String get about;

  /// No description provided for @signOutQ.
  ///
  /// In de, this message translates to:
  /// **'Wirklich abmelden?'**
  String get signOutQ;

  /// No description provided for @changeServer.
  ///
  /// In de, this message translates to:
  /// **'Server wechseln'**
  String get changeServer;

  /// No description provided for @changeServerQ.
  ///
  /// In de, this message translates to:
  /// **'Server wechseln?'**
  String get changeServerQ;

  /// No description provided for @changeServerText.
  ///
  /// In de, this message translates to:
  /// **'Du wirst abgemeldet und kannst eine andere Serveradresse eingeben.'**
  String get changeServerText;

  /// No description provided for @listCode.
  ///
  /// In de, this message translates to:
  /// **'Listen-ID'**
  String get listCode;

  /// No description provided for @listCodeHint.
  ///
  /// In de, this message translates to:
  /// **'ID aus GoodsList („Liste teilen“)'**
  String get listCodeHint;

  /// No description provided for @goodslistUrl.
  ///
  /// In de, this message translates to:
  /// **'Adresse des GoodsList-Servers'**
  String get goodslistUrl;

  /// No description provided for @saveAndTest.
  ///
  /// In de, this message translates to:
  /// **'Speichern und testen'**
  String get saveAndTest;

  /// No description provided for @goodslistOk.
  ///
  /// In de, this message translates to:
  /// **'Verbunden mit der Liste „{name}“.'**
  String goodslistOk(String name);

  /// No description provided for @categoriesExplain.
  ///
  /// In de, this message translates to:
  /// **'Reihenfolge per Griff rechts verschieben; so erscheinen die Kategorien in der Rezeptliste. Gelöschte Kategorien nehmen ihre Rezepte nicht mit.'**
  String get categoriesExplain;

  /// No description provided for @deleteCategoryQ.
  ///
  /// In de, this message translates to:
  /// **'Kategorie „{name}“ löschen?'**
  String deleteCategoryQ(String name);

  /// No description provided for @deleteCategoryText.
  ///
  /// In de, this message translates to:
  /// **'Die Rezepte bleiben erhalten, nur ohne Kategorie.'**
  String get deleteCategoryText;

  /// No description provided for @tagsExplain.
  ///
  /// In de, this message translates to:
  /// **'Umbenennen auf einen vorhandenen Namen führt beide Schlagwörter zusammen.'**
  String get tagsExplain;

  /// No description provided for @noTags.
  ///
  /// In de, this message translates to:
  /// **'Noch keine Schlagwörter.'**
  String get noTags;

  /// No description provided for @deleteTagQ.
  ///
  /// In de, this message translates to:
  /// **'Schlagwort „{name}“ löschen?'**
  String deleteTagQ(String name);

  /// No description provided for @exportExplain.
  ///
  /// In de, this message translates to:
  /// **'Speichert alle Rezepte in einer Datei, auf Wunsch mit Fotos. Damit kannst du sie aufheben oder auf einen anderen Codex Culinarium-Server übertragen.'**
  String get exportExplain;

  /// No description provided for @exportWithPhotos.
  ///
  /// In de, this message translates to:
  /// **'Mit Fotos'**
  String get exportWithPhotos;

  /// No description provided for @exportButton.
  ///
  /// In de, this message translates to:
  /// **'Rezepte sichern'**
  String get exportButton;

  /// No description provided for @exportDone.
  ///
  /// In de, this message translates to:
  /// **'Datei gespeichert'**
  String get exportDone;

  /// No description provided for @importFileExplain.
  ///
  /// In de, this message translates to:
  /// **'Liest eine Sicherung von Codex Culinarium oder eine JSON-Datei mit schema.org-Rezepten ein. Rezepte, deren Name es schon gibt, werden übersprungen.'**
  String get importFileExplain;

  /// No description provided for @importFileButton.
  ///
  /// In de, this message translates to:
  /// **'Datei einlesen'**
  String get importFileButton;

  /// No description provided for @importDone.
  ///
  /// In de, this message translates to:
  /// **'{imported} eingelesen, {skipped} übersprungen'**
  String importDone(int imported, int skipped);

  /// No description provided for @newUser.
  ///
  /// In de, this message translates to:
  /// **'Neuer Benutzer'**
  String get newUser;

  /// No description provided for @newPasswordOptional.
  ///
  /// In de, this message translates to:
  /// **'Neues Passwort (leer = unverändert)'**
  String get newPasswordOptional;

  /// No description provided for @rightEdit.
  ///
  /// In de, this message translates to:
  /// **'Darf Rezepte und den Wochenplan ändern'**
  String get rightEdit;

  /// No description provided for @rightEditShort.
  ///
  /// In de, this message translates to:
  /// **'Bearbeiten'**
  String get rightEditShort;

  /// No description provided for @rightPassword.
  ///
  /// In de, this message translates to:
  /// **'Darf eigenes Passwort ändern'**
  String get rightPassword;

  /// No description provided for @rightAdmin.
  ///
  /// In de, this message translates to:
  /// **'Administrator'**
  String get rightAdmin;

  /// No description provided for @rightReadOnly.
  ///
  /// In de, this message translates to:
  /// **'Nur lesen'**
  String get rightReadOnly;

  /// No description provided for @deleteUserQ.
  ///
  /// In de, this message translates to:
  /// **'Benutzer „{name}“ löschen?'**
  String deleteUserQ(String name);

  /// No description provided for @backupsExplain.
  ///
  /// In de, this message translates to:
  /// **'Der Server sichert die Datenbank jede Nacht und kurz nach Änderungen; je Art bleiben die letzten sieben. Zurückgespielt wird beim nächsten Neustart des Containers. Fotos liegen im Datenordner und sind darin enthalten, wenn du den ganzen Datenordner sicherst.'**
  String get backupsExplain;

  /// No description provided for @backupNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt sichern'**
  String get backupNow;

  /// No description provided for @restorePending.
  ///
  /// In de, this message translates to:
  /// **'Eine Sicherung wird beim nächsten Neustart zurückgespielt.'**
  String get restorePending;

  /// No description provided for @restore.
  ///
  /// In de, this message translates to:
  /// **'Zurückspielen'**
  String get restore;

  /// No description provided for @restoreQ.
  ///
  /// In de, this message translates to:
  /// **'Sicherung zurückspielen?'**
  String get restoreQ;

  /// No description provided for @restoreText.
  ///
  /// In de, this message translates to:
  /// **'Beim nächsten Neustart des Servers ersetzt sie den jetzigen Stand. Der jetzige Stand wird vorher selbst gesichert. Alle Geräte übernehmen die Sicherung ganz: Was seitdem dazukam oder noch nicht abgeglichen ist, entfällt.'**
  String get restoreText;

  /// No description provided for @backupNightly.
  ///
  /// In de, this message translates to:
  /// **'Nächtlich'**
  String get backupNightly;

  /// No description provided for @backupChange.
  ///
  /// In de, this message translates to:
  /// **'Nach Änderung'**
  String get backupChange;

  /// No description provided for @backupManual.
  ///
  /// In de, this message translates to:
  /// **'Von Hand'**
  String get backupManual;

  /// No description provided for @backupBeforeRestore.
  ///
  /// In de, this message translates to:
  /// **'Vor dem Zurückspielen'**
  String get backupBeforeRestore;

  /// No description provided for @appVersion.
  ///
  /// In de, this message translates to:
  /// **'App {version}'**
  String appVersion(String version);

  /// No description provided for @serverVersion.
  ///
  /// In de, this message translates to:
  /// **'Server {version}'**
  String serverVersion(String version);

  /// No description provided for @licenses.
  ///
  /// In de, this message translates to:
  /// **'Lizenzen'**
  String get licenses;

  /// No description provided for @aboutCoffee.
  ///
  /// In de, this message translates to:
  /// **'Wenn du das Projekt unterstützen willst, freue ich mich über einen Kaffee. Codex Culinarium bleibt kostenlos und freie Software.'**
  String get aboutCoffee;

  /// No description provided for @aboutLicence.
  ///
  /// In de, this message translates to:
  /// **'Freie Software unter der GNU Affero General Public License, Version 3.'**
  String get aboutLicence;

  /// No description provided for @aboutSource.
  ///
  /// In de, this message translates to:
  /// **'Quellcode'**
  String get aboutSource;

  /// No description provided for @aboutReport.
  ///
  /// In de, this message translates to:
  /// **'Problem melden'**
  String get aboutReport;

  /// No description provided for @aboutNotesTitle.
  ///
  /// In de, this message translates to:
  /// **'Zweckbestimmung und Hinweise'**
  String get aboutNotesTitle;

  /// No description provided for @aboutNote1Title.
  ///
  /// In de, this message translates to:
  /// **'1. Wofür Codex Culinarium gedacht ist.'**
  String get aboutNote1Title;

  /// No description provided for @aboutNote1Text.
  ///
  /// In de, this message translates to:
  /// **'Deine eigenen Rezepte auf deinem eigenen Server – zum Sammeln, Planen, Einkaufen und Kochen in der App und im Browser.'**
  String get aboutNote1Text;

  /// No description provided for @aboutNote2Title.
  ///
  /// In de, this message translates to:
  /// **'2. Rezepte aus dem Internet.'**
  String get aboutNote2Title;

  /// No description provided for @aboutNote2Text.
  ///
  /// In de, this message translates to:
  /// **'Der Import übernimmt Rezepte nur für deinen privaten Gebrauch. Rechte an Texten und Fotos bleiben bei ihren Urhebern.'**
  String get aboutNote2Text;

  /// No description provided for @aboutNote3Title.
  ///
  /// In de, this message translates to:
  /// **'3. Betrieb.'**
  String get aboutNote3Title;

  /// No description provided for @aboutNote3Text.
  ///
  /// In de, this message translates to:
  /// **'Gedacht für das Heimnetz oder den Zugriff per VPN. Wer den Server direkt aus dem Internet erreichbar macht, ist selbst für Absicherung und Updates verantwortlich.'**
  String get aboutNote3Text;

  /// No description provided for @aboutNote4Title.
  ///
  /// In de, this message translates to:
  /// **'4. Daten sichern.'**
  String get aboutNote4Title;

  /// No description provided for @aboutNote4Text.
  ///
  /// In de, this message translates to:
  /// **'Den Datenordner des Servers (Datenbank, Fotos, Sicherungen) regelmäßig zusätzlich auf einem anderen Datenträger sichern.'**
  String get aboutNote4Text;

  /// No description provided for @aboutNote5Title.
  ///
  /// In de, this message translates to:
  /// **'5. Open Source.'**
  String get aboutNote5Title;

  /// No description provided for @aboutNote5Text.
  ///
  /// In de, this message translates to:
  /// **'Kostenlos und außerhalb einer Geschäftstätigkeit bereitgestellt; der Quellcode ist öffentlich.'**
  String get aboutNote5Text;

  /// No description provided for @aboutNote6Title.
  ///
  /// In de, this message translates to:
  /// **'6. Kontakt.'**
  String get aboutNote6Title;

  /// No description provided for @aboutNote6Text.
  ///
  /// In de, this message translates to:
  /// **'Fehler und Sicherheitslücken bitte über „Problem melden“ auf GitHub melden.'**
  String get aboutNote6Text;

  /// No description provided for @privacyTitle.
  ///
  /// In de, this message translates to:
  /// **'Datenschutz'**
  String get privacyTitle;

  /// No description provided for @privacy1.
  ///
  /// In de, this message translates to:
  /// **'Die App arbeitet auf deinem Gerät und spricht nur mit Adressen, die du selbst angibst: deinem Server, deinem GoodsList-Server und den Rezeptseiten, die du importierst. Sie überträgt keine Daten an den Entwickler und enthält keine Werbung, keine Analyse und keine Absturzberichte. Deinen Server und GoodsList erreicht sie unverschlüsselt per http nur im lokalen Netz, sonst nur per https.'**
  String get privacy1;

  /// No description provided for @privacy2.
  ///
  /// In de, this message translates to:
  /// **'Auf dem Gerät liegen Rezepte, Fotos, Wochenplan, Timer und Einstellungen, die Anmeldung im geschützten Speicher des Systems. Fotos zu einem Rezept gehen nur an deinen Server. Den Text auf einer fotografierten Rezeptseite erkennt das Gerät selbst; dieses Foto wird nicht übertragen.'**
  String get privacy2;

  /// No description provided for @privacyWeb.
  ///
  /// In de, this message translates to:
  /// **'Im Browser kommen alle Rezepte vom Server. Anmeldung, Konto, Einstellungen, abgehakte Zutaten und Timer liegen im lokalen Speicher deines Browsers. Es gibt keine Cookies, keine Werbung und keine Analyse.'**
  String get privacyWeb;

  /// No description provided for @privacy3.
  ///
  /// In de, this message translates to:
  /// **'Für die Daten auf dem Server ist sein Betreiber verantwortlich, in der Regel du selbst. Der Server sendet nur auf deine Aktion etwas nach außen: Der Import in der Weboberfläche ruft die angegebene Rezeptseite und ihr Foto ab, „Einkaufen“ schickt die gewählten Zutaten an den eingestellten GoodsList-Server.'**
  String get privacy3;

  /// No description provided for @privacy4.
  ///
  /// In de, this message translates to:
  /// **'Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername und IP-Adresse in sein Protokoll. Die Einträge bleiben so lange, wie Docker das Container-Protokoll aufbewahrt.'**
  String get privacy4;

  /// No description provided for @privacyFull.
  ///
  /// In de, this message translates to:
  /// **'Vollständige Datenschutzerklärung'**
  String get privacyFull;

  /// No description provided for @imprintTitle.
  ///
  /// In de, this message translates to:
  /// **'Impressum'**
  String get imprintTitle;

  /// No description provided for @imprintProvider.
  ///
  /// In de, this message translates to:
  /// **'Anbieter der Software und verantwortlich für den Inhalt'**
  String get imprintProvider;

  /// No description provided for @imprintCountry.
  ///
  /// In de, this message translates to:
  /// **'Deutschland'**
  String get imprintCountry;

  /// No description provided for @imprintFull.
  ///
  /// In de, this message translates to:
  /// **'Impressum auf der Website'**
  String get imprintFull;

  /// No description provided for @errConflict.
  ///
  /// In de, this message translates to:
  /// **'Das Rezept wurde inzwischen woanders geändert.'**
  String get errConflict;

  /// No description provided for @conflictsBanner.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Rezept wurde hier und am Server geändert – bitte klären} other{{count} Rezepte wurden hier und am Server geändert – bitte klären}}'**
  String conflictsBanner(int count);

  /// No description provided for @conflictsTitle.
  ///
  /// In de, this message translates to:
  /// **'Unterschiedliche Fassungen'**
  String get conflictsTitle;

  /// No description provided for @conflictsExplain.
  ///
  /// In de, this message translates to:
  /// **'Diese Rezepte wurden auf diesem Gerät und gleichzeitig woanders geändert. Wähle je Rezept, welche Fassung gilt. Die andere wird verworfen.'**
  String get conflictsExplain;

  /// No description provided for @noConflicts.
  ///
  /// In de, this message translates to:
  /// **'Alles abgeglichen'**
  String get noConflicts;

  /// No description provided for @versionMine.
  ///
  /// In de, this message translates to:
  /// **'Auf diesem Gerät'**
  String get versionMine;

  /// No description provided for @versionServer.
  ///
  /// In de, this message translates to:
  /// **'Auf dem Server'**
  String get versionServer;

  /// No description provided for @versionDeleted.
  ///
  /// In de, this message translates to:
  /// **'Gelöscht'**
  String get versionDeleted;

  /// No description provided for @changedAt.
  ///
  /// In de, this message translates to:
  /// **'Geändert'**
  String get changedAt;

  /// No description provided for @stepsCount.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Schritt} other{{count} Schritte}}'**
  String stepsCount(int count);

  /// No description provided for @keepMine.
  ///
  /// In de, this message translates to:
  /// **'Diese behalten'**
  String get keepMine;

  /// No description provided for @takeServer.
  ///
  /// In de, this message translates to:
  /// **'Server übernehmen'**
  String get takeServer;

  /// No description provided for @keepDeleted.
  ///
  /// In de, this message translates to:
  /// **'Gelöscht lassen'**
  String get keepDeleted;

  /// No description provided for @takeDeleted.
  ///
  /// In de, this message translates to:
  /// **'Auch hier löschen'**
  String get takeDeleted;

  /// No description provided for @recipeGone.
  ///
  /// In de, this message translates to:
  /// **'Dieses Rezept gibt es nicht mehr.'**
  String get recipeGone;

  /// No description provided for @groupSync.
  ///
  /// In de, this message translates to:
  /// **'Abgleich'**
  String get groupSync;

  /// No description provided for @syncRunning.
  ///
  /// In de, this message translates to:
  /// **'Gleiche ab …'**
  String get syncRunning;

  /// No description provided for @syncDone.
  ///
  /// In de, this message translates to:
  /// **'Abgeglichen'**
  String get syncDone;

  /// No description provided for @syncOffline.
  ///
  /// In de, this message translates to:
  /// **'Server nicht erreichbar – Änderungen werden später abgeglichen'**
  String get syncOffline;

  /// No description provided for @syncError.
  ///
  /// In de, this message translates to:
  /// **'Abgleich fehlgeschlagen ({code})'**
  String syncError(String code);

  /// No description provided for @syncNow.
  ///
  /// In de, this message translates to:
  /// **'Jetzt abgleichen'**
  String get syncNow;

  /// No description provided for @lastSync.
  ///
  /// In de, this message translates to:
  /// **'Zuletzt um {time}'**
  String lastSync(String time);

  /// No description provided for @markFavorite.
  ///
  /// In de, this message translates to:
  /// **'Als Favorit markieren'**
  String get markFavorite;

  /// No description provided for @unmarkFavorite.
  ///
  /// In de, this message translates to:
  /// **'Kein Favorit mehr'**
  String get unmarkFavorite;

  /// No description provided for @nutrition.
  ///
  /// In de, this message translates to:
  /// **'Nährwerte'**
  String get nutrition;

  /// No description provided for @perServing.
  ///
  /// In de, this message translates to:
  /// **'pro Portion'**
  String get perServing;

  /// No description provided for @nutritionPerServing.
  ///
  /// In de, this message translates to:
  /// **'Nährwerte pro Portion'**
  String get nutritionPerServing;

  /// No description provided for @nutritionHint.
  ///
  /// In de, this message translates to:
  /// **'Kommen beim Import mit, wenn die Seite sie angibt. Leere Felder erscheinen nicht im Rezept.'**
  String get nutritionHint;

  /// No description provided for @energy.
  ///
  /// In de, this message translates to:
  /// **'Brennwert'**
  String get energy;

  /// No description provided for @protein.
  ///
  /// In de, this message translates to:
  /// **'Eiweiß'**
  String get protein;

  /// No description provided for @fat.
  ///
  /// In de, this message translates to:
  /// **'Fett'**
  String get fat;

  /// No description provided for @carbs.
  ///
  /// In de, this message translates to:
  /// **'Kohlenhydrate'**
  String get carbs;

  /// No description provided for @importFromPhoto.
  ///
  /// In de, this message translates to:
  /// **'Aus einem Foto'**
  String get importFromPhoto;

  /// No description provided for @importFromPhotoHint.
  ///
  /// In de, this message translates to:
  /// **'Kochbuch, Zeitschrift oder Zettel abfotografieren'**
  String get importFromPhotoHint;

  /// No description provided for @importFromText.
  ///
  /// In de, this message translates to:
  /// **'Aus einem Text'**
  String get importFromText;

  /// No description provided for @importFromTextHint.
  ///
  /// In de, this message translates to:
  /// **'Aus WhatsApp, E-Mail oder PDF einfügen'**
  String get importFromTextHint;

  /// No description provided for @textExplain.
  ///
  /// In de, this message translates to:
  /// **'Den ganzen Text einfügen. Titel, Zutaten und Schritte trennt die App selbst.'**
  String get textExplain;

  /// No description provided for @checkTitle.
  ///
  /// In de, this message translates to:
  /// **'Kurz prüfen'**
  String get checkTitle;

  /// No description provided for @checkExplain.
  ///
  /// In de, this message translates to:
  /// **'Steht etwas an der falschen Stelle? Rechts antippen und ändern.'**
  String get checkExplain;

  /// No description provided for @checkUnsure.
  ///
  /// In de, this message translates to:
  /// **'Zeilen mit Ausrufezeichen waren schlecht lesbar.'**
  String get checkUnsure;

  /// No description provided for @toRecipe.
  ///
  /// In de, this message translates to:
  /// **'Weiter zum Rezept'**
  String get toRecipe;

  /// No description provided for @kindTitle.
  ///
  /// In de, this message translates to:
  /// **'Titel'**
  String get kindTitle;

  /// No description provided for @kindServings.
  ///
  /// In de, this message translates to:
  /// **'Portionen'**
  String get kindServings;

  /// No description provided for @kindTime.
  ///
  /// In de, this message translates to:
  /// **'Zeit'**
  String get kindTime;

  /// No description provided for @kindGroup.
  ///
  /// In de, this message translates to:
  /// **'Gruppe'**
  String get kindGroup;

  /// No description provided for @kindIngredient.
  ///
  /// In de, this message translates to:
  /// **'Zutat'**
  String get kindIngredient;

  /// No description provided for @kindStep.
  ///
  /// In de, this message translates to:
  /// **'Schritt'**
  String get kindStep;

  /// No description provided for @kindSkip.
  ///
  /// In de, this message translates to:
  /// **'Weglassen'**
  String get kindSkip;

  /// No description provided for @pageOf.
  ///
  /// In de, this message translates to:
  /// **'Seite {n} von {total}'**
  String pageOf(int n, int total);

  /// No description provided for @morePages.
  ///
  /// In de, this message translates to:
  /// **'Weitere Seite'**
  String get morePages;

  /// No description provided for @photoStaysHere.
  ///
  /// In de, this message translates to:
  /// **'Das Foto wird nur auf diesem Gerät gelesen.'**
  String get photoStaysHere;

  /// No description provided for @readingPhoto.
  ///
  /// In de, this message translates to:
  /// **'Text wird gelesen …'**
  String get readingPhoto;

  /// No description provided for @noTextFound.
  ///
  /// In de, this message translates to:
  /// **'Auf dem Foto wurde kein Text erkannt. Fotografiere die Seite gerade, scharf und mit gutem Licht.'**
  String get noTextFound;

  /// No description provided for @sendRecipe.
  ///
  /// In de, this message translates to:
  /// **'Rezept verschicken'**
  String get sendRecipe;

  /// No description provided for @sendRecipeMenu.
  ///
  /// In de, this message translates to:
  /// **'Verschicken'**
  String get sendRecipeMenu;

  /// No description provided for @sendWithPhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto mitschicken'**
  String get sendWithPhoto;

  /// No description provided for @sendWithPhotoHint.
  ///
  /// In de, this message translates to:
  /// **'Manche Messenger kürzen dann lange Texte'**
  String get sendWithPhotoHint;

  /// No description provided for @sendAmounts.
  ///
  /// In de, this message translates to:
  /// **'Mengen für {servings}, wie gerade eingestellt'**
  String sendAmounts(String servings);

  /// No description provided for @asText.
  ///
  /// In de, this message translates to:
  /// **'Als Text'**
  String get asText;

  /// No description provided for @asTextHint.
  ///
  /// In de, this message translates to:
  /// **'Für WhatsApp, Signal oder E-Mail'**
  String get asTextHint;

  /// No description provided for @asPdf.
  ///
  /// In de, this message translates to:
  /// **'Als PDF'**
  String get asPdf;

  /// No description provided for @asPdfHint.
  ///
  /// In de, this message translates to:
  /// **'Rezeptblatt auf A4, wie beim Drucken'**
  String get asPdfHint;

  /// No description provided for @copyText.
  ///
  /// In de, this message translates to:
  /// **'Text kopieren'**
  String get copyText;

  /// No description provided for @textCopied.
  ///
  /// In de, this message translates to:
  /// **'Text kopiert'**
  String get textCopied;

  /// No description provided for @source.
  ///
  /// In de, this message translates to:
  /// **'Quelle'**
  String get source;

  /// No description provided for @printRecipe.
  ///
  /// In de, this message translates to:
  /// **'Drucken'**
  String get printRecipe;

  /// No description provided for @otherDate.
  ///
  /// In de, this message translates to:
  /// **'Anderes Datum …'**
  String get otherDate;

  /// No description provided for @useAsCover.
  ///
  /// In de, this message translates to:
  /// **'Als Titelbild verwenden'**
  String get useAsCover;

  /// No description provided for @addMorePhotos.
  ///
  /// In de, this message translates to:
  /// **'Weitere Fotos hinzufügen'**
  String get addMorePhotos;

  /// No description provided for @photoOf.
  ///
  /// In de, this message translates to:
  /// **'Foto {index} von {count}'**
  String photoOf(int index, int count);

  /// No description provided for @shareImporting.
  ///
  /// In de, this message translates to:
  /// **'Geteilte Rezepte werden übernommen ({count}) …'**
  String shareImporting(int count);

  /// No description provided for @shareImported.
  ///
  /// In de, this message translates to:
  /// **'Aus dem Teilen-Menü übernommen: {count}'**
  String shareImported(int count);

  /// No description provided for @shareFailed.
  ///
  /// In de, this message translates to:
  /// **'Nicht übernommen ({host}): {reason}'**
  String shareFailed(String host, String reason);

  /// No description provided for @shareWaiting.
  ///
  /// In de, this message translates to:
  /// **'Ohne Verbindung, wartet noch: {count}'**
  String shareWaiting(int count);

  /// No description provided for @importNoPhoto.
  ///
  /// In de, this message translates to:
  /// **'Foto konnte nicht geladen werden ({reason}).'**
  String importNoPhoto(String reason);

  /// No description provided for @noServer.
  ///
  /// In de, this message translates to:
  /// **'Ohne Server'**
  String get noServer;

  /// No description provided for @noServerHint.
  ///
  /// In de, this message translates to:
  /// **'Alles liegt auf diesem Gerät. Mit einem Server gleichst du mit anderen Geräten ab.'**
  String get noServerHint;

  /// No description provided for @connectServer.
  ///
  /// In de, this message translates to:
  /// **'Verbinden'**
  String get connectServer;

  /// No description provided for @orWithoutServer.
  ///
  /// In de, this message translates to:
  /// **'Kein Server? Kein Problem.'**
  String get orWithoutServer;

  /// No description provided for @useWithoutServer.
  ///
  /// In de, this message translates to:
  /// **'Ohne Server nutzen'**
  String get useWithoutServer;

  /// No description provided for @signOutHint.
  ///
  /// In de, this message translates to:
  /// **'Die Rezepte bleiben auf diesem Gerät.'**
  String get signOutHint;

  /// No description provided for @goodslist.
  ///
  /// In de, this message translates to:
  /// **'GoodsList'**
  String get goodslist;

  /// No description provided for @goodslistAuthor.
  ///
  /// In de, this message translates to:
  /// **'Name in der Liste'**
  String get goodslistAuthor;

  /// No description provided for @goodslistExplain.
  ///
  /// In de, this message translates to:
  /// **'Codex Culinarium schreibt Zutaten direkt in deine GoodsList-Liste. Trag die Adresse deines GoodsList-Servers ein (IP und Port reichen, z. B. 192.168.178.30:8080) und die Listen-ID. Den Namen, unter dem die Zutaten in der Liste stehen, kannst du ändern. Ist GoodsList gerade nicht erreichbar, merkt sich die App die Zutaten und schickt sie nach. Mit Server gelten die Angaben für dein Konto – auf allen Geräten und in der Weboberfläche.'**
  String get goodslistExplain;

  /// No description provided for @shoppingQueued.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{GoodsList nicht erreichbar – 1 Zutat wird nachgesendet} other{GoodsList nicht erreichbar – {count} Zutaten werden nachgesendet}}'**
  String shoppingQueued(int count);

  /// No description provided for @shoppingPending.
  ///
  /// In de, this message translates to:
  /// **'{count, plural, =1{1 Zutat wartet auf GoodsList.} other{{count} Zutaten warten auf GoodsList.}}'**
  String shoppingPending(int count);

  /// No description provided for @shareExisting.
  ///
  /// In de, this message translates to:
  /// **'Schon vorhanden, nicht noch einmal angelegt: {names}'**
  String shareExisting(String names);

  /// No description provided for @duplicateTitle.
  ///
  /// In de, this message translates to:
  /// **'Dieses Rezept gibt es schon'**
  String get duplicateTitle;

  /// No description provided for @duplicateText.
  ///
  /// In de, this message translates to:
  /// **'„{name}“ stammt von derselben Seite und ist schon in deinen Rezepten.'**
  String duplicateText(String name);

  /// No description provided for @duplicateOpen.
  ///
  /// In de, this message translates to:
  /// **'Vorhandenes öffnen'**
  String get duplicateOpen;

  /// No description provided for @duplicateCreate.
  ///
  /// In de, this message translates to:
  /// **'Trotzdem neu anlegen'**
  String get duplicateCreate;
}

class _LDelegate extends LocalizationsDelegate<L> {
  const _LDelegate();

  @override
  Future<L> load(Locale locale) {
    return SynchronousFuture<L>(lookupL(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['de', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_LDelegate old) => false;
}

L lookupL(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'de':
      return LDe();
    case 'en':
      return LEn();
  }

  throw FlutterError(
    'L.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
