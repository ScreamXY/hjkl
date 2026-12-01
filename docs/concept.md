# hjkl — concept and decisions

Started 26 November 2026. Status: working prototype on iPhone, iPad and Mac.

## The idea

Get away from the algorithms of Reddit, X and Instagram, but keep the good part of those apps: a
fast, visual feed that is fun to move through. Hacker News is a good source for this. It has no
personal algorithm, real people vote, and every list has an end. The HN website itself is plain
and hard to read on a phone. hjkl shows HN like a modern feed app.

## What we kept from the first idea

- One post per screen. Swipe up/down for the next/previous story.
- Swipe left/right through the content of a story, like an Instagram carousel.
- The content comes from the real website, loaded with WebKit, shown in a reader view.
- A comment button opens the comments to scroll through.
- A glass (Liquid Glass) bottom bar with the feeds.
- No login. Read-only.

## What we changed, and why

1. **The feed has an end.** The algorithm is only half of what makes these apps addictive. Endless
   scrolling is the other half. A 2026 study (CHI '26, Monge Roffarello and De Luca) found that
   paged scrolling and tap-to-play give users more control than an endless, autoplaying feed. So
   hjkl pages, but in batches of 30. After 30 stories comes "You're all caught up", and the reader
   decides to load more. Seen stories are skipped next time. No autoplay, no badges, no push.
2. **Most HN stories have no image.** A full-screen card with only a title looks empty. People said
   this about HN Hell, a TikTok-style HN web app. The cover uses the page's own preview image
   (Open Graph). The image is shown whole, over a blurred copy of itself, like Instagram Stories
   show wide photos. Without an image, the cover uses the site's colours and a big letter. Text
   posts (Ask HN) show the start of their text.
3. **Comments are often the best part of HN.** So they are always one tap away (the action bar),
   the last page of every story shows the top comments, and the TL;DR has a "What HN says"
   section.
4. **7 feeds do not fit in an iPhone tab bar.** iOS shows 5 tabs at most; with 6 or more you get 4
   tabs and "More". Decision (user, 26 Nov 2026): **4 tabs + More**. Top, New, Ask, Show are tabs;
   Past, Jobs and Comments are under More. On iPad and Mac all feeds are in the tab bar or sidebar
   (`.sidebarAdaptable`).
5. **Reader mode.** WebKit has no public Reader mode; only Safari has one. hjkl does what Firefox
   for iOS does: a hidden `WebPage` loads the page, Mozilla Readability.js finds the article, and
   the app gets it back as blocks. This is what a browser does, not server-side scraping. If there
   is no article (apps, videos, PDFs, paywalls), the page says so and offers the website.
6. **Pages, not scrolling.** If an article page could scroll up and down, it would fight with the
   up/down swipe for the next story. So the app cuts articles into screen-sized pages, like a
   book. Images get their own page, like carousel photos.
7. **TL;DR on the device (user favourite).** Apple's Foundation Models framework writes 3–5 bullet
   points about the article and about the comments. It runs on the device, it is private and it
   is free. The page only appears where Apple Intelligence is available.

## Second round (26 November 2026, user decisions)

- **Skip seen stories:** on by default, with a setting to turn it off and a button to forget
  the seen list.
- **Saved stories:** a bookmark in the action bar (`s` on a keyboard) and a Saved feed (under
  More on iPhone). Stored on the device only (iCloud sync came in the third round).
- **Sharing:** a share menu with the article, the HN discussion and the TL;DR as text, plus
  "Copy link". Comments can be shared too.
- **Comments page like the feed:** full screen, up/down for top-level threads, left/right for
  the replies in each thread (depth first). A reply shows whom it answers and an excerpt of that
  comment. Long comments are split into pages like articles. The classic list stays as a second
  layout (`t` or the toolbar button; default set in Settings).
- **TestFlight** after these features.

## Third round (1 December 2026, user feedback after using the app)

- **"Did I miss something?"** The user felt FOMO: a feed loaded hours ago kept serving that old
  ranking, so it seemed safer to reload before reading on. Now the ranking stays current without
  badges or a refresh on its own (`FeedFreshness`):
  - "Load more" fetches the ranking again and brings the stories that are new to the list.
  - Back in the app (or the tab) after half an hour or more, the story on screen and the ones
    before it stay; the stories after it follow the ranking of now.
  - The "all caught up" page says "3 new stories in the first 30 of Top" or "Nothing new in the
    first 30 of Top", with the time it checked. The answer sits where the reader already decides
    whether to go on, not in a badge.
- **iCloud sync** of seen and saved stories, so the iPhone, the iPad and the Mac skip the same
  stories. iCloud key-value storage in the reader's own account (`CloudSync`); hjkl has no
  server. Merges are unions; "forget seen stories" and unsaving win over older copies. A setting
  turns it off.

## The swipe-through of one story

1. Cover: preview image, title, site, points, comments, author, age.
2. TL;DR (only with Apple Intelligence): "The article" and "What HN says".
3. Article pages (reader view), with image pages in between.
4. Top comments: the three best top-level comments, and "Read all N comments".

The action bar stays in the same place on every page: comments, page dots, share, open website.

## Keyboard

The name is the keyboard. Arrows, PgUp/PgDn and Space move between stories; Home/End and ←/→ move
between pages; Vim keys do the same (`j k h l`, `gg`, `G`, `0`, `$`). `c` opens the comments, `o`
the website, `?` the list of shortcuts. See the README for the table.

## Name and icon

- **hjkl**: Vim's arrow keys (h ← j ↓ k ↑ l →). Chosen by the user on 26 November 2026 from
  several rounds: Satsuma, Tangent, Kumquat, Scrollback, PgDn, Hotpath, Newline, Pfeiltaste,
  BildAb, Pfeil, Umbruch, Querlesen, Weiterlesen.
- No app called exactly "hjkl" was found in the App Store (26 Nov 2026). "VimKey-arrow", a
  keyboard extension, uses HJKL in its description. But App Store Connect reports the name "hjkl"
  as already used (reserved by someone), so the store record is **hjkl: Tech News Reader**. The
  home screen still shows "hjkl".
- Never use "Hacker News" or "Y Combinator" in the name or icon; both are registered trademarks
  of Y Combinator. Subtitle idea: "Tech news, one story at a time".
- Icon: the arrow-key cluster (an inverted T) with the keycaps labelled h, j, k, l. The j key
  ("next story") is HN orange. Drawn by `Tools/make-app-icon.swift`.

## App Store risks

- Guideline 4.2.2: apps that are mainly "a collection of links" get rejected. Older HN clients
  were rejected for this (news:yc 2011, Hacker News Zero 2018). The native reader pages, the
  comment threads and the TL;DR are real features of their own.
- Guideline 5.2: trademarks (see above). Many live clients use "for Hacker News" in their full
  name; YC could still complain.
- Guideline 1.2 (user-generated content: report, block, filter) may apply even to a read-only
  client. Plan a "report" link to the HN page and a way to hide a user.

## Next steps (ideas, not promises)

- Check the Mac app by hand; set up an Xcode Cloud workflow and TestFlight when the app is ready.
- Icon Composer `.icon` file for real Liquid Glass icon layers.
- A reading history.
- Daily edition: "today's 30", like a newspaper you can finish.
- Search (Algolia) as a fifth tab with the search role.
- A setting to turn off "skip seen stories".
- Login (vote, comment) only if it is really wanted later.
