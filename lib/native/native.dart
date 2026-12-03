/// The app's native iOS touches: haptics, the share sheet, sound effects and
/// connectivity, each backed by Swift in ios/Runner/Native.
library;

export 'connectivity.dart' show Connectivity;
export 'haptics.dart' show Haptics;
export 'sfx.dart' show Sfx;
export 'share.dart' show ShareOutcome, ShareUnavailableException, shareResult;
