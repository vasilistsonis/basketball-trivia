# Hoops Trivia — App Store listing

Paste each field into App Store Connect as-is. Character counts are shown against Apple's limits.

## App name  (12/30)

```
Hoops Trivia
```

Keeping "Hoops Trivia": it is the in-app wordmark, it is short, and it already carries the two strongest search terms. No alternative recommended.

## Subtitle  (29/30)

```
Pass-and-play basketball quiz
```

Chosen for search: "basketball" and "quiz" are indexed from the subtitle, so they are left out of the keyword field. Alternative with more voice but less search value (30/30): `Two teams. One phone. Game on.`

## Promotional text  (155/170)

```
Two teams, one phone, 14 questions. Pick your slots, burn your power-ups and settle it at the buzzer. 350+ questions on arenas, history, logos and legends.
```

Promotional text can be changed without a new build; swap it for seasonal copy (playoffs, draft, opening night) whenever you like.

## Description  (1471/4000)

```
Two teams. One phone. Fourteen questions to settle who actually watches the games.

Hoops Trivia is pass-and-play: name your teams, pick your jersey colours, then hand the phone back and forth while the scoreboard keeps count. No accounts, no ads, nothing to buy.

THE BOARD
Five categories, each with slots worth 1, 2 or 3 points. Take the easy bucket or go for the three.

- Geography: arenas, cities and courts, from the pros to European club basketball.
- History: the moments, the records, the dynasties.
- Logo: name the team from its crest.
- Who's Missing?: an iconic starting five with one player gone. Fill the gap.
- Guess the Player: follow a career path and call the name.

POWER-UPS
Each team gets two per game. Double Up puts 2x points on one question. Fifty Fifty wipes out two wrong answers for half the points. Spend them early or save them for the final possession.

A DIFFERENT GAME EVERY TIME
More than 350 questions in the bank, drawn at random, so you never see the same board twice.

PLAY ANYWHERE
A starter pack of questions is built in, so a game works with no signal at all. Online, the full bank loads in the background.

TIMEOUT? NO PROBLEM
Matches save as you play. Close the app mid-game and pick up right where you left off. When it's over, share the final score with the group chat.

ARENA SOUND
Crowd noise, the ref's whistle, the swish of the net, and haptics on the big calls. Mute it when the game is on in the next room.

Drop dimes.
```

## Keywords  (96/100)

```
sports,party,family,friends,team,multiplayer,questions,logo,guess,players,arena,fan,buzzer,board
```

Comma-separated, no spaces. Deliberately excludes words Apple already indexes from the name and subtitle (hoops, trivia, basketball, quiz, pass, play). Deliberately excludes league, team and player trademarks (guidelines 2.3.7 and 5.2) and "jeopardy", which is a registered mark.

## Categories

- Primary: Games → Trivia
- Secondary game subcategory: Games → Sports
- Secondary category: Sports

## Age rating

Expect 4+. Answer "None" / "No" to every item in the questionnaire: no violence, no sexual or nudity content, no profanity, no horror, no medical or drug references, no simulated or real gambling, no contests, no unrestricted web access, no user-generated content, no messaging between users. The app has no in-app browser and no user accounts.

## App Privacy

Select **Data Not Collected**. The app has no accounts, analytics, ads or third-party SDKs that collect data. Saved matches are stored as files in the app's own container on the device and are never uploaded. Questions are fetched over the network, so confirm that the question host does not log or use request data for tracking; standard transient server logs that are not linked to the user and not used for tracking do not change this answer.

## URLs

- Support URL: https://hoopstrivia.com/contact.html
- Privacy Policy URL: https://hoopstrivia.com/privacy.html

**Blocker: publish the app's privacy policy before you submit.** Today `/privacy.html` covers only the waitlist website (sign-up emails, TestFlight invites, cookies) and never mentions the app. Apple requires the linked policy to say what the app itself does with data, who receives it, and how long it is kept (Guideline 5.1.1(i)). A policy that only describes a waitlist is a likely rejection.

- The text to publish is `appstore/privacy-policy.md`. It matches the in-app "Your privacy" sheet and the "Data Not Collected" answer above.
- Put it at `/privacy.html`, as its own section if the waitlist policy stays on that page. Or host it at a new URL, then change the line above and the Privacy section of `README.md`.
- Its line on children ("collects no personal information from anyone, including children") is compatible with a 4+ rating, as is the waitlist page's "not directed at children under 13". A 4+ rating describes content, not audience.

The Support URL points at the contact page, which lists hello@ and privacy@ addresses. Don't use the home page: it is still a "Coming soon · join the waitlist" page that describes things this app does not have (15 slots, four players a side, a numbered jersey, 156 questions, an ad-free unlock). Update it before launch so it matches this listing.

## Screenshots

App Store Connect requires a screenshot set for each kind of device the app runs on. Hoops Trivia runs on iPhone and iPad, so upload both sets. App Store Connect scales each set down for smaller screens of the same kind.

| Set | Folder | Size | Required because |
|---|---|---|---|
| iPhone 6.9" | `appstore/screenshots/` | 1320×2868 | the app runs on iPhone |
| iPad 13" | `appstore/screenshots/ipad/` | 2064×2752 | the app runs on iPad |

Both sets show the same six screens in the same order, so they share captions. Upload them in this order. Every caption is six words or fewer.

| File | Caption |
|---|---|
| 01-home.jpg | Drop dimes. Prove it. |
| 02-setup.jpg | Pick your sides. Name them. |
| 03-board.jpg | Five categories. Fourteen shots. |
| 04-question.jpg | Double up. Lock it in. |
| 05-bucket.jpg | Bucket! Or a wrong call. |
| 06-results.jpg | Final buzzer. Run it back. |

No screenshot shows a Logo question open. Logo questions are text only (they describe a crest; no team artwork is shown anywhere in the app).

### Retaking the screenshots

`integration_test/store_screenshots_test.dart` plays the match shown in the iPhone set (Dime Squad 13, Bucket Getters 6) through the real app. `test_driver/store_screenshots.dart` photographs each screen with a 9:41 status bar and saves sRGB JPEGs with no alpha channel, at the simulator's full resolution. Boot a simulator of the right size in portrait: an iPad Pro 13-inch for the iPad set, or a 6.9" iPhone such as iPhone 18 Pro Max for the iPhone set (with `SCREENSHOT_DIR=appstore/screenshots`). Then run:

```bash
SIMULATOR_UDID=<id> SCREENSHOT_DIR=appstore/screenshots/ipad \
flutter drive --driver=test_driver/store_screenshots.dart \
  --target=integration_test/store_screenshots_test.dart -d <id> \
  --dart-define-from-file=config/public.json
```

Run it online with `config/public.json`, so Home counts the full online bank and agrees with "350+ questions" above. Without them, Home counts only the 56 built-in questions.

Both sets in the repo were taken online from the native app in December 2026, so Home shows 845 questions, the online bank's size then. The question screens show whichever questions the bank drew.

The iPad shots show iPadOS's own window chrome: the app's name beside the date, and a resize handle in the bottom-right corner. The simulator was in Windowed Apps mode, and real iPads in that mode show the same chrome, so the set can be uploaded as it is. To leave the chrome out, choose Full Screen Apps in the simulator's Settings → Multitasking & Gestures, retake the set, and check the first picture before you upload.

`test/tool/appstore_screenshots_test.dart` checks both sets: the six files, their sizes, no alpha channel, an sRGB (or no) colour profile, and a caption row for each.

## Review notes (for the "Notes" field, optional)  (1146/4000)

```
Hoops Trivia is a pass-and-play basketball trivia game for two teams sharing one device.

HOW TO TEST (no login)
1. On Home, tap Start Game.
2. Enter two team names, then tap Tip Off · 14 Questions.
3. Pick any tile on the board, choose an answer, then tap Lock In A/B/C/D.
4. Before locking in, try a power-up (each team has one of each, one per question): Double Up doubles the points; Fifty Fifty removes two wrong answers for half the points.
5. Tap Next Up · [team] to pass the turn. To test saving, tap Pause, then Save & Exit; back on Home, tap Resume.
6. Play all 14 tiles, tap See the Final Score, then tap Share Result on the results screen to open the iOS share sheet.

CREDENTIALS
None needed. The app has no accounts or sign-in.

EXTERNAL SERVICES
Questions download read-only from the app's question server (Supabase). No user data is sent. The app also plays fully offline from its built-in questions.

CONTENT
English only. No purchases, ads or tracking.

LINKS
Privacy policy: https://hoopstrivia.com/privacy.html (also in the app: Privacy on Home, then Read the full privacy policy)
Support: https://hoopstrivia.com/contact.html
```
