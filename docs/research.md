# Research notes (26 November 2026)

What we learned before building hjkl. [V] means checked in a source, [I] means our own
inference. Links are at the end of each section.

## Instagram (iOS)

- Tab bar [V]: Home, Reels, DMs, Search, Profile. Meta announced it on 28 Sep 2025; it rolled out
  from February to March 2026. The Create (+) button moved to the top left.
- Liquid Glass [V]: only the tab bar so far. It floats, is see-through and shrinks when you scroll.
  The rollout was slow (TestFlight in Feb 2026, still not for everyone in May 2026).
- iPad [V]: first native app on 3 Sep 2025 (Reels first, comments in a side pane). A May 2026
  redesign went back to the iPhone model.
- Feed post [I]: header (avatar, name, ⋯), media, action row (heart, comment, repost, share; save
  on the right), likes, caption with "more", "View all N comments", time.
- Carousel: up to 20 items since Aug 2024 [V]; page dots under the media [V].
- Reels overlay [I]: action column on the right, caption and author at the bottom left.
- Comments [I]: a bottom sheet with a medium height that you can drag up; replies one level deep.
- "You're all caught up" [V]: launched 2 Jul 2018 after all posts from the last 48 hours.
  TechCrunch called it Instagram's first "time well spent" feature.

Sources: about.fb.com/news/2025/09/in-india-instagram-debuts-a-reels-first-experience-for-its-mobile-app ·
storrito.com/resources/what-instagrams-navigation-redesign-actually-changed ·
piunikaweb.com/2026/02/13/instagram-liquid-glass-navbar-update-whatsapp-delay ·
bloomberg.com/news/articles/2025-09-03/instagram-unveils-ipad-app-for-first-time-focused-on-reels ·
9to5mac.com/2026/05/08/instagram-redesigns-ipad-app-to-what-it-always-should-have-been ·
macrumors.com/2024/08/08/instagram-20-photos-carousel-posts ·
about.instagram.com/blog/announcements/introducing-youre-all-caught-up-in-feed

## Reddit (iOS)

- Feb 2026 redesign [V]: fewer bottom tabs, bigger search, header scrolls away, bigger cards with
  images expanded.
- May 2026 [V]: Liquid Glass tab bar with three buttons. Reviewers said the rest is "still boxy".
- Oct 2026 [V]: home feed split into For You / Following.
- Card vs. compact view [V]: a global default plus a choice per subreddit.
- Full-screen viewer [V]: one media player since 2024; since Aug 2026 a test of a vertical
  full-screen video feed. Text posts are not part of it.
- Comments: a floating arrow jumps to the next top-level comment [V]. Indent lines and
  tap-to-collapse [I].

Sources: piunikaweb.com/2026/02/25/new-reddit-ui-navigation-and-search ·
piunikaweb.com/2026/05/20/reddit-liquid-glass-ios-update ·
iphoneincanada.ca/2026/10/28/reddit-is-getting-a-tiktok-style-for-you-feed-heres-whats-changing ·
techcrunch.com/2024/04/24/reddit-is-making-it-easier-to-navigate-conversations-on-its-mobile-apps ·
pcworld.com/article/3110977/5-ways-to-make-the-most-of-reddit-for-android-and-ios.html

## Other Hacker News apps

- Hackers (Weiran Zhang, open source, SwiftUI for iOS 26), HACK, Octal (best comment browsing,
  one tap to the next thread), Harmonic (Android), Hacki (offline, Flutter), Hackery, Rosella,
  Hacksy (Liquid Glass), Saturn.
- Closest to hjkl: **Hazumi** ("flip through posts one by one in a full-screen feed"), **FlipHN**
  (Tinder-style swipes, Jan 2026), and web toys: **HN Hell** (TikTok-style, Feb 2025: titles only,
  people wanted to read the article without tapping), **HakHok** (Jan 2026; the app no longer
  loads), newz.dev.
- People on HN like reels-style text apps: "Scroll Wikipedia like TikTok" (330 points) and
  "TikTok for scientific papers" (200 points).
- We found no native app that combines vertical story paging, horizontal article pages, a comment
  sheet and Liquid Glass. Not finding one does not prove there is none.

Sources: github.com/weiran/Hackers · apps.apple.com/app/id1308885491 (Octal) ·
apps.apple.com/it/app/hazumi-for-hacker-news/id1670237209 · news.ycombinator.com/item?id=46513512
(FlipHN) · news.ycombinator.com/item?id=42946918 (HN Hell) · news.ycombinator.com/item?id=46671912
(HakHok)

## Calm-feed research

- CHI '26 (Monge Roffarello, De Luca): tap-to-play gave more control and less time distortion;
  paged scrolling had smaller effects, but users liked it most.
- IMWUT 2026 (Meinhardt et al.): a one-time pop-up quickly loses its effect.
- EU Commission, 6 Feb 2026: preliminary finding that TikTok's infinite scroll, autoplay, push and
  recommendations breach the DSA.

Sources: iris.polito.it/handle/11583/3008098 · arxiv.org/abs/2607.15818 ·
digital-strategy.ec.europa.eu/en/news/commission-preliminarily-finds-tiktoks-addictive-design-breach-digital-services-act

## Hacker News data

- Firebase API: `topstories`, `newstories` (up to 500 ids), `beststories`, `askstories`,
  `showstories`, `jobstories` (up to 200), `item/<id>`. "There is currently no rate limit." Lists
  return only ids, so each item is one more request. `kids` are in ranked order.
- Algolia: `/items/<id>` returns the whole comment tree in one call, but children are oldest first,
  not ranked. hjkl sorts top-level comments by Firebase `kids`. 10,000 requests per hour per IP.
  At most 1,000 hits per query.
- "Past": Algolia's `front_page` tag only covers today. hjkl uses stories of one day sorted by
  points, which is close to HN's /front?day= page, not the same.
- "Comments": `search_by_date?tags=comment`.
- YC's site terms ban scraping; they ask developers to use the API (2014 launch post). hjkl uses
  only the APIs.

Sources: github.com/HackerNews/API · hn.algolia.com/api · ycombinator.com/legal ·
ycombinator.com/blog/hacker-news-api

## Apple frameworks

- `WebPage` / `WebView` (WebKit for SwiftUI, iOS/macOS 26): load, navigation events,
  `callJavaScript` in a content world, user scripts, snapshots. Works without a visible view.
- No Reader mode in WebKit ("Reader is a feature of Safari … not WebKit", Apple engineer, June
  2025). `SFSafariViewController` is not on native macOS.
- Readability.js: Apache 2.0. Firefox for iOS injects it and parses with a 10 s timeout.
- Foundation Models: iOS/macOS 26 with Apple Intelligence (iPhone 15 Pro+, M1+). 4,096-token
  context on OS 26, so inputs are cut to a budget. Summaries are a strength.
  `Guardrails.permissiveContentTransformations` for news text.
- TabView: `tabBarMinimizeBehavior(.onScrollDown)` (iPhone only), `.sidebarAdaptable`, iPhone shows
  4 tabs + More when there are 6 or more.
- Paging: `scrollTargetBehavior(.paging)` + `containerRelativeFrame`. Known bug: a paging scroll
  view that starts at a page other than 0 can show the wrong page; hjkl moves pages with
  `ScrollViewReader` for that reason.

Sources: developer.apple.com/documentation/webkit/webpage · developer.apple.com/forums/thread/788484 ·
github.com/mozilla/readability · github.com/mozilla-mobile/firefox-ios ·
developer.apple.com/documentation/technotes/tn3193-managing-the-on-device-foundation-model-s-context-window ·
developer.apple.com/documentation/swiftui/tabbarminimizebehavior ·
developer.apple.com/forums/thread/801904

## App Store

- 5.2.1 / 4.1(c): no third-party trademarks in the name or icon without permission. Many live HN
  clients still use "for Hacker News".
- 4.2.2: no apps that are mainly "a collection of links". news:yc (2011) and Hacker News Zero
  (2018) were rejected.
- 1.2: user-generated content rules may apply to read-only clients.

Sources: developer.apple.com/app-store/review/guidelines · mjtsai.com/blog/?p=3374 ·
mjtsai.com/blog/2018/11/13/hacker-news-zero-rejected-from-the-app-store
