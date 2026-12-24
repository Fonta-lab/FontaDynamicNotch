# Fonta's Dynamic Notch — Product & Technical Spec

Version 1.0 · 2026-11-10, updated for v0.7 (in progress) 2026-12-23 · Personal-use macOS app, shared on GitHub with Sparkle auto-updates since v0.5 (see RELEASING.md)

Target machine: MacBook Air M5, macOS 27.2.1, plus optional external monitor(s).

Confidence tags used in this document:
- **[Certain]** documented public API or verified behaviour.
- **[Likely]** strong inference / widely used technique, must still be verified on the target macOS.
- **[Guess]** starting value or assumption; tune during development.

---

## 0. Summary

A notch app in the style of a "Dynamic Island" for macOS. It lives around the MacBook's physical notch (and draws a fake notch on screens without one). Closed, it shows the album cover and either animated bars or a running timer/stopwatch. On hover, it springs open into a panel with:

- **Top bar:** Home/Files tabs, screen brightness, keyboard brightness (left of the notch); battery and Open Settings (right of the notch, v0.7).
- **Home tab:** now-playing from Spotify, Apple Music or anything the Mac plays (v0.7; cover, title, artist, progress, transport controls), system volume and output-device picker, and a timer/stopwatch panel (v0.7: swipe between the two).
- **Files tab:** a temporary file shelf with AirDrop and a Trash drop zone.

Everything visual is customizable from a separate macOS-style Settings window with a live preview (v0.7): style, tint, corner radii, shadows, icon size, slider styles, module order, and full spring parameters for each animation.

---

## 1. Platform & project setup

| Item | Decision |
|---|---|
| Language / UI | Swift 6, SwiftUI for views, AppKit for windows/system integration |
| Project generation | **XcodeGen** (`project.yml` committed; `.xcodeproj` regenerated). Lets Claude Code manage the project from the terminal. |
| Target name | `FontaDynamicNotch` (no apostrophe in target/product names to avoid path issues) |
| Display name | `Fonta's Dynamic Notch` via `CFBundleDisplayName` |
| Bundle ID | `com.fonta.dynamicnotch` |
| Deployment target | macOS 14.0 Sonoma (lowered from 26.0 at the user's request for v0.2; the user runs 27.2.1). Target hardware: Apple Silicon Macs with a notch. |
| App Sandbox | **OFF**. Required for scripting Spotify and Music, the Now Playing helper, private frameworks and trashing arbitrary files. |
| Hardened Runtime | ON, with entitlement `com.apple.security.automation.apple-events` |
| Info.plist | `LSUIElement = YES` (no Dock icon); `NSAppleEventsUsageDescription` ("Used to show and control what's playing in Spotify or Music.") |
| Signing | Apple ID "Personal Team" (free) Apple Development certificate. **Do not use ad-hoc signing**: macOS ties permissions (Automation, Notifications) to the signature, and ad-hoc builds would re-prompt for permissions after every build [Likely]. Not notarized (needs paid Developer ID). |
| Updates (v0.5) | Sparkle 2 via SPM. Feed `appcast.xml` on `main` (raw.githubusercontent), zips on GitHub Releases, EdDSA private key only in the release Mac's Keychain. Automatic checks on by default, toggle in Settings → General. Process in `RELEASING.md`. |
| Version control | git, one commit per completed milestone step |
| Launch at login | `SMAppService.mainApp.register()/unregister()` [Certain] |

**Menu bar icon:** an `NSStatusItem` with "Settings…" and "Quit". It can be hidden in Settings. Right-clicking the open notch shows the same menu, so Settings is always reachable even with the icon hidden.

---

## 2. Architecture

```
App (SwiftUI @main + NSApplicationDelegateAdaptor)
├── ScreenManager           — one NotchController per NSScreen, hot-plug, lid state
│   └── NotchController     — owns NotchPanel (NSPanel) + NotchViewModel for that screen
├── MouseTracker            — global/local mouse monitors → hover state per screen, click-through
├── Services (shared, @MainActor @Observable singletons)
│   ├── MusicHub            — the selected music source; starts it and stops the others (v0.7)
│   ├── MusicPlayer         — shared base: song, progress clock, paused timeout; the views only see `MusicPlaying`
│   │   ├── ScriptedPlayer  — AppleScript players: SpotifyService, AppleMusicService
│   │   └── NowPlayingService — whatever the Mac plays, through NowPlayingHelper
│   ├── AudioService        — CoreAudio volume, mute, output devices
│   ├── BrightnessService   — built-in display brightness (private API, feature-flagged)
│   ├── KeyboardLightService— keyboard backlight (private API, feature-flagged)
│   ├── TimerStore          — up to 3 timer chips (starred or running) + a draft, run state, persistence
│   ├── StopwatchStore      — one stopwatch + laps, persistence
│   ├── AlarmService        — looping alarm sound, ringing state
│   ├── ShelfStore          — in-memory file shelf, AirDrop, Trash
│   └── ColorExtractor      — dominant color from artwork (cached per track)
├── SettingsStore           — AppSettings + Themes (Codable JSON), live-applied
└── SettingsWindow          — SwiftUI Settings scene, sidebar layout
```

Rules:
- All notch windows render **the same shared state**. Hover/open state is **per screen**.
- Services are event-driven. **No polling loops while closed and idle** (see §12).
- Each private-API feature sits behind a protocol with an `isAvailable` check. If unavailable, its UI is removed, not disabled.
- Blocking work (AppleScript, file I/O, image decoding) never runs on the main thread.

---

## 3. Windows, geometry, screens

### 3.1 NotchPanel
- `NSPanel` subclass, `styleMask: [.borderless, .nonactivatingPanel]`, `isOpaque = false`, `backgroundColor = .clear`, `hasShadow = false` (the shadow is drawn in SwiftUI).
- Level above the menu bar: `.statusBar` or `.mainMenu + 3` [Likely]. Pick whichever sits over menu bar items without covering system alerts.
- `collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]`. **Do not** include `.fullScreenAuxiliary` (the notch must disappear in full screen, §3.4).
- `canBecomeKey = false` normally. Allow key only if a text field ever needs it (none in v1).
- The frame is fixed at the **maximum open size**, anchored top-center of the screen. The SwiftUI content draws the visible shape inside it.
- **Click-through:** `ignoresMouseEvents` is toggled by MouseTracker. It is `false` only while the cursor is inside the currently visible notch shape. Everything else passes clicks through to the menu bar and apps below.

### 3.2 Notch geometry
- Real notch: `notchHeight = screen.safeAreaInsets.top`; `notchWidth = screen.frame.width − auxiliaryTopLeftArea.width − auxiliaryTopRightArea.width` [Certain: APIs exist since macOS 12].
- Fake notch (screen without a notch, `safeAreaInsets.top == 0`): height = menu bar height (`screen.frame.maxY − screen.visibleFrame.maxY`, falling back to `NSStatusBar.system.thickness`). Width = the built-in notch width if known, else 185 pt [Guess].
- Expose a debug overlay (Settings → Advanced) that outlines the computed notch rect, closed rect, open rect and hot zone.

### 3.3 Multiple screens
- One NotchController per connected screen. **Default: notch on all screens**, with a Settings option "Main display only".
- Recreate controllers on `NSApplication.didChangeScreenParametersNotification`. Screens are identified by `CGDirectDisplayID`.
- Mirrored displays: one notch only.
- **Lid closed** (no screen with `CGDisplayIsBuiltin == true`): the built-in notch controller is gone. On the remaining notches, the **screen-brightness and keyboard-brightness buttons are removed** and the layout reflows.
- **External screen notch, lid open:** screen brightness button removed (it would control the wrong display), keyboard brightness kept.
- Fake notch when idle: stays visible as a black pill the size of a real notch, so there is something to hover. Setting: "Show fake notch when idle" (default ON).

### 3.4 Full screen
- When a full-screen app occupies a screen, that screen's notch disappears. Other screens are unaffected.
- Primary mechanism: no `.fullScreenAuxiliary`, so the panel does not appear in full-screen Spaces [Likely].
- Fallback if needed (verify in M0): on `NSWorkspace.activeSpaceDidChangeNotification` / frontmost-app change, check via `CGWindowListCopyWindowInfo` whether a layer-0 window covers the full frame of that screen, then fade the panel out.

---

## 4. States & visibility

### 4.1 Closed state
Height = notch height ("as tall as the menu bar"), pure black, merged with the physical notch.

```
 [ cover ]███████ real notch ███████[ bars | time ]
   left wing                          right wing
```

| Situation | Left wing | Right wing |
|---|---|---|
| Nothing playing, nothing running | hidden | hidden → notch shrinks to the real notch (invisible) |
| Music active, no timer/stopwatch running | album cover | animated bars |
| Music active + timer/stopwatch running | album cover | time |
| No music, timer/stopwatch running | hidden | time |

- **"Music active"** = the selected source (§5.1) is `playing`, or `paused` for less than 10 minutes (setting, default 10 min). A paused state shows the cover with the bars frozen and dimmed.
- **Which time is shown:** the running timer with the least remaining time. If no timer is running, the running stopwatch. Paused timers/stopwatch do not show in the closed state.
- Closed time format: `m:ss` under 1 h, `h:mm:ss` above; stopwatch without centiseconds. Updates at **1 Hz** only.
- Wing appear/disappear uses the "wings" spring (§9).

### 4.2 Open state
Triggered by hovering the visible closed shape (or the real notch area when idle) for **0.10 s** (setting). Closes **instantly** when the cursor leaves the open shape (close delay setting, default 0 s).

Do **not** close while:
- a slider drag or other mouse-down that began inside the notch is in progress;
- an alarm is ringing (§7.4);
- the right-click menu or output-device list is open;
- a file drag is in progress over the notch.

### 4.3 Open layout (from the user's drawing)

```
 ╭─fillet                                                              fillet─╮
 │         [⌂|🗂] [☀︎] [⌨︎☀︎] ████ real notch ████ [battery] [⚙︎ settings]          │  ← top bar (height = notch height)
 │ ┌──────────┐  🔈━━━━━━━●━━━━━━  [output]         ┌───────────────────────┐ │
 │ │          │  Song name                          │  [chips / name]       │ │
 │ │  COVER   │  Artist                             │    12:34.56           │ │  ← right tool panel
 │ │          │  ━━━━━━━●━━━━━━━━━━━━━━━━           │  [ctrl] [ctrl] [ctrl] │ │
 │ └──────────┘  1:20                        3:30   └───────────────────────┘ │
 │               ⤮    ⏮    ⏯    ⏭    ⟳                                       │
 ╰────────────────────────────────────────────────────────────────────────────╯
```

- **Two styles (v0.7), Settings › Appearance › Style.** They sit above the theme's Solid/Liquid Glass and decide whether widgets float (the theme file's own `glassButtons` and `floatingWidgets` are kept but no longer used):
  - **Classic:** one continuous panel, Solid or Liquid Glass, with the classic player layout (volume row on top). With Liquid Glass the open panel has the widgets' bevelled edge along its sides and bottom and their soft shadow; the Files tab's drop zones and filled buttons aren't glass, but get the same edge at half strength. The timer/stopwatch and the calendar have no box of their own: like the player, they sit directly on the panel, and the timer's buttons are plain icons (v0.7, user request). The panel on the right always shows the timer/stopwatch.
  - **Widget:** always Liquid Glass; separate floating widgets, see "Widget style" below.
  - **First launch of v0.7** (once, `SettingsStore.convertStyleIfNeeded`): new installs get Classic; people whose notch showed floating widgets in v0.6 get Widget; everyone else gets Classic with their Solid or Liquid Glass.
- Classic default open size: **518 × 176 pt** including the top bar, without the calendar (v0.7, user request: the player is then 302 pt wide, like the media widget; a saved 640, the old default, becomes 518 and other widths are kept). Before: 640 × 176 (the user's own setting, made the default in v0.6; 604 × 176 in v0.4–0.5, 600 × 190 before). Configurable.
- **Widget style (v0.7), sizes at 100 %:** media player 302 × 144, timer/stopwatch 155 × 144, 12 pt apart, 16 pt side margins, 8 pt above and below; default order media, timer/stopwatch, calendar (302 × 144). All three: 783 pt, 815 with the margins. All widgets have the same 26 pt continuous corners. The row is centred under the notch. One size scale (85–125 %) resizes everything; it is reduced by itself on a screen too narrow for the row, and the pills never get taller than the notch.
  - The top-bar pills sit 8 pt from the notch on each side, wherever the widgets are, and grow away from it (the brightness slider opens on the left of its icon).
  - The Files tab and the ringing alarm replace the row; they are never narrower than media + timer.
  - Clicks: only the pills and the widgets' area take them. Hover: the notch also stays open in the see-through space between a pill and a small widget.
  - Media player: cover 118 pt, 13 pt from the left, top and bottom, 13 pt corners (concentric). Right column about 146 pt: title/artist and device button, controls (previous, play, next prominent), song bar, volume.
  - Surface: Liquid Glass on macOS 26; blurred material on macOS 14/15; opaque dark fill with Reduce Transparency. The tint, the glass variant, its transparency and the shadow reach every widget and the pills. The widgets' shadow is the theme's, softened (opacity × 0.8, blur × 3 up to 40, offset × 1.25).
  - When v0.6 floating widgets are converted, the glass is set to Clear at full strength: that's what v0.6 always drew there, whatever the theme said.
- **Paused cover (v0.7, both styles):** the open cover shrinks to 85 % around its centre with a gentle spring, and grows back on play. Not darkened.
- **Floating widgets (v0.6; the Widget style since v0.7, whose sizes above win):** the open notch has no background shape at all: the top-bar groups sit in two glass pills (outer edges aligned with the widgets below) and the music and tool panels are separate clear-glass tiles with a Control Center-style bevel and a soft shadow. The notch shape itself never grows: opening, the widgets spring out of the notch one after the other (Open spring) and the cover grows out of the closed cover; closing, they shrink back (Close spring). The music tile uses an iPhone-player layout: cover as tall as the tile (same gap left, top and bottom), title/artist with a round glass output-device button, big previous/play/next (size from "Music controls" icon size; shuffle/repeat smaller), a thicker progress bar with time left as "−m:ss", and a smaller volume bar at the bottom.
- Top corners have **outward concave fillets** that merge into the menu bar (as in the drawing). Bottom corners are rounded: 26 pt by default since v0.7, like the widgets (before, 5 pt without a slider; a saved 5 becomes 26, other values are kept).
- **Top bar left group** (left of the real notch), default order: Home/Files toggle (Boring-Notch style pair of icons), Screen brightness, Keyboard brightness.
- **Top bar right group** (right of the real notch), since v0.7: Battery (percentage and icon; off by default, also for people updating) and Open Settings (on). The battery follows macOS's power notifications, never polls, and hides on Macs without one. (Before v0.7: Timer and Stopwatch selectors, replaced by the swipe and the dots.)
- **Both groups sit 8 pt from the notch in both styles** (v0.7, user request; before, Classic had them at the ends of the panel). Brightness sliders open on the left of their icon; in Classic, Home/Files slides out of sight meanwhile if there's no room.
- Both groups are reorderable and individually hideable in Settings (§10).
- **Timer/stopwatch pages (v0.7):** a sideways two-finger swipe moves between timer and stopwatch: the page follows the fingers, then snaps; one page per swipe, momentum ignored. Each gesture is locked to one direction from its first 4 pt (`SwipeRouter`, which sees the panel's scroll events before any view), so vertical scrolling still changes the digits and scrolls the laps. Two clickable page dots do the same.
- **Right tool panel on open:** the running timer/stopwatch if any (same priority as §4.1), otherwise the last tool used.

### 4.4 Background & shadow (open state)
- If artwork exists: background = **dominant color of the cover** (§5.4), filling the whole open shape. **No fade around the notch** (removed at the user's request after M3; the earlier oval and short-rectangle fades were tried and rejected).
- No artwork / nothing playing: background = **pure black**.
- Outer shadow under the open notch: theme setting (default black, opacity 0.35, radius 12, y-offset 4 [Guess]), similar to Boring Notch's faint shadow.
- Closed state is always pure black (no tint), so it blends with the notch. Exception: with Liquid Glass it's always glass too (fixed in v0.7; a switch before).
- **Closed wings (v0.6):** sized by their content, no width setting. Left wing = as wide as the closed notch is tall, so the cover has the same gap on every side; right wing = the bars or the time plus the same gap on both sides (resizes as the time gets longer or shorter).
- **Liquid Glass surface (v0.3, user request):** a theme's `surfaceStyle` can be `liquidGlass`. On macOS 26+ the notch shape is drawn with `glassEffect` inside a `GlassEffectContainer` (stable `glassEffectID`), its shape animated with the open/close springs; macOS 14/15 fall back to `.ultraThinMaterial`. Options: variant regular/clear, tint (none or colour + intensity; the artwork colour wins while music plays if "Use artwork colour" is on), dimming layer for legibility, glass when closed (default off). Inside the notch the colour scheme is forced to dark. Inner buttons keep their soft highlights (no glass on glass) except in the Widget style (v0.7; "Control Center style" in v0.6): there panels and filled buttons are glass with a bright bevelled edge, the glass shade can be Automatic (follows the Mac's light/dark mode), Light or Dark, and icons get a soft shadow. The output-device list is glass too, and any click outside it closes it.
- Text/icons stay legible: the dominant color is darkened until white text passes a contrast ratio of 4.5:1 (maximum background brightness, fixed at 20.5 % luminance since v0.7, about 4.1:1; chosen by the user). The limit applies to picked tint colours too.

---

## 5. Music

### 5.1 Data sources
Chosen in Settings › Media Player (v0.7): **Spotify** (default), **Apple Music** or **Now Playing**. The player, closed notch, bars, tint and paused timeout all follow it. Switching applies at once; the other sources stop listening and forget their song. The app never switches source by itself.

**Spotify**, through its AppleScript interface:

- **Never launch Spotify by accident:** before any script, check `NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client")`. `tell application "Spotify"` would start it otherwise [Certain].
- **Change events:** observe `DistributedNotificationCenter` notification `com.spotify.client.PlaybackStateChanged` [Likely]. Its `userInfo` carries state, name, artist, track ID, duration and position. On each event, run one script to refresh the full state.
- **Progress bar:** interpolate locally from `(position, timestamp, isPlaying)`. Resync from the player on each event, when the notch opens, and every 5 s **only while the notch is open and playing**; in between, a light script checks just the position every second (v0.7), because restarting a song with the keyboard's "previous" button sends no event. No timers when closed. While the same track keeps playing, a reported position within 1 s of the local clock is ignored (the script's answer arrives late, and adopting it nudged the knob backwards every 5 s); seeks, track changes, pause/play are always taken.
- Run all AppleScript on **one dedicated serial background queue** (NSAppleScript is not thread-safe). Never block the main thread.
- Properties to read: `player state`, `player position`, `shuffling`, `repeating`, and from `current track`: `id`, `name`, `artist`, `album`, `duration` (ms), `artwork url`.
- Commands: `playpause`, `next track`, `previous track`, `set player position to x`, `set shuffling to bool`, `set repeating to bool`.
- Artwork: download `artwork url` with URLSession, decode off-main, cache in memory by track ID (LRU of 20).
- **Permission:** the first script triggers the macOS Automation prompt. If denied, the media area shows "Allow Spotify control" → opens System Settings › Privacy & Security › Automation.

**Apple Music** (v0.7): the Music app, the same way, with its `com.apple.Music.playerInfo` notification. Never launched by accident either. "Previous" restarts the song first, like the app's own button; repeat switches between all and off. The cover comes from the script (`raw data of artwork 1`); streamed songs may not have one, so after a second try the Now Playing helper is asked, and otherwise the placeholder shows. If the script can't read a streamed song or radio, the notification's title and artist are used.

**Now Playing** (v0.7): whatever the Mac is playing, in any app or browser.
- Since macOS 15.4 normal apps can't use MediaRemote, so the app bundles [ungive/mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) (BSD 3-Clause, `ThirdParty/`, notice shipped in the app), which runs inside `/usr/bin/perl`. Checked in the signed app on macOS 27.3.
- The helper runs only while this source is selected, and reports changes by itself (no polling). It ends with the app, even after a crash or force-quit (it watches a pipe the app holds open).
- Buttons the current player doesn't support are dimmed. Play and pause are sent as separate commands, because some websites (YouTube) ignore the combined one.
- Covers can be small (Spotify gives 144 px), and shuffle/repeat only work when the player reports its mode.
- If the helper can't work (a macOS update can break it): "Now Playing isn't working" with "Try Again", in the notch and in Settings. Once per macOS version, when nothing is playing, the adapter's own check tells silence from being blocked.

### 5.2 Media UI (Home tab)
- Cover (left, rounded; theme radius). Pictures that aren't square, such as video thumbnails, are shown whole inside the same square (v0.7).
- Volume row **directly under the real notch, above the song info**: speaker icon (click = mute toggle), system volume slider, output-device button (§6).
- Song name and artist. Long titles always scroll as a marquee on hover.
- Progress slider (draggable; seeks on release) with current time on the left and length on the right.
- Controls: shuffle, previous, play/pause, next, repeat.
- **Repeat** is an on/off toggle. Spotify exposes only a boolean, so "repeat one track" is not available from the notch [Likely]. Verify in M0; if a three-state value turns out to be readable, show it.
- **Player not running:** placeholder with an "Open Spotify" / "Open Music" button (launches it); messages always name the selected source. Ads, podcasts or local files without artwork: placeholder cover, black background.

### 5.3 Animated bars (closed right wing)
- Fake visualizer, not real audio analysis (decided by the user).
- 5 bars [Guess], random target heights, smooth spring between targets. Color = dominant artwork color (lightened) or theme color (setting).
- Animate **only** when music is playing and the wing is visible; otherwise freeze. Use `TimelineView(.animation(minimumInterval: 1/30))` or equivalent: cap at 30 fps.
- Settings: bar count (3–8, default 4), speed (default 0.3), color source.

### 5.4 Dominant color
- Downscale the artwork to ~40×40, cluster (k-means, k=5), and prefer the largest cluster with saturation > 0.2 and brightness between 0.15 and 0.9. Fall back to the average color.
- Compute off-main and cache by track ID.
- Settings: "Use artwork color" on/off, intensity (0–1), max background brightness.

---

## 6. Audio (system)

CoreAudio, public API [Certain].

- **Device list:** `kAudioHardwarePropertyDevices`, filtered to devices with output streams (`kAudioDevicePropertyStreams`, output scope). Show only connected devices; CoreAudio lists only those.
- **Name and icon:** `kAudioObjectPropertyName`; icon from `kAudioDevicePropertyTransportType` (built-in → laptop speaker, Bluetooth → headphones/speaker, AirPlay → AirPlay, USB/HDMI → cable/display).
- **Current device:** `kAudioHardwarePropertyDefaultOutputDevice`. Clicking another device in the list sets it as default.
- **Volume:** `kAudioHardwareServiceDeviceProperty_VirtualMainVolume` on the default output device. **Mute:** `kAudioDevicePropertyMute`. Devices with no software volume (some HDMI) → slider disabled with tooltip.
- **Listeners** (`AudioObjectAddPropertyListenerBlock`) for the device list, default device, volume and mute, so the UI follows changes made elsewhere (keyboard keys, Control Center).
- Output picker UI: the button opens an inline dropdown under the volume row, listing devices with a checkmark on the current one. The notch stays open while it is shown.

---

## 7. Tools (right panel)

### 7.1 Timers
Redesigned in v0.4 at the user's request (replaces the 5 named presets).
- **Chips = timers.** Up to **3 chips** on top of the timer box, in 3 equal slots, in the order they were added. A chip is a timer that is **starred** (kept, shows its length, e.g. "5:00") or **started** (running/paused/ringing: shows its live countdown and a dot — accent when running, dim when paused, red when ringing). **Several timers can run at the same time** (one per chip).
- **+ chip:** same shape as the timer chips, in the next free slot whenever there are fewer than 3 chips. It starts a **new timer** (the "draft") with the last length set; the + is highlighted while the draft is the one shown. Start (▶) makes the draft a running chip; the star keeps it. Selecting another chip lets an untouched draft go.
- The middle shows the **selected** timer. While it's idle its length is set right there: hovering a number (hours, minutes or seconds) gives it a soft highlight; scrolling over it or dragging it up/down changes it (up = more; 1 h / 1 min / 1 s steps, 1 s – 23:59:59). **Click/tap to round:** on the hours, minutes and seconds become 00; on the minutes, the seconds become 00 (nothing if that would leave 0:00). No arrows or extra buttons (arrows were tried and rejected by the user). On a starred timer this changes its saved length.
- **Star:** keeps the selected timer as a chip; star again to un-star (an idle un-starred timer leaves the chip row). A timer that wasn't starred leaves the chips once it has ended and the alarm is stopped (or it's reset while another chip is shown).
- **At most 3 chips**: starring or starting a 4th shows a short message "3 timers already saved" (≈1.6 s) over the chip row. Settings › Timers lists the starred timers with Remove.
- Controls: **Start/Pause** and **Reset** (panel buttons, bottom row) and a **plain star** symbol with no box **right of the time** (outline = not saved, filled = saved); an equal empty space on the left keeps the time centred.
- State: `idle | running(endDate) | paused(remaining) | ringing`.
- Scheduling: a single task that sleeps until the nearest `endDate`, recomputed whenever a timer changes and on `NSWorkspace.didWakeNotification`. No per-second ticks unless a time is visible.
- **Persistence and reboot behaviour:**
  - App running, timer ends → ring (§7.4).
  - Mac was asleep when it ended → ring on wake.
  - App was not running (quit/reboot) when it ended → on next launch, post a notification "⏲ <length> timer ended at HH:MM" and set that timer to idle. No ringing.
  - Still running across a reboot (end date in the future) → keeps counting down (wall-clock `endDate`).
- Migration: from v0.3, the selected preset becomes the shown timer (no stars); from the early-0.4 single timer, its starred lengths become starred chips.

### 7.2 Stopwatch
- One stopwatch. State: `idle | running(startDate, accumulated) | paused(accumulated)`, plus `laps: [TimeInterval]`.
- Controls: Start/Pause, Lap, Reset. Reset clears everything; no lap history is kept.
- Display: `mm:ss.cc` (h:mm:ss.cc after 1 h), refreshed at ~30 Hz **only while open and visible**.
- Laps: the last lap shows small under the main time. Hovering the time shows a scrollable list of all laps.
- Survives reboot: wall-clock based (`startDate`), so time keeps counting while the Mac is off.

### 7.3 Counters
Removed in v0.7. A saved state whose last tool was the counter opens on the timer.

### 7.4 Alarm
- When a timer ends: `AVAudioPlayer` loops the selected sound (`numberOfLoops = -1`) **until dismissed**.
- The notch **opens automatically on the screen where the mouse is**, showing the timer's length and a large **Stop** button. It does not close on mouse-leave while ringing.
- Several timers ringing at once: their lengths are listed, and one Stop dismisses all.
- Stop from any screen's notch stops it everywhere. The sound plays once (not once per screen).
- Settings: sound chosen from `/System/Library/Sounds` or a user-imported audio file (copied into Application Support), preview button, alarm volume (relative).
- If the app cannot play sound (e.g. the output device disappears), post a notification as a fallback.

### 7.5 Calendar (v0.7)
- **Data:** EventKit, full access to events and reminders. Read off the main thread, and only while a calendar is on screen; changes made meanwhile mark it as old. Follows EventKit's change notification, midnight and time-zone changes.
- **Permission:** never asked at launch. Asked by the widget's "Allow calendar access" button or when the calendar is switched on in Settings. If refused, the widget says so with a button to System Settings.
- **Look:** month (bold) and year top left; day disc beside them; below, the selected day's list: a bar in the calendar's original colour, title on up to two lines, location, start and end times. All-day events first. Events that ended today are dimmed. Reminders have a round checkbox in their list's colour. Reminders already done (option) and declined invitations aren't shown; one ticked in the notch stays until the list is shown again. Clicking an event opens it in Calendar. The list starts at the first event that hasn't ended, ignoring all-day ones (option).
- **Day disc:** 10 days back to 10 ahead, drawn as the rim of a disc seen from the front. A sideways two-finger swipe anywhere on the calendar turns it (vertical scrolls the list, same `SwipeRouter` as §4.3); it glides, settles on a day, gives way softly at the ends, ticks the trackpad once per day. Clicking a day turns to it. Opening the notch goes back to today. Flat, without glide, with Reduce Motion.
- **Where:** Widget: on by default. Classic: off by default; a 240 pt block right of the timer/stopwatch, and the open notch gets that much wider (never wider than the screen).

---

## 8. Files tab (shelf, AirDrop, Trash)

Modelled on Boring Notch's shelf.

- **Opening by drag:** while the user drags files (pasteboard `.drag` contains file URLs) over the notch's hot zone, the notch opens **immediately (no 0.1 s delay)** directly on the Files tab.
- **Shelf:** dropped files are stored as **references** (URLs, security-scoped bookmarks not needed: no sandbox), shown as a horizontal scrolling row of QuickLook thumbnails (`QLThumbnailGenerator`) with names. Hovering an item shows an ✕ to remove it; "Clear all" button.
- **Drag out:** items can be dragged from the shelf to Finder or any app (`NSItemProvider` with the file URL).
- **Not persistent:** the shelf empties on quit/reboot (user's choice).
- **AirDrop zone:** dropping files on it, or clicking it with shelf items selected, calls `NSSharingService(named: .sendViaAirDrop)?.perform(withItems:)` [Certain].
- **Trash zone:** dropping files on it (from the shelf **or straight from Finder**) calls `FileManager.default.trashItem(at:resultingItemURL:)` immediately. No confirmation, no undo (user's choice). Files trashed from the shelf are also removed from the shelf. On failure (e.g. network volume), shake the zone and show a short error.
- Files only in v1. Dropped text or images from browsers are ignored (possible v2).

---

## 9. Animations

All springs use SwiftUI springs. Since v0.6 Settings shows only **Open** and **Close**, each with `duration`, `bounce` and "Reset to default" (the advanced editor and the preview were removed at the user's request). The other springs keep their values without settings. Open and Close drive the shape, the cover and (with floating widgets) the widgets. In Widget the cover opens at the Open speed but without its bounce (v0.7.1): it travels the furthest, so the bounce looked like a twitch.

| Animation | Default (response / damping); since v0.6 the user's own tuning |
|---|---|
| Open | 0.40 / 0.78 |
| Close | 0.30 / 0.90 |
| Closed wings appear/disappear | 0.40 / 0.80 |
| Brightness slider expand/collapse | 0.12 / 1.5 |
| Tab switch (Home ↔ Files, tool switch) | 0.35 / 0.90 |
| Alarm auto-open | 0.32 / 0.65 |

Also configurable: hover-open delay (default 0.08 s since v0.6) and close delay (default 0 s).

**Brightness controls (top bar):** hovering the screen-brightness or keyboard-brightness icon expands it horizontally into a slider capsule (neighbouring icons slide aside); leaving collapses it.

---

## 10. Settings window

The window opens at 820 × 680 pt and can't be made smaller than 720 × 572 pt (v0.7).

A macOS-style window (SwiftUI, sidebar navigation like System Settings). Changes apply **live**.

1. **General:** launch at login (toggle), show notch on all screens / main display only, show fake notch when idle, menu-bar icon on/off, "paused music stays visible for N minutes".
2. **Appearance (v0.7):** a **live preview** pinned at the top, then the options.
   - **Preview:** the real notch views, scaled to fit, over a drawn wallpaper, with an Open / Closed switch (some options only show when closed). macOS draws glass differently inside a normal window, so the preview lives in its own transparent panel attached to the Settings window; that panel ignores the mouse, so nothing in it can control music, timers or reminders. Sample song when no music is active, sample events without calendar access. In Widget, dragging a widget reorders the row.
   - **Style:** Classic / Widget.
   - **Classic:** Look (Solid / Liquid Glass); with Liquid Glass: Glass (Regular / Clear), Transparency; Tint; Sliders; Corner rounding (open bottom and top corners, closed bottom corners, cover open, cover closed, buttons); Shadow; Icon size.
   - **Widget:** the three widgets with a switch and arrows (one always stays on); Glass, Transparency; Tint; Sliders; Shadow; Icon size.
   - **Glass:** the names are Apple's (`Glass.regular`, `Glass.clear`), as the user asked. In a floating panel like the notch, Regular lets more shapes through and Clear blurs more, the opposite of glass inside a normal window (checked on macOS 27). (The two names were the other way round until v0.7; saved themes keep the glass they had, so the words in the file are the other way round.) macOS ignores the tint of Regular glass in windows that are never active, like the notch, so there the app draws the tint on top.
   - **Tint:** Clear (plain glass, or black in Solid) / Solid colour / Artwork (the cover's colour while music is active, none otherwise); on glass the cover's colour is brightened up to the readability limit, so dark covers show their hue. It has an intensity that Solid and Liquid Glass each remember. Stored in the older keys: `useArtworkColor` → Artwork, else `glassTintEnabled` → Solid colour, else Clear.
   - **Sliders:** height, knob size, shape, only on hover, knob shadow, fill (white / artwork colour).
   - **No longer in Settings, the same for everyone** (`Theme.withFixedValues`, from `Theme.default`): all text, icon, accent and slider colours, background colour, maximum background brightness, glass shade (Automatic), darkening (none), glass when closed (on).
   - **Themes** have no list any more: the selected theme is the one being edited. Theme files stay on disk, unused values included. "Reset all settings" sets the edited look aside as `default.before-reset.json.bak`.
3. **Notch:** left and right top-bar groups (switch, drag or arrows); bars beside the closed notch (count, speed, colour); size: open width/height in Classic, one widget size in Widget.
4. **Animations:** Open and Close springs (§9), duration and bounce, with reset.
5. **Media Player:** Source: Spotify / Apple Music / Now Playing, with a line explaining the chosen one, and its status when something is wrong (not open, not allowed, not working).
6. **Timers:** starred times (list, remove); alarm sound picker, import, preview; alarm volume.
7. **Calendar:** Show calendar (for the current style; in Widget the same switch as in Appearance); Hide completed reminders (on), Hide all-day events (off), Auto-scroll to next event (on), Always show full event titles (off); then every calendar and reminders list with a switch in its colour (all on at first), or a message and a button when access is missing.
8. **Advanced:** opening and closing (hover delay, close delay); feature report (screen and keyboard brightness, selected media source, calendar, reminders, notifications); debug geometry overlay; open data folder; reset all settings.

Closing the window takes its views down, so nothing keeps drawing.

---

## 11. Persistence

Folder: `~/Library/Application Support/FontaDynamicNotch/`

| File | Content | Write policy |
|---|---|---|
| `settings.json` | `AppSettings` (Codable, versioned with `schemaVersion`) | debounced 0.5 s after change |
| `themes/*.json` | the look (`default.json`), plus any themes made before v0.7 | on save |
| `state.json` | timers (length, run state, starred), selected timer, stopwatch, last selected tool | debounced 0.5 s + on quit + on sleep |
| `sounds/` | imported alarm sounds | on import |

Decoding must tolerate missing keys (defaults) and skip unknown names in saved lists one by one (v0.7), so adding settings later never wipes the user's config.

---

## 12. Performance budget

- **Idle (closed, nothing playing):** ~0% CPU. Only event monitors and notification observers are active; no timers.
- **Closed + music playing:** bars at ≤ 30 fps only while visible; closed time at 1 Hz.
- **Open:** progress interpolation and stopwatch at ≤ 30 Hz. In Widget with Liquid Glass the whole panel is redrawn on every frame while open (`GlassRedraw`, v0.7.1): without it the glass shows a vertical line where macOS redrew only a part. Nothing runs when closed.
- Memory: aim for < 100 MB [Guess]. Artwork cache capped (§5.1).
- Verify with Instruments (Time Profiler, Allocations, Energy) in M10.

**MouseTracker:** `NSEvent.addGlobalMonitorForEvents(matching: [.mouseMoved, .leftMouseDragged])` plus a local monitor. Global mouse-moved monitoring does not require Accessibility permission [Likely]; verify in M0. Fallback: poll `NSEvent.mouseLocation` at 20 Hz. (v0.7) It stops listening while one of the app's own menus is open, because the global monitor takes the mouse moves the menu needs and its highlight lags. It resumes when the menu closes. So hovering the notch doesn't open it while a menu is open.

---

## 13. Private APIs (isolated, feature-flagged)

These may break with a macOS update. Each one is wrapped so that a failure only removes its button.

| Feature | Mechanism | Confidence |
|---|---|---|
| Built-in display brightness | `dlopen` `/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices`; `DisplayServicesGetBrightness(CGDirectDisplayID, *Float)` / `DisplayServicesSetBrightness(CGDirectDisplayID, Float)` on the display where `CGDisplayIsBuiltin` is true | [Likely] |
| Keyboard backlight | `CoreBrightness.framework`, class `KeyboardBrightnessClient` via the Objective-C runtime: the built-in keyboard's ID (`copyKeyboardBacklightIDs` + `isKeyboardBuiltIn:`), read `brightnessForKeyboard:`, set `setBrightness:fadeSpeed:commit:forKeyboard:` (fallback `setBrightness:forKeyboard:`). The control is never disabled for `isBacklightSuppressedOnKeyboard:`: it's also true at level 0 and while idle-dimmed, and setting from there works (a v0.4 build that disabled it left users unable to turn the light back on). Re-probed after 5 s if not ready at launch (v0.4, after a macOS 15 report) | [Likely] |

Brightness sliders must also follow changes made with the keyboard keys: re-read the value when the slider appears, no polling.

---

## 14. Permissions summary

| Permission | When asked | If denied |
|---|---|---|
| Automation → Spotify or Music | first script, for the selected source only | media area shows "Allow Spotify control" / "Allow Music control" |
| Calendars and Reminders (v0.7) | "Allow calendar access" in the notch, or switching the calendar on in Settings | the calendar shows a message and a button to System Settings |
| Notifications | first time a fallback notification is needed (or at first launch from Settings) | alarm still rings; missed-timer notices are lost |
| None for mouse tracking, CoreAudio, AirDrop, Trash | — | — |

---

## 15. Milestones

Each milestone ends with a build the user runs, plus a short checklist of what to test, in plain language.

- **M0 – Setup & risk checks.** Install XcodeGen, generate the project, signing with the Personal Team, git init. Small test harness (debug menu) that checks on macOS 27.2.1: (a) display brightness get/set, (b) keyboard backlight get/set, (c) Spotify AppleScript read/control + PlaybackStateChanged notification + whether repeat is boolean, (d) global mouse-moved monitor without extra permission, (e) panel hidden in full-screen Spaces without `.fullScreenAuxiliary`. **Report results to the user before continuing.**
- **M1 – Notch window & geometry.** Panel per screen, real/fake notch, debug overlay, hot-plug, lid-closed detection, full-screen hiding, click-through.
- **M2 – Hover & shape.** Notch shape with top fillets, closed↔open springs, 0.1 s hover delay, instant close, the close-blocking rules from §4.2, shadow.
- **M3 – Spotify.** SpotifyService, Home tab media UI, closed wings (cover + bars), dominant-color background (no notch fade).
- **M4 – Audio.** Volume slider, mute, output-device dropdown, listeners.
- **M5 – Brightness.** Screen + keyboard hover-to-slider controls, feature flags, per-screen/lid rules.
- **M6 – Timers & alarm.** 5 presets, chips, start/pause/reset, concurrent timers, alarm sound and auto-open, persistence and reboot rules, closed-state time priority.
- **M7 – Stopwatch & counters.** Laps, hover lap list, multiple counters, persistence.
- **M8 – Files tab.** Drag-to-open, shelf, drag-out, AirDrop, Trash.
- **M9 – Settings window.** All sections in §10, themes with JSON import/export, module reorder, launch at login, live apply.
- **M10 – Polish & performance.** Instruments pass, edge cases below, app icon.

---

## 16. Edge cases checklist

- Player closed / opened / quit while the notch is open; switching source while something plays; ads; podcasts; local files without artwork.
- Track change while dragging the progress slider.
- Screen connected/disconnected while open; lid closed while an alarm is ringing; display scaling changed.
- Sleep/wake with running timers and stopwatch; system clock or time-zone change.
- Timer ending while the length is being edited or a chip is clicked; two timers ending in the same second.
- Mission Control / Space switching; Stage Manager; "Automatically hide menu bar" enabled.
- Very long song/artist names; very long timer names.
- Dragging a folder or many files to the Trash zone; files on read-only/network volumes.
- AirDrop with nobody nearby.
- Output device with no volume control; Bluetooth device disconnecting while selected.
- Private APIs unavailable → buttons removed and layout reflowed.
