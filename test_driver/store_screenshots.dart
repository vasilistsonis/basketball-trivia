// Host side of the App Store screenshot run
// (integration_test/store_screenshots_test.dart).
//
//   SIMULATOR_UDID=<id> SCREENSHOT_DIR=appstore/screenshots/ipad \
//   flutter drive --driver=test_driver/store_screenshots.dart \
//     --target=integration_test/store_screenshots_test.dart -d <id> \
//     --dart-define-from-file=config/public.json
//
// SIMULATOR_UDID must name the simulator given to -d. The driver sets its
// status bar to 9:41 with full Wi-Fi and battery, photographs the whole
// screen whenever the test asks (see
// integration_test/support/store_handshake.dart), and saves <name>.jpg in
// $SCREENSHOT_DIR (default build/store_screenshots): an sRGB JPEG with no
// alpha channel at the simulator's full resolution, as App Store Connect
// takes it. The status bar goes back to normal at the end.
import 'dart:async';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

import '../integration_test/support/store_handshake.dart';

const String _bundleId = 'com.hoopstrivia.app';
const String _srgb = '/System/Library/ColorSync/Profiles/sRGB Profile.icc';

Future<void> main() async {
  final device = Platform.environment['SIMULATOR_UDID'] ?? '';
  if (device.isEmpty) {
    stderr.writeln('Set SIMULATOR_UDID to the simulator passed to -d.');
    exit(64);
  }
  final output = Directory(
    Platform.environment['SCREENSHOT_DIR'] ?? 'build/store_screenshots',
  )..createSync(recursive: true);

  // Clear first: an override laid over an earlier one can keep the old
  // weekday on iPad.
  await _simctl(['status_bar', device, 'clear']);
  await _simctl(['status_bar', device, 'override', ..._statusBar()]);
  final camera = _Camera(device, output);
  final photographing = camera.run();
  await integrationDriver(
    responseDataCallback: (_) async {
      camera.stop();
      await photographing;
      await _simctl(['status_bar', device, 'clear']);
    },
    writeResponseOnFailure: true,
  );
}

/// Apple's 9:41, full Wi-Fi, a full battery and no cellular signal.
List<String> _statusBar() => [
  // An ISO date sets the date on iPad as well; the simulator shows it in the
  // Mac's time zone.
  '--time',
  DateTime(2007, 1, 9, 9, 41).toUtc().toIso8601String(),
  '--dataNetwork',
  'wifi',
  '--wifiMode',
  'active',
  '--wifiBars',
  '3',
  '--cellularMode',
  'notSupported',
  '--batteryState',
  'discharging',
  '--batteryLevel',
  '100',
];

/// Answers the test's requests for pictures until stopped.
final class _Camera {
  _Camera(this.device, this.output);

  final String device;
  final Directory output;
  bool _stopped = false;

  void stop() => _stopped = true;

  Future<void> run() async {
    Directory? requests;
    while (!_stopped) {
      // Looked up again until the test has made the folder: the app may not
      // be installed yet, or a reinstall may move its container.
      if (requests == null || !requests.existsSync()) {
        requests = await _requestFolder();
      }
      if (requests != null && requests.existsSync()) {
        final ready =
            requests
                .listSync()
                .whereType<File>()
                .where((file) => file.path.endsWith(storeShotReady))
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));
        for (final request in ready) {
          final file = request.uri.pathSegments.last;
          final name = file.substring(0, file.length - storeShotReady.length);
          await _photograph(name);
          request.deleteSync();
          File('${requests.path}/$name$storeShotDone').writeAsStringSync('');
        }
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
  }

  /// The folder in the app's data container where the test leaves its
  /// requests, or null until the app is installed.
  Future<Directory?> _requestFolder() async {
    final result = await Process.run('xcrun', [
      'simctl',
      'get_app_container',
      device,
      _bundleId,
      'data',
    ]);
    if (result.exitCode != 0) return null;
    final container = (result.stdout as String).trim();
    return Directory('$container/tmp/$storeShotFolder');
  }

  Future<void> _photograph(String name) async {
    final raw = File('${Directory.systemTemp.path}/hoops-store-$pid-$name.png');
    await _simctl([
      'io',
      device,
      'screenshot',
      '--type=png',
      '--mask=ignored',
      raw.path,
    ]);
    final jpeg = '${output.path}/$name.jpg';
    // JPEG has no alpha channel; the pixels are matched to sRGB.
    await _run('sips', [
      '-s',
      'format',
      'jpeg',
      '-s',
      'formatOptions',
      '90',
      '-m',
      _srgb,
      raw.path,
      '--out',
      jpeg,
    ]);
    raw.deleteSync();
    stdout.writeln('Saved $jpeg');
  }
}

Future<void> _simctl(List<String> arguments) =>
    _run('xcrun', ['simctl', ...arguments]);

Future<void> _run(String executable, List<String> arguments) async {
  final result = await Process.run(executable, arguments);
  if (result.exitCode != 0) {
    throw ProcessException(
      executable,
      arguments,
      '${result.stderr}'.trim(),
      result.exitCode,
    );
  }
}
