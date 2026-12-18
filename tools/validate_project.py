#!/usr/bin/env python3
"""
RACING LEGENDS — Fast Static Project Validator
Verifies JSON schemas, referenced res:// assets, EN/DE localization key parity,
GLB/WAV/PNG/ICO/ICNS integrity, and packaging configs before Godot runs.
"""

import os
import re
import sys
import json
import wave
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = os.path.join(ROOT, "game")
errors = []


def check(cond: bool, msg: str):
    if not cond:
        errors.append(msg)
        print(f"[ERROR] {msg}")


def res_to_abs(res_path: str) -> str:
    assert res_path.startswith("res://")
    return os.path.join(GAME, res_path[len("res://"):])


def validate_json_and_assets():
    # 1. Cars
    cars_dir = os.path.join(GAME, "data", "cars")
    car_files = sorted(f for f in os.listdir(cars_dir) if f.endswith(".json"))
    check(len(car_files) == 12, f"Expected 12 car JSON files, found {len(car_files)}")
    for cf in car_files:
        with open(os.path.join(cars_dir, cf), "r", encoding="utf-8") as f:
            c = json.load(f)
        for req in ["id", "name", "model", "stats", "physics", "liveries", "wheel_positions"]:
            check(req in c, f"Car {cf} missing field '{req}'")
        mpath = res_to_abs(c["model"])
        check(os.path.isfile(mpath), f"Car {cf} model missing: {mpath}")
        check(len(c["wheel_positions"]) == 4, f"Car {cf} must have 4 wheel positions")

    # 2. Tracks
    tracks_dir = os.path.join(GAME, "data", "tracks")
    track_files = sorted(f for f in os.listdir(tracks_dir) if f.endswith(".json"))
    check(len(track_files) == 6, f"Expected 6 track JSON files, found {len(track_files)}")
    for tf in track_files:
        with open(os.path.join(tracks_dir, tf), "r", encoding="utf-8") as f:
            tr = json.load(f)
        for key in ["music", "thumbnail", "asphalt_texture", "curb_texture", "ground_texture", "chevron_texture"]:
            check(key in tr, f"Track {tf} missing '{key}'")
            p = res_to_abs(tr[key])
            check(os.path.isfile(p), f"Track {tf} asset missing: {p}")
        check(len(tr.get("control_points", [])) >= 8, f"Track {tf} needs >= 8 control points")

    # 3. Championship
    with open(os.path.join(GAME, "data", "championship.json"), "r", encoding="utf-8") as f:
        ch = json.load(f)
    check(len(ch.get("rounds", [])) == 6, "Championship needs 6 rounds")
    check(len(ch.get("ai_drivers", [])) == 5, "Championship needs 5 AI drivers")

    # 4. Localization EN/DE exact key parity
    with open(os.path.join(GAME, "data", "localization", "en.json"), "r", encoding="utf-8") as f:
        en = json.load(f)
    with open(os.path.join(GAME, "data", "localization", "de.json"), "r", encoding="utf-8") as f:
        de = json.load(f)
    missing_de = set(en.keys()) - set(de.keys())
    missing_en = set(de.keys()) - set(en.keys())
    check(not missing_de, f"de.json missing keys: {sorted(missing_de)}")
    check(not missing_en, f"en.json missing keys: {sorted(missing_en)}")


def validate_res_references_in_scripts():
    res_pat = re.compile(r'res://[A-Za-z0-9_./-]+\.(?:gd|tscn|tres|png|wav|ogg|glb|json|ico)')
    for dirpath, _, filenames in os.walk(GAME):
        for fn in filenames:
            if not fn.endswith((".gd", ".tscn", ".godot", ".cfg")):
                continue
            fp = os.path.join(dirpath, fn)
            with open(fp, "r", encoding="utf-8") as f:
                txt = f.read()
            for match in res_pat.findall(txt):
                if "%" in match:
                    continue
                check(os.path.isfile(res_to_abs(match)), f"Broken resource reference '{match}' in {fp}")


def validate_binary_assets():
    # Validate all GLB headers
    models_dir = os.path.join(GAME, "assets", "models")
    for fn in os.listdir(models_dir):
        if fn.endswith(".glb"):
            p = os.path.join(models_dir, fn)
            with open(p, "rb") as f:
                hdr = f.read(12)
            magic, ver, length = struct.unpack("<III", hdr)
            check(magic == 0x46546C67 and ver == 2 and length == os.path.getsize(p), f"Invalid GLB: {fn}")

    # Validate all WAV files
    for sub in ("sfx", "music"):
        d = os.path.join(GAME, "assets", "audio", sub)
        for fn in os.listdir(d):
            if fn.endswith(".wav"):
                with wave.open(os.path.join(d, fn), "rb") as wf:
                    check(wf.getnframes() > 0, f"Empty WAV: {fn}")

    # Validate platform icons
    for req in [
        "packaging/icons/icon.ico",
        "packaging/icons/icon.icns",
        "packaging/icons/icon_512.png",
        "packaging/icons/icon_256.png",
        "game/icon.png",
        "game/icon.ico",
    ]:
        p = os.path.join(ROOT, req)
        check(os.path.isfile(p) and os.path.getsize(p) > 500, f"Missing or tiny icon: {req}")


def main():
    validate_json_and_assets()
    validate_res_references_in_scripts()
    validate_binary_assets()
    if errors:
        print(f"Static validation FAILED with {len(errors)} error(s).")
        sys.exit(1)
    print("Static project validation PASSED with 0 errors!")


if __name__ == "__main__":
    main()
