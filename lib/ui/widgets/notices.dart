import 'package:flutter/widgets.dart';

import '../pressable.dart';
import '../theme.dart';

/// `.ht-notice`: a quiet mono line under an action, such as a storage
/// warning or the setup screen's "different names" error. It includes the
/// legacy 1 dvh gap below it.
///
/// An error announces itself to VoiceOver when it appears (the legacy
/// `role="alert"`); other notices are read in place, like the legacy plain
/// paragraph, unless [liveRegion] says otherwise.
class Notice extends StatelessWidget {
  const Notice(this.message, {super.key, this.error = false, bool? liveRegion})
    : liveRegion = liveRegion ?? error;

  final String message;

  /// Crimson, for errors.
  final bool error;

  /// Whether VoiceOver announces the notice when it appears and whenever
  /// its message changes (the legacy `role="alert"` or `role="status"`).
  /// Errors are by default; a tip shouldn't talk over the screen.
  final bool liveRegion;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: liveRegion,
    child: Padding(
      padding: EdgeInsets.only(bottom: HoopsLayout.dvh(context, 1)),
      child: Text(
        message,
        style: HoopsType.mono(
          size: 11,
          tracking: 0.04,
          color: error ? HoopsColors.crimson : HoopsColors.ink3,
        ),
      ),
    ),
  );
}

/// `.ht-error-banner`: a crimson-outlined message with a dismiss button,
/// including its legacy margins (8 pt above, 22 pt at the sides). Taps
/// anywhere in the banner's padding beside the button dismiss it.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({
    super.key,
    required this.message,
    required this.onDismiss,
  });

  final String message;
  final VoidCallback onDismiss;

  static const double _border = 1.5;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        HoopsLayout.gutter,
        8,
        HoopsLayout.gutter,
        0,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: HoopsColors.errorWash,
          border: Border.all(color: HoopsColors.crimson, width: _border),
        ),
        child: HitSlop(
          padding: const EdgeInsets.symmetric(
            vertical: 10 + _border,
            horizontal: 12 + _border,
          ),
          // The button stretches to the row's height so the slop above and
          // below it lands on it even when the message wraps.
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      message,
                      style: HoopsType.mono(
                        size: 11,
                        tracking: 0.04,
                        color: HoopsColors.crimson,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                _DismissButton(onPressed: onDismiss),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _DismissButton extends StatelessWidget {
  const _DismissButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Pressable(
    onPressed: onPressed,
    semanticLabel: 'Dismiss error',
    builder: (context, pressed) => AnimatedOpacity(
      opacity: pressed ? 0.5 : 1,
      duration: HoopsMotion.press,
      curve: HoopsMotion.ease,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        child: const Center(
          widthFactor: 1,
          child: Padding(
            padding: EdgeInsets.all(8),
            // The legacy glyph, in the system font and line height as the
            // web button had it.
            child: Text(
              '✕',
              style: TextStyle(
                fontFamily: 'CupertinoSystemText',
                fontSize: 13,
                height: kTextHeightNone,
                color: HoopsColors.crimson,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
