import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The channels to the app's Swift layer (ios/Runner/Native).
///
/// Haptics, the share sheet, sound effects, connectivity and web links all
/// go through here. Outside the iOS app (widget tests, `flutter test` on a
/// desktop host) nothing answers on these channels, and an unanswered
/// platform call inside a widget test never completes, so callers check
/// [isAvailable] and fall back without sending anything.
abstract final class NativeBridge {
  static const MethodChannel methods = MethodChannel('hoops_trivia/native');
  static const EventChannel connectivity = EventChannel(
    'hoops_trivia/connectivity',
  );

  static final bool _isIOS = Platform.isIOS;

  /// Overrides [isAvailable] so tests can exercise the channel path against
  /// mock handlers. `null` means "detect".
  @visibleForTesting
  static bool? debugAvailableOverride;

  /// Whether the Swift layer is there to answer.
  static bool get isAvailable => debugAvailableOverride ?? _isIOS;

  /// Fire-and-forget call for effects (a haptic, a sound) whose failure must
  /// never reach the UI: when the platform cannot produce one, the game
  /// simply goes on without it.
  static void send(String method, [Object? arguments]) {
    if (!isAvailable) return;
    methods.invokeMethod<void>(method, arguments).ignore();
  }
}
