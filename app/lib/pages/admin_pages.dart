import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/app_settings.dart' show withScheme;
import '../core/download.dart';
import '../core/models.dart';
import '../core/scope.dart';
import '../l10n/app_localizations.dart';
import '../theme/theme.dart';
import '../widgets/common.dart';

/// Gemeinsamer Rahmen der Unterseiten: Titel, Inhalt mittig begrenzt
class _Page extends StatelessWidget {
  const _Page({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Constrained(
      child: ListView(padding: const EdgeInsets.fromLTRB(18, 8, 18, 40), children: children),
    ),
  );
}

class _Hint extends StatelessWidget {
  const _Hint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Text(text, style: TextStyle(color: context.pal.muted, height: 1.45)),
  );
}

/// GoodsList: Adresse, Listen-ID und Name in der Liste. Die App schickt direkt dorthin;
/// ist ein Server verbunden, nutzt die Weboberfläche dieselben Angaben.
class GoodsListPage extends StatefulWidget {
  const GoodsListPage({super.key});

  @override
  State<GoodsListPage> createState() => _GoodsListPageState();
}

class _GoodsListPageState extends State<GoodsListPage> {
  late final _url = TextEditingController(text: context.settings.goodsUrl);
  late final _code = TextEditingController(text: context.settings.goodsCode);
  late final _author = TextEditingController(text: context.settings.goodsAuthor);
  String? _result;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_url, _code, _author]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Speichern und prüfen, ob die Liste erreichbar ist
  Future<void> _save() async {
    final l = L.of(context);
    setState(() {
      _busy = true;
      _result = null;
    });
    await context.settings.setGoods(url: _url.text, code: _code.text, author: _author.text);
    String result;
    try {
      if (kIsWeb) {
        if (!mounted) return;
        final j = await context.session.api.get<Map<String, dynamic>>('/shopping');
        result = j['configured'] == true
            ? l.goodslistOk(j['list_name'] as String? ?? l.goodslistUnnamed)
            : l.goodslistNotSet;
      } else {
        final r = await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 5),
            receiveTimeout: const Duration(seconds: 8),
            headers: {'X-GoodsList-List': _code.text.trim()},
          ),
        ).get<Map<String, dynamic>>('${withScheme(_url.text)}/list');
        result = l.goodslistOk(r.data?['name'] as String? ?? l.goodslistUnnamed);
      }
      if (mounted) {
        final sent = await context.kitchen.flushShopping();
        if (sent > 0) result = '$result\n${l.sent(sent)}';
      }
    } on DioException catch (e) {
      result = e.response?.statusCode == 404 ? l.errGoodslistList : l.errGoodslistUnreachable;
    } catch (e) {
      result = mounted ? errorText(context, e) : '';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _result = result;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final pending = context.kitchen.pendingShopping;
    return _Page(
      title: l.goodslist,
      children: [
        _Hint(l.goodslistExplain),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(labelText: l.goodslistUrl, hintText: '192.168.178.30:8080'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _code,
          autocorrect: false,
          decoration: InputDecoration(labelText: l.listCode, hintText: l.listCodeHint),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _author,
          decoration: InputDecoration(labelText: l.goodslistAuthor, hintText: 'Codex Culinarium'),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l.saveAndTest)),
        if (_result != null) ...[const SizedBox(height: 14), Text(_result!)],
        if (pending > 0) ...[
          const SizedBox(height: 14),
          Text(l.shoppingPending(pending), style: Theme.of(context).textTheme.bodySmall),
        ],
      ],
    );
  }
}

/// GoodsList-Server und gemeinsame Liste (nur Admins)
class GoodslistAdminPage extends StatefulWidget {
  const GoodslistAdminPage({super.key});

  @override
  State<GoodslistAdminPage> createState() => _GoodslistAdminPageState();
}

class _GoodslistAdminPageState extends State<GoodslistAdminPage> {
  final _url = TextEditingController();
  final _code = TextEditingController();
  bool _hasCode = false;
  bool _busy = false;
  String? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final s = await context.repo.settings();
        if (!mounted) return;
        setState(() {
          _url.text = s['goodslist_url'] ?? '';
          _hasCode = s['goodslist_code'] != null;
        });
      } catch (e) {
        if (mounted) showError(context, e);
      }
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final l = L.of(context);
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      await context.repo.updateSettings({
        'goodslist_url': _url.text.trim(),
        if (_code.text.trim().isNotEmpty) 'goodslist_code': _code.text.trim(),
      });
      if (!mounted) return;
      final s = await context.session.api.get<Map<String, dynamic>>('/shopping');
      if (mounted) {
        setState(() {
          _hasCode = _hasCode || _code.text.trim().isNotEmpty;
          _code.clear();
          _result = s['configured'] == true
              ? l.goodslistOk(s['list_name'] as String? ?? l.goodslistUnnamed)
              : l.goodslistNotSet;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _result = errorText(context, e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return _Page(
      title: l.goodslistServer,
      children: [
        _Hint(l.goodslistAdminExplain),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          autocorrect: false,
          decoration: InputDecoration(labelText: l.goodslistUrl, hintText: 'https://goodslist.de/api'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _code,
          autocorrect: false,
          decoration: InputDecoration(
            labelText: l.sharedListCode,
            hintText: _hasCode ? l.secretStored : l.listCodeHint,
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(onPressed: _busy ? null : _save, child: Text(l.saveAndTest)),
        if (_result != null) ...[const SizedBox(height: 14), Text(_result!)],
      ],
    );
  }
}

/// Kategorien umbenennen, löschen und sortieren
class CategoriesPage extends StatelessWidget {
  const CategoriesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final kitchen = context.kitchen;
    return ListenableBuilder(
      listenable: kitchen,
      builder: (context, _) {
        final cats = kitchen.allCategories;
        int count(String c) => kitchen.recipes.where((r) => r.category == c).length;
        return Scaffold(
          appBar: AppBar(title: Text(l.manageCategories)),
          floatingActionButton: FloatingActionButton(
            tooltip: l.newCategory,
            onPressed: () async {
              final name = await askText(context, title: l.newCategory, ok: l.add);
              if (name != null) kitchen.addCategory(name);
            },
            child: const Icon(Icons.add),
          ),
          body: Constrained(
            child: ReorderableListView.builder(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 90),
              buildDefaultDragHandles: false,
              header: _Hint(l.categoriesExplain),
              itemCount: cats.length,
              onReorder: (from, to) {
                if (to > from) to--;
                final names = [...cats];
                names.insert(to, names.removeAt(from));
                kitchen.orderCategories(names);
                // Gemeinsame Reihenfolge auch am Server (Weboberfläche, andere Geräte)
                if (context.session.signedIn && context.session.user!.editor) {
                  context.repo.orderCategoriesOnServer(names).catchError((_) {});
                }
              },
              itemBuilder: (context, i) {
                final c = cats[i];
                return ListTile(
                  key: ValueKey(c),
                  contentPadding: EdgeInsets.zero,
                  title: Text(c),
                  subtitle: Text(l.recipesCount(count(c))),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: l.rename,
                        onPressed: () async {
                          final name = await askText(context, title: l.rename, initial: c, ok: l.save);
                          if (name != null && name != c) kitchen.renameCategory(c, name);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, size: 20),
                        tooltip: l.delete,
                        onPressed: () async {
                          if (await confirm(
                            context,
                            title: l.deleteCategoryQ(c),
                            text: l.deleteCategoryText,
                            yes: l.delete,
                            danger: true,
                          )) {
                            kitchen.deleteCategory(c);
                          }
                        },
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(padding: EdgeInsets.all(8), child: Icon(Icons.drag_handle)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }
}

/// Schlagwörter umbenennen (gleicher Name = zusammenführen) und löschen
class TagsPage extends StatelessWidget {
  const TagsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final kitchen = context.kitchen;
    return ListenableBuilder(
      listenable: kitchen,
      builder: (context, _) {
        final tags = kitchen.tags;
        return _Page(
          title: l.manageTags,
          children: [
            _Hint(l.tagsExplain),
            if (tags.isEmpty) Text(l.noTags),
            for (final (t, n) in tags)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(t),
                subtitle: Text(l.recipesCount(n)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.edit_outlined, size: 20),
                      tooltip: l.rename,
                      onPressed: () async {
                        final name = await askText(context, title: l.rename, initial: t, ok: l.save);
                        if (name != null && name != t) kitchen.renameTag(t, name);
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outline, size: 20),
                      tooltip: l.delete,
                      onPressed: () async {
                        if (await confirm(context, title: l.deleteTagQ(t), yes: l.delete, danger: true))
                          kitchen.deleteTag(t);
                      },
                    ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Alle Rezepte als Datei sichern bzw. aus einer Datei einlesen
class TransferPage extends StatefulWidget {
  const TransferPage({super.key});

  @override
  State<TransferPage> createState() => _TransferPageState();
}

class _TransferPageState extends State<TransferPage> {
  bool _busy = false;
  bool _images = true;

  Future<void> _export() async {
    final l = L.of(context);
    setState(() => _busy = true);
    try {
      final bytes = kIsWeb ? await context.repo.export(images: _images) : await context.kitchen.exportAll();
      final stamp = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final ok = await saveBytes('culinarium-rezepte-$stamp.json', bytes);
      if (ok && mounted) showMessage(context, l.exportDone);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _import() async {
    final l = L.of(context);
    final picked = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['json']);
    if (picked.isEmpty || !mounted) return;
    final bytes = await picked.single.readAsBytes();
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final (imported, skipped) = kIsWeb
          ? await context.repo.importFile(bytes)
          : await context.kitchen.importAll(bytes);
      if (mounted) showMessage(context, l.importDone(imported, skipped));
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    return _Page(
      title: l.exportImport,
      children: [
        _Hint(l.exportExplain),
        if (kIsWeb)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.exportWithPhotos),
            value: _images,
            onChanged: (v) => setState(() => _images = v),
          ),
        FilledButton.icon(
          onPressed: _busy ? null : _export,
          icon: const Icon(Icons.download_outlined),
          label: Text(l.exportButton),
        ),
        const SizedBox(height: 28),
        _Hint(l.importFileExplain),
        OutlinedButton.icon(
          onPressed: _busy ? null : _import,
          icon: const Icon(Icons.upload_file_outlined),
          label: Text(l.importFileButton),
        ),
        if (_busy)
          const Padding(
            padding: EdgeInsets.only(top: 20),
            child: Center(child: CircularProgressIndicator()),
          ),
      ],
    );
  }
}

/// Benutzer anlegen, Rechte ändern, löschen
class UsersPage extends StatefulWidget {
  const UsersPage({super.key});

  @override
  State<UsersPage> createState() => _UsersPageState();
}

class _UsersPageState extends State<UsersPage> {
  List<User>? _users;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final u = await context.repo.users();
      if (mounted) setState(() => _users = u);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _edit([User? u]) async {
    final l = L.of(context);
    final name = TextEditingController(text: u?.username ?? '');
    final display = TextEditingController(text: u?.displayName ?? '');
    final pass = TextEditingController();
    var admin = u?.isAdmin ?? false;
    var edit = u?.canEdit ?? true;
    var changePw = u?.canChangePassword ?? true;
    final me = context.session.user!.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(u == null ? l.newUser : u.username),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: name,
                    decoration: InputDecoration(labelText: l.username),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: display,
                    decoration: InputDecoration(labelText: l.displayName),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pass,
                    obscureText: true,
                    decoration: InputDecoration(labelText: u == null ? l.password : l.newPasswordOptional),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.rightEdit),
                    value: edit || admin,
                    onChanged: admin ? null : (v) => set(() => edit = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.rightPassword),
                    value: changePw || admin,
                    onChanged: admin ? null : (v) => set(() => changePw = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l.rightAdmin),
                    value: admin,
                    onChanged: u?.id == me ? null : (v) => set(() => admin = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l.cancel)),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(l.save)),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      final data = <String, dynamic>{
        'username': name.text.trim(),
        'display_name': display.text.trim(),
        'is_admin': admin,
        'can_edit': edit,
        'can_change_password': changePw,
        if (pass.text.isNotEmpty) 'password': pass.text,
      };
      try {
        if (u == null) {
          await context.repo.createUser(data);
        } else {
          await context.repo.updateUser(u.id, data);
        }
        await _load();
      } catch (e) {
        if (mounted) showError(context, e);
      }
    }
    for (final c in [name, display, pass]) {
      c.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final users = _users;
    final me = context.session.user!.id;
    return Scaffold(
      appBar: AppBar(title: Text(l.users)),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _edit(),
        tooltip: l.newUser,
        child: const Icon(Icons.person_add_alt),
      ),
      body: users == null
          ? const Center(child: CircularProgressIndicator())
          : Constrained(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 90),
                children: [
                  for (final u in users)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: context.pal.soft,
                        foregroundColor: context.pal.ink,
                        child: Text(u.displayName.characters.first.toUpperCase()),
                      ),
                      title: Text(u.displayName),
                      subtitle: Text(
                        [
                          u.username,
                          if (u.isAdmin) l.rightAdmin else if (u.canEdit) l.rightEditShort else l.rightReadOnly,
                        ].join(' · '),
                      ),
                      onTap: () => _edit(u),
                      trailing: u.id == me
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.delete_outline),
                              tooltip: l.delete,
                              onPressed: () async {
                                if (!await confirm(
                                  context,
                                  title: l.deleteUserQ(u.username),
                                  yes: l.delete,
                                  danger: true,
                                ))
                                  return;
                                try {
                                  if (!context.mounted) return;
                                  await context.repo.deleteUser(u.id);
                                  await _load();
                                } catch (e) {
                                  if (context.mounted) showError(context, e);
                                }
                              },
                            ),
                    ),
                ],
              ),
            ),
    );
  }
}

/// Sicherungen der Datenbank: Liste, „Jetzt sichern“, Zurückspielen beim nächsten Neustart
class BackupsPage extends StatefulWidget {
  const BackupsPage({super.key});

  @override
  State<BackupsPage> createState() => _BackupsPageState();
}

class _BackupsPageState extends State<BackupsPage> {
  List<Backup>? _items;
  bool _pending = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final (items, pending) = await context.repo.backups();
      if (mounted)
        setState(() {
          _items = items;
          _pending = pending;
        });
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _kind(L l, String k) => switch (k) {
    'nightly' => l.backupNightly,
    'change' => l.backupChange,
    'manual' => l.backupManual,
    'before-restore' => l.backupBeforeRestore,
    _ => k,
  };

  @override
  Widget build(BuildContext context) {
    final l = L.of(context);
    final items = _items;
    final fmt = DateFormat.yMd(Localizations.localeOf(context).toLanguageTag()).add_Hm();
    return _Page(
      title: l.backups,
      children: [
        _Hint(l.backupsExplain),
        FilledButton.icon(
          onPressed: _busy ? null : () => _run(context.repo.createBackup),
          icon: const Icon(Icons.save_outlined),
          label: Text(l.backupNow),
        ),
        if (_pending) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: context.pal.soft, borderRadius: BorderRadius.circular(12)),
            child: Row(
              children: [
                Expanded(child: Text(l.restorePending)),
                TextButton(onPressed: () => _run(context.repo.cancelRestore), child: Text(l.cancel)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (items == null)
          const Center(child: CircularProgressIndicator())
        else
          for (final b in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(fmt.format(DateTime.fromMillisecondsSinceEpoch(b.createdAt * 1000))),
              subtitle: Text('${_kind(l, b.kind)} · ${(b.size / 1024).ceil()} KB'),
              trailing: TextButton(
                onPressed: _busy
                    ? null
                    : () async {
                        if (await confirm(context, title: l.restoreQ, text: l.restoreText, yes: l.restore)) {
                          await _run(() => context.repo.restoreBackup(b.name));
                        }
                      },
                child: Text(l.restore),
              ),
            ),
      ],
    );
  }
}
