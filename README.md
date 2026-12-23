# Fonta's Dynamic Notch

🏝️ A "Dynamic Island" for the MacBook notch. Closed, it shows the album cover and animated music bars (or a running timer). Hover it and clear Liquid Glass widgets spring out of the notch, like Control Center, with the album cover growing out of the closed notch. ✨


| 🎵 Music and timer |
|---|
| ![Open notch: floating glass widgets with the music player and a timer](docs/screenshots/home.png) |

| ⏱️ Stopwatch | 🌙 Closed |
|---|---|
| ![Open notch with the stopwatch widget](docs/screenshots/stopwatch.png) | ![Closed notch with the album cover and music bars](docs/screenshots/closed.png) |

*Shown with the built-in Default theme (Liquid Glass, floating widgets) over a colourful background. Song title, artist and cover are blurred.*

## ✨ Features

- 🎵 **Spotify now playing**: an iPhone-style music widget with cover, title, artist, progress bar and playback controls; the background can follow the album cover's colour
- 🔊 **Audio**: system volume, mute and output-device picker
- 💡 **Brightness**: screen and keyboard backlight sliders (where macOS allows it)
- ⏲️ **Timers**: set any length right in the notch (scroll or drag a number), up to 3 timers running at once, star the times you use often; alarms, kept across restarts
- ⏱️ **Stopwatch** with laps; swipe sideways with two fingers to move between timer and stopwatch
- 📁 **Files tab**: a temporary file shelf, AirDrop and Trash drop zones
- 🎨 **Fully customizable**: themes (JSON import/export), colors, corner radii, slider and knob style, layout and module order, spring settings for every animation
- 🫧 **Liquid Glass themes** (macOS 26+): clear glass widgets that float under the notch, with Control Center's bevelled glass edges, following your Mac's light or dark mode
- ♿ **Accessibility**: follows Reduce motion and Reduce transparency; VoiceOver labels on every button
- 🖥️ Works on external displays too (draws a virtual notch)

## ⏲️ Timers

The timer lives in the notch's right-hand panel. While it isn't running, hover the hours, minutes or seconds and **scroll**, or **drag** the number up or down. **Click** the hours or minutes to round them (12:37 → 12:00). Press ▶ to start.

- ⭐ **Star** a time to keep it as a chip at the top of the panel; click a chip to use that time again.
- ➕ adds another timer while others run: up to **3 timers** at once, each chip showing its live countdown.
- 🔔 When a timer ends, the notch opens with an alarm and a big **Stop** button.

## 🎨 Themes

Settings › Appearance lists the built-in **Default** theme plus your own. Default uses Liquid Glass with floating widgets (glass also when closed) and can be edited directly; **Reset to Original** brings back its original look, and **Duplicate** makes a separate copy. Switch its Surface to *Solid* for the classic black notch. Every theme can be exported and imported as JSON.

A theme's **Surface** is either *Solid* or *Liquid Glass*. Glass options:

- 🌗 **Glass shade**: Automatic (follows your Mac's light or dark mode, like Control Center), Light or Dark
- 🫧 **Glass**: Regular (adapts to what's behind) or Clear (more see-through)
- 🎚️ **Transparency**: a Clear ↔ Tinted slider, like the one in macOS's own Appearance settings
- 🖌️ **Tint**: none or a colour, with an intensity. With *Use artwork colour* on, the album cover's colour tints the glass instead while music plays (your tint shows only when nothing is playing)
- 🌗 **Darken for legibility**: a dark layer that keeps text readable over bright windows
- 🎛️ **Control Center style**: glass panels and buttons with bright bevelled edges, and icons that look pressed into the glass
- 🪟 **Floating widgets**: no background panel when open; the widgets float under the notch and pop out of it
- 🌙 **Glass also when closed**: the closed notch is glass too (on in the Default theme); off keeps it black like the real one

Corner rounding and shadow apply to the glass too. **Full Liquid Glass requires macOS 26.** On macOS 14 and 15, glass themes fall back to a blurred material.

## 💻 Requirements

- 🍎 **macOS 14 Sonoma or later**, on a **Mac with a notch (Apple Silicon)**. Liquid Glass themes need **macOS 26** (blurred material before that)
- ✅ Tested on macOS 27 (MacBook Air M5) and macOS 15
- 🛠️ Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen) to build
- 🎧 Spotify desktop app for the music features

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

On first launch macOS will ask permission to control Spotify (Automation) and to send notifications.

## 📝 Notes

- 🔐 The App Sandbox is off: Spotify scripting, brightness control and trashing files need it.
- 🧩 Brightness and keyboard backlight use private macOS APIs and are hidden automatically when unavailable.

## 📄 License

[MIT](LICENSE)
