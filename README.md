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
bundled questions. Saved matches are files in the app's Application Support
folder, so a match resumes after the app is closed.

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
screenshots live in `appstore/`.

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

The privacy policy is at https://hoopstrivia.com/privacy.html. That URL goes
in App Store Connect. The app also explains its data use offline, in the Your
privacy sheet on the Home screen. The App Privacy answers are in
`appstore/listing.md`.

## Fonts

Anton and IBM Plex Mono are bundled under the SIL Open Font License. The
licence texts are `assets/fonts/*-OFL.txt`.
