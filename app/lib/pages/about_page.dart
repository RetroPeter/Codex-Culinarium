import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/logo.dart';

const _site = 'https://www.codexculinarium.de';
const _repo = 'https://github.com/RetroPeter/Codex-Culinarium';

/// Über: Herkunft, Unterstützung, Lizenz, Zweckbestimmung, Datenschutz und Impressum
/// (gleicher Aufbau wie bei den anderen Programmen von RetroPeter). Alles mittig.
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final p = context.pal;
    final session = context.session;
    final german = l.localeName == 'de';
    final notes = [
      (l.aboutNote1Title, l.aboutNote1Text),
      (l.aboutNote2Title, l.aboutNote2Text),
      (l.aboutNote3Title, l.aboutNote3Text),
      (l.aboutNote4Title, l.aboutNote4Text),
      (l.aboutNote5Title, l.aboutNote5Text),
      (l.aboutNote6Title, l.aboutNote6Text),
    ];
    final body = TextStyle(color: p.ink, height: 1.45);
    return Scaffold(
      appBar: AppBar(title: Text(l.about)),
      body: DefaultTextStyle.merge(
        textAlign: TextAlign.center,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              children: [
                const Center(child: CMark(height: 72)),
                const SizedBox(height: 10),
                Text('Codex Culinarium', style: Theme.of(context).textTheme.headlineSmall),
                FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snap) => Text(
                    [
                      if (snap.data != null) l.appVersion(snap.data!.version),
                      if (session.system != null) l.serverVersion(session.system!.version),
                    ].join(' · '),
                    style: TextStyle(color: p.muted),
                  ),
                ),
                const SizedBox(height: 8),
                const Text('© 2026 Peter Schäfer (RetroPeter)'),
                _Links([('www.RetroPeter.de', () => _open('https://www.retropeter.de'))]),
                const Divider(height: 32),
                Text(l.aboutCoffee, style: body),
                const SizedBox(height: 12),
                Center(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFFFDD00),
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => _open('https://www.buymeacoffee.com/RetroPeter'),
                    icon: const Icon(Icons.coffee_outlined),
                    label: const Text('Buy me a coffee'),
                  ),
                ),
                const Divider(height: 32),
                Text(l.aboutLicence, style: body),
                _Links([
                  (l.aboutSource, () => _open(_repo)),
                  (l.aboutReport, () => _open('$_repo/issues')),
                  (l.licenses, () => showLicensePage(context: context, applicationName: 'Codex Culinarium')),
                ]),
                const Divider(height: 32),
                Text(l.aboutNotesTitle, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                for (final (title, text) in notes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text.rich(
                      TextSpan(
                        style: body,
                        children: [
                          TextSpan(
                            text: '$title ',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          TextSpan(text: text),
                        ],
                      ),
                    ),
                  ),
                const Divider(height: 32),
                Text(l.privacyTitle, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                for (final text in [
                  if (kIsWeb) l.privacyWeb else ...[l.privacy1, l.privacy2],
                  l.privacy3,
                  l.privacy4,
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(text, style: body),
                  ),
                _Links([(l.privacyFull, () => _open('$_site/${german ? 'datenschutz.html' : 'en/privacy.html'}'))]),
                const Divider(height: 32),
                Text(l.imprintTitle, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 10),
                Text(
                  '${l.imprintProvider}:\n\nPeter Schäfer\nMartin-Luther-Straße 6\n72108 Rottenburg am Neckar\n${l.imprintCountry}',
                  style: body,
                ),
                _Links([
                  (german ? '0171 1406028' : '+49 171 1406028', () => _open('tel:+491711406028')),
                  ('info@retropeter.de', () => _open('mailto:info@retropeter.de')),
                ]),
                _Links([(l.imprintFull, () => _open('$_site/${german ? 'impressum.html' : 'en/legal.html'}'))]),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Links extends StatelessWidget {
  const _Links(this.links);

  final List<(String, VoidCallback)> links;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: 8,
    children: [
      for (final (label, onTap) in links)
        TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: onTap,
          child: Text(label),
        ),
    ],
  );
}

Future<void> _open(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
