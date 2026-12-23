import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_settings.dart';
import 'core/cook_timers.dart';
import 'core/scope.dart';
import 'core/session.dart';
import 'data/kitchen.dart';
import 'l10n/app_localizations.dart';
import 'pages/login_page.dart';
import 'pages/shell.dart';
import 'theme/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(_bundledLicenses);
  final session = await Session.load();
  final settings = await AppSettings.load();
  final kitchen = await Kitchen.open();
  final timers = await CookTimers.load();
  kitchen.goodsTarget = () => settings.goodsTarget;
  runApp(CulinariumApp(session: session, settings: settings, kitchen: kitchen, timers: timers));
}

/// Lizenzen mitgelieferter Bestandteile, die kein Dart-Paket sind (Einstellungen → Über → Lizenzen)
Stream<LicenseEntry> _bundledLicenses() async* {
  for (final (names, file) in const [
    (['Tesseract', 'Tesseract4Android'], 'Apache-2.0'),
    (['Leptonica'], 'BSD-Leptonica'),
    (['Fraunces'], 'OFL-Fraunces'),
    (['Instrument Sans'], 'OFL-InstrumentSans'),
  ]) {
    yield LicenseEntryWithLineBreaks(names, await rootBundle.loadString('assets/licenses/$file.txt'));
  }
}

class CulinariumApp extends StatefulWidget {
  const CulinariumApp({
    super.key,
    required this.session,
    required this.settings,
    required this.kitchen,
    required this.timers,
  });

  final Session session;
  final AppSettings settings;
  final Kitchen kitchen;
  final CookTimers timers;

  @override
  State<CulinariumApp> createState() => _CulinariumAppState();
}

class _CulinariumAppState extends State<CulinariumApp> with WidgetsBindingObserver {
  String? _linked = '';
  Timer? _every;
  final _messenger = GlobalKey<ScaffoldMessengerState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_onSession);
    _onSession();
    // Abgelaufener Timer: Hinweis auf jeder Seite, nicht nur im Kochmodus
    widget.timers.onRing = (t) => _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(t.alertTitle)));
    // Regelmäßig abgleichen, solange die App offen ist (im Heimnetz geht es dann von selbst)
    _every = Timer.periodic(const Duration(minutes: 2), (_) => _refresh());
  }

  @override
  void dispose() {
    _every?.cancel();
    widget.timers.onRing = null;
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refresh();
    } else if (state == AppLifecycleState.paused || state == AppLifecycleState.inactive) {
      unawaited(widget.kitchen.flush());
    }
  }

  /// Rezepte und Einstellungen mit dem Server abgleichen
  void _refresh() {
    unawaited(widget.kitchen.sync());
    unawaited(widget.settings.refresh());
  }

  /// Anmeldung geändert: Abgleich mit dem Konto verbinden bzw. trennen
  void _onSession() {
    final s = widget.session;
    final key = s.signedIn ? s.syncKey : null;
    if (key == _linked) return;
    _linked = key;
    widget.kitchen.connect(key == null ? null : s.api, key: key, canEdit: s.user?.editor ?? true);
    unawaited(widget.settings.connect(key == null ? null : s.repo));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, widget.settings]),
    builder: (context, _) {
      final session = widget.session;
      final ready = session.signedIn || (session.localMode && !kIsWeb);
      return AppScope(
        session: session,
        settings: widget.settings,
        kitchen: widget.kitchen,
        timers: widget.timers,
        child: MaterialApp(
          scaffoldMessengerKey: _messenger,
          title: 'Codex Culinarium',
          debugShowCheckedModeBanner: false,
          theme: buildTheme(Palette.light, Brightness.light),
          darkTheme: buildTheme(Palette.dark, Brightness.dark),
          themeMode: switch (widget.settings.appearance) {
            Appearance.system => ThemeMode.system,
            Appearance.light => ThemeMode.light,
            Appearance.dark => ThemeMode.dark,
          },
          locale: widget.settings.locale,
          supportedLocales: L.supportedLocales,
          localizationsDelegates: const [
            L.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ready ? Shell(key: ValueKey(session.user?.id)) : const LoginPage(),
        ),
      );
    },
  );
}
