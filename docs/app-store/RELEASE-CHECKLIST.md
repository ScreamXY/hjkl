# hjkl release checklist

Prepared 1 December 2026. Shared release status is in the Obsidian ScreamXY TODO; the shared checks
are in the portal's `RELEASE.md`.

## Prepared in source

- [x] Portal card, support page and privacy policy (`ScreamXY/screamxy.github.io`, `apps/hjkl/`),
      published 1 December 2026 (portal commit `a163079`, all three pages answer 200).
- [x] In-app links: Settings → About shows "Help and contact", "Privacy policy" and
      `screamcode@gmail.com` (`App/HjklLinks.swift`).
- [x] Privacy manifest: no collected data, `UserDefaults` reason `CA92.1`. Export compliance:
      `ITSAppUsesNonExemptEncryption = NO` (HTTPS only).
- [x] iCloud key-value storage entitlement in `project.yml` (`App/Hjkl.entitlements`).
- [x] Listing and review-note drafts in `LISTING.md` and `review-notes.txt`.
- [ ] Screenshots (iPhone 6.9", iPad 13").

## Before submission

- [x] App Store Connect record **hjkl: Tech News Reader** (Apple ID `6839692774`), 26 November 2026.
- [ ] iCloud capability on the App ID `ch.screamxy.hjkl`: a signed device build from Xcode, or tick
      iCloud (no CloudKit container) under Identifiers on developer.apple.com. Without it,
      signing fails because of the new key-value storage entitlement.
- [x] Xcode Cloud workflow on `main` (Archive, TestFlight Internal Testing), 1 December 2026.
- [ ] A first build from `main` is processed and selectable in Add Build (this confirms
      Distribution Preparation **App Store Connect** in the Archive action).
- [ ] Two-device iCloud check: seen stories on the iPhone are skipped on the iPad, and a story
      unsaved on one device disappears on the other.
- [ ] Content Rights answer (third-party content: Hacker News stories and comments, article reader
      mode; see `LISTING.md`). Optional written OK from api@ycombinator.com.
- [ ] Optional before review (guideline 1.2): a "Hide this user" action for comments. The review
      notes explain that hjkl is read-only and links each comment to Hacker News for flagging.
- [ ] Fill the record from `LISTING.md`: subtitle, News category, description, keywords, URLs,
      copyright, review contact and notes, age rating, Data Not Collected label, Free, manual
      release.
