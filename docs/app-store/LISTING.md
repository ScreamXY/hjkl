# App Store listing · hjkl 1.0

Copy for App Store Connect, prepared 1 December 2026. Character counts are checked against Apple's
field limits. What is still open before submitting is in [RELEASE-CHECKLIST.md](RELEASE-CHECKLIST.md).
The record exists (created 26 November 2026, see `AGENTS.md`); none of the fields below have been
entered yet.

## App information

| Field              | Value                                                                               | Limit   |
| ------------------ | ----------------------------------------------------------------------------------- | ------- |
| Name               | hjkl: Tech News Reader (the name "hjkl" alone is taken in App Store Connect)        | 22 / 30 |
| Subtitle           | Tech news, one story at a time                                                      | 30 / 30 |
| Bundle ID          | `ch.screamxy.hjkl`                                                                  |         |
| Apple ID / SKU     | `6839692774` / `hjkl-ios`                                                           |         |
| Primary language   | English (U.S.)                                                                      |         |
| Primary category   | News                                                                                |         |
| Secondary category | None (optional: Reference)                                                          |         |
| Content rights     | **Yes**, it shows third-party content. Pascal decides the rights answer (see below) |         |
| Age rating         | See "Age rating" below                                                              |         |
| Copyright          | 2026 Pascal Schrei                                                                  |         |
| Price              | Free, no in-app purchases, no ads (see "Content rights")                            |         |
| Support URL        | `https://screamxy.github.io/apps/hjkl/` (ScreamXY/screamxy.github.io portal)        |         |
| Privacy Policy URL | `https://screamxy.github.io/apps/hjkl/privacy/`                                     |         |
| Marketing URL      | Optional: `https://screamxy.github.io/apps/hjkl/`                                   |         |
| Review contact     | Pascal Schrei, screamcode@gmail.com                                                 |         |
| Review notes       | [review-notes.txt](review-notes.txt)                                                |         |
| Release            | Manual                                                                              |         |

`App/HjklLinks.swift` carries the same two URLs and the contact address `screamcode@gmail.com`
(Settings → About); change them together. Edits to the page text go to the portal repository, which
is their source of truth.

## Content rights

hjkl shows third-party content: Hacker News stories and comments from the official Hacker News API
(Firebase) and the Algolia HN Search API, and, on request, a reader-mode copy of the linked article
made on the device. Checked on 1 December 2026:

- Y Combinator's terms of use (ycombinator.com/legal) forbid scraping the site and using it "for
  any commercial purposes". They do not mention the API. hjkl never scrapes news.ycombinator.com,
  and stays free with no ads or purchases so it is not a commercial use.
- The API README says "There is currently no rate limit" and sets no usage conditions. Its MIT
  license covers the API's code and documentation, not the stories and comments.
- YC released the API in 2014 for "apps and projects" that scraped the site.
- Guideline 5.2.2 asks to be "specifically permitted" under the service's terms. No text grants
  that explicitly. Many Hacker News readers are on the App Store (Octal, Hack, Hackers, Hazumi).
  Optional: ask api@ycombinator.com for a written OK and keep the answer here.
- "Hacker News" is a registered trademark of Y Combinator. It is not in the name, subtitle, icon or
  keywords (guideline 2.3.7). The description says "for Hacker News" and that hjkl is not
  affiliated, as Settings → About does.

The Content Rights answer is Pascal's decision; it is not entered yet.

## Age rating

Answer the questionnaire for what the app shows, then let App Store Connect compute the rating:

- User-generated content: **Yes**. Comments are written by Hacker News users; hjkl only shows them.
- Unrestricted web access: **Yes**. The original article opens in an in-app web view, and its links
  can lead anywhere. This raises the rating.
- Everything else (violence, sexual content, gambling, contests, medical, messaging): **None/No**.

## Description

```text
Read the tech news like a book: one story per screen. Swipe up for the next story, swipe left for the article, a short summary and the top comments. When you have read 30 stories, hjkl says you are all caught up.

A calm reader for Hacker News:

• Native article pages. hjkl turns the linked article into clean pages that fit your screen, without ads or pop-ups.
• TL;DR. A short summary of the article and the discussion, made on your device with Apple Intelligence. Nothing is sent to a server.
• Comments you can follow. One comment per screen, up and down for threads, left and right for replies. Or the whole thread in one list.
• Finite feeds. Top, New, Past, Ask, Show and Jobs come in batches of 30. Stories you have already seen are skipped, and the last page tells you whether anything new has come in.
• Saved stories. Keep a story for later, with a copy of it.
• Your iPhone and iPad stay in step. Seen and saved stories sync through your own iCloud account.
• Keyboard first. h, j, k and l move left, down, up and right, as in vim. The arrow keys work too.

No account, no ads, no tracking, no notifications and no badges.

Stories and comments come from the official Hacker News API and the Algolia HN Search API. hjkl is not affiliated with Y Combinator or Hacker News.
```

## Keywords

90 / 100 characters. Words in the name and subtitle (hjkl, tech, news, reader, story, time) are left
out because Apple indexes those fields. No trademarks ("hacker news", "yc").

```text
programming,developer,startup,comments,swipe,tldr,summary,article,calm,keyboard,vim,coding
```

## Promotional text

```text
Swipe through the tech news one story at a time, with clean article pages, on-device summaries and comments you can follow.
```

## App privacy

**Data Not Collected.** hjkl has no server, account, analytics or advertising. Seen and saved stories
stay on the device and in the reader's own iCloud key-value storage, which the developer cannot read;
Apple does not count that as collected. Requests go straight from the device to the Hacker News API,
Algolia and the article websites. `App/Resources/PrivacyInfo.xcprivacy` declares no collected data
and the `UserDefaults` reason `CA92.1`.

## Screenshots

Not made yet. iPhone 6.9" and iPad 13" are required; take them in the simulator with the Debug launch
arguments (`-hjkl.feed`, `-hjkl.story`, `-hjkl.page`, `-hjkl.comments YES`), from a Debug build
against live data, and check that no screenshot shows a third-party logo or trademark large.
