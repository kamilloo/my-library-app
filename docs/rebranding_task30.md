# Task 30 rebranding

The previous public name was **Moja Biblioteka**. The official name is
**ZmojejBiblioteki**, with this exact spelling and no spaces. Use
**Z mojej biblioteki** in natural Polish promotional copy where it fits.
**Z mojej biblioteki do Twojej** is reserved for a future book-sharing campaign.

The intended permanent domain is `mojabiblioteka.app`. Task 30 did not verify
ownership, DNS, hosting, HTTPS or public availability. Existing deployment
documentation describes earlier infrastructure and needs revalidation before use.

## Audit

| Classification | Findings and disposition |
| --- | --- |
| Public-facing brand | Updated the Android application label, native iOS display name, Flutter title and Welcome, tutorial and Help copy, supporter screens and thank-you text, readable SMS templates, suggested backup filenames, and the web title, heading, platform message, support heading and install metadata. The web entry now has a branded description. Android debug/profile manifests have no label overrides and there are no localized app-label overrides. |
| Natural-language marketing | Added a Polish introductory line to the README. Recorded the future campaign slogan for later use. |
| Compatibility-sensitive | Kept QR v1, the legacy readable invitation header, the installed-app and billing identities, SQLite and preference keys, backup archive metadata and paths, saved message text, and web offline storage keys. Existing support, legal, installation and service destinations retain their configured values. |
| Historical evidence | Retained the historical MVP specification, PR and QA evidence, screenshots and old message/backup test fixtures. Screenshot captions that describe old captures can still refer to the former brand. |
| Internal technical | Kept the Dart package `my_library`, repository `my-library-app`, icon asset names, CI artifact names, JS bridge and infrastructure path names. |

The audit covered case and grammatical variants in application source, Android
manifests/resources, the iOS plist, web entry and metadata, store and publishing
notes, tests, and current and historical documentation. Ordinary feature text
such as **Moje książki**, **Pożyczone**, **Historia**, and **Właściciel**
describes the user's books or the workflow. The reminder text, notification
settings, backup and restore dialogs, and remaining error messages use
feature descriptions and needed no brand change. The repository contains
historical screenshots and launcher/supporter artwork. Current Play listing
graphics and external marketing content require a manual review.

## Files changed

- Native display labels in `android/app/src/main/AndroidManifest.xml` and
  `ios/Runner/Info.plist`.
- Flutter branding in `lib/main.dart`, `lib/screens/tutorial_screen.dart`,
  `support_screen.dart` and `supporter_badge.dart`. Readable messaging changes
  are in `lib/models/readable_loan.dart`, `loan_message.dart`,
  `lib/screens/loan_messaging.dart` and `lib/data/library_repository.dart`.
  The Android and browser export filenames come from `lib/services/library_backup.dart`
  and `browser_library_backup.dart`.
- Web entry and install metadata in `web/index.html`, `entry.js` and
  `manifest.webmanifest`.
- Brand, SMS, QR, tutorial, supporter and recovery regression tests under
  `test/` and the Android `BackupArchiveTest.kt`.
- README, canonical specification, first-launch tutorial, QR protocol and
  messaging guides, backup guide, Android release and QA guides, camera
  example, Google Play supporter checklist, and Safari, web release and
  voluntary support documentation.

## Compatibility and Android updates

- Keep application ID and namespace `com.kamilloo.mylibrary`, Kotlin package,
  `com.kamilloo.mylibrary.MainActivity`, existing signing configuration and
  existing Play application. Keep the launcher artwork. The production version
  and build code in source were left as found. A subsequent Play update must use
  the existing signing identity and an unused version code greater than the
  reported live code 18. Check all Play tracks and uploads before selecting it.
- Keep `library_supporter_badge` and the current purchase and restoration
  integration. No new permissions, backend, or tracking are introduced.
- Keep `my_library.db`, schema 8, `tutorial_completed_v1`,
  `qr_owner_name`, other local settings, reminder channels and IDs. Keep
  MethodChannels `my_library/backup`, `my_library/offline_loans` and
  `my_library/reminders`.
- Keep `.mlbak` ZIP format 1, `manifest.json`, `database/my_library.db`,
  `covers/`, and archive application ID. Old and new suggested filenames can be
  selected for restore. Saved library data, owner names and reminders follow
  the same installed-app and recovery paths.
- Keep QR v1 prefix `moja-biblioteka:`, payload marker `moja-biblioteka`,
  transfer and loan IDs, owner metadata, dates, collision handling, and
  revision and duplicate rules. Keep the same web routes, storage and
  offline cache namespace.

## Readable SMS

New invitations begin with `ZmojejBiblioteki — informacja o wypożyczeniu`.
Imports also accept the exact historical header
`Moja Biblioteka — informacja o wypożyczeniu`. Both go through identical
validation, editable preview and explicit confirmation. Duplicate detection
checks the normalized message body under either recognized header and retains
the original stored text. The installation-link rules and configuration stay
the same. An older build whose parser only understands the original header can
receive the new message as plain text and enter it manually or use QR.

New extension requests, approvals and rejections use the new brand. The
readable extension workflow is manual. Historical encoded message codecs and
stored records remain supported as before.

## Manual Google Play update

On the existing `com.kamilloo.mylibrary` listing in Play Console:

- [ ] Change the application name to **ZmojejBiblioteki**, including localized listings.
- [ ] Review the short and full descriptions for the old name and update as needed.
- [ ] Replace screenshots and promotional or feature graphics that show the old brand.
- [ ] Review support website references and verify destinations before editing them.
- [ ] Review the optional supporter product description separately. Keep the
      product ID, purchase option and purchase restoration on the existing app.
- [ ] Verify listing status in Play Console. Approval has not been confirmed.
- [ ] Before an authorized release, select an unused code above 18, verify the
      signing identity and test an in-place install and purchase restoration on
      an approved Play test track.

## Tests and deployment

Regression coverage checks the source Android label, Flutter title and Welcome,
Help and main-screen text, web title and install metadata, QR v1 identity and
duplicate handling, both readable SMS headers and duplicate handling, extension
messages, installed preferences, schema and recovery, and supporter billing.
Validation used Flutter 3.47.5. `flutter clean`, `flutter pub get`,
`dart format --output=none --set-exit-if-changed lib test`, `flutter analyze`
and all 470 `flutter test` cases passed. `git diff --check` passed. The web
release built for `/app/` and the Node.js 22 preparation step packaged 49
offline resources.

The debug APK built and installed in place over the previous debug install
on a read-only Pixel 3a Android 14 emulator. Android reported
`com.kamilloo.mylibrary/.MainActivity`, version 1.0.0 (17). App info displayed
**ZmojejBiblioteki** and the launcher exposed the same full label to
accessibility. The Pixel launcher visually abbreviated the name under the
icon. Opening the updated app led directly to the library. Production-signed
upgrade and live Play purchase restoration still require the Play test track.

Domain follow-up belongs to a separate deployment. Confirm ownership and DNS,
validate existing hosting and routes over HTTPS, and plan redirects only if
needed. Verify legal and support destinations and external marketing copy with
their maintainers. Google Play and domain deployment are manual follow-ups.
