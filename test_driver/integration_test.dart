// Host side of `flutter drive`: runs integration_test/app_flow_test.dart and
// saves every binding.takeScreenshot(name) as <name>.png in $SCREENSHOT_DIR
// (default build/screenshots).
import 'dart:io';

import 'package:integration_test/integration_test_driver_extended.dart';

Future<void> main() async {
  final directory = Directory(
    Platform.environment['SCREENSHOT_DIR'] ?? 'build/screenshots',
  );
  await integrationDriver(
    onScreenshot: (name, bytes, [args]) async {
      final file = File('${directory.path}/$name.png');
      await file.create(recursive: true);
      await file.writeAsBytes(bytes);
      return true;
    },
  );
}
