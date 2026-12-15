# eink — BOOX Note Plus as a wired Mac e-ink display

[中文说明](README.zh-CN.md)

Turn an old **BOOX Note Plus** e-ink tablet into a portrait second display for a Mac, over **one USB cable**. Drag a PDF or calibre window onto it, then tap, scroll and turn pages with your finger. No Wi-Fi, no ADB and no root at runtime.

The Mac creates an independent 702 × 936 pt (1404 × 1872 px) virtual display, captures it with ScreenCaptureKit, encodes it as H.264 and streams it over USB Android Open Accessory (AOA). The tablet decodes it with its hardware decoder and sends raw touches back. The Mac turns them into clicks, scrolling, page turns and drags.

## Status

Working daily setup, tested on one device. Version 2.3.1 has passed hardware acceptance on the author's tablet:

- Login item starts the menu app; one instance; permissions survive a reboot.
- Cable unplug and replug, Mac sleep and wake, and three replugs with USB debugging and Wi-Fi **off** all recover without manual steps.
- Single-finger tap, scroll, page turn and long-press drag in PDF readers and calibre.

Known limits are listed [below](#known-limitations).

## How it works

```mermaid
flowchart LR
  subgraph Mac
    App["Menu bar app<br/>supervises connections"] -->|one process per connection| Helper["video daily<br/>virtual display · capture · H.264 · input"]
  end
  subgraph Tablet["BOOX Note Plus"]
    Recv["NoteP Video<br/>MediaCodec decode · touch"]
  end
  Helper -->|"USB AOA: video frames, pointer"| Recv
  Recv -->|"raw touches, frame ACKs"| Helper
```

- **The Mac decides, the tablet reports.** Gesture recognition, target checks and frame pacing all live on the Mac. The tablet only renders and reports touches.
- **One process per connection.** A long-lived menu bar app starts a fresh helper for every connection and retries with backoff when it exits.
- **E-ink friendly.** Identical frames are suppressed, and the app never forces a full refresh.

Design details: [architecture spine](_bmad-output/planning-artifacts/architecture/architecture-eink-2026-12-15/ARCHITECTURE-SPINE.md) (English) and [explainer](_bmad-output/planning-artifacts/architecture/architecture-eink-2026-12-15/ARCHITECTURE-EXPLAINER.md) (Chinese).

## Requirements

| | Tested |
|---|---|
| Tablet | BOOX Note Plus (RK3288, 32-bit ARMv7), Android 6.0.1 / API 23, BOOX firmware 3.3.2 |
| Mac | Apple Silicon, macOS 27.2.1 |
| Cable | USB data cable; the Mac is the USB host and powers the tablet |
| Build tools | Xcode command line tools, Homebrew `libusb`, JDK 17, Android SDK Platform 23 and Build Tools 35.0.0, `adb` for installing |
| Signing | An Apple Development certificate in your keychain (free with an Apple ID in Xcode) |

Other BOOX models or Android versions are untested. The tablet must support USB accessory mode.

## Build and install

From the repository root:

```sh
brew install libusb openjdk@17
brew install --cask android-platform-tools
export JAVA_HOME=/opt/homebrew/opt/openjdk@17/libexec/openjdk.jdk/Contents/Home
export ANDROID_JAR="$HOME/Library/Android/sdk/platforms/android-23/android.jar"
export BUILD_TOOLS="$HOME/Library/Android/sdk/build-tools/35.0.0"
export OUT=/private/tmp/eink-m1
bash poc/video/tests/run.sh
bash poc/video/build.sh
```

Install Platform 23 and Build Tools 35.0.0 into `~/Library/Android/sdk` with Android Studio's SDK Manager or `sdkmanager "platforms;android-23" "build-tools;35.0.0"`. The build writes `NoteP.app` and `video.apk` to `$OUT`. The app's menus and messages are in Chinese.

1. Copy `$OUT/NoteP.app` to `~/Applications/` and open it. Allow **Screen Recording** and **Accessibility** when asked.
2. Turn on USB debugging on the tablet once, then run `adb install -r $OUT/video.apk`.
3. Plug in the tablet. Choose **信任 NoteP …** (trust NoteP) in the menu and allow the USB accessory on the tablet.
4. Optional: turn on **登录时打开** (open at login) in the menu. You can now turn USB debugging off.

**Keep your APK signing key.** `build.sh` creates `$OUT/video.p12` on first build, and an APK signed with a different key cannot update the installed app. Back it up outside the repository; `/private/tmp` is cleared on reboot. See [poc/video/README.md](poc/video/README.md) for build details, signing and diagnostics (Chinese).

## Usage

Drag a document window onto the NoteP display.

| Gesture | Action |
|---|---|
| Tap | Click and focus the window |
| Swipe up or down | Scroll |
| Swipe left / right | Next / previous page |
| Hold ½ s, then move | Drag; on text, select by word |

Page turns go only to the focused window under your finger on the NoteP display. The menu shows connection status, and has stop, retry and quit.

## Known limitations

- Tested on a single BOOX Note Plus and a single Mac.
- Uses the private macOS `CGVirtualDisplay` API and Onyx's hidden refresh API. A macOS or firmware update may break them.
- Unplugging the cable while the Mac is asleep once reset the tablet. It recovered on replug; the cause is unknown.
- Switching the tablet to MTP while NoteP runs is undone: the Mac switches it back to video mode.
- With USB debugging on, each USB mode switch waits about 10 s for the tablet's USB stack.
- `Info.plist` declares macOS 13.0, but builds target the macOS you build on.
- Small text may show slight edge artifacts compared with native e-ink rendering.

## Repository layout

| Path | Contents |
|---|---|
| `poc/video/` | The app: Mac host and menu app (`*.m`, `*.h`), Android receiver (`*.java`), tests, build scripts |
| `poc/aoa/` | M0 AOA echo prototype, kept as a USB transport baseline |
| `_bmad-output/` | Specs, acceptance records, architecture and research, written with the [BMAD Method](https://github.com/bmad-code-org/BMAD-METHOD) |
| `_bmad/`, `.claude/`, `.agent/`, `AGENTS.md` | AI-agent development setup used to build this project |

## Background

The author first tried existing options. spacedesk over Wi-Fi works in landscape, but forced portrait squeezes the image and misplaces touches. A browser-based display fell back to MJPEG and overloaded the tablet. An HDMI capture card would need the tablet to act as a USB host. USB AOA keeps the Mac as host and needs no firmware changes.

[Spanly](https://github.com/caigenix/spanly) (GPL-3.0) inspired the virtual-display approach, and this project borrows a subset of its public message framing; no Spanly code is included. [Screenlet](https://github.com/DavideLoconte/Screenlet-macos) (MIT) was used as a reference.

## Disclaimer

This is an independent hobby project, not affiliated with or endorsed by Onyx International (BOOX) or Apple. It relies on private and undocumented APIs. Use at your own risk.

## License

[Apache License 2.0](LICENSE). The vendored BMAD files under `_bmad/` keep their own [MIT license](_bmad/LICENSE).
