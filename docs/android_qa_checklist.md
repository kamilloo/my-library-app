# Android V1 QA checklist

See the [canonical Android V1 specification](MyLibrary_Version_1_Updated_Specification.txt)
for current scope, PR #19 schema v6 and seven-slide tutorial. The **2026-11-10 execution
record below is the Task 12 / PR #13 historical snapshot**, including its 194-test
result; it is not a new/current suite run. Later PR test snapshots are recorded in
the canonical specification. Unexecuted upgrade cases below now target v6.
All physical tutorial/QR/SMS/reminder/upgrade checks remain pending until recorded.

## Android edge-to-edge (Task 29)

Use the [Task 29 native matrix](android_edge_to_edge_task29.md#native-qa-matrix)
for API 34–36. Record both navigation modes. On API 35/36 repeat with rotation,
cutouts, large fonts and the keyboard visible. Include native crop and system-bar
contrast in the evidence. This checklist supplements the widget tests.

## Task 32 manual backup and recovery

Run on a clean disposable Android installation. Record the model/API, commit,
APK signing type, selected provider and results. Keep physical-device and
emulator evidence separate. Repeat on a second physical device when available.
Use only synthetic data in screenshots and backup files.

1. Create three books in different genres. Save an on-device cover for at least
   one book. Lend one book with a future return date, add a manually borrowed
   book, set a preferred owner name, and explicitly enable a return reminder.
2. Open **Pomoc → Kopia zapasowa** and export to **Downloads** or an installed
   document provider. Confirm the success message and find the file independently
   in the system Files app. Cancel another export and check the feedback.
3. Uninstall and reinstall on the disposable device. Open Help, select the file,
   and cancel the first confirmation. Verify the clean library is unchanged.
4. Select the file again and confirm. Check all books, genres, local cover
   offline, history, loan dates, manually borrowed record and owner name.
5. Verify restored reminder settings and pending schedules, respecting the
   reinstall's notification permission. Restart and check that data persists.
6. Try an invalid file. Verify that the restore is rejected without changing
   the library. Restore the valid file again and verify there are no duplicates.
7. Capture the Help buttons, Help section order, backup screen and restore dialog.

The [API 34 emulator record](screenshots/task32/emulator-qa/README.md) documents
the installed-device recovery results and links to native screenshots. The
earlier Flutter widget captures are also retained. See the [archive and
recovery specification](manual_library_backup.md).

## Task 20: SMS and offline extension QA

All physical-device cases remain **Pending**. Execute the two-device workflow,
share-sheet cancellation, message copy fallback, Unicode/multipart SMS, offline/restart,
stale/replayed codes and APK permission checks listed in
[offline loan messaging](offline_loan_messaging.md#limits).
Record device model/API, commit, signing identity, tester, evidence and outcome.
Automated tests mock the Android sharing channel. PR #19 schema is v6;
installed upgrades from v1–v5 must preserve owned books, history, opt-in, borrower
records, messages and contacts. Legacy directory values intentionally become
Bez gatunku; no genre is inferred. Explicitly review the authenticity and delivery warnings.



## Execution record

Repository: kamilloo/my-library-app. Preparation date: 2026-11-10.
Target: Android only. No Android device/emulator was connected (`adb devices -l`
returned an empty list; Flutter doctor listed Linux/Chrome only). **No
physical-device scenario below is marked passed.** Do not infer device delivery,
installation or upgrade success from a host build.

| Evidence | Environment | Status |
| --- | --- | --- |
| Unit/widget/SQLite regression suite | Ubuntu 22.04, Flutter 3.47.5 / Dart 3.13.4, SQLite FFI, fake HTTP/notifications, temporary files | 194 tests pass |
| Formatting and analysis | Same host | Pass |
| Clean debug APK compilation | Android platform 37.0; JDK from Android Studio; Gradle 9.3.1 | Pass |
| Release APK/AAB packaging and signatures | Existing private local signing configuration; no key generated | Both build; APK verifies, AAB jar verified and bundletool validates; JDK 25 stream-order warning requires release review |
| Packaged APK identity/permissions/components | Android SDK tools, host | Pass: com.kamilloo.mylibrary, 1.0.0+8, API 24/36; corrected APK/AAB each verified with exactly one AD_ID, no broad storage; signature evidence in release record |
| Missing-credentials APK/AAB guard | Both Gradle release tasks, explicitly empty signing environment | Pass: both rejected with the intended credentials error |
| Physical install, launch, upgrade, notification delivery | No connected Android device, rechecked after laptop restart | Pending |

Use a new execution row for **every executed device test**, including failures.
Required fields: case ID, device model, physical/emulator, Android/API, OS build
fingerprint, app version/code, commit, signing certificate SHA-256, execution
date/time/timezone, result (PASS/FAIL/BLOCKED), evidence, tester and notes.
Record before/after database snapshots privately; borrower information must not
be posted in public PR artifacts. No device result rows exist yet.

Required device coverage: one physical Android 13+ device and at least one other
supported API level (minimum API 24). Include a 16 KB page-size device/emulator
for native compatibility, labeled separately from physical delivery tests.

## Device cases — all PENDING

### Install, upgrade and lifecycle

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| A01 | Fresh install intended com.kamilloo.mylibrary identity; launcher label ZmojejBiblioteki, icon/adaptive masks, launch without demo data or unsolicited permission prompts | Pending |
| A02 | Install compatible-signed update over v1 fixture without clearing data; compare all books, metadata, covers, borrowers, original/due dates and history; schema becomes 6 with every book assigned Bez gatunku and directory removed | Pending |
| A03 | Repeat over v2–v5 including reminder opt-in/disabled rows/IDs, borrowed/transfer rows and v5 messages/contacts; schema becomes 6 with no duplicate indexes, records or notifications | Pending |
| A04 | Restart, process death, background/foreground and reboot; saved collection immediately available; run integrity/FK checks on private copied DB | Pending |
| A05 | Verify offline launch/list/search/sort/filter/manual save; remote image placeholders; no dependence on Open Library connectivity | Pending |
| A06 | Small display, rotation during forms/dialogs/scanner, large font/display scale, keyboard; controls remain reachable and drafts do not corrupt saved records | Pending |
| A07 | Low storage during add/edit/cover copy/upgrade; Polish failure feedback, original rows/history/cover retained, retry possible | Pending |
| A08 | Confirm Android automatic backup/transfer exclusions and complete Task 32 manual recovery QA before release | Pending |
| A09 | Test release on 16 KB page-size runtime; verify all native libraries, camera/scanner/cropper and SQLite work | Pending |

For upgrade tests, retain the original installed app ID and compatible signing
identity. **Do not uninstall, clear data or downgrade a real user's collection.**
Use isolated test installations. Take a private backup of test DB and managed
covers before interruption/low-storage exercises. Debug-to-production certificate
changes are not an upgrade path; never solve incompatibility by clearing data.

### Cover files and picker recovery

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| C01 | Gallery selection on API 24 and 33+: system picker/fallback, no broad storage prompt; crop/save/reopen uses managed support-directory copy | Pending |
| C02 | Cover photography: camera prompt on invocation; grant/deny/permanent denial; library and manual entry remain usable | Pending |
| C03 | Replace, remove and cancel edit/crop/picker; old saved cover persists on cancellation/failed save | Pending |
| C04 | Shared cover referenced by two books: delete one without removing the other's image | Pending |
| C05 | Missing file: placeholder without crash; restart/reboot/update preserve existing managed cover bytes and relative references | Pending |
| C06 | Kill app process while system picker/camera is open; reopen and verify retrieveLostData recovery, then crop/save/cancel; no accidental book insertion | Pending |
| C07 | Interrupt while cropper is open; saved book remains unchanged; unsaved draft may be lost, no user-owned file deletion | Pending |

### Scanner and metadata

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| M01 | Camera opens only after explicit scanning; grant/deny/permanent denial/cancel; Polish fallback feedback | Pending |
| M02 | Scan ISBN-10 and ISBN-13; invalid checksum/unsupported barcode handled; manual entry always available | Pending |
| M03 | Manual ISBN: empty/invalid cause no HTTP; successful lookup; no match/offline/timeout/HTTP error and retry retain draft | Pending |
| M04 | Search title-only, author-only, combined and Polish characters; covers/placeholders/year, next pages stop at five pages/100 results | Pending |
| M05 | Search selection fills appropriate fields; uncertain edition leaves ISBN alone; cancellation/pending stale responses cannot replace newer edits | Pending |
| M06 | Existing title/author/local cover require confirmation to replace; correction remains editable; save is explicit and creates one record | Pending |
| M07 | Equivalent/existing ISBN add/edit rejected with Polish feedback; self edit and blank ISBN allowed; no changes to saved loans/history from search | Pending |
| M08 | Metadata requests contain only intended ISBN/title/author/cover query data, never borrower/history; inspect separately from existing ML Kit SDK diagnostic traffic and document Data safety | Pending |
| M09 | Task 37: disable Wi-Fi and mobile data, scan a valid ISBN and choose **Wpisz dane ręcznie**. Verify the ISBN, enter a title and author, then save. Scan another book offline, reconnect and use **Pobierz dane książki** without rescanning. Verify editing and saving. | BLOCKED — no Android device connected for camera QA |

### Loans, dates and history

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| L01 | Available→borrowed→returned→borrowed by another person; original loan date stable within each loan, new opt-in required | Pending |
| L02 | Give away available and borrowed books; status filters/count/search/sort accurate; due date cleared and history correct | Pending |
| L03 | Add/earlier/later/clear return date; no-op makes no event; reject past date and nonborrowed books | Pending |
| L04 | Extend +7/+14/+30 or custom, including overdue/month-end/leap/DST; calculate from saved term; reject unchanged/earlier/still-overdue result | Pending |
| L05 | Repeated taps and stale dialogs reject obsolete source loan; borrower, original borrowing date, metadata/cover preserved; exactly one event per success | Pending |
| L06 | Details/list refresh immediately; book history excludes other books, newest first, global History retained; deleting follows cascade policy | Pending |

### Reminders

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| N01 | Defaults off; absent borrower/date/past 09:00 ineligible; enabling asks permission only when needed | Pending |
| N02 | Android 13+ permission grant/deny/rationale/settings; Android 8+ Terminy zwrotu channel; deny/block/revoke does not undo loan writes | Pending |
| N03 | Disable channel or global notifications, then restore and resume; saved opt-in recovers with stable ID and no duplicates | Pending |
| N04 | Future date delivery around local 09:00 in foreground/background/process termination; Polish text, white icon and private lock-screen display | Pending |
| N05 | Date change/prolongation replace same ID; clear/return/give/delete/disable cancel; reborrow starts off | Pending |
| N06 | Restart/reboot/package update recover pending reminders with stable IDs; no prompt during automatic reconciliation | Pending |
| N07 | Change timezone/DST, resume and inspect new 09:00 schedule; closed app retains old timezone until resume; no immediate firing for past dates | Pending |
| N08 | Doze/battery saver/OEM restrictions and force-stop; record delays, reopen to reconcile; no exact-time guarantee | Pending |
| N09 | More than 60 enabled loans: nearest 60 pending, refill on resume; failures for one ID do not erase unrelated valid reminders | Pending |

Notifications use **inexactAllowWhileIdle**. A host/fake backend cannot prove
physical delivery, and 09:00 is not an exact alarm promise.

## Planned advertising — all PENDING

Advertising is planned; the developer reports declaring advertising plans in Play
Console. That Console state is not independently verified here. Contains ads and
Advertising ID declarations are separate: verify both against the shipped app and
the selected SDK's actual ID use. Declaring AD_ID alone does not integrate ads,
read an ID, obtain consent, or complete privacy/Data safety obligations.

| ID | Procedure and expected result | Status |
| --- | --- | --- |
| AD01 | Select/integrate the intended advertising SDK and any mediation adapters in a separate authorized task; review supported Android versions and SDK data disclosures | Pending |
| AD02 | Inspect final merged release APK/AAB after integration: one AD_ID entry when SDK uses Google Play services Advertising ID; no conflicting removal or duplicate declarations | Pending |
| AD03 | Verify applicable consent, age/region handling, denial/revocation and deleted/reset Advertising ID behavior before ad/ID use | Pending |
| AD04 | Verify privacy policy and Data safety against actual SDK network/data behavior; do not send borrower/library/history data as targeting parameters | Pending |
| AD05 | Independently verify Contains ads and Advertising ID Console declarations, purposes and listing for the shipped build | Pending |
| AD06 | Test ad/consent behavior, offline/error recovery and library usability on devices; permission-only host verification does not prove SDK behavior | Pending |

This correction adds no advertising SDK or placements. Existing signing, backup,
SQLite and Android security behavior remain in scope as previously documented.

## Release gates

Confirmation of the intended production certificate and Play signing setup,
JDK 17/internal-track review of the documented AAB signature warnings, real
installed-upgrade tests, physical notification delivery, private-data loss
disclosure, advertising SDK/consent/disclosure verification (AD01–AD06),
privacy policy/listing/Data safety, Play internal testing and final
version-code checks remain developer release gates. Do not publish on the basis
of this checklist's existence. Record evidence first; no Play Console access or
publication has been performed.
