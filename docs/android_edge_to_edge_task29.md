# Task 29 · Android edge-to-edge

## Google Play findings

Production was reported as version code **18**, version name **1.0.0**.

- Edge-to-edge: “Wyświetlanie bez ramki może być niedostępne w przypadku niektórych użytkowników.”
- Deprecated edge-to-edge APIs: `android.view.Window.setStatusBarColor` and `android.view.Window.setNavigationBarColor`. The report supplied obfuscated callers `p20.b`, `q20.b`, `s20.b` and `u20.b`.

The source baseline is merged `main` at `1f4eed5` (Task 42 release R8 configuration). This checkout declares `1.0.0+17`. The exact Play version 18 AAB, APK and its matching R8 mapping were unavailable. The four reported names therefore remain unresolved. An obfuscated name from another build is insufficient for attribution.

## Toolchain and window baseline

| Setting | Baseline |
| --- | --- |
| Flutter / Dart | 3.47.5 / 3.13.4, framework `6a19cca564`, engine `af7e796e16` |
| Android SDK | compile 37.0, min 24, target 36 (min and target from Flutter Gradle extension) |
| Android build | AGP 9.1.1, Gradle 9.3.1, JVM target 17. Release enables R8 and resource shrinking |
| Flutter Activity | Android embedding v2, `adjustResize`, activity handles orientation, size, font scale and UI mode changes |
| Window themes | Day and night launch/normal window backgrounds. No opt-out or app-authored window color setters |
| AndroidX packaged in debug APK | Activity 1.13.0, Core 1.19.0, read from APK version metadata |
| Relevant packages | `mobile_scanner` 7.4.2, `image_picker_android` 0.8.13+25, `image_cropper` 13.0.0 with uCrop 2.2.11, `in_app_purchase_android` 0.5.5 |

Android 15 enforces edge-to-edge for target 35+. Android 16 disables the opt-out for apps targeting 36. Flutter's embedding supplies the insets to Flutter and uses Android's enforced layout on API 35+. On older devices the embedding retains its compatibility behavior. The app does not select a custom system UI mode. No native edge-to-edge helper or theme opt-out was added. The app retains platform navigation-bar contrast handling, including the three-button scrim. The app theme is light under either system appearance. The ISBN scanner uses a dark surface.

See [Flutter edge-to-edge migration](https://docs.flutter.dev/release/breaking-changes/default-systemuimode-edge-to-edge), [Android edge-to-edge behavior](https://developer.android.com/develop/ui/views/layout/edge-to-edge) and [Android 16 behavior changes](https://developer.android.com/about/versions/16/behavior-changes-16).

## Deprecated call-site investigation

| Component | Source finding | After this change |
| --- | --- | --- |
| App Kotlin and Android themes | Source search found no calls to either setter and no explicit bar-color theme items | No app-authored native call |
| Flutter Material 3 `AppBar` | Fall-back overlay requests a transparent status bar. The embedding can translate the color to `setStatusBarColor` before API 35 | App theme and dark ISBN scanner request status icon brightness only |
| Flutter embedding `FlutterActivity` | Calls `setStatusBarColor` on Activity setup below API 35 | Guarded pre-35 compatibility call remains in the engine |
| Flutter embedding `PlatformPlugin` | Overlay styling contains both setters. Each is guarded to pre-35 and requires its corresponding non-null color | Guarded engine APIs remain in dependency bytecode |
| Flutter embedding `FlutterFragmentActivity` | Its compatibility status-bar setup also references `setStatusBarColor`. The manifest launches `FlutterActivity` via `MainActivity` | Present in debug DEX |
| AndroidX Activity 1.13.0 | `EdgeToEdgeApi23`, `EdgeToEdgeApi26`, `EdgeToEdgeApi29` and `EdgeToEdgeApi35` each call both APIs in `setUp` | Both methods appear in debug DEX. The app adds no direct AndroidX edge-to-edge invocation |
| AndroidX Core 1.19.0 | `WindowCompat.enableEdgeToEdge` calls both APIs directly | Both methods appear in debug DEX |
| Cropper and other packaged plugins | No additional direct calls to either `Window` setter in the debug DEX scan. Cropper is a separate native Activity that owns its own insets via uCrop | Keep the native crop flow and verify it on Android 15/16 |

Pinned source: [Material AppBar](https://github.com/flutter/flutter/blob/3.47.5/packages/flutter/lib/src/material/app_bar.dart), [FlutterActivity](https://github.com/flutter/flutter/blob/3.47.5/engine/src/flutter/shell/platform/android/io/flutter/embedding/android/FlutterActivity.java), [PlatformPlugin](https://github.com/flutter/flutter/blob/3.47.5/engine/src/flutter/shell/platform/android/io/flutter/plugin/platform/PlatformPlugin.java), [image_cropper changelog](https://pub.dev/packages/image_cropper/changelog).

The engine already guards the window-color calls on API 35+. Flutter [#165328](https://github.com/flutter/flutter/issues/165328) and its merged [PR #183072](https://github.com/flutter/flutter/pull/183072) address legacy window configuration. The current upstream `PlatformPlugin` still contains compatibility calls. The current AndroidX sources also retain both methods, including the API 35-specific Activity helper. The stable AndroidX Core 1.19.1 release notes describe a lint dependency fix. No verified Flutter or AndroidX update removes all observed references from shipped code. `image_cropper` already contains its edge-to-edge fix. Version 14's changelog does not report removal of either API. There is no dependency upgrade justified solely by these findings. Stripping guarded code or replacing the embedding could break older system bars or the camera/crop flow. See [AndroidX Activity source](https://github.com/androidx/androidx/blob/androidx-main/activity/activity/src/main/java/androidx/activity/EdgeToEdge.kt), [AndroidX Core source](https://github.com/androidx/androidx/blob/androidx-main/core/core/src/main/java/androidx/core/view/WindowCompat.java) and [Core release notes](https://developer.android.com/jetpack/androidx/releases/core#1.19.1).

## Layout changes and audit

- Library, History and Pożyczone retain body SafeArea and the Material navigation bar owns its bottom and side insets. The navigation bar grows within a cap for larger text and uses stable bottom view padding while the keyboard is visible. Short windows use a compact Add Book button at the trailing edge.
- Add/Edit Book, Book Details with reminders/date controls, genre management, QR display, SMS/manual import and messaging add side and bottom insets to their existing route list padding. AppBar owns the top inset.
- The lending sheet avoids top/side cutouts. IME padding bounds the scroll viewport, and the bottom SafeArea handles the system area when the keyboard is closed. AlertDialog owns the keyboard inset for the owner field. Lending and QR preview, date picker and extension dialogs retain Material dialog positioning.
- QR scanner controls stay in SafeArea. QR display limits the symbol to the available height. ISBN scanner panels scroll within the available height. The camera surface remains full size behind the ISBN overlay.
- Open Library search and results share a scroll viewport so the search and manual-entry actions stay reachable in a short window with the keyboard.
- Welcome/tutorial, Help, backup/restore and support/billing already have scrollable content and SafeArea. System picker, crop Activity, backup document provider and Play purchase UI require native QA.

## Validation record

`aapt dump badging` on the debug APK verified application ID `com.kamilloo.mylibrary`, version `1.0.0+17`, compile API 37, min API 24, target API 36 and the debuggable flag. All 16 DEX files were disassembled with Android Build Tools 36.0.0 `dexdump -d` and inspected for direct invocations of the two `Window` setters. The table above reports the call sites found. A debug APK shows which code is packaged before R8 and cannot establish that a call site is reachable or survives in the current release artifact.

The workspace contained no matching version 18 release or R8 mapping. Available GitHub artifacts were Android debug and web builds. Private release credentials were unavailable, so no signed release APK/AAB, release certificate check or new minified mapping was possible. The later release build should inspect the signed APK's DEX and use the actual AAB mapping to determine which calls survive R8.

| Command | Result |
| --- | --- |
| `flutter doctor -v` | Flutter 3.47.5 / Dart 3.13.4 found. Doctor reported missing Android command-line tools, unknown SDK license status and missing Linux desktop build prerequisites. Gradle used the installed Android SDK |
| `flutter clean` and `flutter pub get` | Passed. The lockfile did not change |
| `dart format --output=none --set-exit-if-changed lib test` | Passed |
| `flutter analyze` | Passed with no issues |
| `flutter test` | Passed, 464 tests. Seven new widget cases cover 320 × 480 logical pixels, 160% text, light and dark test themes, navigation and borrower actions, compact landscape Add Book, details and lending, owner-name IME, landscape search IME, and QR placement |
| `flutter build apk --debug` | Passed |
| `git diff --check` | Passed |

The widget suite injects Flutter metrics. Native window behavior, keyboard rendering, Android appearance and manufacturer-specific cutouts are separate checks.

## Native QA matrix

| Android version | Gesture navigation | Three-button navigation |
| --- | --- | --- |
| 14 / API 34 | Portrait launch to Welcome verified | Portrait launch to Welcome verified. System navigation mode 0 confirmed |
| 15 / API 35 | Portrait, light system, 360 × 640 dp. Completed Welcome with IME and opened main tabs | Landscape, dark system, 960 × 640 dp, 140% font. Opened Pożyczone and checked all three actions above the taskbar |
| 16 / API 36 | Portrait, light system, 360 × 640 dp. Welcome with IME, all tabs, Add Book, details, lending with IME, owner edit/save with IME and full QR/Close reached | Landscape, dark system, 480 × 320 dp, 140% font, emulated tall cutout. Scrolled to all three Pożyczone entry actions. Screens below |

### Android 14 screenshots

[Gesture Welcome](screenshots/task29/api34-gestural-welcome.png) · [Three-button Welcome](screenshots/task29/api34-threebutton-welcome.png)

### Android 15 screenshots

[Welcome with IME](screenshots/task29/api35-gesture-welcome-ime.png) · [Three-button large landscape Pożyczone](screenshots/task29/api35-three-button-large-landscape.png)

### Android 16 screenshots

These captures precede the compact floating button adjustment. The depicted routes and inset handling are the same in the final build.

[Welcome](screenshots/task29/api36-gesture-welcome.png) · [Welcome with IME](screenshots/task29/api36-gesture-welcome-ime.png) · [Pożyczone](screenshots/task29/api36-gesture-borrowed.png) · [Lending with IME](screenshots/task29/api36-gesture-lending-ime.png) · [Owner name with IME](screenshots/task29/api36-gesture-owner-ime.png) · [QR and Close](screenshots/task29/api36-gesture-qr.png) · [Three-button landscape Pożyczone](screenshots/task29/api36-three-button-landscape-borrowed.png)

### Remaining device checks

For each API 35/36 navigation mode, run portrait and landscape, light and dark system appearance, keyboard open and closed, standard and enlarged font, a display cutout (including landscape side inset) and small and large windows. Use synthetic books and owner names. Record device/API, mode, display configuration, build and commit with screenshots. All physical-device cases are pending. API 35 cutout coverage and the unlisted orientation, keyboard and navigation-mode combinations remain pending. Repeat on hardware, especially for camera capture, QR scanning, crop handles, keyboard and bar-icon contrast. The matrix records the emulator combinations actually exercised. The screenshots use synthetic data.

1. Fresh launch through Welcome, including owner entry with IME. Open each main tab, search and use the add FAB and three Pożyczone actions.
2. Open Book Details. Scroll to lend, edit, delete and return actions. Add and edit a book, use Open Library search with the keyboard, select and manage genres, choose/crop a cover and set a reminder.
3. Lend with and without return dates. Keep the IME open while scrolling to the lending confirmation and while saving the owner name. Show and scan QR using two devices, review import preview, then try readable SMS and manual import.
4. Copy/share the prepared message, select/edit a return date and review the extension confirmation. Open Help/tutorial, backup/restore and the supporter flow, including Play test purchase where authorized.
5. Check that bars and cutouts leave controls tappable, the whole QR can be viewed, light/dark system-bar icons have contrast and controls remain reachable after rotating or resizing.

## Release and Play validation

This PR preserves `1.0.0+17` for source and local builds. For the next Play release, use `1.0.0` with the first verified unused code greater than 18 and greater than every previously uploaded code across relevant tracks. Code **19** is only a candidate. Track occupancy was not checked.

On a later authorized release, archive the signed AAB and the matching `build/app/outputs/mapping/release/mapping.txt` with the commit and artifact checksum. Check the manifest, SDKs and upload certificate. In Play Console, select the uploaded version in App bundle explorer after processing. Review the edge-to-edge and deprecated-API findings for that version. If Play reports obfuscated callers, match those names against that version's mapping and inspect the corresponding DEX call sites. Widget and debug APK results cannot tell whether those warnings will clear.
