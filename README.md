# GopsMacIsland

GopsMacIsland turns the top edge of your Mac’s main display into a small control panel. Hover over the notch to start a Focus timer, switch headphones, check your next meeting or grab a recent screenshot. On a display without a notch, use the top centre of the screen.

**Version 1.7.2** · Apple silicon · macOS 14 or later · SwiftUI and AppKit

**[Download GopsMacIsland for Mac (.dmg)](https://github.com/KenilGopani/GopsMacIsland/releases/download/v1.7.2/GopsMacIsland-1.7.2-arm64.dmg)** · [Release notes and checksum](https://github.com/KenilGopani/GopsMacIsland/releases/tag/v1.7.2)

<img src="docs/images/drawer.png" width="542" alt="Focus panel with a 25-minute timer and quick controls for Focus, Privacy, Output and Note">

[Install](#install) · [First launch](#first-launch) · [Features](#features) · [Shortcuts](#shortcuts) · [Privacy](#privacy) · [Updates](#updates) · [Troubleshooting](#troubleshooting)

## Install

### Install from the DMG

You need a Mac with an Apple chip (M1 or newer) running macOS 14 or later. No Terminal, Xcode or developer tools are needed for this download.

1. [Download the DMG](https://github.com/KenilGopani/GopsMacIsland/releases/download/v1.7.2/GopsMacIsland-1.7.2-arm64.dmg) and double-click it in Downloads.
2. Quit any running copy of GopsMacIsland. Drag **GopsMacIsland.app** onto the **Applications** shortcut in the disk image.
3. Eject **GopsMacIsland 1.7.2** in Finder. Open **Applications** and double-click **GopsMacIsland**.
4. Hover at the top centre of the main screen or press **Control + Option + Space**.

**First launch warning** — This build is ad hoc signed and has not been notarized by Apple. If macOS cannot verify the developer, review [Apple’s guidance](https://support.apple.com/en-us/102445). Only if you trust the download, go to **System Settings → Privacy & Security** after the failed launch and choose **Open Anyway** for GopsMacIsland if offered. Stop if macOS reports malware or a damaged app.

### If you downloaded the source code

You’ll need an Apple silicon Mac, write access to `/Applications` and Apple’s Swift compiler with the **macOS 26 SDK or newer** to compile the Liquid Glass code. The built app runs on macOS 14 or later. No Homebrew, browser extension or third-party packages are required.

1. Download the project using **Code → Download ZIP** on GitHub and unzip it, or use an existing checkout.
2. Open **Terminal**. If you don’t have the developer tools, run `xcode-select --install` and wait for installation to finish. Check the SDK with `xcrun --sdk macosx --show-sdk-version`. If it’s older than 26, update the Command Line Tools or use a recent Xcode installation.
3. In Terminal, type `cd` followed by a space. Drag the extracted folder containing [Update.command](Update.command) and [build.sh](build.sh) into Terminal, then press Return.
4. Run these commands from that folder while signed in to your Mac’s desktop.

```sh
chmod +x build.sh Update.command
./Update.command
```

Despite its name, **Update.command also handles the first install**. It compiles the app, signs it locally, runs the self-test, installs it in `/Applications`, verifies the signature and opens it. Look for `Installed GopsMacIsland in Applications.` in Terminal.

To try the app without installing it, run `./build.sh` instead of `./Update.command`, then open `build/GopsMacIsland.app` in Finder.

## First launch

1. Hover over the **centre of the notch** or press **Control + Option + Space**. The app lives at the top of the screen, so you won’t see a regular Dock window.
2. Select **Focus**, choose **25** and click **Start**. Move the pointer away. The countdown stays visible, with controls at the sides to pause, resume or add five minutes.
3. Hover over the centre to reopen the panel. Pull down on the header or click the chevron to reveal **Focus**, **Privacy**, **Output** and **Note**.
4. Click the pin to keep the panel open. Press **Esc** to close it.

The gear opens **Settings**. To start the installed copy automatically, turn on **Launch at Login** under **Login & Alerts**. Approve it in macOS Login Items if prompted. To quit, select **Quit GopsMacIsland** in the Settings sidebar.

## Features

### Playback and devices

- **Now Playing** controls the active macOS player when the local queue is empty. In **Settings → Playback**, enable **Read system track info when available** to request titles, artwork and playback position. Browser players can show only generic controls even when Control Centre displays a title.
- **Local audio** lets you select one or more files with the folder button. Swipe across the music card to skip tracks. Embedded artwork and the waveform depend on the file. You can enable media keys for local playback with a generic title.
- **Devices** lets you change the Mac’s sound output, adjust volume or mute supported outputs. The local player has a separate volume control.
- **AirPods and Bluetooth** show connection cards and available battery readings. Enable **Paired Bluetooth audio** in Devices and allow Bluetooth access. Connect to an already paired device, then choose it as the sound output if needed. A dash means the device hasn’t reported that level.

<img src="docs/images/connection.png" width="386" alt="Sample AirPods Pro connection card with separate battery levels for the left earbud, right earbud and case">

### Time, meetings and alerts

- **Focus and alarms** support preset or custom timers and an option to keep the Mac awake during focus. Keep the app running for alarms. A sleeping Mac may alert after waking.
- **Today** shows calendar events for the next 24 hours and opens supported meeting links when you choose **Join**.
- **Smart notifications** show charging changes, full charge and low battery alerts at 20% and 10%. Optional USB monitoring lasts until quit. Volume and brightness indicators depend on hardware support.
- **Activities** let you cycle through up to eight items submitted by Apple Shortcuts. To try one, enable **Accept alert and activity links from other apps** in **Settings → Login & Alerts**, then use the **Open URLs** action in Shortcuts with the following URL.

```text
gopsmacisland://activity?title=Laundry&detail=Dryer&minutes=45&id=dryer
```

Append `&progress=0.5` to the example URL and open it again to update the same activity. Open `gopsmacisland://activity?id=dryer&end=1` to finish it. Use `gopsmacisland://notify?title=Demo&body=Ready` for a brief alert. Any app or website that can open these links can supply display text while enabled. Use nonsensitive labels. These activities don’t mirror iPhone notifications.

### Files, notes and windows

| Tool | How to use it |
| --- | --- |
| File shelf | Drop files onto the shelf. Drag them out or right-click for Quick Look, Open, AirDrop or Remove. Undo restores the last shelf removal or clear. It cannot undo Finder changes. |
| Screenshot shelf | Choose **Watch screenshots** and select your screenshot folder. The shelf keeps up to 12 new images named with the “Screenshot ” or “Screen Shot ” prefix. Choose the folder again after restarting. |
| Floating note | Keep a plain-text note handy. You can also paste one image for the current session. |
| Clipboard | Enable recording to search, preview, pin and copy up to 50 entries. Optional rich copies include small images and file references. |
| Reopen apps | Enable tracking to reopen one of the last ten closed apps. Unsaved work isn’t restored. |
| Desktops | View window outlines and app icons, then click to activate an app. Use Mission Control to move windows between Spaces. |

### Appearance and gestures

<img src="docs/images/settings.png" width="720" alt="Appearance settings showing the live island preview, three shapes, five themes and animation controls">

Choose **Notch + Midnight Black** for solid black. **Liquid Glass** uses native glass when expanded on macOS 26 or later. **Floating** leaves a small gap below the menu bar. Older systems use a material background. Reduce Transparency gives the panel an opaque base.

Choose Midnight Black, Frosted Glass, Ocean Blue, Emerald or a custom accent. Adjust width, height, corner radius and animation speed in the live preview. Optional effects include Living Light, adaptive colours, particles and trackpad haptics. Reduce Motion limits animations.

- Swipe horizontally over the header to change tabs. Pinch inward to collapse.
- Use **Minimal mode** to keep the compact view focused on timers, alarms and privacy.
- Change full-screen auto-hide and compact controls under **Settings → Behaviour**.
- The experimental lock card can show generic playback, timer or alarm details. macOS may suppress it. Enabling locked playback controls lets anyone at the Mac operate playback.

*Images use the app’s preview mode. The AirPods readings are simulated and the previews use opaque backgrounds for glass surfaces.*

## Shortcuts

| Keys | Action |
| --- | --- |
| Control + Option + Space | Show or hide the island |
| Control + Option + N | Open the floating note |
| Control + Option + V | Open clipboard history |
| Control + Option + Z | Show recently closed apps |
| Control + Option + P | Toggle manual privacy |
| Command + , | Open Settings while the island has focus |
| Command + P | Pin the first clipboard search result in Clipboard |
| Esc | Close the panel |

## Privacy

GopsMacIsland runs in the [macOS App Sandbox](sandbox.plist) without network client or server entitlements. It includes no telemetry or automatic updater. macOS and other apps can still sync data through services such as iCloud and Universal Clipboard. Opening files, joining meetings and using AirDrop hand content to the relevant system service or app.

- **Before sharing your screen**, check that privacy mode is on. Use **Control + Option + P** to toggle it. Privacy mode masks sensitive tabs, hides floating utilities and pauses clipboard and screenshot collection. It doesn’t erase history or hide other apps. Automatic sharing detection can miss sessions. Optional camera detection checks activity without reading frames.
- **Clipboard recording starts off.** History stays in memory and clears on quit or when recording is disabled. Password filtering can miss secrets. Clearing history leaves the system clipboard unchanged.
- **Notes** are saved as plain text in local preferences without separate encryption. Avoid storing passwords or recovery codes.
- **Files** use read-only access to items you select. The screenshot watcher checks the selected folder for new files and creates thumbnails locally. It doesn’t need Screen Recording permission.
- **Calendar** requires full calendar permission from macOS. The app only reads upcoming events. Disable the feature to stop queries or revoke access in **System Settings → Privacy & Security**. Bluetooth access is optional.

## Updates

**DMG installs** — Download the new DMG from [GitHub Releases](https://github.com/KenilGopani/GopsMacIsland/releases/latest). Quit the app, repeat the installation steps and choose **Replace** when Finder asks. Keep the old DMG if you want to roll back.

**Source installs** — Get the newer source folder and run `./Update.command` from it, or double-click the script in Finder if it’s executable. The script builds and tests the new copy, saves the existing app to `build/previous-<timestamp>.zip` in that folder, quits the old copy, replaces it and relaunches.

**Save anything temporary first.** Note text and appearance preferences persist. Running timers, clipboard history, shelf references and session-only settings reset when the app quits. The backup contains the app only.

To roll back, quit GopsMacIsland, unzip the desired backup and replace the copy in Applications. Open it again from Applications.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| Hover doesn’t open the island | Aim for the top centre of the main display. In Floating mode, try the pill or the gap above it. In full screen, hold briefly or press Control + Option + Space. Check **Settings → Behaviour** for auto-hide. |
| A shortcut doesn’t work | Check whether another app or macOS already uses the same key combination. |
| Terminal reports “Permission denied” | Check that you’re in the project folder and run the `chmod` command above. If you can’t write to Applications, try the build-only option. |
| The compiler can’t find `glassEffect` | Check the active SDK version with `xcrun --sdk macosx --show-sdk-version`. The build needs SDK 26 or later even when targeting an older Mac. |
| Track details, battery levels or desktops are missing | Check the relevant opt-in and permissions. MediaRemote, SkyLight and DisplayServices are private interfaces. Availability can change with macOS, the player or the device. |

## Verify a local build

Run these commands in the source folder from a logged-in desktop session.

```sh
./build.sh
codesign --verify --strict build/GopsMacIsland.app
codesign -d --entitlements - build/GopsMacIsland.app
build/GopsMacIsland.app/Contents/MacOS/GopsMacIsland --self-test
```

The self-test checks panel geometry, interrupted animations, hover bounds, timer controls, privacy, clipboard handling, the screenshot watcher and simulated device events. It doesn’t validate physical accessories, live playback, global shortcut conflicts or real screen sharing.

## Credits

[Veylit](https://github.com/code-savan/veylit) inspired the island design. Portions of [Controls.swift](Controls.swift), [DesktopMap.swift](DesktopMap.swift) and [Pods.swift](Pods.swift) adapt Veylit code under the [Veylit contributors’ MIT license](Veylit-LICENSE.txt). The build includes that notice.
