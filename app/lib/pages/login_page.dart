import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/scope.dart';
import '../core/session.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import '../widgets/logo.dart';

/// Server-Adresse (nur App), Anmeldung oder Einrichtung des ersten Kontos. Alles mittig.
class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.pushed = false});

  /// Aus den Einstellungen geöffnet (App läuft schon ohne Server)
  final bool pushed;

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _server = TextEditingController();
  final _user = TextEditingController();
  final _name = TextEditingController();
  final _pass = TextEditingController();
  final _pass2 = TextEditingController();
  bool _busy = false;
  String? _error;
  bool _checkedWeb = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = context.session;
    _server.text = s.serverUrl ?? _server.text;
    // Im Browser steht der Server fest: gleich fragen, ob er eingerichtet ist
    if (Session.fixedServer && !_checkedWeb && s.system == null) {
      _checkedWeb = true;
      _run(() => s.connect(Uri.base.origin));
    }
  }

  @override
  void dispose() {
    for (final c in [_server, _user, _name, _pass, _pass2]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
      // Angemeldet: zurück in die App
      if (mounted && widget.pushed && context.session.signedIn) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.session;
    final l = L.of(context);
    final p = context.pal;
    final needsServer = !Session.fixedServer && (s.system == null || !s.hasServer);
    final setup = s.system?.setupRequired == true;

    final Widget form;
    if (s.unreachable) {
      form = _unreachable(l);
    } else if (needsServer) {
      form = Column(
        children: [
          Text(
            l.serverIntro,
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted),
          ),
          const SizedBox(height: 16),
          _field(_server, l.serverAddress, hint: '192.168.178.30:4040', type: TextInputType.url, onDone: _connect),
          const SizedBox(height: 16),
          _button(l.connect, _connect),
          if (!widget.pushed) ...[
            const SizedBox(height: 18),
            Text(l.orWithoutServer, style: TextStyle(color: p.muted)),
            const SizedBox(height: 6),
            TextButton(onPressed: () => s.setLocalMode(true), child: Text(l.useWithoutServer)),
          ],
        ],
      );
    } else {
      form = AutofillGroup(
        child: Column(
          children: [
            if (setup) ...[
              Text(
                l.setupIntro,
                textAlign: TextAlign.center,
                style: TextStyle(color: p.muted),
              ),
              const SizedBox(height: 16),
            ],
            _field(_user, l.username, autofill: AutofillHints.username),
            if (setup) ...[const SizedBox(height: 10), _field(_name, l.displayName)],
            const SizedBox(height: 10),
            _field(
              _pass,
              l.password,
              obscure: true,
              autofill: setup ? AutofillHints.newPassword : AutofillHints.password,
              onDone: setup ? null : _login,
            ),
            if (setup) ...[const SizedBox(height: 10), _field(_pass2, l.passwordRepeat, obscure: true, onDone: _login)],
            const SizedBox(height: 16),
            _button(setup ? l.createAccount : l.signIn, _login),
            if (!Session.fixedServer) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : () => _run(s.forgetServer),
                child: Text(l.otherServer(s.serverUrl ?? '')),
              ),
            ],
          ],
        ),
      );
    }

    return Scaffold(
      appBar: widget.pushed ? AppBar() : null,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const StackedLogo(),
                  const SizedBox(height: 28),
                  form,
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Color(0xFFC0392B)),
                    ),
                  ],
                  const SizedBox(height: 32),
                  const _LookAndLanguage(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _unreachable(L l) => Column(
    children: [
      Text(l.serverUnreachable, textAlign: TextAlign.center),
      const SizedBox(height: 16),
      _button(l.retry, () => context.session.retry()),
      const SizedBox(height: 8),
      TextButton(onPressed: _busy ? null : () => _run(context.session.logout), child: Text(l.signOut)),
    ],
  );

  Future<void> _connect() => _run(() => context.session.connect(_server.text));

  Future<void> _login() async {
    final s = context.session;
    final l = L.of(context);
    if (s.system?.setupRequired == true) {
      if (_pass.text != _pass2.text) {
        setState(() => _error = l.passwordsDiffer);
        return;
      }
      await _run(() => s.setup(_user.text, _pass.text, _name.text));
    } else {
      await _run(() => s.login(_user.text, _pass.text));
    }
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    bool obscure = false,
    TextInputType? type,
    String? autofill,
    Future<void> Function()? onDone,
  }) => TextField(
    controller: c,
    obscureText: obscure,
    keyboardType: type,
    textAlign: TextAlign.center,
    autocorrect: false,
    enableSuggestions: !obscure,
    autofillHints: autofill == null ? null : [autofill],
    textInputAction: onDone == null ? TextInputAction.next : TextInputAction.done,
    onSubmitted: onDone == null ? null : (_) => onDone(),
    decoration: InputDecoration(
      labelText: label,
      hintText: hint,
      floatingLabelAlignment: FloatingLabelAlignment.center,
    ),
  );

  Widget _button(String text, Future<void> Function() onTap) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: _busy ? null : onTap,
      child: _busy
          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : Text(text),
    ),
  );
}

/// Darstellung und Sprache gleich auf der Anmeldeseite, mittig untereinander.
/// Hört selbst auf die Einstellungen, damit die Auswahl nach jedem Tipp neu markiert wird.
class _LookAndLanguage extends StatelessWidget {
  const _LookAndLanguage();

  @override
  Widget build(BuildContext context) {
    final st = context.settings;
    return ListenableBuilder(listenable: st, builder: (context, _) => _build(context, st));
  }

  Widget _build(BuildContext context, AppSettings st) {
    final l = L.of(context);
    return Column(
      children: [
        SegmentedButton<Appearance>(
          showSelectedIcon: false,
          segments: [
            ButtonSegment(value: Appearance.system, label: Text(l.appearanceSystem)),
            ButtonSegment(value: Appearance.light, label: Text(l.appearanceLight)),
            ButtonSegment(value: Appearance.dark, label: Text(l.appearanceDark)),
          ],
          selected: {st.appearance},
          onSelectionChanged: (v) => st.setAppearance(v.first),
        ),
        const SizedBox(height: 10),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'de', label: Text('DE')),
            ButtonSegment(value: 'en', label: Text('EN')),
          ],
          selected: {Localizations.localeOf(context).languageCode == 'en' ? 'en' : 'de'},
          onSelectionChanged: (v) => st.setLanguage(v.first),
        ),
      ],
    );
  }
}
