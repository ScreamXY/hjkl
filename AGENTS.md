# hjkl

A calm, swipeable Hacker News reader for iPhone, iPad and Mac. One story per screen: up/down for
stories, left/right for the pages of a story (cover, TL;DR, article pages, top comments).
Read-only, no login. Read `README.md`, `docs/concept.md` and `docs/research.md` before you change
the product.

- One multiplatform SwiftUI target (`Hjkl`) for iOS, iPadOS and macOS 26+. Swift 6 with strict
  concurrency. No third-party Swift dependencies.
- Generated Xcode project: edit `project.yml`, regenerate with `scripts/xcodegen.sh` (pinned
  XcodeGen 2.46.0), and commit the project plus the generated Info.plists, entitlements and shared
  schemes. Regenerate also after adding, removing or renaming a source file. CI runs
  `scripts/xcodegen.sh --check` and fails when they drift. Shared rule for all ScreamXY apps since
  14 October 2026.
- `Sources/HjklCore` is platform-free (Foundation only) and tested with `swift test`. The app target
  compiles these files directly, so app files never `import HjklCore`. Put new logic that does not
  need SwiftUI, WebKit or Foundation Models into the core, with tests.
- Data comes only from the official Firebase API and the Algolia HN Search API. Never scrape
  news.ycombinator.com. Tests use fixtures in `Tests/HjklCoreTests/Fixtures` and never call the
  network.
- Reader mode: Readability.js runs in a hidden `WebPage` in the `.defaultClient` content world.
  `App/Resources/Reader/Readability.js` is Mozilla Readability 0.6.0 (Apache 2.0, SHA-256
  `34dcab3d0832d0019f02990eed6b6124e029e8c32b9f0c6f2550544ff8dff174`). Keep its license file next to
  it. `Extractor.js` must return JSON that matches `ReaderDocument`.
- Reader pages never scroll. The paginator measures with `ReaderStyle` fonts, and the views draw
  with the same fonts. Change both together. Check changed pages with the largest text size and on an
  iPhone in landscape: the header and the action bars use `barTypeSize()`, the other pages shrink
  their text until it fits (`typeSizeThatFits()`, both in `App/Views/Theme.swift`).
- TL;DR uses only the on-device Foundation Models. Never send article text or comments to a cloud
  model. Hide the page when the model is not available.
- Calm design is a product rule: finite batches of 30, the "all caught up" page, no autoplay, no
  push notifications, no badges, seen stories skipped. Do not add infinite scroll or engagement
  tricks.
- Never put "Hacker News" or "Y Combinator" in the app name or icon. Both are registered
  trademarks. Describing the app as a reader "for Hacker News" in text is fine.
- Debug builds take launch arguments for screenshots (`App/Debug/DebugLaunch.swift`): `-hjkl.feed`,
  `-hjkl.story`, `-hjkl.page`, `-hjkl.comments YES`, `-hjkl.thread`, `-hjkl.threadPage`,
  `-hjkl.shortcuts YES`, `-hjkl.settings YES`, `-hjkl.readerDelay <seconds>` (a slow article).
  Preferences can be set the same way, e.g. `-skipSeenStories NO` or `-commentsLayout list`.
- User data stays on the device and in the reader's own iCloud, never on a server of ours: seen
  story ids in `UserDefaults`, saved stories in `Application Support/saved-stories.json`, and both
  in iCloud key-value storage (`App/Services/CloudSync.swift`, 1 MB in all, entitlement in
  `project.yml`). Lists from iCloud are merged with `SeenList.merged(with:)` and
  `SavedList.merged(with:)` (core, tested); keep old local formats decodable. The offline UI tests
  never sync. Settings keys live in `App/Models/Preferences.swift`.
- The support page and privacy policy live in the portal (`ScreamXY/screamxy.github.io`,
  `apps/hjkl/`); `App/HjklLinks.swift` (Settings → About) has the same URLs and
  `screamcode@gmail.com`. When the app's data flows change (a new host, a new stored list, sync),
  update the policy and its date in the same change. The App Store kit is in `docs/app-store/`
  (`LISTING.md`, `RELEASE-CHECKLIST.md`, `review-notes.txt`).
- Feeds stay current without refreshing on their own (`FeedFreshness`): "load more" uses the
  ranking of now, a return after 30 minutes replaces only the stories after the one on screen,
  and the "all caught up" page says whether there is anything new. No badges.
- Every pager (stories, story pages, comment threads, replies) uses `App/Views/Pager.swift`, and
  every key binding goes through `KeyInterpreter` (`HjklCore`, tested). Keep the feed and the
  comments consistent. The pager works out the page from the scroll offset. Do not go back to
  `scrollPosition(id:)`: in the horizontal pagers inside the vertical one it reports nil after
  every swipe, and the page dots stay on page 1. Do not animate a position change that comes with new pages
  before the current one ("load more"): in an animated update the scroll view keeps the old page
  in view, and the pager commits it again.
- Keys reach a screen through `pagerKeys` (`App/Views/KeyCommands.swift`). On iPhone and iPad
  that is a UIKit first responder, not SwiftUI focus: iPadOS gave no focus to an app that was
  running before hardware-keyboard mode started, and then no key worked until a restart. Do not
  go back to `focusable()` + `onKeyPress` on iOS. While a sheet is on top, pass `isActive: false`.
  SwiftUI `keyboardShortcut`s may not fire while the key view is first responder, so screens
  handle their keys (Escape, `n`) in their key handler too. The Mac keeps SwiftUI focus.
- UI tests (`UITests/`, XCUITest, iOS only) check the pagers, page indicators, keys and rotation.
  They run the Debug app offline: the test passes every response in the `HJKL_FIXTURES`
  environment variable (`App/Debug/Fixtures.swift`, Debug only), and any other URL fails, so a
  new request in the app makes the tests fail instead of reaching the network. The data is in
  `UITests/Fixtures`, and the URL list is in `UITests/OfflineData.swift`. Run them with
  `scripts/ui-test.sh`. CI only compiles them.
- Product notes for ScreamXY apps live in the Obsidian vault at
  `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Privat/Development/ScreamXY/`. hjkl has
  no planning note there yet. If the vault is not on this machine, say so.

## Shared release and CI rules

- Public support and security contact: `screamcode@gmail.com`. Keep in-app contact details, portal policies and App Store metadata consistent.
- `AGENTS.md` owns the rules. `CLAUDE.md` contains only: `See @AGENTS.md for monorepo documentation and guidelines.`
- Delivery (14 October 2026): feature branches are run from Xcode directly on the device with development signing. A push to `main` triggers the app's Xcode Cloud workflow, which archives the release scheme and delivers it to the internal TestFlight group; `ci_scripts/ci_post_xcodebuild.sh` writes the "What to Test" notes from the commit subjects. GitHub Actions stays the fast PR check and never signs or uploads. Xcode Cloud stamps its own build number (ignore `CURRENT_PROJECT_VERSION` there); after a manual upload, raise the next build number in the product's Xcode Cloud settings. A red Xcode Cloud run on `main` is a release problem: fix it on a branch, do not retry.
- After Apple approves a version, raise `MARKETING_VERSION` in `project.yml`, run `scripts/xcodegen.sh` and commit the result before the next push to `main`. Apple accepts no new builds for an approved version: the Xcode Cloud run fails with "Preparing build for App Store Connect failed".
- App Store eligibility: in the Xcode Cloud Archive action, set Distribution Preparation to **App Store Connect** (called **TestFlight and App Store** in Apple's documentation), with **Restrict Editing** enabled under General. Keep **TestFlight Internal Testing** as the post-action for the internal group. **TestFlight (Internal Testing Only)** in the Archive action makes that uploaded build ineligible for App Store submission; changing the workflow requires a new build with a higher build number. Verify that the processed build is selectable in the App Store version's Add Build dialog before calling it a release candidate.
- Every Actions job needs a finite timeout and minimal permissions. Cancel superseded checks, but let an active production deployment finish.
- Exclude confirmed internal documentation from app builds. Documentation shipped in the product remains a build input. Scope jobs to their component and shared dependencies; unknown paths still run. Keep fixtures, migrations, dependency locks, localization and build configuration in CI scope.
- GitHub runners are for fast lint, type checks, deterministic unit tests and compilation only. Extensive browser E2E, simulator/device suites and screenshots run locally, including when agents code; do not add hosted opt-ins for them. Never run paid AI calls, live provider corpus runs, production database tests or signing/publishing as routine PR checks.
- Keep artifacts short-lived (7 days or less), and release bundles limited to tags/manual runs. Cheap lint, type checks, deterministic tests and compilation remain automatic.
- Release status lives in the Obsidian vault: `~/Library/Mobile Documents/iCloud~md~obsidian/Documents/Privat/Development/ScreamXY/` (`ScreamXY.md`, `TODO.md`). If unavailable, say so. Distinguish prepared files, published pages, CI results and hardware verification.

Status (1 December 2026): prototype, iOS first.

- Team `QC8483T34B` (Pascal Michael Schrei). Never use the POLYPOINT AG team (`L38ZPY74P8`), which
  the same Apple ID can also see.
- Bundle ID `ch.screamxy.hjkl` registered ("XC ch screamxy hjkl").
- App Store Connect record: **hjkl: Tech News Reader**, Apple ID `6839692774`, SKU `hjkl-ios`,
  English (U.S.), iOS only. The name "hjkl" alone is already taken in App Store Connect; the
  home screen name stays "hjkl". The store name can change until the first App Store release.
- TestFlight internal group "Internal" with automatic distribution and one tester.
- Xcode Cloud workflow on `main`: in place since 1 December 2026. Release scheme: `Hjkl`. Not
  checked yet: a processed build that is selectable in the App Store version's Add Build dialog.

## Local validation required for relevant changes

`scripts/check.sh` (runs `swift test`, `scripts/xcodegen.sh --check`, Release builds for iOS
Simulator and macOS, and a Debug build of the app and the UI tests). For changes to the pagers,
navigation, keys or page indicators, run `scripts/ui-test.sh` (it finds an iPhone and an iPad
simulator, or takes UDIDs). For UI changes, run the `Hjkl` scheme in an iPhone and an iPad
simulator and check the changed screens; use the Debug launch arguments to open a feed, story or
page directly. Discover installed simulators first. Check keyboard changes on the Mac or with an
iPad hardware keyboard.

Run the affected suites before committing and report what actually ran. Keep tests
and local scripts even when their hosted jobs are removed. Do not increase a CI
timeout to hide a hang; inspect the failure first.
