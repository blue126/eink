---
name: 'NoteP wired second display'
type: architecture-spine
purpose: build-substrate
altitude: feature
paradigm: 'Smart host, thin terminal; process-per-session supervisor on the Mac'
scope: 'poc/video (Mac menu app, video helper, Android receiver) and poc/aoa M0 diagnostics'
status: final
created: '2026-12-15'
updated: '2026-12-15'
binds: [CAP-1, CAP-2, CAP-3, CAP-4, CAP-5, M2.5]
sources:
  - _bmad-output/specs/spec-notep-touch-daily/SPEC.md
  - _bmad-output/specs/spec-notep-refresh/SPEC.md
  - AGENTS.md
  - poc/video/README.md
companions: []
---

# Architecture Spine — NoteP wired second display / NoteP 有线副屏

## Design Paradigm

**Smart host, thin terminal（Mac 大脑，平板薄终端）。** The Mac owns every policy decision: capture, encoding, sampling, gesture meaning, target checks and supervision. NoteP renders frames and reports raw touch. **Process-per-session（每次连接一个进程）。** A long-lived menu app supervises one short-lived `video daily` helper per connection.

```mermaid
flowchart LR
  subgraph Mac
    App["app.m<br/>menu supervisor"] -->|spawn, stdout lines, exit code| Helper["video daily<br/>host.m + desktop.m"]
    Helper --> MacRules["touch.h · daily.h · sampling.h"]
    App --> MacRules
  end
  subgraph NoteP
    Main["Main.java<br/>Activity lifecycle"] --> DroidRules["Wire · Output · Touch · Refresh · UsbState"]
  end
  Helper <-->|"USB AOA framed protocol<br/>video down, touch and ACK up"| Main
```

| Role / 职责 | Mac | NoteP |
| --- | --- | --- |
| Supervisor / 托管 | `app.m` | — |
| OS glue / 系统调用 | `host.m` (USB, encode, loop), `desktop.m` (virtual display, capture, input) | `Main.java` (USB, codec, Surface) |
| Tested units / 有测试的规则 | `touch.h`, `daily.h`, `sampling.h` | `Wire`, `Output`, `Touch`, `Refresh`, `UsbState` |
| Tests | `tests/touch.c`, `tests/sampling.c` | `tests/*Test.java` |

Decision rules live in the tested units. `Output` and `Refresh` also perform the USB write and the vendor refresh call they wrap.

## Invariants & Rules

### AD-1 — Mac decides, tablet reports [ADOPTED]

- **Binds:** CAP-1, CAP-2; `touch.h`, `desktop.m`, `Touch.java`, `Main.java`
- **Prevents:** gesture meaning split across two release trains.
- **Rule:** NoteP sends only raw actions (DOWN, MOVE, UP, CANCEL, HOLD) in native pixels with elapsed time. NoteP may only cancel on multitouch, margins, focus loss or resize, throttle MOVE, and send HOLD (first at 500 ms, then every 350 ms). Tap, wheel, page, grab and drag are decided in `touch.h` on the Mac.

### AD-2 — One helper per connection, reporting by stdout and exit code [ADOPTED]

- **Binds:** CAP-4, CAP-5; `app.m`, `host.m`, `desktop.m`, `daily.h`
- **Prevents:** reconnect state drifting between supervisor and helper; duplicate virtual displays; menu status out of step with the helper.
- **Rule:** `app.m` never opens USB, captures, or posts video. Each connection is a fresh `video daily` child that never retries a lost session; it exits with a `daily.h` `Failure` code and the supervisor owns backoff, sleep/wake and stop. At most one child exists. The helper talks to the supervisor only through newline-terminated stdout and its exit code. Status lines start with `WAIT`, `SWITCH`, `PAIR`, `VERIFIED`, `LIVE`, `TARGET_OK`, `TARGET_LOST`, `HELD`, `RELEASED`, or the frozen prefixes `Waiting for` and `NoteP capture`; any other line is diagnostic. A signal exit maps to the generic failure.

### AD-3 — Session epoch on every upstream message [ADOPTED]

- **Binds:** CAP-3, CAP-5; `host.m`, `Wire.java`, `Output.java`, `touch.h`
- **Prevents:** ACKs, touches or keep-alives from an earlier session acting on the current one.
- **Rule:** Each session starts with a nonzero random challenge in a lone 10-byte write. Every NoteP→Mac message after HELLO carries that epoch; the Mac accepts only the latest. NoteP drops queued output for an ended epoch and discards transfers read before a challenge on a reopened descriptor.

### AD-4 — Wire protocol ships lockstep [ADOPTED]

- **Binds:** `host.m`, `Wire.java`, `Output.java`, `Main.java`, `poc/video/README.md`
- **Prevents:** one side parsing a payload the other no longer sends.
- **Rule:** No version negotiation. HELLO capability bits are the only compatibility mechanism (bit 0: separate pointer layer). Any change to a message type or payload updates both ends and the README message table together, and both apps are rebuilt and installed together. The AOA identity (`NoteP Lab` / `NoteP Video` / `1.0` / `NoteP-Video`) changes only the same way.

### AD-5 — USB framing limits [ADOPTED]

- **Binds:** `host.m`, `Wire.java`, `Main.java`
- **Prevents:** Android 6 accessory reads stalling or merging messages.
- **Rule:** Each bulk write is at most 16383 bytes and never a multiple of 512 bytes; only a challenge is a lone 10-byte write. The receiver reassembles by message length, caps a frame at 1 MiB and never calls FIONREAD.

### AD-6 — Coordinates are native pixels on the wire [ADOPTED]

- **Binds:** CAP-1; `touch.h`, `desktop.m`, `Touch.java`
- **Prevents:** off-by-scale or off-origin clicks when the display moves or is HiDPI.
- **Rule:** Touch and pointer coordinates on the wire are 1404 × 1872 native pixels relative to the fitted video view. Only the Mac converts to 702 × 936 logical points, using the virtual display's current origin, including negative origins.

### AD-7 — Input only to the trusted device's target on the virtual display [ADOPTED]

- **Binds:** CAP-1, CAP-3, CAP-4; `desktop.m`, `host.m`, `app.m`, `daily.h`
- **Prevents:** a tablet touch clicking or paging the main screen, or an unconfirmed device controlling the desktop.
- **Rule:** At touch-down the hit window must lie on the virtual display and becomes the target. While a button is held, the target must stay focused and the pointer must stay on the virtual display, or the gesture is cancelled. A mouse-up may go straight to the target's process when the point is unsafe, and the supervisor may send one after a helper exits. Only `app.m` writes `TrustedNoteP` (lowercase hex SHA-256 of the USB serial), after a matching `VERIFIED`. `video daily` for an untrusted device prints `PAIR` and exits; the CLI falls back to view-only.

### AD-8 — Daily path needs no ADB, Wi-Fi or root [ADOPTED]

- **Binds:** CAP-4, CAP-5; all runtime code
- **Prevents:** a feature that works only on a debug-enabled tablet.
- **Rule:** Runtime behaviour uses only USB AOA, Android accessory permission and macOS permissions. ADB is for install, logs and diagnostics. NoteP readiness comes from `USB_STATE` via `UsbState`.

### AD-9 — Frames, refresh and recovery [ADOPTED]

- **Binds:** M2.5 refresh, CAP-3; `sampling.h`, `host.m`, `Refresh.java`
- **Prevents:** flashing from extra refreshes, and a static page stalling ACKs.
- **Rule:** Never request a full refresh or change the app or system refresh mode. The Mac decides whether a frame warrants refresh through FRAME flags; only `Refresh.java` calls the Onyx helper, and extra refresh is off unless `NOTEP_REFRESH=regal`. The Mac suppresses identical frames, except up to 3 follow-up frames while ACKs lag, and forces a keyframe when two frames are unconfirmed so the decoder always has room for one more.

### AD-10 — Signing identities are fixed [ADOPTED]

- **Binds:** `build.sh`, `sign-mac.sh`
- **Prevents:** an update that cannot install over the existing app or loses macOS permissions.
- **Rule:** The Mac app reuses the installed app's certificate and passes the two-way designated-requirement check. Before every APK build, restore the backed-up `video.p12` from Bitwarden and check its hash; `build.sh` makes a new key if the file is missing, which would block in-place updates.

### AD-11 — Login item is opt-in [ADOPTED]

- **Binds:** CAP-4; `app.m`
- **Prevents:** the app registering itself or changing settings the user did not choose.
- **Rule:** First run never registers a login item; only the explicit menu toggle does. The app changes no other macOS or NoteP system setting.

### AD-12 — Capture only the new virtual display [ADOPTED]

- **Binds:** CAP-1, CAP-4; `desktop.m`
- **Prevents:** capturing or driving the main screen.
- **Rule:** ScreenCaptureKit captures only the virtual display this helper created. Main or mirrored at startup exits with `DISPLAY_LAYOUT`. While running, losing independence or the 702 × 936 logical size ends the session; frames of the wrong size are dropped.

### AD-13 — Diagnostics and the M0 baseline stay usable [ADOPTED]

- **Binds:** `poc/aoa`, `host.m`
- **Prevents:** losing the tools that isolate transport regressions.
- **Rule:** `poc/aoa` keeps its own AOA identity and the 40/40 checksum test. `video start|listen|file|probe` keep working beside `daily`. The NoteP log tag stays `NotePVideo`.

## Consistency Conventions

| Concern | Convention |
| --- | --- |
| Byte order and framing | Big-endian 32-bit integers; header `0x5a`, type, 4-byte length |
| Message types | 0 keep-alive, 1 SIZE, 2 CONFIG, 3 FRAME, 11 HELLO, 12 ACK, 13 challenge, 14 touch, 15 alive, 16 pointer, 32 STOP |
| Failure codes | `daily.h` `Failure` enum; one code per user-actionable cause |
| Testable rules | New decision logic goes into the tested units listed above, with a case in `tests/run.sh` |
| User-facing text | Chinese status strings; tablet strings live in `UsbState` or `Main`, Mac strings in `app.m` |
| Docs | Hardware evidence goes to `poc/video/README.md`; acceptance results to the implementation spec; deferred items to `deferred-work.md` |
| FRAME flags | bit 0 (1) keyframe, bit 1 (2) large change, bit 2 (4) legacy large change, bit 3 (8) small change |
| Versions | `Info.plist` and `AndroidManifest.xml` bump on every installed change |
| Build | JDK at `/opt/homebrew/opt/openjdk@17`, SDK at `~/Library/Android/sdk`; `$OUT=/private/tmp/eink-m1` is wiped on reboot |
| Install | Quit NoteP, replace `~/Applications/NoteP.app`, relaunch; APK via `adb install -r` with USB debugging on |

## Stack

| Name | Version |
| --- | --- |
| macOS (built and tested) | 27.2.1; binaries carry minos 27.2 |
| Compiler / SDK | `/usr/bin/clang`, MacOSX SDK 27.2 (Xcode 27.0 installed) |
| libusb (Homebrew, static) | 1.0.30 |
| Android target / min SDK | API 23 (6.0.1) |
| Android Build Tools | 35.0.0 |
| JDK (Homebrew `openjdk@17`) | 17.0.21.1 |
| Video codec | H.264 Baseline, VideoToolbox → MediaCodec `video/avc` (observed `OMX.rk.video_decoder.avc`) |
| Private / vendor APIs | `CGVirtualDisplay` (macOS 27.2.1), Onyx `ViewUpdateHelper` (BOOX 3.3.2 build 8706), hidden `USB_STATE` (Android 6.0.1) — retest after each OS or firmware update |

## Structural Seed

```text
poc/
  aoa/      # M0 AOA echo prototype; transport regression baseline
  video/
    app.m          # menu supervisor (AD-2, AD-3)
    host.m         # helper: USB, AOA, encode, session loop
    desktop.m/.h   # virtual display, capture, synthetic input
    touch.h daily.h sampling.h   # Mac pure rules
    Main.java      # NoteP Activity and USB lifecycle
    Wire Output Touch Refresh UsbState .java   # NoteP pure rules
    tests/         # run.sh drives all automated tests
    build.sh sign-mac.sh
```

```mermaid
flowchart TB
  subgraph Mac["Mac (host, power)"]
    Login["Login item (optional)<br/>SMAppService"] -.-> NoteP_app["~/Applications/NoteP.app"]
  end
  subgraph Tablet["BOOX Note Plus"]
    APK["local.notep.video<br/>video.apk"]
  end
  NoteP_app -- "USB 2.0 AOA, 18d1:2d00/2d01" --> APK
  Build["build.sh on this Mac<br/>OUT=/private/tmp/eink-m1"] -->|install| NoteP_app
  Build -->|adb install -r| APK
  BW[("Bitwarden<br/>video.p12")] -->|restore before build| Build
```

## Structural Seed

```text
poc/
  aoa/      # M0 AOA echo prototype; transport regression baseline
  video/
    app.m          # menu supervisor (AD-2)
    host.m         # helper: USB, AOA, encode, session loop
    desktop.m/.h   # virtual display, capture, synthetic input
    touch.h daily.h sampling.h   # Mac tested rules
    Main.java      # NoteP Activity and USB lifecycle
    Wire Output Touch Refresh UsbState .java   # NoteP tested rules
    tests/         # run.sh drives all automated tests
    build.sh sign-mac.sh
```

```mermaid
flowchart TB
  subgraph Mac["Mac (host, power)"]
    Login["Login item (optional)<br/>SMAppService"] -.-> NoteP_app["~/Applications/NoteP.app"]
  end
  subgraph Tablet["BOOX Note Plus"]
    APK["local.notep.video"]
  end
  NoteP_app -- "USB 2.0 AOA" --> APK
  BW[("Bitwarden<br/>video.p12")] -.->|restore before build| Build["build.sh → $OUT<br/>NoteP.app, video.apk"]
  Build -.->|manual install| NoteP_app
  Build -.->|manual adb install -r| APK
```

## Deferred

- **Protocol version negotiation** — lockstep install (AD-5) covers a single user; revisit if the two apps ever ship separately.
- **Other devices, Android versions or wireless transport** — out of scope; no transport or device abstraction.
- **Lossless still frames and glyph-edge work** — investigation closed 2026-12-15; reopen via the clarity research.
- **HEVC** — decoder listed but untested.
- **NoteP reset on unplug during Mac sleep** — cause unknown, tracked in `deferred-work.md`.
- **CI and remote hosting** — local-only repository; no CI pipeline yet.

## Open Questions

- **macOS floor** — `Info.plist` says 13.0 but binaries are built for 27.2. Decide when supporting another Mac.
- **Tablet liveness** — the Mac drops a silent tablet after 5 s; NoteP has no deadline for a silent Mac.
