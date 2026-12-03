/// The app's native iOS touches: haptics, the share sheet, sound effects,
/// connectivity and web links, each backed by Swift in ios/Runner/Native.
library;

export 'connectivity.dart' show Connectivity;
export 'haptics.dart' show Haptics;
export 'links.dart' show openUrl;
export 'sfx.dart' show Sfx;
export 'share.dart' show ShareOutcome, ShareUnavailableException, shareResult;
