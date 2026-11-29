# APEX HORIZON

**Stylized 3D Arcade Drift & Circuit Racing Game** built with **Godot 4**.

Every single 3D model, texture, icon, sound effect, and synthwave racing music track in this repository is 100% originally created and bundled via reproducible pipelines (`tools/`).

---

## Features

- **4 Iconic 3D Circuits** with elevation changes, banked corners, automatic sharp-turn chevron signage, and glowing boost pads:
  1. **Coastal Sunset** — Golden-hour Amalfi/Pacific coastal highway with palm trees, ocean sailboats & flowing sweepers
  2. **Alpine Pass** — Bavarian mountain circuit with dramatic elevation climbs, snow-dusted pines, chalets & hairpins
  3. **Canyon Rush** — Red rock desert speedway with high-speed banked drift bowls & mesas
  4. **Neon Metro** — Midnight cyberpunk expressway with glowing neon arches, skyscrapers & tight chicanes
- **5 Handcrafted 3D Vehicles** (`SOLARIS GT`, `KAZE DRIFTER`, `TITAN V8`, `AERO VECTOR`, `APEX PROTOTYPE`) with rotating/steering 3D wheels, suspension body roll & pitch, brake lights, drift smoke, tiered sparks, exhaust flames, and 5 selectable paint liveries each in the **3D Showroom Garage**.
- **3-Tier Drift-to-Boost, Nitro Afterburner & Slipstream Drafting** running on a crisp, deterministic 60Hz arcade-sim physics core.
- **3 Game Modes**:
  - **Grand Prix Championship** (4-round points cup with 5 competitive AI rivals & trophies)
  - **Single Race** (custom track, car, laps, Easy / Normal / Pro AI)
  - **Time Trial** (solo hotlapping with Gold / Silver / Bronze medals & translucent **Ghost Car** replay!)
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

The workflow `.github/workflows/build-release.yml` automatically tests, compiles, and packages **Apex Horizon** for all major desktop platforms:

| Platform | Package Format | How to Install / Run |
|---|---|---|
| **macOS** (Apple Silicon & Intel) | `.dmg` | Open `.dmg`, drag **Apex Horizon.app** to **Applications** |
| **Linux** (Universal) | `.flatpak` | `flatpak install ApexHorizon-*.flatpak && flatpak run com.apexhorizon.ApexHorizon` |
| **Linux** (Debian / Ubuntu) | `.deb` | `sudo apt install ./ApexHorizon-*-linux-amd64.deb` then run `apex-horizon` |
| **Linux** (Portable) | `.AppImage` | `chmod +x ApexHorizon-*.AppImage && ./ApexHorizon-*.AppImage` |
| **Windows 64-bit** (Portable) | `.exe` | Double-click `ApexHorizon-*-windows-x86_64.exe` directly |
| **Windows 64-bit** (Installer) | `.msi` | Double-click `ApexHorizon-*-windows-x86_64.msi` for Start Menu & Desktop setup |

All 6 packages (plus `SHA256SUMS.txt`) are downloadable from the **Artifacts** tab of every **Build & Package All Platforms** workflow run — and automatically attached to **GitHub Releases** whenever a `v*` tag is pushed or **Run workflow** is triggered with `create_release: true`.

---

## Automated Testing & Asset Pipeline

- **Automated Godot CI Tests** (`.github/workflows/ci-test.yml`): Headless asset import verification, unit tests for splines, vehicle physics, drift-boost, barrier & car-to-car collisions, AI full-lap completion simulation, Save/Load + Ghost replay persistence, all-scene instantiation smoke tests, plus an Xvfb + Mesa 3D Visual Screenshot Smoke Test!
- **Asset Generators** (`tools/`):
  - `python3 tools/generate_textures.py` — textures, banners & PNG/ICO/ICNS icons
  - `python3 tools/generate_models.py` — glTF 2.0 (`.glb`) 3D cars, wheels & biome props
  - `python3 tools/generate_audio.py` — synthesized SFX & 4-track electronic soundtrack
  - `python3 tools/validate_project.py` — fast static consistency check
