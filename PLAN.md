# Windowflight product plan

The original roadmap is preserved below. See [the current build guide](README.md) for shipped features and Lock Screen setup.

Windowflight is a macOS live-wallpaper app built around taking a passenger seat and watching the world go by. The first release takes you through one complete Alpine flight. Subsequent releases add a car, motorbike, ship, and Santa’s sleigh. The website follows a tested, signed Mac build.

[Railpaper’s site](https://railpaper.pages.dev/) and [its repository](https://github.com/kunal-png/railpaper) are references for the experience of looking out a window and controlling the ride from the menu bar. Windowflight uses a native renderer and original visual assets. The plane experience centers on a passenger’s view through the cabin window, with the wing and world beyond it. A separate exterior preview shows the whole aircraft.

## Start with the app

The local prototype ships one scene, **Alpine Passage**. It has a native preview window, a click-through desktop view, Window Seat and Open Sky views, Sunrise and Blue Hour treatments, pause, and a 15 fps battery setting. The scene uses a foreground passenger window and wing plate, a slowly moving landscape, and separately animated mist. It is the desktop and art-direction prototype for the full flight.

Run it on macOS with Swift Command Line Tools.

```sh
./scripts/build-app.sh
open build/Windowflight.app
```

Click **Apply Wallpaper**. Use the airplane in the menu bar to reopen the library, pause the flight, remove the wallpaper, or quit. The app draws its own desktop windows. Closing those windows reveals the previous system wallpaper. The local bundle uses an ad hoc signature. Public distribution needs Developer ID signing and notarization.

## Plane release

### The experience

1. Open the Library to a live preview of Alpine Passage. The preview uses the same scene, camera, and settings as the wallpaper.
2. Start in **Window Seat**, beside a large cabin window with the wing visible. **Open Sky** offers an unobstructed view of the same landscape at passenger eye level. In the Library, an **Exterior** preview shows the selected aircraft from a slow quartering angle. Both wallpaper views keep the passenger perspective.
3. Choose **Auto**, **Sunrise**, or **Blue Hour** lighting. Auto follows the authored route lighting. Battery Saver and Hold Frame are available without leaving the preview.
4. Apply to one display or all displays. The menu bar gives direct access to pause, camera, route, and remove. Audio is opt-in and muted at first launch.
5. Leave it running. The long cruise cycle has few conspicuous changes. Choose **Full Journey** to fly the departure-to-arrival sequence once. Arrival holds on the apron. Replay is explicit.

### Alpine Passage storyboard

Use a fictional airport pair and aircraft livery. Keep one coherent route geography, prevailing light direction, and camera height across views.

| Beat | Starting duration | View and motion |
| --- | --- | --- |
| Taxi | 35 sec | Taxi lights and apron markings slide past the window. Gentle turns swing the background behind the wing. |
| Takeoff | 30 sec | Runway markings rush past beneath the wing, then the ground drops away. The wing flexes gently and the horizon stays within a comfortable range. |
| Climb | 75 sec | Trees and valleys fall away. A brief, soft cloud layer joins the runway and cruise views. The flaps retract in view as the aircraft climbs. |
| Cruise | 6 min per cycle | Cloud banks cross the foreground, high ridges recede past the horizon, and the airframe banks gently. Aim for a seamless loop with no visible terrain wrap. Full Journey plays one cycle. |
| Descent | 80 sec | Valleys return, warm lights become visible below, and the flaps extend as the approach lights slide into view. |
| Arrival | 55 sec | The runway rises to meet the window view, spoilers deploy on touchdown, and a slow taxi ends with a still view across the apron. |

Block all six beats in gray materials before detailing the aircraft. Match camera timing between views to within one rendered frame. Camera changes crossfade from the current position in the route. Prototype the cruise seam and takeoff motion before animating the rest.

### Build the full plane

Create an original fictional twin-engine passenger jet in Blender. Start with a simple coherent silhouette. Establish a common origin, aircraft axes, a meter scale, and named anchors for each camera. Verify proportions in side, top, and three-quarter views.

- **Airframe** includes fuselage, windscreen, wings and winglets, tail, nacelles, pylons, wheels, struts, and gear doors. Name moveable parts and place pivots at their hinges. Rig gear, doors, flaps, and fans independently so the route can drive each action. Bake materials and limit transparent surfaces to glass and essential effects.
- **Passenger cabin** gets a detailed window surround, curved glazing, softly lit wall trim, and the wing from a fixed row. Match the wing and engine placement to the exterior model. Anchor the camera at a seated eye height and pick a row just ahead of the wing so the landscape still dominates. Keep glass reflections weak enough to read through and let the wing shadow and cabin light follow the same sun.
- **Cameras** live on the same aircraft transform. Store anchors, field of view, and per-display crop rules. Preserve the same side-facing eye line when toggling the window frame. Use restrained banking and a steady head position in the default cruise. Add a Reduced Motion setting with a fixed horizon and no roll.
- **Lighting** shares sun direction, exposure, atmospheric haze, and cabin accent lighting across views. Keep the upper and right-hand parts of the composition readable for desktop icons. Review 16:9, 16:10, 21:9, and vertical crops.
- **Environment** uses far sky and terrain plates, a middle depth layer for mountain ridges, and low-resolution soft cloud fields upscaled in the compositor. For takeoff and arrival, add reusable 3D runway, terrain, approach lights, and apron sets for true perspective near the ground.
- **Exports** keep the editable .blend master, texture sources, and asset credits. Bake approved textures and animation clips into versioned runtime assets. Test one glTF proof with cameras, materials, and gear animation before writing a runtime import path. Bake window and wing foreground layers from the approved model for a lightweight cruise mode. Keep flight phases that need articulated parts on the animated path. [Blender glTF export documentation](https://docs.blender.org/manual/en/latest/addons/import_export/scene_gltf2.html)

The visual checkpoint is a 20-second sequence rendered from Window Seat, Open Sky, and the Library's exterior preview using the same timeline. Review airframe continuity, the apparent direction of movement, the cloud seam, and legibility on a desktop with files present. Target a 4K master for landscape and passenger cabin source art. Choose textures and render scale independently at runtime.

## Application design

| Module | Interface | Responsibility |
| --- | --- | --- |
| Flight timeline | Select a route, seek to a timestamp, and sample a frame | Map a monotonic clock to route position, camera transforms, lighting, and named animation cues. Use a route seed for reproducible environmental variation. Never advance by counting frames. |
| Scene renderer | Present a sampled frame to a surface with a quality preset | Own Metal pipelines, texture residency, per-view composition, materials, and device recovery. Use progressive detail for preview, wallpaper, and battery. |
| Desktop controller | Apply or remove a session on selected displays | Own AppKit desktop-level windows, click-through input, geometry, Spaces, hot-plug, and lifecycle. Rebuild changed displays without restarting the route. |
| Route library | List journeys, load a compatible route, and return its bundled fallback on failure | Validate IDs and assets, load the current and next scene, and keep a usable bundled route after failures. |
| Preferences | Read and persist user choices | Store selected route, per-display camera, lighting, quality, and opt-in launch behavior. Keep runtime pause and suspension separate so wake respects a manual pause. |

Keep the preview and desktop on a shared timeline. The view receives a scene sample and render settings through one small interface. Prefer authoring vehicle motion as named animation cues and curves. Give the renderer a vehicle-specific implementation only where an effect needs it.

AppKit places click-through windows below desktop icons. MetalKit draws to each window and can switch between timed and explicit drawing. macOS owns the underlying wallpaper. Display changes, system sleep, and inactive sessions pause or reconfigure rendering. Desktop-window behavior needs physical testing across supported versions and display configurations. [Desktop window level](https://developer.apple.com/documentation/coregraphics/cgwindowlevelkey/desktopwindow) · [MetalKit drawing modes](https://developer.apple.com/documentation/metalkit/mtkview/)

Develop on Apple silicon with macOS 14 as the provisional minimum. Publish only the OS and hardware combinations tested before release. Add launch at login through an opt-in setting once restore and crash behavior are verified. [Apple Service Management](https://developer.apple.com/documentation/servicemanagement/smappservice)

### Route packs

Keep the first release offline and bundled. Each pack describes a schema version, stable route and vehicle IDs, available cameras and aspect ratios, a timeline with named cues, an asset index, quality tiers, and credits. Runtime assets are data. Validate compatibility and asset budgets before activation. A failing wallpaper camera returns to Window Seat and a failing optional pack returns to Alpine Passage.

When a second vehicle ships, introduce a signed catalog and staged downloads if needed. Validate hashes and sizes, activate only a fully verified pack, retain the previous valid pack, and allow optional offline removal. Keep the installer release independent from pack updates.

## Milestones and acceptance

Planning estimate for the plane beta is five to eight weeks for one developer and artist working together, subject to art iteration and the results of desktop and GPU profiling. The first week should turn that range into a capacity estimate using actual render and asset-production times.

| Order | Work | Exit condition |
| --- | --- | --- |
| 1 | Desktop prototype and art direction | Preview and wallpaper render the same scene. Apply, pause, remove, and quit work on the development Mac. |
| 2 | Complete aircraft and shared camera proof | Approved airframe silhouette, three views of the same 20-second timeline, proof that glass and rigging export correctly. |
| 3 | Full route and quiet cruise | Every route beat is playable. Cruise repeats cleanly. Camera switches preserve phase and manual pause is stable. |
| 4 | Wallpaper integration and profiling | Hot-plug, Spaces, sleep and wake, battery mode, display scale, and failure recovery pass on the supported matrix. |
| 5 | Flight beta and packaging | One bundled route works offline. Accessibility passes, clean installs and removal pass, and a signed, notarized DMG opens on a clean Mac. |
| 6 | Vehicle expansion | Each pack meets the same route, desktop, motion, performance, and framing checks. |
| 7 | Website | Start after the first signed, tested plane app. Publish its actual download, requirements, screenshots, and a browser preview from exported app art. |

### Verification and performance

- **Desktop lifecycle**. Test one built-in display, built-in plus external, an external display positioned left of the primary, mirroring, and a rotated display. Verify icons remain clickable, drag selection works, and windows cover the wallpaper normally. Check Mission Control, Stage Manager, Spaces, full-screen apps, display disconnects, sleep, lock/unlock, and force quit.
- **Timeline**. Test pause and resume drift, cue ordering, cruise loop seams at 15 and 30 fps, camera changes during transitions, and system sleep while manually paused. A sequence rendered twice at the same seed and timestamp should reuse the same positions and cue state.
- **Performance**. On the M2 baseline, target sustained 30 fps, GPU p95 under 16 ms at the selected desktop resolution, and 15 fps on battery with a visibly smooth route. Use ≤250 MB combined steady app memory on one display as an initial budget. Keep two route segments resident, draw no active Metal frames during sleep, and track thermal behavior over 30 minutes. Record CPU, GPU, memory, dropped frames and energy before raising effects quality. These are targets to profile.
- **Accessibility**. Run keyboard and VoiceOver passes, use readable control labels and status text, honor Reduce Motion, and offer a static hold or remove action. Verify the preview remains useful at the minimum window size.
- **Distribution**. Run clean install and removal tests, test corrupt or missing content, and sign with Developer ID and hardened runtime before notarizing and stapling the DMG. Publish release notes and checksums alongside the download. [Apple notarization guide](https://developer.apple.com/documentation/security/notarizing-macos-software-before-distribution)

### Lock screen

The app-first release covers the desktop. After beta, investigate a separate, opt-in screen saver using Apple's ScreenSaver framework and evaluate its behavior around lock and wake on verified macOS versions. Keep this work independent from the desktop renderer's launch and recovery. The desktop implementation requires no Screen Recording access or changes to Apple’s Aerial files. [Apple Screen Saver framework](https://developer.apple.com/documentation/screensaver)

## Vehicles after the plane

| Vehicle and first route | Signature camera | Motion and transitions |
| --- | --- | --- |
| Car · Coastal Blue Hour | Front passenger view past the side mirror | Road curvature, tunnel entry and exit, coastal haze, passing light across the glass. |
| Motorbike · Mountain Pass | Pillion passenger’s view to the side through an open helmet visor | The nearby road passes faster than the distant landscape. |
| Ship · North Atlantic | Passenger lounge window and open deck | Slow swell, horizon stabilization for Reduced Motion, water wake, fog clearing at a harbor. |
| Santa’s sleigh · Aurora Crossing | Passenger bench overlooking the runners | Snow, a soft aurora, moonlit rooftops, and gradual altitude changes. |

Use the car as the first test of the route format. It exercises a continuous horizon at ground level and a foreground occlusion in the tunnel while reusing the same preview, pause, apply, and desktop controls.

## Website after the first Mac release

Use the finished app as the source of visual truth. Export clean video loops and stills from approved routes. Start the site with a lightweight poster, an optional motion preview that respects reduced-motion settings, and a download tied to the signed release. Only build an interactive web renderer once the app is stable and the preview justifies it. A shared asset and route format makes this possible without placing a browser runtime in the Mac app.

## Prototype art

The shipped foreground and landscape were generated with the built-in ImageGen tool. The passenger window PNG retains the generated alpha. The landscape was converted to JPEG for the app bundle.

- [PassengerWindow.png](Sources/Windowflight/Resources/PassengerWindow.png). A wide, photorealistic passenger-side cabin window with molded trim, a transparent view aperture, and part of the wing in the foreground.
- [Sunrise.jpg](Sources/Windowflight/Resources/Sunrise.jpg). A photorealistic 29,000-foot Alpine panorama at sunrise, with a slate-to-apricot sky, stratocumulus, low sun on the left, and snowy peaks on the right.

<details>
<summary>ImageGen prompts</summary>

**Passenger Window**

> Use case: photorealistic-natural. Generate a wide 16:9 foreground plate with true transparent alpha for a premium macOS live wallpaper. The viewer is a seated AIRPLANE PASSENGER directly beside ONE large side window, looking squarely through the window at eye level, row just in front of a passenger jet's wing. One big rounded-rectangle opening, the shape of a Boeing 787-style tall passenger window viewed slightly wide-angle close enough that it occupies about 72 percent of frame WIDTH and 93 percent of frame HEIGHT; its left and right edges are gently curved. The window fills the scene beautifully and lets the viewer clearly enjoy the outside world. Recognizable two soft beveled off-white window surrounds, slim cabin wall edges and a compact sill, gentle sunrise reflected warmly from left. Realistic molded ivory plastic bay and dark muted cabin edges in peripheral vision, cinematic editorial composition, no seats, no people, no pilot, no dashboard, no text, no screen. Design the pane as a physically empty alpha hole for compositing. The ONLY solid shape projecting into the transparent opening is the visible silvery aircraft wing, seen out the side by the passenger. Wing root starts at the far lower right edge of the window, then swept tapered wing extends diagonally into the LOWER RIGHT quarter and ends in a compact rose-red upward winglet at around 64 percent of image width and 65 percent of image height. Wing has a realistic airfoil and a softly lit satin aluminum top. Wing tip fully visible and surrounded by actual transparent alpha. All space around the wing and wholly inside the window is truly transparent, NO scenery, NO sky, NO green screen, NO reflections, NO window glass texture. Fill the space around the window with opaque plausible airplane cabin walls that extend to all canvas edges. Focus on being an unmistakable passenger's view through one large window opening. Output wide 16:9 with an intact, prominent window frame and actual transparency in the view aperture.

**Sunrise**

> Use case: photorealistic-natural. Full-bleed wide 16:9 scenic aerial photograph at 29,000 feet for an elegant premium Mac wallpaper. Sunrise over a sea of stratocumulus and Alpine summits, from an airliner looking straight ahead outside. Top half clean deep slate-blue sky which transitions to pale apricot and ivory immediately above a far level horizon around 44% from the top. Sun very soft and low well off-center toward the left, broad layered pale ivory and peach cloud banks drift out toward the horizon, snowy peaks seen through patches below on the lower right. The foreground is mostly mist over real valleys, restrained contrast, cinematic realistic atmospheric perspective and panoramic wide-angle composition. Muted, warm pale golden light on the left, soft blue shadows, see real cloud and icy rock detail. A calm pristine sky and natural landscape from edge to edge. No aircraft, no wings, no windows, no cockpit, no text, no border, no logo, no watermark.

</details>
