# Hoops Trivia

A two-team, pass-and-play basketball trivia game for iPhone and iPad. Teams
share one device and take turns on a fourteen-slot board: five categories,
each with questions worth 1 to 3 points, plus Double Up and Fifty Fifty
power-ups. No accounts, ads or tracking.

## Architecture

A native iOS app: Flutter and Dart for the interface and the game, Swift for
platform integrations. The Dart code is compiled ahead of time to machine code
and Flutter's Impeller renderer draws the UI natively. There is no WebView and
no web content.

| Path | Contents |
|---|---|
| `lib/game/` | Game logic: rules, board catalog, question bank and saved matches. Pure Dart, covered by `test/`. |
| `lib/screens/` | The screens and their sheets. |
| `lib/ui/` | The design system: colours, type (Anton, IBM Plex Mono) and shared widgets. |
| `ios/Runner/Native/` | Swift: haptics through UIKit feedback generators, the share sheet through `UIActivityViewController`, sound through `AVAudioEngine` in an ambient audio session (it mixes with other audio and respects the silent switch), connectivity through `NWPathMonitor`. |

The question bank works offline first. 56 questions ship inside the app, so a
first launch with no signal can still play a full game. When the app is built
with a Supabase URL and anon key, it also downloads the online bank in the
background and caches it on the device. A slot the online bank lacks keeps its
bundled questions. Saved matches and the sound setting are files in the app's
Application Support folder, so a match resumes after the app is closed, and
iOS backs them up. The downloaded bank is a cache in the app's Caches folder,
which iOS leaves out of backups and may clear when storage runs low; the app
then plays from its bundled questions until it downloads the bank again.

## Requirements

- macOS with Xcode 27 or later (deployment target iOS 15.0)
- Flutter 3.47 or later (Dart 3.13)

The app targets iOS only, with no Android or web build.

## Run

```bash
flutter run                                              # bundled questions only
flutter run --dart-define-from-file=config/public.json   # plus the online bank
```

`config/public.json` holds the two public values the app reads,
`SUPABASE_URL` and `SUPABASE_ANON_KEY`. Copy `config/public.example.json` and
fill it in. Git ignores the file. Dart defines are compiled into the app, so
rebuild after changing them.

## Test

```bash
flutter analyze
flutter test
flutter drive --driver=test_driver/integration_test.dart \
  --target=integration_test/app_flow_test.dart -d <simulator>
```

`flutter drive` runs the end-to-end test on an iOS simulator. Boot one first
(`open -a Simulator`); `flutter devices` lists its id. The test plays a whole
match through the real app, saves and resumes it on the way, and writes a
screenshot of each screen to `build/screenshots`, or to `$SCREENSHOT_DIR` if
set. The software keyboard and the status bar are not in those images.

The Swift layer has its own XCTest suite in `ios/RunnerTests/`. Build the app
for the simulator once first, so `ios/Flutter/Generated.xcconfig` exists and
points at `lib/main.dart`:

```bash
flutter build ios --simulator --debug
cd ios && xcodebuild test -workspace Runner.xcworkspace -scheme Runner \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' \
  -only-testing:RunnerTests
```

The share-sheet popover test runs only on an iPad and is skipped on an
iPhone.

## Release

1. Bump `version:` in `pubspec.yaml` (currently `1.1.0+2`). The part before
   `+` is the App Store version. The number after it is the build number,
   which must increase with every upload.
2. `flutter build ipa --release --dart-define-from-file=config/public.json`
3. Upload `build/ios/ipa/*.ipa` with Transporter, or open
   `build/ios/archive/Runner.xcarchive` in Xcode's Organizer and choose
   Distribute App.

The bundle ID is `com.hoopstrivia.app`. Keep it in sync with App Store
Connect. iPhone is portrait-only (`ios/Runner/Info.plist`). Store copy and
screenshots live in `appstore/`: `listing.md`, the iPhone 6.9" set in
`appstore/screenshots/` and the iPad 13" set in `appstore/screenshots/ipad/`.
The app runs on iPhone and iPad, so App Store Connect needs both sets. To
retake them, run `integration_test/store_screenshots_test.dart` with
`test_driver/store_screenshots.dart`, as `listing.md` describes.

## Sounds

`dart run tool/render_sfx.dart` renders the synthesized sound effects into
`assets/sounds/`. `intro.m4a` and `swish.m4a` are recorded clips.

## Seeding the online bank

```bash
dart run tool/seed.dart --dry-run   # validate and count per slot; no network
dart run tool/seed.dart             # seed an empty table
dart run tool/seed.dart --force     # DELETE every row, then insert the seed
```

The table is defined in `supabase/schema.sql` and the seed bank in
`tool/seed_questions.dart`. The tool reads `SUPABASE_URL` and
`SUPABASE_SERVICE_ROLE_KEY` from `.env` (see `.env.example`); real environment
variables win. It checks every question against the board before sending
anything: slot, category and points, four distinct options, the answer index,
and unique question text. It refuses to run without a service-role key.

The tool refuses to run when the table already has rows, or when it cannot
count them. The live bank is larger than the seed bank, so `--force` loses
questions that exist nowhere in this repository.

**Warning:** `--force` replaces all rows with a `DELETE` followed by an
`INSERT`, and the two steps are not atomic.

## Security model

- The app carries only public values: the Supabase URL and the anon key from
  `config/public.json`.
- Anything passed with `--dart-define` can be read out of the binary. Never
  pass the service-role key to `flutter build` or `flutter run`.
- `supabase/schema.sql` enables row-level security on `questions` with a
  single SELECT policy. The anon role has no write grants.
- The service-role key lives only in the local `.env` and only
  `tool/seed.dart` uses it. Git ignores `.env` and `config/public.json`.

## Privacy

The app's privacy policy is `appstore/privacy-policy.md`. Publish it at
https://hoopstrivia.com/privacy.html before submitting, then enter that URL in
App Store Connect. Today that page covers only the waitlist website, not the
app. App Review is likely to reject a policy that does not describe the app
(Guideline 5.1.1(i)). If the policy goes to a different URL, update the URLs
section of `appstore/listing.md` too.

The app also explains its data use offline, in the Your privacy sheet on the
Home screen, which ends with a link to the published policy
(`privacyPolicyUrl` in `lib/screens/info_sheet.dart`). The policy, that sheet
and the App Privacy answer in `appstore/listing.md` must agree.

## Differences from the web version

The app plays and looks like the earlier React and Capacitor build, with
these deliberate differences:

- Nothing is carried over from the web version's storage: an unfinished
  match, the mute setting and the cached questions start fresh.
- Text follows the iOS Text Size setting, up to 130 % for body text. The web
  version never scaled its text. Larger type grows only by the points body
  text gains, the way UIKit's text styles do. Home, Setup, the question
  sheet and the results tighten their spacing as text grows, and Home
  switches to its compact cover (no season line) when the screen is short
  for its text. A screen with more than fits scrolls, with its main action
  still in view.
- The Your privacy sheet says saved matches are kept "in this app's storage
  on this device", not "local storage".
- Screens cross-fade over 200 ms instead of switching at once.
- Borders are 1.5 pt (WebKit drew them as 1 pt on 3x screens). The wordmark
  ball's seams are fainter, the results margin line sits about 2 pt lower,
  and the selected colour swatch's ring settles at 100 % instead of 105 %.

## Fonts

Anton and IBM Plex Mono are bundled under the SIL Open Font License. The
licence texts are `assets/fonts/*-OFL.txt`.
