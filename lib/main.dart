import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'game/game_controller.dart';
import 'game/game_storage.dart';
import 'game/question_bank.dart';
import 'native/native.dart';

/// Starts the app.
///
/// Saved matches and the mute setting live in the app's Application Support
/// directory, which iOS backs up. The downloaded question bank is a cache in
/// Library/Caches, which iOS leaves out of backups and may clear; the bank
/// then downloads it again or plays from its built-in questions
/// ([openAppStorage]).
Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final storage = await openAppStorage(
    supportDirectory: getApplicationSupportDirectory,
    cacheDirectory: getApplicationCacheDirectory,
  );
  Sfx.instance.init(
    storage: storage.game,
    reduceMotion: binding.platformDispatcher.accessibilityFeatures.reduceMotion,
  );
  final connectivity = Connectivity.instance..start();
  // SUPABASE_URL and SUPABASE_ANON_KEY come from
  // `--dart-define-from-file=config/public.json`; without them the game
  // plays from its bundled questions.
  final bank = QuestionBankClient.fromEnvironment(
    storage: storage.questionCache,
    isOnline: () => connectivity.isOnline,
  );
  runApp(
    HoopsTriviaApp(
      createController: () => GameController(bank: bank, storage: storage.game),
    ),
  );
}
