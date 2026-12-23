# Fonta's Dynamic Notch

🏝️ A "Dynamic Island" for the MacBook notch. Closed, it shows the album cover and animated music bars (or a running timer). Hover it and it springs open with your music, timers and calendar, with the album cover growing out of the closed notch. ✨

| 🫧 Widget style |
|---|
| ![Open notch in Widget style: floating glass widgets with the music player, a timer and the calendar](docs/screenshots/home.png) |

| 🏝️ Classic style, Liquid Glass | ⚫ Classic style, Solid |
|---|---|
| ![Open notch in Classic style: one glass panel](docs/screenshots/classic.png) | ![Open notch in Classic style: one black panel](docs/screenshots/solid.png) |

| ⏱️ Stopwatch | 🌙 Closed |
|---|---|
| ![Open notch with the stopwatch widget](docs/screenshots/stopwatch.png) | ![Closed notch with the album cover and music bars](docs/screenshots/closed.png) |

*Shown over a colourful background, with a made-up song and events.*

## ✨ Features

- 🎵 **Music**: cover, title, artist, progress bar and playback controls from **Spotify**, **Apple Music** or **anything your Mac is playing** (YouTube, Netflix, podcasts…); the background can follow the cover's colour
- 📅 **Calendar**: swipe through the days and see your events and reminders; tick reminders off right in the notch
- 🔊 **Audio**: system volume, mute and output-device picker
- 💡 **Brightness**: screen and keyboard backlight sliders (where macOS allows it)
- ⏲️ **Timers**: set any length right in the notch (scroll or drag a number), up to 3 timers running at once, star the times you use often; alarms, kept across restarts
- ⏱️ **Stopwatch** with laps; swipe sideways with two fingers to move between timer and stopwatch
- 📁 **Files tab**: a temporary file shelf, AirDrop and Trash drop zones
- 🎨 **Two styles, customizable**: Classic or Widget, with a live preview in Settings; tint, transparency, corners, shadow, sliders, icon sizes, the order of buttons and widgets, and the opening and closing animations
- 🫧 **Liquid Glass** (macOS 26+): glass with Control Center's bevelled edges, following your Mac's light or dark mode
- 🔋 **Battery** percentage beside the notch, if you like
- ♿ **Accessibility**: follows Reduce motion and Reduce transparency; VoiceOver labels on every button
- 🖥️ Works on external displays too (draws a virtual notch)

## ⏲️ Timers

The timer has its own panel or widget. While it isn't running, hover the hours, minutes or seconds and **scroll**, or **drag** the number up or down. **Click** the hours or minutes to round them (12:37 → 12:00). Press ▶ to start.

- ⭐ **Star** a time to keep it as a chip at the top of the panel; click a chip to use that time again.
- ➕ adds another timer while others run: up to **3 timers** at once, each chip showing its live countdown.
- 🔔 When a timer ends, the notch opens with an alarm and a big **Stop** button.

## 🎵 Music sources

Choose where the music comes from in Settings › Media Player:

- **Spotify** and **Apple Music**: their Mac apps. macOS asks once for permission to control them.
- **Now Playing**: whatever your Mac is playing, in any app or browser. Buttons the player doesn't support are dimmed. macOS has no official way to do this, so a macOS update could break it; the app then tells you, and the other two sources keep working.

## 📅 Calendar

Turn it on in Settings › Calendar. macOS asks for access to your calendars and reminders; they stay on your Mac. You can hide single calendars, all-day events and completed reminders.

## 🎨 Styles

Settings › Appearance shows a live preview of the notch while you change it.

- 🏝️ **Classic**: one panel around the notch, *Solid* (black) or *Liquid Glass*
- 🫧 **Widget**: separate glass widgets that float under the notch. Choose which ones show, and drag them in the preview to reorder them
- 🪟 **Glass**: Regular or Clear, with a Transparency slider
- 🖌️ **Tint**: none, a colour, or the album cover's colour, with an intensity

**Real Liquid Glass requires macOS 26.** On macOS 14 and 15 a blurred material is used instead.

## 💻 Requirements

- 🍎 **macOS 14 Sonoma or later**, on a **Mac with a notch (Apple Silicon)**. Liquid Glass needs **macOS 26** (blurred material before that)
- ✅ Tested on macOS 27 (MacBook Air M5)
- 🛠️ Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build
- 🎧 For music: the Spotify or Music app, or anything that plays sound with Now Playing

## 📦 Install

1. ⬇️ Download the .zip file of the latest version from the [Releases page](https://github.com/Fonta-lab/FontaDynamicNotch/releases) and unzip it.
2. 📂 Drag **FontaDynamicNotch.app** into your Applications folder.
3. 🔓 The app is not notarized by Apple, so the first launch is blocked. Open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway** (or right-click the app → Open).
4. 🔄 That's the only manual install: from 0.5 on, the app updates itself (menu-bar icon → **Check for Updates…**, or Settings → General → Updates).

## 🔨 Build from source

The Xcode project is generated from `project.yml`.

```sh
brew install xcodegen
git clone https://github.com/Fonta-lab/FontaDynamicNotch.git
cd FontaDynamicNotch
xcodegen generate
open FontaDynamicNotch.xcodeproj
```

In `project.yml`, change `DEVELOPMENT_TEAM` to your own Apple team ID (a free Personal Team works), or switch signing to automatic in Xcode. Then build and run.

macOS will ask permission to control Spotify or Music (Automation), to send notifications and, if you turn on the calendar, to read your calendars and reminders.

## 📝 Notes

- 🔐 The App Sandbox is off: controlling Spotify and Music, Now Playing, brightness control and trashing files need it.
- 🧩 Brightness and keyboard backlight use private macOS APIs and are hidden automatically when unavailable.

## 📄 License

[MIT](LICENSE)

Now Playing uses [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg and contributors (BSD 3-Clause, see [ThirdParty](ThirdParty/THIRD-PARTY-NOTICES.txt)).
