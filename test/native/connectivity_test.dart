import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/connectivity.dart';

import 'native_test_utils.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('online until the monitor says otherwise', () {
    expect(Connectivity.forTesting().isOnline, isTrue);
  });

  test('reports transitions only', () async {
    simulateNativeLayer();
    final stream = mockConnectivityStream();
    final connectivity = Connectivity.forTesting();
    final changes = <bool>[];
    connectivity.changes.listen(changes.add);

    connectivity.start();
    await pumpEventQueue();
    final sink = stream.sink();
    expect(sink, isNotNull);

    sink?.success(true); // the current status, sent on listen
    await pumpEventQueue();
    expect(changes, isEmpty);

    sink
      ?..success(false)
      ..success(false);
    await pumpEventQueue();
    expect(connectivity.isOnline, isFalse);

    sink?.success(true);
    await pumpEventQueue();
    expect(connectivity.isOnline, isTrue);
    expect(changes, [false, true]);
  });

  test('ignores malformed events and errors', () async {
    simulateNativeLayer();
    final stream = mockConnectivityStream();
    final connectivity = Connectivity.forTesting()..start();
    await pumpEventQueue();

    stream.sink()
      ?..success('offline')
      ..error(code: 'monitor', message: 'failed');
    await pumpEventQueue();

    expect(connectivity.isOnline, isTrue);
  });

  test('start is idempotent', () async {
    simulateNativeLayer();
    final stream = mockConnectivityStream();
    Connectivity.forTesting()
      ..start()
      ..start();
    await pumpEventQueue();

    expect(stream.listens(), 1);
  });

  test('without the native layer it stays online and silent', () async {
    simulateNoNativeLayer();
    final stream = mockConnectivityStream();
    final connectivity = Connectivity.forTesting()..start();
    await pumpEventQueue();

    expect(stream.listens(), 0);
    expect(connectivity.isOnline, isTrue);
  });
}
