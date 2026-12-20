import 'api.dart';
import 'models.dart';

/// Alle Abfragen an den Server, mit Datenklassen statt JSON.
class Repository {
  Repository(this.api);

  final Api api;

  // Konto und Verwaltung

  Future<User> me() async => User.fromJson(await api.get<Json>('/me'));

  Future<User> updateMe({
    String? displayName,
    String? goodslistCode,
    String? goodslistUrl,
    String? goodslistAuthor,
  }) async => User.fromJson(
    await api.patch<Json>('/me', {
      'display_name': ?displayName,
      'goodslist_code': ?goodslistCode,
      'goodslist_url': ?goodslistUrl,
      'goodslist_author': ?goodslistAuthor,
    }),
  );

  // Für die Weboberfläche: Sicherung aller Rezepte über den Server

  Future<List<int>> export({bool images = true}) => api.bytes('/export', {'images': images});

  /// Liefert (eingelesen, übersprungen)
  Future<(int, int)> importFile(List<int> bytes) async {
    final r = await api.upload<Json>('/import/file', bytes, contentType: 'application/json');
    return (r['imported'] as int? ?? 0, r['skipped'] as int? ?? 0);
  }

  /// Server-Einstellung „gemeinsame Kategorienreihenfolge“ (Weboberfläche und Admin)
  Future<void> orderCategoriesOnServer(List<String> names) async {
    final list = await api.get<List<dynamic>>('/categories');
    final ids = {for (final c in list) (c as Json)['name'] as String: c['id'] as int};
    await api.put<void>('/categories', [for (final n in names) ?ids[n]]);
  }

  Future<void> changePassword(String current, String next) =>
      api.put<void>('/me/password', {'current_password': current, 'new_password': next});

  Future<Json> preferences() => api.get<Json>('/me/preferences');
  Future<void> patchPreferences(Json changes) => api.patch<void>('/me/preferences', changes);

  Future<List<User>> users() async {
    final list = await api.get<List<dynamic>>('/users');
    return [for (final j in list) User.fromJson(j as Json)];
  }

  Future<void> createUser(Json data) => api.post<void>('/users', data);
  Future<void> updateUser(int id, Json data) => api.patch<void>('/users/$id', data);
  Future<void> deleteUser(int id) => api.delete<void>('/users/$id');

  Future<Map<String, String?>> settings() async {
    final j = await api.get<Json>('/settings');
    return {for (final e in j.entries) e.key: e.value as String?};
  }

  Future<void> updateSettings(Map<String, String?> changes) => api.patch<void>('/settings', changes);

  Future<(List<Backup>, bool)> backups() async {
    final j = await api.get<Json>('/backups');
    return ([for (final b in j['items'] as List) Backup.fromJson(b as Json)], j['restore_pending'] == true);
  }

  Future<void> createBackup() => api.post<void>('/backups');
  Future<void> restoreBackup(String name) => api.post<void>('/backups/$name/restore');
  Future<void> cancelRestore() => api.delete<void>('/backups/restore');
}
