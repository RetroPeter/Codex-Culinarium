import 'api.dart';
import 'models.dart';

/// Alle Abfragen an den Server, mit Datenklassen statt JSON.
class Repository {
  Repository(this.api);

  final Api api;

  /// Feste Nummer der Datenbank des Servers; Server vor 1.6.0 nennen keine, dort zählt die Adresse
  Future<String> serverId() async => (await api.get<Json>('/system'))['id'] as String? ?? api.origin;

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

  Future<(List<Backup>, bool)> backups() async {
    final j = await api.get<Json>('/backups');
    return ([for (final b in j['items'] as List) Backup.fromJson(b as Json)], j['restore_pending'] == true);
  }

  Future<void> createBackup() => api.post<void>('/backups');
  Future<void> restoreBackup(String name) => api.post<void>('/backups/$name/restore');
  Future<void> cancelRestore() => api.delete<void>('/backups/restore');
}
