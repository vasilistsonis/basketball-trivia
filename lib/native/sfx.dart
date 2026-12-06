import 'package:flutter/foundation.dart';

import '../game/game_storage.dart';
import 'native_bridge.dart';

/// The game's sound effects and the player's mute preference.
///
/// Playback happens in Swift (ios/Runner/Native/SoundEngine.swift): recorded
/// clips and effects pre-rendered from the web app's synthesizer by
/// tool/render_sfx.dart, mixed through AVAudioEngine in the `.ambient`
/// session, so they mix with the player's music and respect the Ring/Silent
/// switch. Every call is a no-op without the native layer (widget tests).
final class Sfx {
  Sfx._();

  /// A fresh instance, so each test starts a new app session.
  @visibleForTesting
  factory Sfx.forTesting() => Sfx._();

  static final Sfx instance = Sfx._();

  static const String _mutedKey = 'ht-muted';

  final ValueNotifier<bool> _muted = ValueNotifier(false);
  GameStorage? _storage;
  bool _launched = false;

  /// Whether sound is off; listen to it to keep a toggle in sync.
  ValueListenable<bool> get muted => _muted;

  bool get isMuted => _muted.value;

  /// Restores the mute preference. Call once at startup, before any sound.
  ///
  /// An explicit choice from the toggle wins; otherwise Reduce Motion is
  /// taken as a sign the player prefers a quieter experience, and the game
  /// starts muted.
  void init({required GameStorage storage, required bool reduceMotion}) {
    _storage = storage;
    _muted.value = switch (storage.getItem(_mutedKey)) {
      null => reduceMotion,
      final stored => stored == '1',
    };
  }

  /// Turns sound off or on and remembers the choice. Muting also cuts off
  /// whatever is playing.
  void setMuted(bool value) {
    _muted.value = value;
    try {
      _storage?.setItem(_mutedKey, value ? '1' : '0');
    } on Exception {
      // Storage unavailable: keep the in-memory value for this session.
    }
    if (value) NativeBridge.send('stopSounds');
  }

  void toggleMuted() => setMuted(!isMuted);

  /// The launch sound, a recorded arena: crowd building to a roar over a
  /// dribbling ball. It plays once per app session, not on every return to
  /// Home, and the native side skips it if it cannot start within 1.5 s.
  void launch() {
    if (_launched) return;
    // Counted even when muted: unmuting later must not replay the intro.
    _launched = true;
    _play('intro');
  }

  /// The question sheet slides in.
  void open() => _play('open');

  /// A correct answer: a real net swish (one of three, at random), then a
  /// rising arpeggio.
  void correct() => _play('correct');

  /// A wrong answer: a soft falling two-note "miss", informative rather
  /// than punishing.
  void wrong() => _play('wrong');

  /// A power-up activated: a rising zap.
  void powerUp() => _play('powerUp');

  /// The final buzzer, then a fanfare, or a flat resolve for a [tie].
  void finalBuzzer({required bool tie}) => _play(tie ? 'finalTie' : 'final');

  void _play(String sound) {
    if (isMuted) return;
    NativeBridge.send('playSound', sound);
  }
}
