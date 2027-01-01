// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class LEn extends L {
  LEn([String locale = 'en']) : super(locale);

  @override
  String get decimal => '.';

  @override
  String get tabRecipes => 'Recipes';

  @override
  String get tabPlan => 'Plan';

  @override
  String get tabShopping => 'Shopping';

  @override
  String get tabSettings => 'Settings';

  @override
  String get cancel => 'Cancel';

  @override
  String get save => 'Save';

  @override
  String get delete => 'Delete';

  @override
  String get edit => 'Edit';

  @override
  String get add => 'Add';

  @override
  String get apply => 'Apply';

  @override
  String get remove => 'Remove';

  @override
  String get rename => 'Rename';

  @override
  String get retry => 'Try again';

  @override
  String get reload => 'Reload';

  @override
  String get close => 'Close';

  @override
  String get start => 'Start';

  @override
  String get back => 'Back';

  @override
  String get next => 'Next';

  @override
  String get done => 'Done';

  @override
  String get today => 'TODAY';

  @override
  String get loadFailed => 'Could not load';

  @override
  String get serverIntro =>
      'Enter the address of your Codex Culinarium server. Without http(s):// the app tries https first, then http (http only on your home network and via VPN).';

  @override
  String get serverAddress => 'Server address';

  @override
  String get connect => 'Connect';

  @override
  String get setupIntro =>
      'Welcome! Create the first account. It becomes the administrator.';

  @override
  String get username => 'Username';

  @override
  String get displayName => 'Display name';

  @override
  String get password => 'Password';

  @override
  String get passwordRepeat => 'Repeat password';

  @override
  String get passwordsDiffer => 'The passwords do not match.';

  @override
  String get createAccount => 'Create account';

  @override
  String get signIn => 'Sign in';

  @override
  String get signOut => 'Sign out';

  @override
  String otherServer(String url) {
    return 'Other server (now: $url)';
  }

  @override
  String get serverUnreachable =>
      'The server cannot be reached right now. Are you on your home network or connected via VPN?';

  @override
  String get appearance => 'Appearance';

  @override
  String get appearanceSystem => 'System';

  @override
  String get appearanceLight => 'Light';

  @override
  String get appearanceDark => 'Dark';

  @override
  String get language => 'Language';

  @override
  String get errNetwork => 'No connection to the server.';

  @override
  String get errCredentials => 'Wrong username or password.';

  @override
  String get errTooMany => 'Too many failed attempts. Please try again later.';

  @override
  String get errPasswordShort => 'The password needs at least 8 characters.';

  @override
  String get errWrongPassword => 'The current password is wrong.';

  @override
  String get errPasswordDisabled =>
      'Changing the password is disabled for this account.';

  @override
  String get errExists => 'That already exists.';

  @override
  String get errForbidden => 'You are not allowed to do that.';

  @override
  String get errInvalidUrl => 'That is not a valid address.';

  @override
  String get errHttpsRequired =>
      'Unencrypted http only works on the local network. Use https, or connect via VPN and use the local address.';

  @override
  String get errWrongServer => 'This is not a Codex Culinarium server.';

  @override
  String get errCertificate =>
      'The certificate of this server is not trusted. For safety, the app does not fall back to http in this case.';

  @override
  String get errAddressNotAllowed =>
      'For security reasons the import cannot fetch addresses on the home network.';

  @override
  String get errPageUnreachable => 'The page could not be loaded.';

  @override
  String get errNoRecipe => 'No recipe was found on this page.';

  @override
  String get errTooLarge => 'The file is too large.';

  @override
  String get errInvalidImage => 'The image could not be read.';

  @override
  String get errInvalidFile => 'The file is not a recipe backup.';

  @override
  String get errWrongGoodslist => 'This is not a GoodsList server.';

  @override
  String get errGoodslistMissing => 'GoodsList has not been set up yet.';

  @override
  String get errGoodslistUnreachable => 'GoodsList cannot be reached.';

  @override
  String get errGoodslistList =>
      'The GoodsList list was not found. Is the list code correct?';

  @override
  String get errGoodslistBusy =>
      'GoodsList is busy. Please try again in a moment.';

  @override
  String get errSelf => 'You cannot do that to your own account.';

  @override
  String get errName => 'The name is not valid.';

  @override
  String get errNameMissing => 'Please enter a name.';

  @override
  String get errServings => 'Please enter a valid number of servings.';

  @override
  String errAmount(String text) {
    return '“$text” is not a valid amount.';
  }

  @override
  String errUnknown(String code) {
    return 'Unexpected error ($code).';
  }

  @override
  String get searchHint => 'Search recipe or ingredient';

  @override
  String get filterAll => 'All';

  @override
  String get filterFavorites => 'Favorites';

  @override
  String get filterWant => 'Want to cook';

  @override
  String get tags => 'Tags';

  @override
  String get showGrid => 'Show as grid';

  @override
  String get showList => 'Show as list';

  @override
  String get uncategorized => 'Uncategorized';

  @override
  String get noRecipesYet => 'No recipes yet';

  @override
  String get noRecipesYetHint =>
      'Create your first recipe or import one from a link, photo or text.';

  @override
  String get addRecipe => 'Add recipe';

  @override
  String get nothingFound => 'Nothing found';

  @override
  String get newRecipe => 'New recipe';

  @override
  String get newRecipeHint => 'Type it in yourself';

  @override
  String get importFromLink => 'From a link';

  @override
  String get importFromLinkHint => 'Take over a recipe page from the web';

  @override
  String get minutesShort => 'min';

  @override
  String get hoursShort => 'h';

  @override
  String get servingsShort => 'serv.';

  @override
  String get servings => 'Servings';

  @override
  String get ingredients => 'Ingredients';

  @override
  String get preparation => 'Preparation';

  @override
  String get shop => 'Shopping';

  @override
  String get cook => 'Cook';

  @override
  String get prep => 'Prep';

  @override
  String get cookTime => 'Cooking';

  @override
  String cookedTimes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'cooked $count times',
      one: 'cooked once',
    );
    return '$_temp0';
  }

  @override
  String get addToPlan => 'Add to meal plan';

  @override
  String get markWant => 'Want to cook';

  @override
  String get unmarkWant => 'Remove from “Want to cook”';

  @override
  String get markCooked => 'Mark as cooked';

  @override
  String get markedCooked => 'Marked as cooked';

  @override
  String get rate => 'Rate';

  @override
  String get noRating => 'No rating';

  @override
  String deleteRecipeQ(String name) {
    return 'Delete “$name”?';
  }

  @override
  String get deleteRecipeText =>
      'The recipe disappears for all users and from the meal plan.';

  @override
  String get noIngredients => 'No ingredients entered.';

  @override
  String get noSteps => 'No steps entered.';

  @override
  String get notes => 'Notes';

  @override
  String sourceFrom(String name) {
    return 'Source: $name';
  }

  @override
  String addedBy(String name) {
    return 'Added by $name';
  }

  @override
  String stepOf(int n, int total) {
    return 'Step $n of $total';
  }

  @override
  String get newTimer => 'New timer';

  @override
  String get minutesHint => 'Minutes, e.g. 12';

  @override
  String timerLabel(String minutes) {
    return '$minutes min';
  }

  @override
  String stepTimerLabel(int n) {
    return 'Step $n';
  }

  @override
  String startTimer(String time) {
    return 'Start timer $time';
  }

  @override
  String timerDone(String label) {
    return 'Timer “$label” is done.';
  }

  @override
  String get timerFinished => 'Done!';

  @override
  String get timerRunning => 'Timer running';

  @override
  String get timerPaused => 'Paused';

  @override
  String get timerExpired => 'Time is up';

  @override
  String get pauseTimer => 'Pause';

  @override
  String get resumeTimer => 'Resume';

  @override
  String get removeTimer => 'Remove timer';

  @override
  String get cookDoneTitle => 'Enjoy your meal!';

  @override
  String get cookDoneText => 'Mark the recipe as cooked?';

  @override
  String get uncheckedHint => 'Unchecked = already at home';

  @override
  String get goodslistTarget => 'List in GoodsList';

  @override
  String get goodslistUnnamed => 'Unnamed list';

  @override
  String get goodslistNotSet => 'Not set up yet';

  @override
  String sendToGoodslist(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients to GoodsList',
      one: '1 ingredient to GoodsList',
      zero: 'Nothing selected',
    );
    return '$_temp0';
  }

  @override
  String sent(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients added to the list',
      one: '1 ingredient added to the list',
    );
    return '$_temp0';
  }

  @override
  String sentWithSkipped(int added, int skipped) {
    return '$added added, $skipped were already on the list';
  }

  @override
  String get thisWeek => 'This week';

  @override
  String get nextWeek => 'Next week';

  @override
  String recipesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count recipes',
      one: '1 recipe',
      zero: 'No recipes',
    );
    return '$_temp0';
  }

  @override
  String weekRange(int week, String from, String to) {
    return 'Week $week · $from to $to';
  }

  @override
  String get nothingToBuy => 'Nothing to buy';

  @override
  String get nothingToBuyWant =>
      'Mark recipes as “Want to cook” and their ingredients appear here.';

  @override
  String get nothingToBuyPlan => 'Nothing is planned for this week yet.';

  @override
  String get mealBreakfast => 'Breakfast';

  @override
  String get mealLunch => 'Lunch';

  @override
  String get mealDinner => 'Dinner';

  @override
  String get mealSnack => 'Snack';

  @override
  String get openRecipe => 'Open recipe';

  @override
  String get moveToDay => 'Move to another day';

  @override
  String get changeServings => 'Change servings';

  @override
  String get removeFromPlan => 'Remove from plan';

  @override
  String get weekFull => 'All evenings this week are already planned.';

  @override
  String get autofill => 'Fill week';

  @override
  String get autofillTitle => 'Fill the week automatically?';

  @override
  String autofillText(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count free evenings get a recipe.',
      one: 'One free evening gets a recipe.',
    );
    return '$_temp0 “Want to cook” first, then favorites.';
  }

  @override
  String get previousWeek => 'Previous week';

  @override
  String get nextWeekTip => 'Next week';

  @override
  String weekShort(int week) {
    return 'W$week';
  }

  @override
  String get addRecipeOrNote => 'Recipe or note';

  @override
  String get searchRecipe => 'Search recipe';

  @override
  String get addNote => 'Add note';

  @override
  String get addNoteHint => 'e.g. “Leftovers” or “Eating out”';

  @override
  String addedToPlan(String day) {
    return 'Planned for $day';
  }

  @override
  String get editRecipe => 'Edit recipe';

  @override
  String get takePhoto => 'Take photo';

  @override
  String get choosePhoto => 'Choose photo';

  @override
  String get removePhoto => 'Remove photo';

  @override
  String get addPhoto => 'Add photo';

  @override
  String get changePhoto => 'Change photo';

  @override
  String get recipeName => 'Recipe name';

  @override
  String get description => 'Short description';

  @override
  String get category => 'Category';

  @override
  String get noCategory => 'No category';

  @override
  String get newCategory => 'New category';

  @override
  String get servingsUnit => 'Unit';

  @override
  String get servingsUnitHint => 'Servings, pieces, tray …';

  @override
  String get addIngredient => 'Ingredient';

  @override
  String get addGroup => 'Group';

  @override
  String get addGroupHint => 'e.g. “For the dough”';

  @override
  String get pasteIngredients => 'Paste as text';

  @override
  String get pasteIngredientsHint =>
      'One ingredient per line, e.g.\n250 g flour\n1 pinch salt\n\nLines ending with a colon become a group.';

  @override
  String get addStep => 'Step';

  @override
  String get addTagHint => 'Type a tag and press enter';

  @override
  String get notesHint => 'Tips, variations, what was different last time …';

  @override
  String get sourceUrl => 'Source (link)';

  @override
  String get group => 'Group';

  @override
  String get amount => 'Amount';

  @override
  String get unit => 'Unit';

  @override
  String get ingredient => 'Ingredient';

  @override
  String get ingredientNote => 'Note, e.g. “finely chopped”';

  @override
  String get stepHint => 'What needs to be done?';

  @override
  String get timerMinutes => 'Timer (min)';

  @override
  String get discardTitle => 'Discard changes?';

  @override
  String get discardText => 'The recipe has not been saved yet.';

  @override
  String get discard => 'Discard';

  @override
  String get importExplain =>
      'Paste the link of a recipe page. The server reads ingredients, steps and photo; you check everything before saving.';

  @override
  String get importButton => 'Fetch recipe';

  @override
  String get importIncomplete =>
      'Not everything was found – please check ingredients and steps.';

  @override
  String get recipeSaved => 'Recipe saved';

  @override
  String get groupPersonal => 'Personal';

  @override
  String get groupRecipes => 'Recipes';

  @override
  String get groupServer => 'Server';

  @override
  String get groupAbout => 'About';

  @override
  String signedInAs(String user, String server) {
    return '$user · $server';
  }

  @override
  String get showMealplan => 'Meal plan';

  @override
  String get showShopping => 'Shopping';

  @override
  String get allow => 'Allow';

  @override
  String get exactAlarmTitle => 'Timers on time';

  @override
  String get exactAlarmText =>
      'For a timer to alert you on time even when your phone is locked, the app needs the “Alarms & reminders” permission. Without it, the alert may arrive a few minutes late.';

  @override
  String get showShoppingHint => 'Show the “Shopping” tab';

  @override
  String get showMealplanHint => 'Show the “Plan” tab and weekly shopping';

  @override
  String get keepScreenOn => 'Keep screen on while cooking';

  @override
  String get keepScreenOnHint => 'The display stays on in cooking mode';

  @override
  String get changePassword => 'Change password';

  @override
  String get currentPassword => 'Current password';

  @override
  String get newPassword => 'New password';

  @override
  String get passwordChanged =>
      'Password changed. Other devices need to sign in again.';

  @override
  String get manageCategories => 'Categories';

  @override
  String get manageTags => 'Tags';

  @override
  String get exportImport => 'Export and import';

  @override
  String get exportImportHint => 'All recipes as one file';

  @override
  String get users => 'Users';

  @override
  String get backups => 'Backups';

  @override
  String get about => 'About Codex Culinarium';

  @override
  String get signOutQ => 'Sign out?';

  @override
  String get changeServer => 'Change server';

  @override
  String get changeServerQ => 'Change server?';

  @override
  String get changeServerText =>
      'You will be signed out and can enter another server address.';

  @override
  String get listCode => 'List ID';

  @override
  String get listCodeHint => 'ID from GoodsList (“Share list”)';

  @override
  String get goodslistUrl => 'GoodsList server address';

  @override
  String get saveAndTest => 'Save and test';

  @override
  String goodslistOk(String name) {
    return 'Connected to the list “$name”.';
  }

  @override
  String get categoriesExplain =>
      'Drag the handle on the right to reorder; this is the order in the recipe list. Deleting a category keeps its recipes.';

  @override
  String deleteCategoryQ(String name) {
    return 'Delete category “$name”?';
  }

  @override
  String get deleteCategoryText => 'The recipes stay, just without a category.';

  @override
  String get tagsExplain => 'Renaming to an existing name merges both tags.';

  @override
  String get noTags => 'No tags yet.';

  @override
  String deleteTagQ(String name) {
    return 'Delete tag “$name”?';
  }

  @override
  String get exportExplain =>
      'Saves all recipes in one file, optionally with photos. Keep it or move it to another Codex Culinarium server.';

  @override
  String get exportWithPhotos => 'With photos';

  @override
  String get exportButton => 'Export recipes';

  @override
  String get exportDone => 'File saved';

  @override
  String get importFileExplain =>
      'Imports a Codex Culinarium backup or a JSON file with schema.org recipes. Recipes whose name already exists are skipped.';

  @override
  String get importFileButton => 'Import file';

  @override
  String importDone(int imported, int skipped) {
    return '$imported imported, $skipped skipped';
  }

  @override
  String get newUser => 'New user';

  @override
  String get newPasswordOptional => 'New password (empty = unchanged)';

  @override
  String get rightEdit => 'May change recipes and the meal plan';

  @override
  String get rightEditShort => 'Editor';

  @override
  String get rightPassword => 'May change own password';

  @override
  String get rightAdmin => 'Administrator';

  @override
  String get rightReadOnly => 'Read only';

  @override
  String deleteUserQ(String name) {
    return 'Delete user “$name”?';
  }

  @override
  String get backupsExplain =>
      'The server backs up its database every night and shortly after changes; the last seven of each kind are kept. A restore is applied at the next container restart. Photos live in the data folder and are included when you back up the whole data folder.';

  @override
  String get backupNow => 'Back up now';

  @override
  String get restorePending => 'A backup will be restored at the next restart.';

  @override
  String get restore => 'Restore';

  @override
  String get restoreQ => 'Restore backup?';

  @override
  String get restoreText =>
      'At the next server restart it replaces the current state. The current state is backed up first. Every device adopts the backup completely: whatever was added since, or has not been synced yet, is dropped.';

  @override
  String get backupNightly => 'Nightly';

  @override
  String get backupChange => 'After change';

  @override
  String get backupManual => 'Manual';

  @override
  String get backupBeforeRestore => 'Before restore';

  @override
  String appVersion(String version) {
    return 'App $version';
  }

  @override
  String serverVersion(String version) {
    return 'Server $version';
  }

  @override
  String get licenses => 'Licenses';

  @override
  String get aboutCoffee =>
      'If you want to support the project, I’m happy about a coffee. Codex Culinarium stays free of charge and free software.';

  @override
  String get aboutLicence =>
      'Free software under the GNU Affero General Public License, version 3.';

  @override
  String get aboutSource => 'Source code';

  @override
  String get aboutReport => 'Report a problem';

  @override
  String get aboutNotesTitle => 'Intended use and notes';

  @override
  String get aboutNote1Title => '1. What Codex Culinarium is for.';

  @override
  String get aboutNote1Text =>
      'Your own recipes on your own server – to collect, plan, shop and cook in the app and in the browser.';

  @override
  String get aboutNote2Title => '2. Recipes from the web.';

  @override
  String get aboutNote2Text =>
      'The import takes over recipes for your private use only. Rights to texts and photos stay with their authors.';

  @override
  String get aboutNote3Title => '3. Operation.';

  @override
  String get aboutNote3Text =>
      'Meant for the home network or access via VPN. Whoever exposes the server directly to the internet is responsible for securing and updating it.';

  @override
  String get aboutNote4Title => '4. Back up your data.';

  @override
  String get aboutNote4Text =>
      'Regularly back up the server’s data folder (database, photos, backups) to another drive as well.';

  @override
  String get aboutNote5Title => '5. Open source.';

  @override
  String get aboutNote5Text =>
      'Provided free of charge and outside any business activity; the source code is public.';

  @override
  String get aboutNote6Title => '6. Contact.';

  @override
  String get aboutNote6Text =>
      'Please report bugs and security issues via “Report a problem” on GitHub.';

  @override
  String get privacyTitle => 'Privacy';

  @override
  String get privacy1 =>
      'The app works on your device and only talks to addresses you enter yourself: your server, your GoodsList server and the recipe pages you import. It sends no data to the developer and contains no advertising, no analytics and no crash reports. It reaches your server and GoodsList via unencrypted http only on the local network, otherwise only via https.';

  @override
  String get privacy2 =>
      'Recipes, photos, meal plan, timers and settings are kept on the device, the sign-in in the protected storage of the system. Photos of a recipe only go to your server. The text on a photographed recipe page is recognised by the device itself; that photo is not transmitted.';

  @override
  String get privacyWeb =>
      'In the browser all recipes come from the server. Sign-in, account, settings, checked ingredients and timers are kept in your browser’s local storage. There are no cookies, no advertising and no analytics.';

  @override
  String get privacy3 =>
      'The operator of the server, usually you, is responsible for the data on it. The server only sends something out on your action: an import in the web interface fetches the given recipe page and its photo, “Shopping” sends the chosen ingredients to the configured GoodsList server.';

  @override
  String get privacy4 =>
      'At every sign-in and failed attempt the server writes username and IP address to its log. The entries stay as long as Docker keeps the container log.';

  @override
  String get privacyFull => 'Full privacy policy';

  @override
  String get imprintTitle => 'Legal notice';

  @override
  String get imprintProvider =>
      'Provider of the software and responsible for the content';

  @override
  String get imprintCountry => 'Germany';

  @override
  String get imprintFull => 'Legal notice on the website';

  @override
  String get errConflict => 'The recipe was changed elsewhere in the meantime.';

  @override
  String conflictsBanner(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count recipes were changed here and on the server – please decide',
      one: '1 recipe was changed here and on the server – please decide',
    );
    return '$_temp0';
  }

  @override
  String get conflictsTitle => 'Different versions';

  @override
  String get conflictsExplain =>
      'These recipes were changed on this device and elsewhere at the same time. Choose for each recipe which version stays. The other one is discarded.';

  @override
  String get noConflicts => 'Everything is in sync';

  @override
  String get versionMine => 'On this device';

  @override
  String get versionServer => 'On the server';

  @override
  String get versionDeleted => 'Deleted';

  @override
  String get changedAt => 'Changed';

  @override
  String stepsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count steps',
      one: '1 step',
    );
    return '$_temp0';
  }

  @override
  String get keepMine => 'Keep this one';

  @override
  String get takeServer => 'Use server version';

  @override
  String get keepDeleted => 'Keep deleted';

  @override
  String get takeDeleted => 'Delete here too';

  @override
  String get recipeGone => 'This recipe no longer exists.';

  @override
  String get groupSync => 'Sync';

  @override
  String get syncRunning => 'Syncing …';

  @override
  String get syncDone => 'In sync';

  @override
  String get syncOffline =>
      'Server not reachable – changes will be synced later';

  @override
  String syncError(String code) {
    return 'Sync failed ($code)';
  }

  @override
  String get syncNow => 'Sync now';

  @override
  String lastSync(String time) {
    return 'Last at $time';
  }

  @override
  String get markFavorite => 'Add to favourites';

  @override
  String get unmarkFavorite => 'Remove from favourites';

  @override
  String get nutrition => 'Nutrition';

  @override
  String get perServing => 'per serving';

  @override
  String get nutritionPerServing => 'Nutrition per serving';

  @override
  String get nutritionHint =>
      'Filled in on import if the page provides them. Empty fields do not appear in the recipe.';

  @override
  String get energy => 'Energy';

  @override
  String get protein => 'Protein';

  @override
  String get fat => 'Fat';

  @override
  String get carbs => 'Carbohydrates';

  @override
  String get importFromPhoto => 'From a photo';

  @override
  String get importFromPhotoHint => 'Photograph a cookbook, magazine or note';

  @override
  String get importFromText => 'From text';

  @override
  String get importFromTextHint => 'Paste from WhatsApp, email or a PDF';

  @override
  String get textExplain =>
      'Paste the whole text. The app separates title, ingredients and steps.';

  @override
  String get checkTitle => 'Quick check';

  @override
  String get checkExplain =>
      'Something in the wrong place? Tap on the right to change it.';

  @override
  String get checkUnsure =>
      'Lines marked with an exclamation mark were hard to read.';

  @override
  String get toRecipe => 'Continue to recipe';

  @override
  String get kindTitle => 'Title';

  @override
  String get kindServings => 'Servings';

  @override
  String get kindTime => 'Time';

  @override
  String get kindGroup => 'Group';

  @override
  String get kindIngredient => 'Ingredient';

  @override
  String get kindStep => 'Step';

  @override
  String get kindSkip => 'Leave out';

  @override
  String pageOf(int n, int total) {
    return 'Page $n of $total';
  }

  @override
  String get morePages => 'Another page';

  @override
  String get photoStaysHere => 'The photo is only read on this device.';

  @override
  String get readingPhoto => 'Reading text …';

  @override
  String get noTextFound =>
      'No text was found in the photo. Take it straight on, in focus and in good light.';

  @override
  String get sendRecipe => 'Send recipe';

  @override
  String get sendRecipeMenu => 'Send';

  @override
  String get sendWithPhoto => 'Include photo';

  @override
  String get sendWithPhotoHint => 'Some messengers then shorten long texts';

  @override
  String sendAmounts(String servings) {
    return 'Amounts for $servings, as currently set';
  }

  @override
  String get asText => 'As text';

  @override
  String get asTextHint => 'For WhatsApp, Signal or email';

  @override
  String get asPdf => 'As PDF';

  @override
  String get asPdfHint => 'A4 recipe sheet, same as printing';

  @override
  String get copyText => 'Copy text';

  @override
  String get textCopied => 'Text copied';

  @override
  String get source => 'Source';

  @override
  String get printRecipe => 'Print';

  @override
  String get otherDate => 'Other date …';

  @override
  String get useAsCover => 'Use as cover photo';

  @override
  String get addMorePhotos => 'Add more photos';

  @override
  String photoOf(int index, int count) {
    return 'Photo $index of $count';
  }

  @override
  String shareImporting(int count) {
    return 'Importing shared recipes ($count) …';
  }

  @override
  String shareImported(int count) {
    return 'Imported from the share menu: $count';
  }

  @override
  String shareFailed(String host, String reason) {
    return 'Not imported ($host): $reason';
  }

  @override
  String shareWaiting(int count) {
    return 'No connection, still waiting: $count';
  }

  @override
  String importNoPhoto(String reason) {
    return 'Photo could not be loaded ($reason).';
  }

  @override
  String get noServer => 'Without server';

  @override
  String get noServerHint =>
      'Everything is stored on this device. With a server you sync with other devices.';

  @override
  String get connectServer => 'Connect';

  @override
  String get orWithoutServer => 'No server? No problem.';

  @override
  String get useWithoutServer => 'Use without server';

  @override
  String get signOutHint => 'The recipes stay on this device.';

  @override
  String get goodslist => 'GoodsList';

  @override
  String get goodslistAuthor => 'Name in the list';

  @override
  String get goodslistExplain =>
      'Codex Culinarium writes ingredients straight into your GoodsList list. Enter your GoodsList server address (IP and port are enough, e.g. 192.168.178.30:8080) and the list ID. You can change the name shown in the list. If GoodsList cannot be reached, the app remembers the ingredients and sends them later. With a server, these details apply to your account – on all devices and in the web interface.';

  @override
  String shoppingQueued(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'GoodsList not reachable – $count ingredients will be sent later',
      one: 'GoodsList not reachable – 1 ingredient will be sent later',
    );
    return '$_temp0';
  }

  @override
  String shoppingPending(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count ingredients are waiting for GoodsList.',
      one: '1 ingredient is waiting for GoodsList.',
    );
    return '$_temp0';
  }

  @override
  String shareExisting(String names) {
    return 'Already there, not added again: $names';
  }

  @override
  String get duplicateTitle => 'This recipe already exists';

  @override
  String duplicateText(String name) {
    return '“$name” comes from the same page and is already in your recipes.';
  }

  @override
  String get duplicateOpen => 'Open existing';

  @override
  String get duplicateCreate => 'Add anyway';
}
