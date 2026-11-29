# RACING LEGENDS

**Stylized 3D Arcade Drift & Circuit Racing Game** built with **Godot 4**.

Every single 3D model, texture, icon, sound effect, and synthwave racing music track in this repository is 100% originally created and bundled via reproducible pipelines (`tools/`).

---

## Features (v3.0.0 Mega-Update)

- **6 Iconic 3D Circuits** (all playable in **Normal** and **Mirror ⇄** layouts!) with elevation changes, banked corners, automatic sharp-turn chevron signage, and glowing boost pads:
  1. **Coastal Sunset** — Golden-hour coastal highway with palm trees, ocean sailboats & flowing sweepers
  2. **Alpine Pass** — Bavarian mountain circuit with dramatic elevation climbs, snow-dusted pines, chalets & hairpins
  3. **Sakura Harbor** *(NEW)* — Spring Japanese waterfront framed by cherry blossom trees, floating pink sakura petals, crimson Torii gates & a coastal lighthouse
  4. **Canyon Rush** — Red rock desert speedway with high-speed banked drift bowls & mesas
  5. **Neon Metro** — Midnight cyberpunk expressway with glowing neon arches, skyscrapers & tight chicanes
  6. **Volcano Caldera** *(NEW)* — Dramatic obsidian volcanic rim overlooking a pulsing molten lava lake, glowing obsidian arches & rising volcanic embers
- **5 Handcrafted 3D Vehicles + 4×3 Garage Performance Tuning**: `SOLARIS GT`, `KAZE DRIFTER`, `TITAN V8`, `AERO VECTOR`, `APEX PROTOTYPE` — upgrade **Engine, Turbo, Handling & Drift Kit** up to Level 3 in the 3D Showroom Garage (with live stat bar updates, paint liveries & interactive **Rev Engine** flame test).
- **Dynamic Weather System**: Race in **Clear**, **Rain** (wet glossy asphalt, rain streaks, tire mist spray & slicker wet grip), **Snow** (frosty surface & snowfall), or **Fog** on any circuit.
- **6 Game Modes**:
  - **Grand Prix Championship** (6-round points cup across all 6 circuits!)
  - **Online Multiplayer** (Zero Port-Forwarding via Cloudflare Quick Tunnels + 4-Digit Host PIN, now with **Race & Elimination**, **Weather & Mirror sync**, **Fair Stock Cars** toggle, **Lobby & In-Race Chat / Quick Emotes (`1`–`4`)**, and **Live Spectator Camera (`C`)**)
  - **Single Race** (custom circuit, car, laps, weather, mirror, Easy / Normal / Pro AI)
  - **Elimination / Knockout** (last-place car eliminated every 18 seconds until 1 Legend remains!)
  - **Drift Attack** (90-second solo sideways combo challenge with `×1`–`×5` multipliers & Gold/Silver/Bronze medals!)
  - **Time Trial** (solo hotlapping with medals & translucent **Ghost Car** replay)
- **Pro-Motorsport HUD, Juice & 10 Achievements**: F1-style live standings tower, rear rival proximity warning arrows, finish-line slow-motion + victory confetti + cinematic orbit camera, live 4-sector splits, and **10 unlockable Achievements** with Credit rewards & toast popups.
- **Accessibility & Localization**: Live **English & Deutsch** UI switching, `km/h` & `mph` toggle, Colorblind HUD palettes, click-to-rebind keyboard controls, and full out-of-the-box **Gamepad/Controller** support.

---

## Controls

| Action | Keyboard (Default) | Gamepad / Controller |
|---|---|---|
| Accelerate | `W` / `Up Arrow` | `R2` / Right Trigger |
| Brake / Reverse | `S` / `Down Arrow` | `L2` / Left Trigger |
| Steer | `A` `D` / `Left` `Right` | Left Stick / D-Pad |
| Drift / Handbrake | `Space` | `B` / `L1` |
| Nitro Boost | `Shift` / `N` | `A` / `R1` |
| Switch Camera (Chase / Hood / High) | `C` | `Y` |
| Look Back | `B` | — |
| Reset Car to Track | `R` | `X` |
| Pause | `Esc` / `P` | `Start` |

---

## Downloads (All 6 Desktop Formats via GitHub Actions)

The workflow `.github/workflows/build-release.yml` automatically tests, compiles, and packages **Racing Legends** for all major desktop platforms:

| Platform | Package Format | How to Install / Run |
|---|---|---|
| **macOS** (Apple Silicon & Intel) | `.dmg` | Open `.dmg`, drag **Racing Legends.app** to **Applications** |
| **Linux** (Universal) | `.flatpak` | `flatpak install RacingLegends-*.flatpak && flatpak run com.racinglegends.RacingLegends` |
| **Linux** (Debian / Ubuntu) | `.deb` | `sudo apt install ./RacingLegends-*-linux-amd64.deb` then run `racing-legends` |
| **Linux** (Portable) | `.AppImage` | `chmod +x RacingLegends-*.AppImage && ./RacingLegends-*.AppImage` |
| **Windows 64-bit** (Portable) | `.exe` | Double-click `RacingLegends-*-windows-x86_64.exe` directly |
| **Windows 64-bit** (Installer) | `.msi` | Double-click `RacingLegends-*-windows-x86_64.msi` for Start Menu & Desktop setup |

All 6 packages (plus `SHA256SUMS.txt`) are downloadable from the **Artifacts** tab of every **Build & Package All Platforms** workflow run — and automatically attached to **GitHub Releases** whenever a `v*` tag is pushed or **Run workflow** is triggered with `create_release: true`.

---

## Automated Testing & Asset Pipeline

- **Automated Godot CI Tests** (`.github/workflows/ci-test.yml`): Headless asset import verification, unit tests for splines, vehicle physics, drift-boost, barrier & car-to-car collisions, AI full-lap completion simulation, Save/Load + Ghost replay persistence, all-scene instantiation smoke tests, plus an Xvfb + Mesa 3D Visual Screenshot Smoke Test!
- **Asset Generators** (`tools/`):
  - `python3 tools/generate_textures.py` — textures, banners & PNG/ICO/ICNS icons
  - `python3 tools/generate_models.py` — glTF 2.0 (`.glb`) 3D cars, wheels & biome props
  - `python3 tools/generate_audio.py` — synthesized SFX & 4-track electronic soundtrack
  - `python3 tools/validate_project.py` — fast static consistency check
