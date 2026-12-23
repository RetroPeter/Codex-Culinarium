/// Ein Fehler des Servers: nur ein fester Code, die Oberfläche übersetzt ihn.
class ApiException implements Exception {
  ApiException(this.code, [this.status, this.data]);

  /// `network`, wenn der Server gar nicht antwortet
  final String code;
  final int? status;

  /// Vollständige Antwort (z. B. die Serverfassung bei einem Konflikt)
  final Map<String, dynamic>? data;

  @override
  String toString() => 'ApiException($code, $status)';
}
