import 'dart:io';

/// A small synchronous key-value store, the native counterpart of the web
/// build's `localStorage`. The app opens two ([openAppStorage]): one for
/// saved matches and the mute preference, one for the question cache.
///
/// Reads return `null` when a value is missing or unreadable. Writes and
/// removals throw on failure, so callers can surface a storage warning
/// instead of pretending a match was saved.
abstract class GameStorage {
  String? getItem(String key);
  void setItem(String key, String value);
  void removeItem(String key);
}

/// In-memory storage, for tests and as a last resort when one of the app's
/// directories is unavailable.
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

/// One file per key inside [directory]: Application Support or Caches
/// ([openAppStorage]). Writes go to a temporary file first and are renamed
/// into place, so a crash or a full disk never leaves a half-written match
/// behind.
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

/// Where the app keeps what it stores ([openAppStorage]).
typedef AppStorage = ({GameStorage game, GameStorage questionCache});

/// Opens the app's two stores.
///
/// - [AppStorage.game], in [supportDirectory] (the app's Application
///   Support directory): the saved match and the sound setting, which only
///   this device has. iOS includes them in iCloud and computer backups;
///   the Files app never shows them.
/// - [AppStorage.questionCache], in [cacheDirectory] (the app's
///   Library/Caches directory): the downloaded copy of the online question
///   bank. iOS leaves it out of backups, as it asks of anything an app can
///   download again, and may delete it when the device runs low on space.
///   The bank then plays from its built-in questions until it has
///   downloaded the online bank again.
///
/// A directory the platform cannot provide falls back to memory: the game
/// still plays and only forgets between launches. So without a cache
/// directory the question cache stays in memory, and the bank downloads
/// again on each launch, rather than move into Application Support, which
/// would put a copy of the online bank into the player's backups.
Future<AppStorage> openAppStorage({
  required Future<Directory> Function() supportDirectory,
  required Future<Directory> Function() cacheDirectory,
}) async => (
  game: await _openDirectory(supportDirectory),
  questionCache: await _openDirectory(cacheDirectory),
);

Future<GameStorage> _openDirectory(
  Future<Directory> Function() directory,
) async {
  try {
    return FileGameStorage(await directory());
  } on Exception {
    return MemoryGameStorage();
  }
}
