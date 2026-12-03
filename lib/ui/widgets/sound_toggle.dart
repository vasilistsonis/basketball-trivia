import 'package:flutter/widgets.dart';

import '../../native/native.dart' show Sfx;
import '../icons.dart';
import 'buttons.dart';

/// The speaker button that mutes and unmutes the game (`SoundToggle.tsx`).
///
/// It follows [Sfx.muted], so every toggle on screen stays in sync, and
/// reports "sound on" to VoiceOver as its selected state, the legacy
/// `aria-pressed`. Use [light] on the dark results screen.
class SoundToggle extends StatelessWidget {
  const SoundToggle({super.key, this.light = false});

  final bool light;

  @override
  Widget build(BuildContext context) {
    final sfx = Sfx.instance;
    return ValueListenableBuilder<bool>(
      valueListenable: sfx.muted,
      builder: (context, muted, _) => TopBarIconButton(
        icon: muted ? HoopsIcon.soundMuted : HoopsIcon.sound,
        semanticLabel: muted ? 'Turn sound on' : 'Turn sound off',
        selected: !muted,
        light: light,
        onPressed: sfx.toggleMuted,
      ),
    );
  }
}
