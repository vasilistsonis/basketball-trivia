/// How the App Store screenshot test (integration_test/
/// store_screenshots_test.dart) and its host driver (test_driver/
/// store_screenshots.dart) take turns. Plain Dart: the driver runs on the
/// Mac, outside Flutter.
///
/// An app cannot photograph the status bar, so for each screenshot the test
/// writes `<name>.ready` into this folder in the app's tmp directory and
/// waits. The driver finds the folder in the simulator's data container,
/// photographs the whole screen with `simctl io screenshot`, then writes
/// `<name>.done` for the test to carry on.
library;

/// The folder inside the app's tmp directory.
const String storeShotFolder = 'hoops-store-screenshots';

/// Written by the test: please take this one now.
const String storeShotReady = '.ready';

/// Written by the driver: taken.
const String storeShotDone = '.done';
