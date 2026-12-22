# Padbury Clock Revived

English | [简体中文](README_CN.md)

![macOS](https://img.shields.io/badge/macOS-13.0%2B-informational)
![Swift](https://img.shields.io/badge/language-Swift-orange)
![License](https://img.shields.io/github/license/Skeaner/Padbury-Clock-Revived)
![Latest Release](https://img.shields.io/github/v/release/Skeaner/Padbury-Clock-Revived)

<img src="screenshots/screenshot-0.png" width="100%">

A minimalist macOS clock screensaver forked from [Kamik423/Padbury-Clock-Revived](https://github.com/Kamik423/Padbury-Clock-Revived), originally inspired by [Robert Padbury](https://twitter.com/Padbury)'s [Padbury Clock](https://padbury.app).

This fork builds on the clean, native Swift screensaver with Fliqlo-inspired rounded flip-clock cards, a top date and weekday display, an adaptive anti-burn-in wave sweep, and automated macOS Universal Binary releases via GitHub Actions.

## Features

- **Fliqlo-Style Background Cards** *(optional)*: Rounded-rectangle cards for hours, minutes, and optional seconds with a subtle horizontal flip-clock hinge line and built-in AM/PM badge in 12-hour mode.
- **Top Date & Weekday Display** *(optional)*: Clean, borderless `yyyy-MM-dd EE` date line above the clock that automatically follows your macOS system language (e.g. `2026-12-22 Tue` or `2026-12-22 周二`).
- **Anti-Burn-In Wave Effect** *(optional)*: Periodically sweeps a multi-layered translucent sine wave across the full screen at 60 FPS (while idling at 1 FPS for low power usage). Adapts automatically to Dark, Light, and Night Time modes, with configurable interval (`1 / 5 / 10 / 15 / 30 / 60 min`) and an instant **Preview** button in settings.
- **Themes & Night Time Mode**: Supports Dark, Light, and dynamic System appearance, plus a Night Time Mode that renders the clock in red from 10:00 PM to 6:00 AM.
- **Customizable Typography**: Choose between San Francisco, SF Mono, SF Rounded, New York, and Neue Helvetica (Padbury Original) with dynamic font weight selection.
- **Flexible Layout**: 12h/24h time, optional seconds, optional colon separators, customizable footer text, and a Main Screen Only option for multi-display setups.

<img src="screenshots/screenshot-1.png" width="32%"> <img src="screenshots/screenshot-2.png" width="32%"> <img src="screenshots/screenshot-3.png" width="32%">
<img src="screenshots/screenshot-4.png" width="32%"> <img src="screenshots/screenshot-5.png" width="32%"> <img src="screenshots/screenshot-6.png" width="32%">

## Installation

1. Download [the latest release (`Padbury.Clock.Revived.saver.zip`)](https://github.com/Skeaner/Padbury-Clock-Revived/releases/latest/download/Padbury.Clock.Revived.saver.zip) from the [Releases page](https://github.com/Skeaner/Padbury-Clock-Revived/releases).
2. Unzip the archive and double-click `Padbury Clock Revived.saver` to install it into macOS System Settings.
3. Open **System Settings -> Screen Saver -> Padbury Clock Revived** and click **Options...** to customize your clock.

> **macOS Gatekeeper Note:** Because community release builds are ad-hoc signed rather than notarized with a paid Apple Developer ID, macOS may prompt that the developer cannot be verified on first launch. To allow it:
> - Go to **System Settings -> Privacy & Security** and click **Open Anyway**, or
> - Remove the quarantine attribute via Terminal before opening:
>   ```bash
>   xattr -dr com.apple.quarantine "/path/to/Padbury Clock Revived.saver"
>   ```

## Automated Build & Release (GitHub Actions)

This repository includes a manual release workflow at [`.github/workflows/release.yml`](.github/workflows/release.yml):

1. Open the **Actions** tab in GitHub and select **Build and Release**.
2. Click **Run workflow** and enter a semantic version number (e.g. `1.3.0` or `v1.3.0`), plus optional release notes.
3. The workflow builds a Universal Binary (`arm64` + `x86_64`) `.saver` bundle on a GitHub-hosted macOS runner (`macos-15-intel` by default, selectable), applies ad-hoc signing, packages `Padbury.Clock.Revived.saver.zip`, creates and pushes the Git tag (`v<version>`), and publishes a GitHub Release automatically.

## Credits

- Forked from [Kamik423/Padbury-Clock-Revived](https://github.com/Kamik423/Padbury-Clock-Revived) by Hans Schülein and contributors.
- Original concept by Robert Padbury ([padbury.app](https://padbury.app)).

## Changelog

### 1.3.0

* Added toggleable Fliqlo-style rounded background cards with center flip-clock divider line
* Added toggleable top date and weekday display (`yyyy-MM-dd EE`, localized to system language)
* Added anti-burn-in full-screen translucent wave sweep with toggle, interval selector (`1`–`60 min`), and live preview button
* Rebuilt the Configure Sheet UI programmatically in Swift
* Added GitHub Actions manual release workflow for Universal Binary `.saver` packaging
* Updated `README.md` and added Chinese documentation (`README_CN.md`)

### 1.2.0 (2026-04-13)

* Added an optional footer message
* Updated for Apple Silicon and macOS 26
* Cleaned up preference persistence and redraw behavior
* Improved screen selection logic for multi-display setups
* Reduced unnecessary redraw frequency for the clock view

### 1.1.4 (2022-03-03)

* Added SF Rounded Font

### 1.1.3 (2022-02-22)

* Added support for dynamic system appearance
* Improved layout constraints for settings screen

### 1.1.2 (2022-02-14)

* Dynamically load font weights and display them in the dropdown
* Compute font size dynamically based on enabled and disabled features
* Compute correct vertical centering instead of guesstimating it

### 1.1.1 (2022-02-10)

* Added option for main screen only
* Matched shade of red to original Padbury Clock
* Neue Helvetica now uses rounded, raised colons (TrueType Stylistic Sets 6 and 17)
* Reduced deployment target to macOS 10.15
* Made SF Mono slightly smaller as not to cut it off with am/pm

### 1.1.0 (2022-02-10)

* Added more font options
* Added GitHub button
* Added version number to settings screen

### 1.0.2 (2022-02-09)

* Added night time mode
* Fixed settings not saving correctly

### 1.0.1 (2022-02-09)

* Rebuilt as Universal Binary

### 1.0.0 (2022-02-08)

* Initial Release

## License

This project is licensed under the [MIT License](LICENSE.md).
