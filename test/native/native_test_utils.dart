import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hoops_trivia/native/native_bridge.dart';

TestDefaultBinaryMessenger get _messenger =>
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

/// Pretends to run inside the iOS app for the rest of the test.
void simulateNativeLayer() {
  NativeBridge.debugAvailableOverride = true;
  addTearDown(() => NativeBridge.debugAvailableOverride = null);
}

/// Pretends to run where there is no native layer, as widget tests do.
void simulateNoNativeLayer() {
  NativeBridge.debugAvailableOverride = false;
  addTearDown(() => NativeBridge.debugAvailableOverride = null);
}

/// Answers calls on the native method channel with [answer] (or `null`) and
/// returns the calls received, in order.
List<MethodCall> mockNativeMethods([
  Future<Object?> Function(MethodCall call)? answer,
]) {
  final calls = <MethodCall>[];
  _messenger.setMockMethodCallHandler(NativeBridge.methods, (call) async {
    calls.add(call);
    return answer?.call(call);
  });
  addTearDown(
    () => _messenger.setMockMethodCallHandler(NativeBridge.methods, null),
  );
  return calls;
}

/// Records what is written to the clipboard; [fail] makes the write throw.
List<String> mockClipboard({bool fail = false}) {
  final copied = <String>[];
  _messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method != 'Clipboard.setData') return null;
    if (fail) throw PlatformException(code: 'clipboard', message: 'denied');
    if (call.arguments case {'text': final String text}) copied.add(text);
    return null;
  });
  addTearDown(
    () => _messenger.setMockMethodCallHandler(SystemChannels.platform, null),
  );
  return copied;
}

/// Serves the connectivity event channel; returns the sink once listened to
/// and how many times a listener subscribed.
({MockStreamHandlerEventSink? Function() sink, int Function() listens})
mockConnectivityStream() {
  MockStreamHandlerEventSink? sink;
  var listens = 0;
  _messenger.setMockStreamHandler(
    NativeBridge.connectivity,
    MockStreamHandler.inline(
      onListen: (arguments, events) {
        listens++;
        sink = events;
      },
    ),
  );
  addTearDown(
    () => _messenger.setMockStreamHandler(NativeBridge.connectivity, null),
  );
  return (sink: () => sink, listens: () => listens);
}
