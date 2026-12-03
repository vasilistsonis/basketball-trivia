import 'package:flutter/services.dart';

import 'native_bridge.dart';

/// How a [shareResult] call ended.
enum ShareOutcome {
  /// The player picked an activity and it completed.
  shared,

  /// The player dismissed the share sheet.
  cancelled,

  /// There is no share sheet here; the text went to the clipboard instead.
  copied,
}

/// Neither the share sheet nor the clipboard could take the text. The UI
/// answers with "Sharing is unavailable right now."
final class ShareUnavailableException implements Exception {
  const ShareUnavailableException(this.message);

  final String message;

  @override
  String toString() => 'ShareUnavailableException: $message';
}

const String _subject = 'Hoops Trivia · Final score';

/// Shares [text] through the iOS share sheet, or copies it to the clipboard
/// where there is no native layer (widget tests).
///
/// On iPad the sheet is a popover, so pass the share button's bounds as
/// [origin] in global logical coordinates; without one it is centred.
/// Throws a [ShareUnavailableException] when sharing fails outright.
Future<ShareOutcome> shareResult(String text, {Rect? origin}) async {
  if (NativeBridge.isAvailable) {
    try {
      final reply = await NativeBridge.methods.invokeMethod<String>('share', {
        'text': text,
        'subject': _subject,
        if (origin != null)
          'origin': {
            'x': origin.left,
            'y': origin.top,
            'width': origin.width,
            'height': origin.height,
          },
      });
      return switch (reply) {
        'shared' => ShareOutcome.shared,
        'cancelled' => ShareOutcome.cancelled,
        _ => throw ShareUnavailableException('Unexpected share reply: $reply'),
      };
    } on PlatformException catch (error) {
      throw ShareUnavailableException(error.message ?? error.code);
    } on MissingPluginException {
      // The plugin is not registered with this engine: use the clipboard.
    }
  }
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException catch (error) {
    throw ShareUnavailableException(error.message ?? error.code);
  }
  return ShareOutcome.copied;
}
