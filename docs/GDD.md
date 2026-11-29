# RACING LEGENDS — Game Design Document (GDD)

> Structured according to the `game-dev` & `game-from-zero` development methodology.

---

## 1. Core Concept

- **Title**: RACING LEGENDS
- **Elevator Pitch**: A vibrant, stylized 3D arcade-drift circuit racer built in Godot 4 where players master high-speed drift-to-boost cornering, slipstreaming, and nitro management across four iconic global biomes.
- **Genre**: Stylized 3D Arcade Racing / Drift Circuit Racer
- **USP (Unique Selling Points)**:
  - Tactile **3-Tier Drift-to-Boost** system (Blue -> Orange -> Purple drift sparks release escalating mini-turbo bursts on corner exit).
  - **Dynamic Slipstream Drafting** behind rivals builds speed and nitro charge.
  - **Procedural Spline Circuits** with authentic elevation changes, banked curves, automatic sharp-corner chevron signage, and zero physics seam snags.
  - **Time Trial Ghost Replays** — race your own translucent holographic best-lap ghost.
  - Fully cross-platform desktop release (Windows EXE/MSI, macOS Universal DMG, Linux AppImage/DEB/Flatpak) running smoothly at 60-120 FPS.
- **Target Player**: Arcade & sim-cade racing fans who enjoy crisp handling, chasing lap times, and instant "one more race" flow (inspired by *OutRun 2*, *Horizon Chase*, *Ridge Racer*, and *Art of Rally*).

---

## 2. Gameplay Pillars

1. **Flow & Drift Mastery**: Every corner invites an intentional drift; holding drift smoothly rotates the car while maintaining controllable slip angle and charging an exit turbo boost.
2. **Readable Speed**: High-contrast apex curbs, automatic outside-corner chevron signs, dynamic FOV scaling, speed lines, and responsive audio convey velocity clearly at 250+ km/h.
3. **Competitive Pack Racing**: 5 AI drivers with distinct skill curves, racing-line anticipation, overtaking lanes, and clean wheel-to-wheel bumping keep every lap exciting.
4. **Immediate Depth & Replayability**: Quick Single Races, a 4-round Grand Prix Championship, Time Trial Ghost chasing, and a 3D Garage with 5 distinct unlockable cars & paint liveries.

---

## 3. Core Mechanics & Systems

### Driving Physics (Fixed 60Hz Timestep)
- **Throttle & Braking**: Progressive acceleration curve with simulated 6-speed automatic gearbox & RPM curve for engine audio and tachometer feedback.
- **Speed-Sensitive Steering**: High responsiveness at low speeds, smooth stability at top speed.
- **Drift-to-Boost Mechanic**:
  - Triggered by holding Drift (`Space` / Gamepad `B`/`X`/L1) while steering above 65 km/h.
  - Builds drift charge across 3 tiers:
    - **Tier 1 (0.7s+, Cyan sparks)**: +18% mini-turbo burst for 0.65s
    - **Tier 2 (1.6s+, Amber sparks)**: +28% mini-turbo burst for 1.05s
    - **Tier 3 (2.6s+, Magenta sparks)**: +38% mini-turbo burst for 1.50s
  - Drifting also refills Nitro fuel and scores Drift Points (converting to bonus Credits after the race).
- **Nitro Boost**: Press `Shift` / `N` / Gamepad `A`/`R1` to burn Nitro fuel for immediate +32% acceleration & higher top speed ceiling, blue exhaust flames, radial speed lines, and widened FOV.
- **Slipstream Drafting**: Following within 22m directly behind another car builds draft momentum and slowly refills Nitro.
- **Off-Road & Barrier Handling**: Driving onto gravel/grass shoulders applies soft drag and dust particles; hitting guardrails deflects smoothly along the wall tangent with sparks and controlled speed damping (no hard stops or geometry snags).

### Game Modes
1. **Grand Prix Championship**: 4 consecutive races across all 4 tracks with F1-style points (`1st: 10, 2nd: 6, 3rd: 4, 4th: 3, 5th: 2, 6th: 1`), cumulative leaderboard, and Championship Trophy rewards.
2. **Single Race**: Choose Track, Car, Laps (1–5), and AI Difficulty (Easy / Normal / Pro).
3. **Time Trial**: Solo hotlap mode featuring target Gold/Silver/Bronze medal times and a live translucent **Ghost Car** of your personal best lap.
4. **3D Garage**: Turntable showcase of all 5 vehicles with stat comparisons, career credit unlocks, and custom paint liveries.

---

## 4. Progression & Economy

- **Career Credits (`CR`)**: Earned after every race based on finishing position, difficulty multiplier, drift bonus points, and Time Trial medals.
- **Vehicle Roster (5 Handcrafted 3D Cars)**:
  1. **SOLARIS GT** — *Unlocked by default* | Balanced Sports Coupe (Top Speed 78, Accel 76, Handling 80, Drift 78, Nitro 75)
  2. **KAZE DRIFTER** — *Unlocked by default* | Widebody Drift Specialist (Top Speed 74, Accel 80, Handling 85, Drift 95, Nitro 82)
  3. **TITAN V8** — *500 CR* | Heavy Muscle Interceptor (Top Speed 86, Accel 88, Handling 68, Drift 74, Nitro 84)
  4. **AERO VECTOR** — *1,000 CR* | Mid-Engine Track Supercar (Top Speed 92, Accel 86, Handling 92, Drift 84, Nitro 85)
  5. **APEX PROTOTYPE** — *1,800 CR* | Le Mans Cyber Hypercar (Top Speed 98, Accel 94, Handling 90, Drift 88, Nitro 96)
- **Paint Liveries**: Every car supports 5 custom racing color schemes selectable in the Garage at no cost.

---

## 5. Level Design (4 Circuits)

| # | Track | Biome | Difficulty | Signature Features |
|---|-------|-------|------------|--------------------|
| 1 | **Coastal Sunset** | Golden-Hour Pacific Coast | Easy | Wide flowing ocean curves, palm-lined sweepers, gentle hills, fast chicane |
| 2 | **Alpine Pass** | Bavarian Mountain Circuit | Medium | Steep elevation climb & descent, hairpins, snow-dusted pines, mountain chalets |
| 3 | **Canyon Rush** | Red Rock Desert Speedway | Medium-Hard | High-speed banked canyon bends, sandstone mesas, massive drift corners |
| 4 | **Neon Metro** | Midnight Cyber Expressway | Hard | Illuminated skyscraper canyon, glowing neon gantries, tight technical chicanes & high-speed tunnel straight |

---

## 6. UI/UX & Accessibility

- **Main Menu**: Full-bleed vibrant key art + animated live racing backdrop, quick launch buttons (Championship, Single Race, Time Trial, Garage, Settings, Quit).
- **Racing HUD**: Custom vector analog/digital tachometer + speedometer (`km/h` or `mph`), gear indicator, nitro fuel gauge, drift score/tier popup, live standings (`1st / 6`), lap counter, split/best lap timer, real-time 2D track minimap with racer dots, wrong-way warning, and animated 3-2-1-GO countdown lights.
- **Accessibility**:
  - Full **English & German** (`EN` / `DE`) live localization.
  - **Colorblind HUD Presets** (Default, Protanopia, Deuteranopia, Tritanopia).
  - **Unit Toggle** (`km/h` / `mph`).
  - **Control Rebinding** (Keyboard) + full out-of-the-box **Gamepad/Controller** support.
  - Adjustable difficulty (Easy / Normal / Pro) and 3 switchable camera views (`C`).

---

## 7. Art Direction

- Stylized modern arcade 3D visuals with bold color palettes per biome, crisp geometric silhouettes, painted racing liveries, glowing emissive lights (headlights, brake lights, boost pads, neon billboards), particle effects (tire smoke, tiered drift sparks, nitro flames), and dynamic road skid marks.
- Runs on Godot 4's `gl_compatibility` OpenGL 3 renderer for maximum visual consistency and 60+ FPS across Windows, macOS, and Linux (including older/integrated GPUs).

---

## 8. Audio Direction

- **4 Mixer Buses**: `Master`, `Music`, `SFX`, `Engine`.
- **Synthesized Adaptive SFX**: Layered engine audio modulated continuously by RPM and gear shifts, slip-angle modulated tire screech, nitro turbo whoosh, velocity-scaled barrier/car impacts, tiered drift boost chimes, countdown beeps, lap fanfare, and tactile UI clicks.
- **Original Synthesized Soundtrack**: 4 custom-generated synthwave/arcade electronic tracks (Menu Theme + 3 energetic racing themes matched to track biomes).

---

## 9. Technical & Pipeline Summary

- **Engine**: Godot 4.4.1 (GDScript, GL Compatibility renderer).
- **Data-Driven**: Cars, tracks, championship, and translations live in clean JSON files under `game/data/`.
- **Persistence**: Versioned JSON save file (`user://save_data.json`) storing best laps, medals, credits, unlocked cars, livery choices, ghost laps, and user settings.
- **Automated CI/CD**: GitHub Actions runs headless Godot import checks, unit & race simulation tests, and packages all 6 distribution formats (Windows `.exe` & `.msi`, macOS `.dmg`, Linux `.AppImage`, `.deb`, `.flatpak`).
