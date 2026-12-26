# Darksidebar-11

<p align="center">
  <img src="assets/preview.png" alt="Darksidebar-11 Preview" width="240" />
</p>

<p align="center">
  <b>Modern, hardware-accelerated multifunctional desktop sidebar for Rainmeter on Windows 11.</b>
</p>

<p align="center">
  <a href="https://github.com/Anilexis/Darksidebar-11/releases/latest"><img src="https://img.shields.io/github/v/release/Anilexis/Darksidebar-11?style=flat-square&color=00B4FF" alt="GitHub release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="License: MIT"></a>
  <a href="https://www.rainmeter.net/"><img src="https://img.shields.io/badge/Rainmeter-5.0%2B-informational?style=flat-square" alt="Rainmeter 5.0+"></a>
  <img src="https://img.shields.io/badge/Windows-10%201903%2B%20%7C%2011%20x64-blue?style=flat-square" alt="Windows 10/11 x64">
</p>

---

<p align="center">
  <a href="#english">English</a> • <a href="README.ru.md">Русская версия</a>
</p>

---

<a name="english"></a>
## 🚀 Features

- **🎨 Modern Windows 11 Glass Aesthetic:** Designed with a 240px clean dark layout (`#121212` with 86% opacity), subtle 1px border, crisp vector `Meter=SVG` icons, and native Rainmeter 5.0 High-DPI / `!SetZoomFactor` scaling.
- **🕒 Precision Analog Clock:** High-precision analog clock with customizable hand thickness and clean digital date.
- **📅 Interactive Calendar:** Full monthly grid, Monday/Sunday first-day toggle, today indicator, previous/next month navigation, national holiday highlights, and quick launcher.
- **⛅ Open-Meteo Weather:** Real-time weather and 3-day forecast via native `WebParser JsonPointer` (no API key required), automatic 2-line word wrapping for multi-word weather descriptions, automatic IP-based location detection on first run, city search, and metric/imperial unit toggle.
- **💾 Dynamic Drive Monitor:** Automatically detects all connected fixed drives (C:, D:, etc.), displays free space and usage percentage bars. Single click opens the drive root in File Explorer.
- **⚡ Zero-Overhead Hardware Telemetry:** Built-in `Measure=Registry` CPU detection + custom NativeAOT in-process plugin (`NvBridge.dll`, .NET 8 x64) for CPU Package temperature, NVIDIA GPU load/temp/VRAM/FPS, with automatic built-in `Measure=UsageMonitor` fallback for AMD/Intel GPUs.
- **🖥️ Smart Display Binding:** Zero-process Lua positioning (`Align.lua`) via `OnDisplayMetricsChangeAction` and `[$Display...]` logical coordinates, binding cleanly to any selected display by name or device ID.
- **⚙️ Built-in GUI Settings:** Interactive configuration panel (accessible via the bottom-right gear icon or right-click) with native `Meter=TextEdit` city search, UTF-8 localization (English/Russian), and `Invisible` power-saving update mode (`Update=1000 | Invisible 10000`).

---

## 📦 Installation

### Option 1: 1-Click Install (.rmskin) — Recommended

1. Download the latest **`Darksidebar-11-v2.0.8.rmskin`** from [GitHub Releases](https://github.com/Anilexis/Darksidebar-11/releases/latest).
2. Double-click the downloaded file.
3. Rainmeter's Skin Installer will open automatically. Click **Install**.
4. The sidebar will immediately appear on your primary screen!

> **Prerequisite:** Requires **[Rainmeter 5.0.0](https://www.rainmeter.net/)** or newer (64-bit Windows 10 1903+ or Windows 11). Rainmeter 4.5.x is not supported starting from v2.0.0.

---

### Option 2: Scoop Package Manager

If you use [Scoop](https://scoop.sh/), you can install and update Darksidebar-11 effortlessly:

```powershell
# 1. Add the Darksidebar-11 bucket
scoop bucket add darksidebar https://github.com/Anilexis/Darksidebar-11

# 2. Install the skin
scoop install darksidebar-11

# 3. Update whenever a new version is released
scoop update darksidebar-11
```

---

## ⚙️ Configuration

Click the **Gear icon** in the bottom-right corner of the sidebar or right-click the skin to open the **Settings** window:

- **Target Monitor:** Choose which display to place the sidebar on (Primary, Secondary, or custom).
- **Placement:** Dock to the Right or Left screen edge with custom margins.
- **Weather & Location:** Search any city worldwide or click *Auto-detect by IP*.
- **Units:** Toggle between Celsius (°C) and Fahrenheit (°F).
- **Calendar & Clock:** Set first day of week (Monday/Sunday) and clock hand thickness (Thin, Normal, Thick).
- **App Launchers:** Assign custom apps to launch when clicking the Calendar or Weather modules.
- **Language:** Seamlessly switch between English and Russian on the fly.

---

## 🛠️ Building from Source

To compile the NativeAOT hardware telemetry plugin and build the `.rmskin` package locally:

1. Clone this repository:
   ```powershell
   git clone https://github.com/Anilexis/Darksidebar-11.git
   cd Darksidebar-11
   ```
2. Build the package using PowerShell:
   ```powershell
   .\build-package.ps1 -Version "2.0.8" -RebuildPlugin
   ```
   The resulting `.rmskin` file will be generated in the `dist/` directory.

---

## 📄 License

Distributed under the [MIT License](LICENSE).
