<div align="center">

<img src="assets/app-icon.png" width="96" alt="Wayline app icon">

# Wayline

<p><b>Take the window seat.</b> A native macOS live wallpaper with 18 rides — fly, ride, drive, sail and sleigh across a desktop that moves with you.</p>

<p>
<a href="https://github.com/JayDev-27/wayline/stargazers"><img src="https://img.shields.io/github/stars/JayDev-27/wayline?style=for-the-badge&color=4D99FF" alt="Stars"></a>
<a href="LICENSE"><img src="https://img.shields.io/github/license/JayDev-27/wayline?style=for-the-badge&color=4D99FF" alt="License"></a>
<img src="https://img.shields.io/badge/platform-macOS%2014%2B-informational?style=for-the-badge" alt="Platform: macOS 14 and later">
<img src="https://img.shields.io/badge/built%20with-Swift%20%2B%20Metal-4D99FF?style=for-the-badge" alt="Built with Swift and Metal">
</p>

<p>
<a href="#-quick-start">Quick start</a> ·
<a href="#-gallery">Gallery</a> ·
<a href="#-journeys">Journeys</a> ·
<a href="#-lock-screen-macos-26">Lock Screen</a> ·
<a href="PLAN.md">Product plan</a>
</p>

<img src="assets/demo.gif" width="100%" alt="Wayline live wallpaper — Coast Road from the front passenger seat, with the roadside scenery streaming past">

<sub>Live capture of <b>Coast Road</b> (car · front passenger seat). The preview uses the same Metal renderer as the desktop wallpaper.</sub>

</div>

## ✨ Why Wayline

- ✈️ **18 rides, 6 ways to travel.** Plane, train, car, motorbike, ship and Santa's sleigh — three themes each, from Alpine Passage to Aurora Crossing.
- 🎬 **A window seat, not a video loop.** Original panoramic artwork is composited in Metal behind a passenger-window foreground — wing, mirror, visor or lounge included — so the world drifts past with real parallax.
- 🖥️ **Desktop-native.** Click-through wallpaper windows sit below your icons, follow your Spaces, and can cover the main display or all displays.
- 🔒 **Lock Screen Aerials on macOS 26+.** One click renders the ride as a silent HEVC Aerial for your Lock Screen and screen saver.
- 🔋 **Polite on battery.** Battery Saver caps animation at 15 fps, and rendering suspends automatically on sleep, lock or an inactive session — resuming on wake.
- 🧭 **Full journeys, menu-bar control.** Fly the complete Taxi → Takeoff → Climb → Cruise → Descent → Arrival sequence if you like, or loop Cruise forever — all from the menu bar.

## 📸 Gallery

<table>
<tr>
<td width="50%"><img src="assets/screenshots/library-plane-alpine.jpg" alt="Alpine Passage — airplane window seat above the Alps at sunrise"><p align="center"><sub><b>Alpine Passage</b> — airplane window seat</sub></p></td>
<td width="50%"><img src="assets/screenshots/library-train-cedar.jpg" alt="Cedar Line — train window seat through a misty redwood forest"><p align="center"><sub><b>Cedar Line</b> — train window seat</sub></p></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/library-car-coast.jpg" alt="Coast Road — front passenger seat on a coastal road at dusk, mirror reflecting the sea"><p align="center"><sub><b>Coast Road</b> — front passenger seat</sub></p></td>
<td width="50%"><img src="assets/screenshots/library-bike-dolomite.jpg" alt="Dolomite Ascent — pillion passenger view through an open helmet visor"><p align="center"><sub><b>Dolomite Ascent</b> — pillion passenger, open visor</sub></p></td>
</tr>
<tr>
<td width="50%"><img src="assets/screenshots/library-ship-atlantic.jpg" alt="North Atlantic — passenger lounge looking out over open water"><p align="center"><sub><b>North Atlantic</b> — passenger lounge</sub></p></td>
<td width="50%"><img src="assets/screenshots/library-sleigh-aurora.jpg" alt="Aurora Crossing — sleigh passenger bench over a snowy village under the northern lights"><p align="center"><sub><b>Aurora Crossing</b> — sleigh passenger bench</sub></p></td>
</tr>
</table>

<sub>All screenshots are real captures of the Wayline library on macOS — the preview and the desktop wallpaper share one renderer.</sub>

## 🧭 Journeys

| Vehicle | Themes |
|---|---|
| ✈️ Plane | Alpine Passage · Moonlit Peaks · Pacific Light |
| 🚋 Train | Alpine Rail · Cedar Line · Dune Express |
| 🚗 Car | Coast Road · Redwood Rain · Painted Desert |
| 🏍️ Motorbike | Dolomite Ascent · Lake Garda · Highland Mist |
| 🚢 Ship | North Atlantic · Fjord Light · Island Waters |
| 🎅 Santa's Sleigh | Aurora Crossing · Winter Forest · Frozen Lake |

Each vehicle has its own seat and its own motion: the car's mirror reflects the passing scenery, the roadside streams faster than the distant terrain, and the motorbike's side-facing camera gently leans behind an open visor.

## 🚀 Quick start

**Requirements:** macOS 14 or later and the Swift Command Line Tools (`xcode-select --install`, if you don't have them).

```bash
git clone https://github.com/JayDev-27/wayline.git
cd wayline
./scripts/build-app.sh
open build/Wayline.app
```

Pick a ride in the library and click **Apply Wallpaper**. The build is ad-hoc signed for local use — follow the [product plan](PLAN.md) for the signed, notarized distribution path.

## 🖥️ Usage

### Desktop wallpaper

Open **Wayline** from the menu bar any time to reopen the library, switch journeys, pause, or remove the wallpaper. Playback settings:

| Setting | What it does |
|---|---|
| Displays | Main display only, or all displays |
| Speed | Journey speed from 0.25× to 2× |
| Battery Saver | Limits animation to 15 frames per second |
| Gentler Motion | Calmer camera movement |
| Open at Login | Launches Wayline when you sign in |

The renderer suspends when macOS reports the display asleep, the screen locked, or the session inactive, and resumes afterwards — preserving a manual pause.

### ✈️ Full flight (Plane)

**Cruise** loops indefinitely. From the flight menu choose **Start Full Flight**, or jump directly to Taxi, Takeoff, Climb, Cruise, Descent or Arrival. The **3D** button opens an interactive model of the jet.

## 🔒 Lock Screen (macOS 26+)

Select a ride in Wayline and use **Lock Screen → Prepare Aerial**. Wayline renders a silent HEVC Aerial and opens macOS Wallpaper settings — select the matching **Wayline** Aerial as your wallpaper, and turn on **Show as Screen Saver** if you want it on the idle screen too. To switch back, choose another wallpaper in System Settings, then use **Restore macOS Gallery** in Wayline.

> [!NOTE]
> macOS controls Lock Screen animation on the awake screen and may show a default picture before first login after a restart. macOS updates can require preparing a ride again; each ride keeps its own movie plus a catalog backup. See [Apple's Aerial wallpaper guide](https://support.apple.com/guide/mac-help/customize-the-wallpaper-on-your-mac-mchlp3013/mac).

## 🧠 How it works

```mermaid
flowchart LR
    A[Panoramas +<br/>window foreground plates] --> B[Metal renderer<br/>shared preview + desktop]
    B --> C[Click-through<br/>desktop windows]
    B --> D[HEVC encoder]
    D --> E[macOS Aerial<br/>Lock Screen + screen saver]
```

Original photographic artwork and a Metal shader (`Sources/Windowflight/Flight.metal`) animate layered scenery plates per vehicle — near roadside, midground and sky move at different rates for genuine depth. The same sampled scene drives the library preview, every desktop display, and the Lock Screen render.

## ✅ Build and verification

```bash
./scripts/build-app.sh   # release build → build/Wayline.app
./scripts/verify-app.sh  # engine checks against the bundled artwork
```

The verifier uses Metal and AVFoundation: it renders every theme and flight phase, checks for moving pixels, and verifies HEVC encoding plus registration in a temporary Aerial catalog.

## 🗺️ Roadmap

- [x] 18 rides across 6 vehicles, desktop + Lock Screen Aerials
- [x] Full-flight timeline, menu-bar controls, Battery Saver
- [ ] Developer ID signing and notarization with a downloadable DMG
- [ ] Public website with motion previews

See [PLAN.md](PLAN.md) for the full product and engineering plan.

## 🤝 Contributing

Issues and pull requests are welcome. Please run `./scripts/verify-app.sh` before submitting, and test on a real Mac if you touch rendering or desktop-window behaviour.

## 📄 License

[MIT](LICENSE) © 2026 JayDev-27. The bundled artwork is original to this project.

<div align="center">
<sub>If Wayline brightened your desktop, consider giving it a ⭐ · <a href="#top">Back to top ↑</a></sub>
</div>
