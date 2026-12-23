/// Im Browser kommt alles vom Server; nichts wird dauerhaft gespeichert.
class LocalFiles {
  LocalFiles._();

  static const persistent = false;

  static Future<LocalFiles> open() async => LocalFiles._();

  Future<String?> readDb() async => null;
  Future<void> keepDamagedDb() async {}
  Future<void> writeDb(String json) async {}
  String? imagePath(String name) => null;
  bool hasImage(String name) => false;
  Future<void> saveImage(String name, List<int> bytes) async {}
  Future<List<int>?> readImage(String name) async => null;
  Future<void> removeImagesExcept(Set<String> keep) async {}
}
