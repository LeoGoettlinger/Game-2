# RACING LEGENDS — Technical Design Document

## 1. Architecture Overview

RACING LEGENDS uses a decoupled, data-driven Godot 4 architecture following the patterns in `SKILL.md` and `SKILL (1).md`:

```
Autoload Singletons
├── EventBus        (Decoupled Signal Bus: race events, drift, nitro, laps, settings)
├── DataManager     (Loads JSON specs for cars, tracks, championship)
├── Localization    (Loads EN/DE JSON dictionaries, live UI translation signal)
├── SaveManager     (Versioned JSON persistence, ghost replays, settings, credits)
├── AudioManager    (Bus volume control, music crossfading, pooled SFX playback)
└── GameState       (Game State Machine + active race/championship session config)
```

### Game State Machine
`BOOT -> MAIN_MENU -> RACE_SETUP / GARAGE -> COUNTDOWN -> RACING -> PAUSED -> RESULTS`

All transitions emit signals on `EventBus` so HUD, Audio, AI, and Camera react without tight coupling.

---

## 2. Procedural Track & Spline System

### `TrackSpline.gd`
- Takes closed-loop 3D control points `(x, y, z, width, bank_deg)` from `game/data/tracks/<id>.json`.
- Evaluates a closed centripetal/uniform Catmull-Rom spline and resamples it at uniform arc-length intervals (~360-480 samples per circuit).
- Precomputes at each sample:
  - `position: Vector3`
  - `forward: Vector3` (unit tangent)
  - `right: Vector3` (horizontal right tilted by banking angle)
  - `up: Vector3` (surface normal `right x forward` oriented upward)
  - `width: float`, `curvature: float`, `distance: float`
- Provides fast spatial queries:
  - `sample_at_distance(s)` — interpolated road frame at any arc distance `s` (wrapping smoothly modulo `total_length`).
  - `project_point(world_pos, hint_index)` — local window search + fallback full search returning `(distance, lateral_offset, surface_frame, segment_index)` in O(1) amortized time per frame!

### `TrackBuilder.gd`
- Generates procedural `ArrayMesh` geometry with clean normals and tiled UV coordinates:
  - Main asphalt ribbon + checkered Start/Finish strip
  - Beveled left/right racing curbs
  - Outer shoulder terrain skirt (grass/sand/snow/concrete) + expansive ground plane
  - Left/right racing guardrails/barriers
  - Automatically places **corner chevron arrows** where `abs(curvature)` exceeds threshold
  - Places **boost pads**, **start/finish gantry with countdown lights**, **grandstands**, and **biome-specific `.glb` props** (verified against spline clearance so zero props ever intrude onto the drivable surface).

---

## 3. Custom Arcade-Sim Vehicle Physics (`CarPhysics.gd`)

Rather than relying on fragile rigid-body wheel raycasts over triangle seams, `CarPhysics.gd` runs a deterministic 60Hz fixed-timestep kinematic-dynamic hybrid integrated cleanly with `TrackSpline`:

1. **Surface Projection**: Each step projects the car onto the road spline frame `(pos, forward, right, up)` to get exact track elevation, slope, banking normal, and signed lateral offset `d_lat`.
2. **Velocity Decomposition**: World velocity is decomposed into car-local `v_forward` and `v_lateral` on the local tangent plane.
3. **Engine & Gears**: Smooth power curve scaled by car stats (`top_speed`, `acceleration`, `nitro_power`), computing realistic simulated Gear (1–6) and normalized RPM (0.15–1.0).
4. **Drift & Slip Dynamics**:
   - Normal driving applies high lateral tire grip (`grip_normal`), keeping slip minimal and crisp.
   - Holding Drift reduces rear lateral grip (`grip_drift`), adds yaw authority into the turn, and smoothly counter-steers.
   - Sustained drift above minimum speed & slip angle charges `drift_timer` through Tiers 1, 2, and 3; releasing Drift triggers a timed `mini_turbo_timer` boost burst and emits `EventBus.drift_boost_triggered`.
5. **Nitro & Slipstream**:
   - Nitro burns `nitro_fuel` (0..100) for extra thrust & +24% top-speed cap.
   - Following within 22m and +/-2.2m lateral alignment behind another racer charges `slipstream_factor` (0..1), adding bonus forward acceleration and passive nitro regeneration.
6. **Barrier & Car-to-Car Collisions**:
   - Track boundary walls at `+/- (half_width + shoulder_margin)` softly clamp lateral penetration, reflect outward velocity component with restitution `0.35`, dampen speed proportionally to impact angle, and emit impact intensity for sparks/SFX/camera shake.
   - Pairwise circle/capsule collision between all active cars computes clean separation impulse & lateral rub without tunneling or flipping.
7. **Suspension Body Feel**:
   - Visual chassis node receives spring-damped pitch (dive on brake, squat on accel/nitro), roll (lean outward in corners/drift), and subtle road rumble vibration.

---

## 4. AI Driver Architecture (`AIDriver.gd`)

- **Lookahead Curvature Planning**: Samples upcoming spline curvature 25m–75m ahead to calculate optimal target corner entry speed.
- **Dynamic Racing Line**: Shifts target lateral offset toward the inside apex of upcoming corners while adding smooth per-driver personality variation.
- **Overtaking & Avoidance**: Scans nearby cars ahead and smoothly shifts lateral lane to pass without rear-ending.
- **Difficulty & Light Rubber-Banding**:
  - `Easy`: 0.84 base pace, gentle cornering
  - `Normal`: 0.94 base pace, uses drift & nitro selectively
  - `Pro`: 1.02 base pace, aggressive apex lines & tactical nitro on straights

---

## 5. Save Data & Ghost Schema (`SaveManager.gd`)

Stored at `user://save_data.json`:
```json
{
  "version": 1,
  "credits": 250,
  "unlocked_cars": ["solaris_gt", "kaze_drifter"],
  "selected_liveries": { "solaris_gt": 0 },
  "championships_won": 0,
  "total_drift_score": 0,
  "track_records": {
    "coastal_sunset": {
      "best_lap": 42.18,
      "best_race": 131.44,
      "medal": "gold"
    }
  },
  "ghosts": {
    "coastal_sunset": {
      "car_id": "solaris_gt",
      "lap_time": 42.18,
      "sample_interval": 0.1,
      "samples": [[x, y, z, yaw, pitch, roll], ...]
    }
  },
  "settings": {
    "language": "en",
    "units": "kmh",
    "master_volume": 0.85,
    "music_volume": 0.70,
    "sfx_volume": 0.85,
    "fullscreen": false,
    "vsync": true,
    "msaa": 2,
    "show_minimap": true,
    "colorblind_mode": "none",
    "keybinds": {}
  }
}
```

---

## 6. Asset Generation Pipeline (`tools/`)

All assets are 100% original and reproducibly generated:
- `tools/generate_models.py`: Outputs binary glTF 2.0 (`.glb`) 3D meshes with multi-material primitives, smooth/flat normals, and proper UVs for all 5 cars, wheels, and environment props.
- `tools/generate_textures.py`: Generates tileable asphalt, racing curbs, grass, sand, snow, wet city asphalt, checkered flags, chevrons, boost pads, car livery textures, track preview thumbnails, and platform app icons (`.png`, `.ico`, `.icns`, `.svg`).
- `tools/generate_audio.py`: Synthesizes seamless looping engine waves, tire screech, nitro burn, impacts, UI sounds, fanfares, and 4 full electronic/synthwave racing tracks as `.wav` files.

---

## 7. CI/CD & Multi-Platform Packaging (`.github/workflows/`)

- **`ci-test.yml`**: Runs on push & PR. Downloads Godot 4.4.1 headless, executes `--import`, runs `TestRunner.gd` (unit + spline + physics + AI race + save/load + scene smoke tests), and validates all JSON data & packaging configs.
- **`build-release.yml`**: Builds and packages all 6 desktop targets in parallel across `windows-latest`, `macos-latest`, and `ubuntu-latest`:
  - Windows Portable `.exe` (embedded PCK + app icon)
  - Windows Installer `.msi` (WiX Toolset v5 with Start Menu & Desktop shortcuts)
  - macOS Universal `.dmg` (Apple Silicon + Intel `.app` bundle, ad-hoc signed, Applications symlink)
  - Linux `.deb` (Debian/Ubuntu package with desktop entry & icons)
  - Linux `.AppImage` (Portable self-contained executable)
  - Linux `.flatpak` (Single-file Flatpak bundle targeting `org.freedesktop.Platform//24.08`)
  - Uploads all packages + `SHA256SUMS.txt` as downloadable GitHub Actions Artifacts and optionally publishes a GitHub Release.
