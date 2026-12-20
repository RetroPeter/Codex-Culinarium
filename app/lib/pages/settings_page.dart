import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/app_settings.dart';
import '../core/scope.dart';
import '../core/session.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';
import 'about_page.dart';
import 'admin_pages.dart';
import 'conflicts_page.dart';
import 'login_page.dart';
import '../data/kitchen.dart';
import 'package:intl/intl.dart';

/// „Mehr“: alles an einem Ort, in Gruppen – Persönlich, Rezepte, Server, Über.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final s = context.session;
    final st = context.settings;
    final user = s.user;
    final p = context.pal;
    final kitchen = context.kitchen;

    void push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

    return ListenableBuilder(
      listenable: kitchen,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text(l.tabSettings)),
        body: Constrained(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 40),
            children: [
              _Group(l.groupPersonal),
              _Card(
                children: [
                  if (user == null)
                    ListTile(
                      leading: const Icon(Icons.phone_android_outlined),
                      title: Text(l.noServer),
                      subtitle: Text(l.noServerHint),
                      trailing: FilledButton(
                        onPressed: () => push(const LoginPage(pushed: true)),
                        child: Text(l.connectServer),
                      ),
                    )
                  else
                    ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(user.displayName),
                      subtitle: Text(l.signedInAs(user.username, s.serverUrl ?? Uri.base.host)),
                      trailing: const Icon(Icons.edit_outlined, size: 18),
                      onTap: () async {
                        final name = await askText(
                          context,
                          title: l.displayName,
                          initial: user.displayName,
                          ok: l.save,
                        );
                        if (name == null || !context.mounted) return;
                        try {
                          await context.repo.updateMe(displayName: name);
                          await s.refreshAccount();
                        } catch (e) {
                          if (context.mounted) showError(context, e);
                        }
                      },
                    ),
                  _Tile(
                    icon: Icons.palette_outlined,
                    title: l.appearance,
                    child: SegmentedButton<Appearance>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: Appearance.system, label: Text(l.appearanceSystem)),
                        ButtonSegment(value: Appearance.light, label: Text(l.appearanceLight)),
                        ButtonSegment(value: Appearance.dark, label: Text(l.appearanceDark)),
                      ],
                      selected: {st.appearance},
                      onSelectionChanged: (v) => st.setAppearance(v.first),
                    ),
                  ),
                  _Tile(
                    icon: Icons.translate,
                    title: l.language,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(value: 'system', label: Text(l.appearanceSystem)),
                        const ButtonSegment(value: 'de', label: Text('Deutsch')),
                        const ButtonSegment(value: 'en', label: Text('English')),
                      ],
                      selected: {st.language},
                      onSelectionChanged: (v) => st.setLanguage(v.first),
                    ),
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.calendar_month_outlined),
                    title: Text(l.showMealplan),
                    subtitle: Text(l.showMealplanHint),
                    value: st.mealplan,
                    onChanged: st.setMealplan,
                  ),
                  SwitchListTile(
                    secondary: const Icon(Icons.shopping_basket_outlined),
                    title: Text(l.showShopping),
                    subtitle: Text(l.showShoppingHint),
                    value: st.shoppingTab,
                    onChanged: st.setShoppingTab,
                  ),
                  if (!kIsWeb)
                    SwitchListTile(
                      secondary: const Icon(Icons.light_mode_outlined),
                      title: Text(l.keepScreenOn),
                      subtitle: Text(l.keepScreenOnHint),
                      value: st.keepScreenOn,
                      onChanged: st.setKeepScreenOn,
                    ),
                  ListTile(
                    leading: const Icon(Icons.shopping_basket_outlined),
                    title: Text(l.goodslist),
                    subtitle: Text(
                      st.goodsTarget.complete
                          ? '${st.goodsAuthor} · ${Uri.tryParse(st.goodsTarget.url)?.authority ?? ''}'
                          : l.goodslistNotSet,
                    ),
                    onTap: () => push(const GoodsListPage()),
                  ),
                  if (user != null && (user.canChangePassword || user.isAdmin))
                    ListTile(
                      leading: const Icon(Icons.key_outlined),
                      title: Text(l.changePassword),
                      onTap: () => changePasswordDialog(context),
                    ),
                ],
              ),
              if (user != null) ...[
                _Group(l.groupSync),
                _Card(
                  children: [
                    ListTile(
                      leading: Icon(switch (kitchen.syncState) {
                        SyncState.idle => Icons.cloud_done_outlined,
                        SyncState.running => Icons.cloud_sync_outlined,
                        _ => Icons.cloud_off_outlined,
                      }),
                      title: Text(switch (kitchen.syncState) {
                        SyncState.idle => l.syncDone,
                        SyncState.running => l.syncRunning,
                        SyncState.offline => l.syncOffline,
                        SyncState.error => l.syncError(kitchen.lastError ?? ''),
                        SyncState.off => l.noServer,
                      }),
                      subtitle: kitchen.lastSync == null
                          ? null
                          : Text(
                              l.lastSync(
                                DateFormat.Hm(
                                  Localizations.localeOf(context).toLanguageTag(),
                                ).format(kitchen.lastSync!),
                              ),
                            ),
                      trailing: TextButton(
                        onPressed: kitchen.syncState == SyncState.running ? null : kitchen.sync,
                        child: Text(l.syncNow),
                      ),
                    ),
                    if (kitchen.conflicts.isNotEmpty)
                      ListTile(
                        leading: Icon(Icons.call_split, color: p.accentText),
                        title: Text(l.conflictsBanner(kitchen.conflicts.length)),
                        onTap: () => push(const ConflictsPage()),
                      ),
                  ],
                ),
              ],
              if (context.canEdit) ...[
                _Group(l.groupRecipes),
                _Card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.folder_outlined),
                      title: Text(l.manageCategories),
                      onTap: () => push(const CategoriesPage()),
                    ),
                    ListTile(
                      leading: const Icon(Icons.sell_outlined),
                      title: Text(l.manageTags),
                      onTap: () => push(const TagsPage()),
                    ),
                    ListTile(
                      leading: const Icon(Icons.import_export),
                      title: Text(l.exportImport),
                      subtitle: Text(l.exportImportHint),
                      onTap: () => push(const TransferPage()),
                    ),
                  ],
                ),
              ],
              if (user != null && user.isAdmin) ...[
                _Group(l.groupServer),
                _Card(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.link),
                      title: Text(l.goodslistServer),
                      subtitle: Text(l.goodslistServerHint),
                      onTap: () => push(const GoodslistAdminPage()),
                    ),
                    ListTile(
                      leading: const Icon(Icons.group_outlined),
                      title: Text(l.users),
                      onTap: () => push(const UsersPage()),
                    ),
                    ListTile(
                      leading: const Icon(Icons.backup_outlined),
                      title: Text(l.backups),
                      onTap: () => push(const BackupsPage()),
                    ),
                  ],
                ),
              ],
              _Group(l.groupAbout),
              _Card(
                children: [
                  ListTile(
                    leading: const Icon(Icons.info_outline),
                    title: Text(l.about),
                    onTap: () => push(const AboutPage()),
                  ),
                  if (user != null)
                    ListTile(
                      leading: Icon(Icons.logout, color: p.accentText),
                      title: Text(l.signOut, style: TextStyle(color: p.accentText)),
                      subtitle: Session.fixedServer ? null : Text(l.signOutHint),
                      onTap: () async {
                        if (await confirm(context, title: l.signOutQ, yes: l.signOut)) await s.logout();
                      },
                    ),
                  if (!Session.fixedServer && user != null)
                    ListTile(
                      leading: const Icon(Icons.dns_outlined),
                      title: Text(l.changeServer),
                      onTap: () async {
                        if (await confirm(
                          context,
                          title: l.changeServerQ,
                          text: l.changeServerText,
                          yes: l.changeServer,
                        )) {
                          await s.changeServer();
                        }
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionLabel(text, padding: const EdgeInsets.fromLTRB(4, 20, 0, 8));
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) const Divider(indent: 56), c],
      ],
    ),
  );
}

/// Einstellung mit Auswahl darunter (passt auch auf schmale Handys)
class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.child});

  final IconData icon;
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, color: context.pal.ink),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 8),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: child),
            ],
          ),
        ),
      ],
    ),
  );
}

Future<void> changePasswordDialog(BuildContext context) async {
  final l = L.of(context);
  final current = TextEditingController();
  final next = TextEditingController();
  final again = TextEditingController();
  String? error;
  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: Text(l.changePassword),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: current,
              obscureText: true,
              decoration: InputDecoration(labelText: l.currentPassword),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: next,
              obscureText: true,
              decoration: InputDecoration(labelText: l.newPassword),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: again,
              obscureText: true,
              decoration: InputDecoration(labelText: l.passwordRepeat),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(error!, style: const TextStyle(color: Color(0xFFC0392B))),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l.cancel)),
          FilledButton(
            onPressed: () async {
              if (next.text != again.text) {
                set(() => error = l.passwordsDiffer);
                return;
              }
              try {
                await context.repo.changePassword(current.text, next.text);
                if (ctx.mounted) Navigator.pop(ctx);
                if (context.mounted) showMessage(context, l.passwordChanged);
              } catch (e) {
                set(() => error = errorText(context, e));
              }
            },
            child: Text(l.save),
          ),
        ],
      ),
    ),
  );
  for (final c in [current, next, again]) {
    c.dispose();
  }
}
