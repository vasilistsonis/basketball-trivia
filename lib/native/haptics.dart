import 'native_bridge.dart';

/// Taptic feedback from UIKit's feedback generators, kept prepared on the
/// Swift side so they fire without warm-up lag.
///
/// Reserved for the moments that matter (picking an answer, the verdict,
/// the final buzzer) so they stay meaningful. Every call is fire-and-forget
/// and a no-op where there is no Taptic Engine or no native layer.
abstract final class Haptics {
  /// A selection tick, for picking an answer.
  static void select() => NativeBridge.send('haptic', 'select');

  /// A success notification, for a correct answer.
  static void correct() => NativeBridge.send('haptic', 'correct');

  /// A warning notification, for a wrong answer.
  static void wrong() => NativeBridge.send('haptic', 'wrong');

  /// A heavy impact, for the final buzzer.
  static void finalBuzzer() => NativeBridge.send('haptic', 'final');
}
