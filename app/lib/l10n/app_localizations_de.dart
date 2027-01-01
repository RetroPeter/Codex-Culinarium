// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for German (`de`).
class LDe extends L {
  LDe([String locale = 'de']) : super(locale);

  @override
  String get decimal => ',';

  @override
  String get tabRecipes => 'Rezepte';

  @override
  String get tabPlan => 'Plan';

  @override
  String get tabShopping => 'Einkauf';

  @override
  String get tabSettings => 'Einstellungen';

  @override
  String get cancel => 'Abbrechen';

  @override
  String get save => 'Speichern';

  @override
  String get delete => 'Löschen';

  @override
  String get edit => 'Bearbeiten';

  @override
  String get add => 'Hinzufügen';

  @override
  String get apply => 'Übernehmen';

  @override
  String get remove => 'Entfernen';

  @override
  String get rename => 'Umbenennen';

  @override
  String get retry => 'Erneut versuchen';

  @override
  String get reload => 'Neu laden';

  @override
  String get close => 'Schließen';

  @override
  String get start => 'Starten';

  @override
  String get back => 'Zurück';

  @override
  String get next => 'Weiter';

  @override
  String get done => 'Fertig';

  @override
  String get today => 'HEUTE';

  @override
  String get loadFailed => 'Laden fehlgeschlagen';

  @override
  String get serverIntro =>
      'Gib die Adresse deines Codex Culinarium-Servers ein. Ohne http(s):// probiert die App zuerst https, dann http (http nur im Heimnetz und per VPN).';

  @override
  String get serverAddress => 'Serveradresse';

  @override
  String get connect => 'Verbinden';

  @override
  String get setupIntro =>
      'Willkommen! Lege das erste Konto an. Es wird Administrator.';

  @override
  String get username => 'Benutzername';

  @override
  String get displayName => 'Anzeigename';

  @override
  String get password => 'Passwort';

  @override
  String get passwordRepeat => 'Passwort wiederholen';

  @override
  String get passwordsDiffer => 'Die Passwörter stimmen nicht überein.';

  @override
  String get createAccount => 'Konto anlegen';

  @override
  String get signIn => 'Anmelden';

  @override
  String get signOut => 'Abmelden';

  @override
  String otherServer(String url) {
    return 'Anderer Server (jetzt: $url)';
  }

  @override
  String get serverUnreachable =>
      'Der Server ist gerade nicht erreichbar. Bist du im Heimnetz oder per VPN verbunden?';

  @override
  String get appearance => 'Darstellung';

  @override
  String get appearanceSystem => 'System';

  @override
  String get appearanceLight => 'Hell';

  @override
  String get appearanceDark => 'Dunkel';

  @override
  String get language => 'Sprache';

  @override
  String get errNetwork => 'Keine Verbindung zum Server.';

  @override
  String get errCredentials => 'Benutzername oder Passwort falsch.';

  @override
  String get errTooMany =>
      'Zu viele Fehlversuche. Bitte später erneut versuchen.';

  @override
  String get errPasswordShort => 'Das Passwort braucht mindestens 8 Zeichen.';

  @override
  String get errWrongPassword => 'Das bisherige Passwort stimmt nicht.';

  @override
  String get errPasswordDisabled =>
      'Für dieses Konto ist das Ändern des Passworts gesperrt.';

  @override
  String get errExists => 'Das gibt es schon.';

  @override
  String get errForbidden => 'Dafür fehlt dir die Berechtigung.';

  @override
  String get errInvalidUrl => 'Das ist keine gültige Adresse.';

  @override
  String get errHttpsRequired =>
      'Unverschlüsseltes http geht nur im lokalen Netz. Nimm https oder verbinde dich per VPN und nutze die lokale Adresse.';

  @override
  String get errWrongServer => 'Dies ist kein Codex Culinarium Server.';

  @override
  String get errCertificate =>
      'Das Zertifikat dieses Servers ist nicht vertrauenswürdig. Zur Sicherheit weicht die App dann nicht auf http aus.';

  @override
  String get errAddressNotAllowed =>
      'Adressen im Heimnetz kann der Import aus Sicherheitsgründen nicht abrufen.';

  @override
  String get errPageUnreachable => 'Die Seite ließ sich nicht laden.';

  @override
  String get errNoRecipe => 'Auf dieser Seite wurde kein Rezept gefunden.';

  @override
  String get errTooLarge => 'Die Datei ist zu groß.';

  @override
  String get errInvalidImage => 'Das Bild ließ sich nicht lesen.';

  @override
  String get errInvalidFile => 'Die Datei ist keine Rezeptsicherung.';

  @override
  String get errWrongGoodslist => 'Dies ist kein GoodsList Server.';

  @override
  String get errGoodslistMissing => 'GoodsList ist noch nicht eingerichtet.';

  @override
  String get errGoodslistUnreachable => 'GoodsList ist nicht erreichbar.';

  @override
  String get errGoodslistList =>
      'Die GoodsList-Liste wurde nicht gefunden. Stimmt der Listencode?';

  @override
  String get errGoodslistBusy =>
      'GoodsList ist gerade ausgelastet. Bitte gleich noch einmal.';

  @override
  String get errSelf => 'Das geht beim eigenen Konto nicht.';

  @override
  String get errName => 'Der Name ist ungültig.';

  @override
  String get errNameMissing => 'Bitte einen Namen eingeben.';

  @override
  String get errServings => 'Bitte eine gültige Portionenzahl eingeben.';

  @override
  String errAmount(String text) {
    return '„$text“ ist keine gültige Menge.';
  }

  @override
  String errUnknown(String code) {
    return 'Unerwarteter Fehler ($code).';
  }

  @override
  String get searchHint => 'Rezept oder Zutat suchen';

  @override
  String get filterAll => 'Alle';

  @override
  String get filterFavorites => 'Favoriten';

  @override
  String get filterWant => 'Will ich kochen';

  @override
  String get tags => 'Schlagwörter';

  @override
  String get showGrid => 'Als Raster zeigen';

  @override
  String get showList => 'Als Liste zeigen';

  @override
  String get uncategorized => 'Ohne Kategorie';

  @override
  String get noRecipesYet => 'Noch keine Rezepte';

  @override
  String get noRecipesYetHint =>
      'Lege dein erstes Rezept an oder hole eins aus einem Link, Foto oder Text.';

  @override
  String get addRecipe => 'Rezept hinzufügen';

  @override
  String get nothingFound => 'Nichts gefunden';

  @override
  String get newRecipe => 'Neues Rezept';

  @override
  String get newRecipeHint => 'Selbst eintippen';

  @override
  String get importFromLink => 'Aus einem Link';

  @override
  String get importFromLinkHint => 'Rezeptseite aus dem Internet übernehmen';

  @override
  String get minutesShort => 'Min.';

  @override
  String get hoursShort => 'Std.';

  @override
  String get servingsShort => 'Port.';

  @override
  String get servings => 'Portionen';

  @override
  String get ingredients => 'Zutaten';

  @override
  String get preparation => 'Zubereitung';

  @override
  String get shop => 'Einkaufen';

  @override
  String get cook => 'Kochen';

  @override
  String get prep => 'Vorbereitung';

  @override
  String get cookTime => 'Kochen';

  @override
  String cookedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count-mal gekocht',
      one: '1-mal gekocht',
    );
    return '$_temp0';
  }

  @override
  String get addToPlan => 'In den Wochenplan';

  @override
  String get markWant => 'Will ich kochen';

  @override
  String get unmarkWant => 'Nicht mehr „Will ich kochen“';

  @override
  String get markCooked => 'Als gekocht markieren';

  @override
  String get markedCooked => 'Als gekocht markiert';

  @override
  String get rate => 'Bewerten';

  @override
  String get noRating => 'Keine Bewertung';

  @override
  String deleteRecipeQ(String name) {
    return '„$name“ löschen?';
  }

  @override
  String get deleteRecipeText =>
      'Das Rezept verschwindet für alle Benutzer und aus dem Wochenplan.';

  @override
  String get noIngredients => 'Keine Zutaten eingetragen.';

  @override
  String get noSteps => 'Keine Arbeitsschritte eingetragen.';

  @override
  String get notes => 'Notizen';

  @override
  String sourceFrom(String name) {
    return 'Quelle: $name';
  }

  @override
  String addedBy(String name) {
    return 'Eingetragen von $name';
  }

  @override
  String stepOf(int n, int total) {
    return 'Schritt $n von $total';
  }

  @override
  String get newTimer => 'Neuer Timer';

  @override
  String get minutesHint => 'Minuten, z. B. 12';

  @override
  String timerLabel(String minutes) {
    return '$minutes Min.';
  }

  @override
  String stepTimerLabel(int n) {
    return 'Schritt $n';
  }

  @override
  String startTimer(String time) {
    return 'Timer $time starten';
  }

  @override
  String timerDone(String label) {
    return 'Timer „$label“ ist abgelaufen.';
  }

  @override
  String get timerFinished => 'Fertig!';

  @override
  String get timerRunning => 'Timer läuft';

  @override
  String get timerPaused => 'Pausiert';

  @override
  String get timerExpired => 'Abgelaufen';

  @override
  String get pauseTimer => 'Pause';

  @override
  String get resumeTimer => 'Weiter';

  @override
  String get removeTimer => 'Timer entfernen';

  @override
  String get cookDoneTitle => 'Guten Appetit!';

  @override
  String get cookDoneText => 'Soll das Rezept als gekocht markiert werden?';

  @override
  String get uncheckedHint => 'Nicht angehakt = schon zu Hause';

  @override
  String get goodslistTarget => 'Liste in GoodsList';

  @override
  String get goodslistUnnamed => 'Liste ohne Namen';

  @override
  String get goodslistNotSet => 'Noch nicht eingerichtet';

  @override
  String sendToGoodslist(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten an GoodsList',
      one: '1 Zutat an GoodsList',
      zero: 'Nichts ausgewählt',
    );
    return '$_temp0';
  }

  @override
  String sent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten auf die Liste gesetzt',
      one: '1 Zutat auf die Liste gesetzt',
    );
    return '$_temp0';
  }

  @override
  String sentWithSkipped(int added, int skipped) {
    return '$added neu auf der Liste, $skipped standen schon drauf';
  }

  @override
  String get thisWeek => 'Diese Woche';

  @override
  String get nextWeek => 'Nächste Woche';

  @override
  String recipesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Rezepte',
      one: '1 Rezept',
      zero: 'Keine Rezepte',
    );
    return '$_temp0';
  }

  @override
  String weekRange(int week, String from, String to) {
    return 'KW $week · $from bis $to';
  }

  @override
  String get nothingToBuy => 'Nichts einzukaufen';

  @override
  String get nothingToBuyWant =>
      'Markiere Rezepte mit „Will ich kochen“, dann erscheinen ihre Zutaten hier.';

  @override
  String get nothingToBuyPlan => 'Für diese Woche ist noch nichts geplant.';

  @override
  String get mealBreakfast => 'Frühstück';

  @override
  String get mealLunch => 'Mittag';

  @override
  String get mealDinner => 'Abend';

  @override
  String get mealSnack => 'Zwischendurch';

  @override
  String get openRecipe => 'Rezept öffnen';

  @override
  String get moveToDay => 'Auf anderen Tag legen';

  @override
  String get changeServings => 'Portionen ändern';

  @override
  String get removeFromPlan => 'Aus dem Plan nehmen';

  @override
  String get weekFull => 'Alle Abende dieser Woche sind schon geplant.';

  @override
  String get autofill => 'Woche füllen';

  @override
  String get autofillTitle => 'Woche automatisch füllen?';

  @override
  String autofillText(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count freie Abende bekommen ein Rezept.',
      one: 'Ein freier Abend bekommt ein Rezept.',
    );
    return '$_temp0 Zuerst „Will ich kochen“, dann Favoriten.';
  }

  @override
  String get previousWeek => 'Vorige Woche';

  @override
  String get nextWeekTip => 'Nächste Woche';

  @override
  String weekShort(int week) {
    return 'KW $week';
  }

  @override
  String get addRecipeOrNote => 'Rezept oder Notiz';

  @override
  String get searchRecipe => 'Rezept suchen';

  @override
  String get addNote => 'Notiz eintragen';

  @override
  String get addNoteHint => 'z. B. „Reste vom Vortag“ oder „Essen gehen“';

  @override
  String addedToPlan(String day) {
    return 'Für $day eingeplant';
  }

  @override
  String get editRecipe => 'Rezept bearbeiten';

  @override
  String get takePhoto => 'Foto aufnehmen';

  @override
  String get choosePhoto => 'Foto auswählen';

  @override
  String get removePhoto => 'Foto entfernen';

  @override
  String get addPhoto => 'Foto hinzufügen';

  @override
  String get changePhoto => 'Foto ändern';

  @override
  String get recipeName => 'Name des Rezepts';

  @override
  String get description => 'Kurzbeschreibung';

  @override
  String get category => 'Kategorie';

  @override
  String get noCategory => 'Ohne Kategorie';

  @override
  String get newCategory => 'Neue Kategorie';

  @override
  String get servingsUnit => 'Einheit';

  @override
  String get servingsUnitHint => 'Portionen, Stück, Blech …';

  @override
  String get addIngredient => 'Zutat';

  @override
  String get addGroup => 'Gruppe';

  @override
  String get addGroupHint => 'z. B. „Für den Teig“';

  @override
  String get pasteIngredients => 'Als Text einfügen';

  @override
  String get pasteIngredientsHint =>
      'Eine Zutat je Zeile, z. B.\n250 g Mehl\n1 Prise Salz\n\nZeilen mit Doppelpunkt am Ende werden zur Gruppe.';

  @override
  String get addStep => 'Schritt';

  @override
  String get addTagHint => 'Schlagwort eingeben und Eingabe drücken';

  @override
  String get notesHint =>
      'Tipps, Abwandlungen, was beim letzten Mal anders war …';

  @override
  String get sourceUrl => 'Quelle (Link)';

  @override
  String get group => 'Gruppe';

  @override
  String get amount => 'Menge';

  @override
  String get unit => 'Einheit';

  @override
  String get ingredient => 'Zutat';

  @override
  String get ingredientNote => 'Hinweis, z. B. „fein gehackt“';

  @override
  String get stepHint => 'Was ist zu tun?';

  @override
  String get timerMinutes => 'Timer (Min.)';

  @override
  String get discardTitle => 'Änderungen verwerfen?';

  @override
  String get discardText => 'Das Rezept ist noch nicht gespeichert.';

  @override
  String get discard => 'Verwerfen';

  @override
  String get importExplain =>
      'Füge den Link einer Rezeptseite ein. Der Server liest Zutaten, Schritte und Foto aus; du prüfst alles vor dem Speichern.';

  @override
  String get importButton => 'Rezept holen';

  @override
  String get importIncomplete =>
      'Nicht alles gefunden – bitte Zutaten und Schritte prüfen.';

  @override
  String get recipeSaved => 'Rezept gespeichert';

  @override
  String get groupPersonal => 'Persönlich';

  @override
  String get groupRecipes => 'Rezepte';

  @override
  String get groupServer => 'Server';

  @override
  String get groupAbout => 'Über';

  @override
  String signedInAs(String user, String server) {
    return '$user · $server';
  }

  @override
  String get showMealplan => 'Wochenplan';

  @override
  String get showShopping => 'Einkauf';

  @override
  String get allow => 'Erlauben';

  @override
  String get exactAlarmTitle => 'Timer pünktlich melden';

  @override
  String get exactAlarmText =>
      'Damit ein Timer auch bei gesperrtem Handy pünktlich meldet, braucht die App die Erlaubnis „Wecker und Erinnerungen“. Ohne sie kommt die Meldung unter Umständen einige Minuten später.';

  @override
  String get showShoppingHint => 'Reiter „Einkauf“ anzeigen';

  @override
  String get showMealplanHint => 'Reiter „Plan“ und Wocheneinkauf anzeigen';

  @override
  String get keepScreenOn => 'Bildschirm beim Kochen anlassen';

  @override
  String get keepScreenOnHint => 'Im Kochmodus geht das Display nicht aus';

  @override
  String get changePassword => 'Passwort ändern';

  @override
  String get currentPassword => 'Bisheriges Passwort';

  @override
  String get newPassword => 'Neues Passwort';

  @override
  String get passwordChanged =>
      'Passwort geändert. Andere Geräte müssen sich neu anmelden.';

  @override
  String get manageCategories => 'Kategorien';

  @override
  String get manageTags => 'Schlagwörter';

  @override
  String get exportImport => 'Sichern und einlesen';

  @override
  String get exportImportHint => 'Alle Rezepte als Datei';

  @override
  String get users => 'Benutzer';

  @override
  String get backups => 'Sicherungen';

  @override
  String get about => 'Über Codex Culinarium';

  @override
  String get signOutQ => 'Wirklich abmelden?';

  @override
  String get changeServer => 'Server wechseln';

  @override
  String get changeServerQ => 'Server wechseln?';

  @override
  String get changeServerText =>
      'Du wirst abgemeldet und kannst eine andere Serveradresse eingeben.';

  @override
  String get listCode => 'Listen-ID';

  @override
  String get listCodeHint => 'ID aus GoodsList („Liste teilen“)';

  @override
  String get goodslistUrl => 'Adresse des GoodsList-Servers';

  @override
  String get saveAndTest => 'Speichern und testen';

  @override
  String goodslistOk(String name) {
    return 'Verbunden mit der Liste „$name“.';
  }

  @override
  String get categoriesExplain =>
      'Reihenfolge per Griff rechts verschieben; so erscheinen die Kategorien in der Rezeptliste. Gelöschte Kategorien nehmen ihre Rezepte nicht mit.';

  @override
  String deleteCategoryQ(String name) {
    return 'Kategorie „$name“ löschen?';
  }

  @override
  String get deleteCategoryText =>
      'Die Rezepte bleiben erhalten, nur ohne Kategorie.';

  @override
  String get tagsExplain =>
      'Umbenennen auf einen vorhandenen Namen führt beide Schlagwörter zusammen.';

  @override
  String get noTags => 'Noch keine Schlagwörter.';

  @override
  String deleteTagQ(String name) {
    return 'Schlagwort „$name“ löschen?';
  }

  @override
  String get exportExplain =>
      'Speichert alle Rezepte in einer Datei, auf Wunsch mit Fotos. Damit kannst du sie aufheben oder auf einen anderen Codex Culinarium-Server übertragen.';

  @override
  String get exportWithPhotos => 'Mit Fotos';

  @override
  String get exportButton => 'Rezepte sichern';

  @override
  String get exportDone => 'Datei gespeichert';

  @override
  String get importFileExplain =>
      'Liest eine Sicherung von Codex Culinarium oder eine JSON-Datei mit schema.org-Rezepten ein. Rezepte, deren Name es schon gibt, werden übersprungen.';

  @override
  String get importFileButton => 'Datei einlesen';

  @override
  String importDone(int imported, int skipped) {
    return '$imported eingelesen, $skipped übersprungen';
  }

  @override
  String get newUser => 'Neuer Benutzer';

  @override
  String get newPasswordOptional => 'Neues Passwort (leer = unverändert)';

  @override
  String get rightEdit => 'Darf Rezepte und den Wochenplan ändern';

  @override
  String get rightEditShort => 'Bearbeiten';

  @override
  String get rightPassword => 'Darf eigenes Passwort ändern';

  @override
  String get rightAdmin => 'Administrator';

  @override
  String get rightReadOnly => 'Nur lesen';

  @override
  String deleteUserQ(String name) {
    return 'Benutzer „$name“ löschen?';
  }

  @override
  String get backupsExplain =>
      'Der Server sichert die Datenbank jede Nacht und kurz nach Änderungen; je Art bleiben die letzten sieben. Zurückgespielt wird beim nächsten Neustart des Containers. Fotos liegen im Datenordner und sind darin enthalten, wenn du den ganzen Datenordner sicherst.';

  @override
  String get backupNow => 'Jetzt sichern';

  @override
  String get restorePending =>
      'Eine Sicherung wird beim nächsten Neustart zurückgespielt.';

  @override
  String get restore => 'Zurückspielen';

  @override
  String get restoreQ => 'Sicherung zurückspielen?';

  @override
  String get restoreText =>
      'Beim nächsten Neustart des Servers ersetzt sie den jetzigen Stand. Der jetzige Stand wird vorher selbst gesichert. Alle Geräte übernehmen die Sicherung ganz: Was seitdem dazukam oder noch nicht abgeglichen ist, entfällt.';

  @override
  String get backupNightly => 'Nächtlich';

  @override
  String get backupChange => 'Nach Änderung';

  @override
  String get backupManual => 'Von Hand';

  @override
  String get backupBeforeRestore => 'Vor dem Zurückspielen';

  @override
  String appVersion(String version) {
    return 'App $version';
  }

  @override
  String serverVersion(String version) {
    return 'Server $version';
  }

  @override
  String get licenses => 'Lizenzen';

  @override
  String get aboutCoffee =>
      'Wenn du das Projekt unterstützen willst, freue ich mich über einen Kaffee. Codex Culinarium bleibt kostenlos und freie Software.';

  @override
  String get aboutLicence =>
      'Freie Software unter der GNU Affero General Public License, Version 3.';

  @override
  String get aboutSource => 'Quellcode';

  @override
  String get aboutReport => 'Problem melden';

  @override
  String get aboutNotesTitle => 'Zweckbestimmung und Hinweise';

  @override
  String get aboutNote1Title => '1. Wofür Codex Culinarium gedacht ist.';

  @override
  String get aboutNote1Text =>
      'Deine eigenen Rezepte auf deinem eigenen Server – zum Sammeln, Planen, Einkaufen und Kochen in der App und im Browser.';

  @override
  String get aboutNote2Title => '2. Rezepte aus dem Internet.';

  @override
  String get aboutNote2Text =>
      'Der Import übernimmt Rezepte nur für deinen privaten Gebrauch. Rechte an Texten und Fotos bleiben bei ihren Urhebern.';

  @override
  String get aboutNote3Title => '3. Betrieb.';

  @override
  String get aboutNote3Text =>
      'Gedacht für das Heimnetz oder den Zugriff per VPN. Wer den Server direkt aus dem Internet erreichbar macht, ist selbst für Absicherung und Updates verantwortlich.';

  @override
  String get aboutNote4Title => '4. Daten sichern.';

  @override
  String get aboutNote4Text =>
      'Den Datenordner des Servers (Datenbank, Fotos, Sicherungen) regelmäßig zusätzlich auf einem anderen Datenträger sichern.';

  @override
  String get aboutNote5Title => '5. Open Source.';

  @override
  String get aboutNote5Text =>
      'Kostenlos und außerhalb einer Geschäftstätigkeit bereitgestellt; der Quellcode ist öffentlich.';

  @override
  String get aboutNote6Title => '6. Kontakt.';

  @override
  String get aboutNote6Text =>
      'Fehler und Sicherheitslücken bitte über „Problem melden“ auf GitHub melden.';

  @override
  String get privacyTitle => 'Datenschutz';

  @override
  String get privacy1 =>
      'Die App arbeitet auf deinem Gerät und spricht nur mit Adressen, die du selbst angibst: deinem Server, deinem GoodsList-Server und den Rezeptseiten, die du importierst. Sie überträgt keine Daten an den Entwickler und enthält keine Werbung, keine Analyse und keine Absturzberichte. Deinen Server und GoodsList erreicht sie unverschlüsselt per http nur im lokalen Netz, sonst nur per https.';

  @override
  String get privacy2 =>
      'Auf dem Gerät liegen Rezepte, Fotos, Wochenplan, Timer und Einstellungen, die Anmeldung im geschützten Speicher des Systems. Fotos zu einem Rezept gehen nur an deinen Server. Den Text auf einer fotografierten Rezeptseite erkennt das Gerät selbst; dieses Foto wird nicht übertragen.';

  @override
  String get privacyWeb =>
      'Im Browser kommen alle Rezepte vom Server. Anmeldung, Konto, Einstellungen, abgehakte Zutaten und Timer liegen im lokalen Speicher deines Browsers. Es gibt keine Cookies, keine Werbung und keine Analyse.';

  @override
  String get privacy3 =>
      'Für die Daten auf dem Server ist sein Betreiber verantwortlich, in der Regel du selbst. Der Server sendet nur auf deine Aktion etwas nach außen: Der Import in der Weboberfläche ruft die angegebene Rezeptseite und ihr Foto ab, „Einkaufen“ schickt die gewählten Zutaten an den eingestellten GoodsList-Server.';

  @override
  String get privacy4 =>
      'Bei jeder Anmeldung und jedem Fehlversuch schreibt der Server Benutzername und IP-Adresse in sein Protokoll. Die Einträge bleiben so lange, wie Docker das Container-Protokoll aufbewahrt.';

  @override
  String get privacyFull => 'Vollständige Datenschutzerklärung';

  @override
  String get imprintTitle => 'Impressum';

  @override
  String get imprintProvider =>
      'Anbieter der Software und verantwortlich für den Inhalt';

  @override
  String get imprintCountry => 'Deutschland';

  @override
  String get imprintFull => 'Impressum auf der Website';

  @override
  String get errConflict => 'Das Rezept wurde inzwischen woanders geändert.';

  @override
  String conflictsBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Rezepte wurden hier und am Server geändert – bitte klären',
      one: '1 Rezept wurde hier und am Server geändert – bitte klären',
    );
    return '$_temp0';
  }

  @override
  String get conflictsTitle => 'Unterschiedliche Fassungen';

  @override
  String get conflictsExplain =>
      'Diese Rezepte wurden auf diesem Gerät und gleichzeitig woanders geändert. Wähle je Rezept, welche Fassung gilt. Die andere wird verworfen.';

  @override
  String get noConflicts => 'Alles abgeglichen';

  @override
  String get versionMine => 'Auf diesem Gerät';

  @override
  String get versionServer => 'Auf dem Server';

  @override
  String get versionDeleted => 'Gelöscht';

  @override
  String get changedAt => 'Geändert';

  @override
  String stepsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Schritte',
      one: '1 Schritt',
    );
    return '$_temp0';
  }

  @override
  String get keepMine => 'Diese behalten';

  @override
  String get takeServer => 'Server übernehmen';

  @override
  String get keepDeleted => 'Gelöscht lassen';

  @override
  String get takeDeleted => 'Auch hier löschen';

  @override
  String get recipeGone => 'Dieses Rezept gibt es nicht mehr.';

  @override
  String get groupSync => 'Abgleich';

  @override
  String get syncRunning => 'Gleiche ab …';

  @override
  String get syncDone => 'Abgeglichen';

  @override
  String get syncOffline =>
      'Server nicht erreichbar – Änderungen werden später abgeglichen';

  @override
  String syncError(String code) {
    return 'Abgleich fehlgeschlagen ($code)';
  }

  @override
  String get syncNow => 'Jetzt abgleichen';

  @override
  String lastSync(String time) {
    return 'Zuletzt um $time';
  }

  @override
  String get markFavorite => 'Als Favorit markieren';

  @override
  String get unmarkFavorite => 'Kein Favorit mehr';

  @override
  String get nutrition => 'Nährwerte';

  @override
  String get perServing => 'pro Portion';

  @override
  String get nutritionPerServing => 'Nährwerte pro Portion';

  @override
  String get nutritionHint =>
      'Kommen beim Import mit, wenn die Seite sie angibt. Leere Felder erscheinen nicht im Rezept.';

  @override
  String get energy => 'Brennwert';

  @override
  String get protein => 'Eiweiß';

  @override
  String get fat => 'Fett';

  @override
  String get carbs => 'Kohlenhydrate';

  @override
  String get importFromPhoto => 'Aus einem Foto';

  @override
  String get importFromPhotoHint =>
      'Kochbuch, Zeitschrift oder Zettel abfotografieren';

  @override
  String get importFromText => 'Aus einem Text';

  @override
  String get importFromTextHint => 'Aus WhatsApp, E-Mail oder PDF einfügen';

  @override
  String get textExplain =>
      'Den ganzen Text einfügen. Titel, Zutaten und Schritte trennt die App selbst.';

  @override
  String get checkTitle => 'Kurz prüfen';

  @override
  String get checkExplain =>
      'Steht etwas an der falschen Stelle? Rechts antippen und ändern.';

  @override
  String get checkUnsure => 'Zeilen mit Ausrufezeichen waren schlecht lesbar.';

  @override
  String get toRecipe => 'Weiter zum Rezept';

  @override
  String get kindTitle => 'Titel';

  @override
  String get kindServings => 'Portionen';

  @override
  String get kindTime => 'Zeit';

  @override
  String get kindGroup => 'Gruppe';

  @override
  String get kindIngredient => 'Zutat';

  @override
  String get kindStep => 'Schritt';

  @override
  String get kindSkip => 'Weglassen';

  @override
  String pageOf(int n, int total) {
    return 'Seite $n von $total';
  }

  @override
  String get morePages => 'Weitere Seite';

  @override
  String get photoStaysHere => 'Das Foto wird nur auf diesem Gerät gelesen.';

  @override
  String get readingPhoto => 'Text wird gelesen …';

  @override
  String get noTextFound =>
      'Auf dem Foto wurde kein Text erkannt. Fotografiere die Seite gerade, scharf und mit gutem Licht.';

  @override
  String get sendRecipe => 'Rezept verschicken';

  @override
  String get sendRecipeMenu => 'Verschicken';

  @override
  String get sendWithPhoto => 'Foto mitschicken';

  @override
  String get sendWithPhotoHint => 'Manche Messenger kürzen dann lange Texte';

  @override
  String sendAmounts(String servings) {
    return 'Mengen für $servings, wie gerade eingestellt';
  }

  @override
  String get asText => 'Als Text';

  @override
  String get asTextHint => 'Für WhatsApp, Signal oder E-Mail';

  @override
  String get asPdf => 'Als PDF';

  @override
  String get asPdfHint => 'Rezeptblatt auf A4, wie beim Drucken';

  @override
  String get copyText => 'Text kopieren';

  @override
  String get textCopied => 'Text kopiert';

  @override
  String get source => 'Quelle';

  @override
  String get printRecipe => 'Drucken';

  @override
  String get otherDate => 'Anderes Datum …';

  @override
  String get useAsCover => 'Als Titelbild verwenden';

  @override
  String get addMorePhotos => 'Weitere Fotos hinzufügen';

  @override
  String photoOf(int index, int count) {
    return 'Foto $index von $count';
  }

  @override
  String shareImporting(int count) {
    return 'Geteilte Rezepte werden übernommen ($count) …';
  }

  @override
  String shareImported(int count) {
    return 'Aus dem Teilen-Menü übernommen: $count';
  }

  @override
  String shareFailed(String host, String reason) {
    return 'Nicht übernommen ($host): $reason';
  }

  @override
  String shareWaiting(int count) {
    return 'Ohne Verbindung, wartet noch: $count';
  }

  @override
  String importNoPhoto(String reason) {
    return 'Foto konnte nicht geladen werden ($reason).';
  }

  @override
  String get noServer => 'Ohne Server';

  @override
  String get noServerHint =>
      'Alles liegt auf diesem Gerät. Mit einem Server gleichst du mit anderen Geräten ab.';

  @override
  String get connectServer => 'Verbinden';

  @override
  String get orWithoutServer => 'Kein Server? Kein Problem.';

  @override
  String get useWithoutServer => 'Ohne Server nutzen';

  @override
  String get signOutHint => 'Die Rezepte bleiben auf diesem Gerät.';

  @override
  String get goodslist => 'GoodsList';

  @override
  String get goodslistAuthor => 'Name in der Liste';

  @override
  String get goodslistExplain =>
      'Codex Culinarium schreibt Zutaten direkt in deine GoodsList-Liste. Trag die Adresse deines GoodsList-Servers ein (IP und Port reichen, z. B. 192.168.178.30:8080) und die Listen-ID. Den Namen, unter dem die Zutaten in der Liste stehen, kannst du ändern. Ist GoodsList gerade nicht erreichbar, merkt sich die App die Zutaten und schickt sie nach. Mit Server gelten die Angaben für dein Konto – auf allen Geräten und in der Weboberfläche.';

  @override
  String shoppingQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'GoodsList nicht erreichbar – $count Zutaten werden nachgesendet',
      one: 'GoodsList nicht erreichbar – 1 Zutat wird nachgesendet',
    );
    return '$_temp0';
  }

  @override
  String shoppingPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count Zutaten warten auf GoodsList.',
      one: '1 Zutat wartet auf GoodsList.',
    );
    return '$_temp0';
  }

  @override
  String shareExisting(String names) {
    return 'Schon vorhanden, nicht noch einmal angelegt: $names';
  }

  @override
  String get duplicateTitle => 'Dieses Rezept gibt es schon';

  @override
  String duplicateText(String name) {
    return '„$name“ stammt von derselben Seite und ist schon in deinen Rezepten.';
  }

  @override
  String get duplicateOpen => 'Vorhandenes öffnen';

  @override
  String get duplicateCreate => 'Trotzdem neu anlegen';
}
