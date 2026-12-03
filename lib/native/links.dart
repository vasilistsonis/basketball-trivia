import 'package:flutter/services.dart';

import 'native_bridge.dart';

/// Opens [url], an absolute `https` address, outside the app: in the
/// default browser, Safari unless the player chose another. Completes with
/// whether it opened.
///
/// Where there is no native layer (widget tests) it sends nothing and
/// completes with false. A failure on the Swift side, including a [url] it
/// refuses, also completes with false: it never reaches the UI.
Future<bool> openUrl(String url) async {
  if (!NativeBridge.isAvailable) return false;
  try {
    return await NativeBridge.methods.invokeMethod<bool>('openUrl', url) ??
        false;
  } on PlatformException {
    return false;
  } on MissingPluginException {
    // The plugin is not registered with this engine.
    return false;
  }
}
