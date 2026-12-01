<img src="App/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-iOS.png" width="128" alt="hjkl app icon: four keycaps h, j, k, l in an arrow-key layout">

# hjkl

A calm, swipeable reader for Hacker News on iPhone, iPad and Mac.

It feels like Instagram or Reels: one story per screen, swipe up for the next story, swipe
sideways through the story. But there is no algorithm. Real people vote on Hacker News, and
every list has an end.

- **Up / down:** the next or previous story.
- **Left / right:** the pages of the story, like a carousel. The cover (with the site's own preview
  image), an on-device TL;DR, the article as book-like pages, and the top comments.
- **Comments:** one tap opens them full screen, and they page the same way. Up/down for the next
  top-level thread, left/right through its replies. Each reply shows whom it answers. A classic
  threaded list is one tap away.
- **Saved stories:** tap the bookmark (or press `s`); the Saved feed keeps them.
- **Sharing:** share the article, the HN discussion, a comment, or the TL;DR as text.
- **Finite feed:** 30 stories per batch, then "You're all caught up". You choose to load more.
  Stories you have seen are skipped next time (a setting, on by default). "Load more" and a
  return after a break follow the ranking of now, and the end of a batch says whether there is
  anything new, so nobody has to reload just in case.
- **iCloud sync:** seen and saved stories are the same on iPhone, iPad and Mac, through the
  reader's own iCloud (a setting, on by default).
- **Keyboard first on iPad and Mac:** arrows, PgUp/PgDn, Home/End, and Vim keys. That is the name.

Read-only. No login, no account, no tracking, no ads.

## Feeds

Top, New, Ask, Show, Saved, Past (best stories of a day), Jobs and Comments (newest comments on
the site). On iPhone the first four are tabs and the rest are under "More". On iPad and Mac all of them are in
the tab bar or sidebar.

## Keyboard

| Keys                    | Action                   |
| ----------------------- | ------------------------ |
| `↓` `PgDn` `Space` `j`  | Next story               |
| `↑` `PgUp` `⇧Space` `k` | Previous story           |
| `g g` / `G`             | First / last story       |
| `→` `l` / `←` `h`       | Next / previous page     |
| `Home` `0` / `End` `$`  | First / last page        |
| `c`                     | Comments                 |
| `s`                     | Save or unsave the story |
| `o`                     | Open website             |
| `r`                     | Refresh                  |
| `?`                     | Show all shortcuts       |

In comments the same keys move between threads (`↓` `↑` `j` `k`) and replies (`→` `←` `l` `h`);
`t` switches between pages and list, `o` opens the comment on Hacker News.

## How it works

- **Data:** the official [Hacker News Firebase API](https://github.com/HackerNews/API) for the
  lists and items, and the [Algolia HN Search API](https://hn.algolia.com/api) for whole comment
  threads, the Past feed and the Comments feed. hjkl never scrapes news.ycombinator.com.
- **Reader pages:** WebKit has no public Reader mode. hjkl does what Firefox for iOS does: it loads
  the page in a hidden `WebPage` (WebKit for SwiftUI), runs Mozilla's
  [Readability.js](https://github.com/mozilla/readability) in an isolated content world, and gets
  the article back as blocks. The app then cuts the blocks into screen-sized pages, so a page never
  scrolls and a vertical swipe always means "next story".
- **Cover images:** the page's Open Graph image, read from the page head, like a link preview in a
  messenger. Without one, the cover uses the site's colours.
- **TL;DR:** Apple's Foundation Models framework, on the device. Nothing leaves the device. Shown
  only where Apple Intelligence is available.

## Project

- SwiftUI, Swift 6, iOS / iPadOS / macOS 26 or later. One multiplatform target, no dependencies.
- `Sources/HjklCore`: platform-free logic (API client, models, HN HTML parser, feed queue,
  paginator, summary prompts), tested with `swift test`.
- `App/`: the SwiftUI app. It compiles the core sources directly.
- `project.yml` is the source of truth for the Xcode project. Run `scripts/xcodegen.sh` after
  changing it and commit the result.
- `Tools/make-app-icon.swift` draws the app icon.

```sh
swift test             # core tests
scripts/check.sh       # tests, project drift check, builds for iOS and macOS
scripts/ui-test.sh     # UI tests on an iPhone and an iPad simulator, offline
```

Debug builds accept launch arguments for screenshots, for example
`xcrun simctl launch booted ch.screamxy.hjkl -hjkl.feed ask -hjkl.story 2 -hjkl.page 1`.
See `App/Debug/DebugLaunch.swift`.

More: [docs/concept.md](docs/concept.md) (product decisions) and
[docs/research.md](docs/research.md) (Instagram, Reddit, other HN apps, APIs).

## Third-party code

`App/Resources/Reader/Readability.js` is Mozilla Readability 0.6.0, licensed under the Apache
License 2.0 (`App/Resources/Reader/Readability-LICENSE.md`).

hjkl is not affiliated with Y Combinator or Hacker News.
