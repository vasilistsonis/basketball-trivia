import 'dart:async';

import 'package:flutter/foundation.dart';

import 'native_bridge.dart';

/// Whether the device has a network path, from NWPathMonitor on the Swift
/// side. The question bank skips network refreshes while offline and
/// refreshes again when the connection comes back.
final class Connectivity {
  Connectivity._();

  /// A fresh instance, so each test starts from the initial state.
  @visibleForTesting
  factory Connectivity.forTesting() => Connectivity._();

  static final Connectivity instance = Connectivity._();

  final StreamController<bool> _changes = StreamController<bool>.broadcast();
  StreamSubscription<Object?>? _subscription;
  bool _isOnline = true;

  /// The last known status. Assumed online until the first report, so a
  /// slow monitor never holds back a refresh that would have worked.
  bool get isOnline => _isOnline;

  /// Every change of [isOnline], as it happens: `true` when the device comes
  /// back online, `false` when it drops off.
  Stream<bool> get changes => _changes.stream;

  /// Starts listening to the native monitor. Safe to call more than once;
  /// without the native layer [isOnline] simply stays `true`.
  void start() {
    if (_subscription != null || !NativeBridge.isAvailable) return;
    _subscription = NativeBridge.connectivity.receiveBroadcastStream().listen(
      (event) {
        if (event case final bool online) _update(online);
      },
      // A failed monitor leaves the last known status in place.
      onError: (Object _) {},
    );
  }

  void _update(bool online) {
    if (online == _isOnline) return;
    _isOnline = online;
    _changes.add(online);
  }
}
