import 'dart:io';

/// A small synchronous key-value store, the native counterpart of the web
/// build's `localStorage`. Saved matches, the question cache and the mute
/// preference all go through it.
///
/// Reads return `null` when a value is missing or unreadable. Writes and
/// removals throw on failure, so callers can surface a storage warning
/// instead of pretending a match was saved.
abstract class GameStorage {
  String? getItem(String key);
  void setItem(String key, String value);
  void removeItem(String key);
}

/// In-memory storage, for tests and as a last resort when the app's
/// support directory is unavailable.
class MemoryGameStorage implements GameStorage {
  MemoryGameStorage([Map<String, String>? initial]) : _values = {...?initial};

  final Map<String, String> _values;

  Map<String, String> get values => Map.unmodifiable(_values);

  @override
  String? getItem(String key) => _values[key];

  @override
  void setItem(String key, String value) => _values[key] = value;

  @override
  void removeItem(String key) => _values.remove(key);
}

/// One file per key inside the app's Application Support directory
/// (backed up by iCloud, never shown in Files). Writes go to a temporary
/// file first and are renamed into place, so a crash or a full disk never
/// leaves a half-written match behind.
class FileGameStorage implements GameStorage {
  FileGameStorage(this.directory);

  final Directory directory;

  File _file(String key) {
    // Keys are app constants like `hoops-trivia:match:v1`; keep file names
    // portable all the same.
    final safe = key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return File('${directory.path}/$safe.json');
  }

  @override
  String? getItem(String key) {
    try {
      final file = _file(key);
      return file.existsSync() ? file.readAsStringSync() : null;
    } on FileSystemException {
      return null;
    } on FormatException {
      // Not valid UTF-8: treat as missing, exactly like a corrupt value.
      return null;
    }
  }

  @override
  void setItem(String key, String value) {
    directory.createSync(recursive: true);
    final target = _file(key);
    final temp = File('${target.path}.tmp');
    temp.writeAsStringSync(value, flush: true);
    temp.renameSync(target.path);
  }

  @override
  void removeItem(String key) {
    final file = _file(key);
    if (file.existsSync()) file.deleteSync();
  }
}
