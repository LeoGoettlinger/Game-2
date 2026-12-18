<p align="center">
  <img src="game/assets/ui/title_bg.png" alt="Racing Legends Banner" width="100%" />
</p>

<h1 align="center">RACING LEGENDS</h1>

<p align="center">
  <strong>Stylized 3D Arcade Drift &amp; Circuit Racing Game built with Godot 4</strong><br/>
  6 Circuits (Normal &amp; Mirror) • 5 Tunable 3D Cars • Dynamic Weather • Elimination &amp; Drift Attack • Zero-Port-Forwarding Online Multiplayer
</p>

<p align="center">
  <a href="https://github.com/LeoGoettlinger/Game-2/releases/latest">
    <img src="https://img.shields.io/badge/Release-v3.0.2-ff4b2b?style=for-the-badge" alt="Release v3.0.2" />
  </a>
  <img src="https://img.shields.io/badge/Engine-Godot%204.4.1-478cbf?style=for-the-badge" alt="Godot 4.4.1" />
  <img src="https://img.shields.io/badge/Platforms-macOS%20%7C%20Linux%20%7C%20Windows-00d4ff?style=for-the-badge" alt="Platforms" />
  <img src="https://img.shields.io/badge/Tests-CI%20Verified-22c55e?style=for-the-badge" alt="CI verified" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-fbbf24?style=for-the-badge" alt="MIT License" />
  </a>
</p>

---

## Download & Play

Grab the ready-to-play desktop build for your OS from the **[Latest GitHub Release (v3.0.2)](https://github.com/LeoGoettlinger/Game-2/releases/latest)**:

| Platform | Package Format | How to Install / Run |
|---|---|---|
| **macOS** (Apple Silicon & Intel) | `.dmg` | Open `RacingLegends-3.0.2-macos-universal.dmg`, drag **Racing Legends.app** to **Applications** |
| **Windows 64-bit** (Installer) | `.msi` | Double-click `RacingLegends-3.0.2-windows-x86_64.msi` for Start Menu & Desktop setup |
| **Windows 64-bit** (Portable) | `.exe` | Double-click `RacingLegends-3.0.2-windows-x86_64.exe` directly — no installation needed |
| **Linux** (Universal) | `.flatpak` | `flatpak install RacingLegends-3.0.2-linux-x86_64.flatpak && flatpak run com.racinglegends.RacingLegends` |
| **Linux** (Debian / Ubuntu) | `.deb` | `sudo apt install ./RacingLegends-3.0.2-linux-amd64.deb` then run `racing-legends` |
| **Linux** (Portable) | `.AppImage` | `chmod +x RacingLegends-3.0.2-linux-x86_64.AppImage && ./RacingLegends-3.0.2-linux-x86_64.AppImage` |

> Every desktop installer bundles official `cloudflared` for instant zero-config online hosting (and portable `.exe` auto-downloads it on first Host click). Verify downloads with `SHA256SUMS.txt`.

---

## Circuits (12 Layouts: 6 Circuits × Normal & Mirror ⇄)

| Coastal Sunset | Alpine Pass | Sakura Harbor *(NEW)* |
| :---: | :---: | :---: |
| <img src="game/assets/textures/thumb_coastal.png" alt="Coastal Sunset" width="280" /> | <img src="game/assets/textures/thumb_alpine.png" alt="Alpine Pass" width="280" /> | <img src="game/assets/textures/thumb_sakura.png" alt="Sakura Harbor" width="280" /> |
| Golden-hour coastal highway with palm trees, ocean sailboats & flowing sweepers | Bavarian mountain circuit with dramatic elevation climbs, chalets & hairpins | Japanese spring harbor framed by cherry blossoms, floating petals, Torii gates & lighthouse |

| Canyon Rush | Neon Metro | Volcano Caldera *(NEW)* |
| :---: | :---: | :---: |
| <img src="game/assets/textures/thumb_canyon.png" alt="Canyon Rush" width="280" /> | <img src="game/assets/textures/thumb_neon.png" alt="Neon Metro" width="280" /> | <img src="game/assets/textures/thumb_volcano.png" alt="Volcano Caldera" width="280" /> |
| Red rock desert speedway with high-speed banked drift bowls & canyon mesas | Midnight cyberpunk expressway with glowing neon arches, skyscrapers & chicanes | Volcanic obsidian rim overlooking a pulsing molten lava lake, glowing arches & rising embers |

---

## Key Features

- **6 Game Modes**:
  - **Grand Prix Championship** — 6-round points cup across all 6 circuits against 5 competitive AI rivals.
  - **Online Multiplayer** — Zero port-forwarding via **Cloudflare Quick Tunnels + 4-Digit Host PIN**, supporting Race & Elimination modes, Weather & Mirror sync, **Fair Stock Cars** toggle, Lobby & In-Race **Chat / Quick Emotes (`1`–`4`)**, and **Live Spectator Camera (`C`)**.
  - **Single Race** — Custom circuit, car, laps, weather, mirror layout, and Easy / Normal / Pro AI.
  - **Elimination / Knockout** — Last-place racer is knocked out every 18 seconds until only 1 Legend remains.
  - **Drift Attack** — 90-second sideways combo challenge with `×1`–`×5` multipliers, per-track high scores & Gold / Silver / Bronze medals.
  - **Time Trial** — Solo hotlapping with medals and translucent **Ghost Car** replay.
- **12 Handcrafted 3D Vehicles + 4×3 Garage Tuning**:
  - `SOLARIS GT` • `KAZE DRIFTER` • `TITAN V8` • `AERO VECTOR` • `APEX PROTOTYPE` • `TEMPEST RALLY` • `BOREALIS E` • `AURORA GT` • `FALCON R` • `VORTEX X` • `ZENITH E` • `MONARCH 69`
  - Upgrade **Engine, Turbo, Handling, and Drift Kit** (Lv 0 → 3) in the **3D Showroom Garage** with live stat updates, 3–5 paint liveries per car, treaded wheel meshes, and an interactive **Rev Engine** flame test.
- **Richer PBR track and vehicle materials**: high-resolution biome ground maps, asphalt/terrain normal and roughness maps, rippled reflective water, layered guardrail trim, and clear-coated car paint.
- **Dynamic Weather System**: Race any circuit in **Clear**, **Rain** (wet glossy asphalt, rain streaks, tire mist spray & slicker wet grip), **Snow** (frosty road & snowfall), or **Fog**.
- **Arcade-Sim 60Hz Physics & Pro-Motorsport HUD**:
  - 3-Tier Drift-to-Boost, Perfect Launch start-line boost, Nitro afterburner, Slipstream drafting, and Live 4-Sector splits (`S1`–`S4`).
  - F1-style live standings tower, rear rival proximity warning arrows, finish-line slow-motion + victory confetti + cinematic orbit camera, and **10 Unlockable Achievements** with Credit rewards.
- **Localization & Accessibility**: Live **English & Deutsch** UI switching, `km/h` & `mph` units, Colorblind HUD palettes, click-to-rebind keyboard controls, and full out-of-the-box **Gamepad/Controller** support.

---

## How Online Multiplayer Works

1. **Host**: Open **Online Multiplayer → Host**. Racing Legends launches a local WebSocket server and starts a **Cloudflare Quick Tunnel** automatically, showing **only the short room slug** (e.g. `myapp123`, 1-click Copy).
2. **Join**: Friends click **Connect** and enter that short slug (pasting a full `https://myapp123.trycloudflare.com` URL also works — the game strips the prefix/suffix automatically) and immediately receive a **4-digit PIN** on screen.
3. **Approve & Race**: The Host enters the friend's 4-digit PIN — verified & joined immediately! Configure Track, Laps, Race/Elimination, Weather, Mirror Layout, AI Fill, and **Fair Stock Cars**, chat or send emotes, and launch a synchronized countdown.

---

## Controls

| Action | Keyboard (Default) | Gamepad / Controller |
|---|---|---|
| Accelerate | `W` / `Up Arrow` | `R2` / Right Trigger |
| Brake / Reverse | `S` / `Down Arrow` | `L2` / Left Trigger |
| Steer | `A` `D` / `Left` `Right` | Left Stick / D-Pad |
| Drift / Handbrake | `Space` | `B` / `L1` |
| Nitro Boost | `Shift` / `N` | `A` / `R1` |
| Switch Camera / Cycle Spectator Target | `C` | `Y` |
| Look Back | `B` | — |
| Reset Car to Track | `R` | `X` |
| Multiplayer Quick Emotes | `1` `2` `3` `4` | — |
| Pause | `Esc` / `P` | `Start` |

---

## Running from Source & Development

Every 3D model, texture, icon, SFX, and synthwave track in this repository is 100% original and generated via reproducible scripts in `tools/`.

```bash
# 1. Run static validation (JSON schemas, asset links, EN/DE localization parity)
python3 tools/validate_project.py

# 2. Launch the game in Godot 4.4.1
godot --path game

# 3. Run the headless automated unit & integration test suite
godot --headless --path game --import --quit
godot --headless --path game res://tests/TestScene.tscn

# 4. Regenerate procedural assets (optional; requires Pillow, numpy, scipy)
python3 tools/generate_textures.py
python3 tools/generate_models.py
python3 tools/generate_audio.py
```

### Repository Structure

```text
├── game/                   # Godot 4.4.1 project (scripts, scenes, data, assets, tests)
│   ├── assets/             # 3D .glb models, textures, UI artwork, SFX & music
│   ├── data/               # 5 car JSONs, 6 track JSONs, championship.json, EN/DE localization
│   ├── scenes/             # MainMenu, GarageScene, RaceScene, MultiplayerScene
│   ├── scripts/            # autoload/, track/, vehicle/, race/, ui/
│   └── tests/              # TestRunner.gd (unit/integration) & VisualSmoke.gd (7 3D renders)
├── packaging/              # macOS DMG, Linux Flatpak/DEB/AppImage, Windows MSI installers
├── tools/                  # Asset generators & static project validator
├── docs/                   # Game Design Document (GDD.md) & Technical Design
└── .github/workflows/      # ci-test.yml & build-release.yml (all 6 desktop packages)
```

---

## License

Licensed under the [MIT License](LICENSE).
