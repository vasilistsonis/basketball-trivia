import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app.dart';
import 'game/game_controller.dart';
import 'game/game_storage.dart';
import 'game/question_bank.dart';
import 'native/native.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final storage = await _openStorage();
  Sfx.instance.init(
    storage: storage,
    reduceMotion: binding.platformDispatcher.accessibilityFeatures.reduceMotion,
  );
  final connectivity = Connectivity.instance..start();
  // SUPABASE_URL and SUPABASE_ANON_KEY come from
  // `--dart-define-from-file=config/public.json`; without them the game
  // plays from its bundled questions.
  final bank = QuestionBankClient.fromEnvironment(
    storage: storage,
    isOnline: () => connectivity.isOnline,
  );
  runApp(
    HoopsTriviaApp(
      createController: () => GameController(bank: bank, storage: storage),
    ),
  );
}

/// Saved matches, the question cache and the mute setting live in the app's
/// Application Support directory. Without one the game still plays; it just
/// forgets between launches.
Future<GameStorage> _openStorage() async {
  try {
    return FileGameStorage(await getApplicationSupportDirectory());
  } on Exception {
    return MemoryGameStorage();
  }
}
