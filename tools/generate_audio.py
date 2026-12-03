#!/usr/bin/env python3
"""
RACING LEGENDS — Procedural Audio & Music Synthesizer
Generates seamless looping engine audio, arcade racing SFX, and 4 original
synthwave/electronic racing soundtrack loops as 16-bit PCM WAV files.
"""

import os
import math
import wave
import numpy as np
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_DIR = os.path.join(ROOT, "game", "assets", "audio", "sfx")
MUS_DIR = os.path.join(ROOT, "game", "assets", "audio", "music")
os.makedirs(SFX_DIR, exist_ok=True)
os.makedirs(MUS_DIR, exist_ok=True)

RNG = np.random.default_rng(2026)


def write_wav(path: str, samples: np.ndarray, sr: int = 44100, peak: float = 0.88):
    arr = np.asarray(samples, dtype=np.float64)
    mx = np.max(np.abs(arr))
    if mx > 1e-6:
        arr = arr * (peak / mx)
    pcm = np.clip(arr * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def lowpass(x: np.ndarray, cutoff_hz: float, sr: int, order: int = 4) -> np.ndarray:
    nyq = sr * 0.5
    wn = min(0.95, max(0.005, cutoff_hz / nyq))
    b, a = signal.butter(order, wn, btype="low")
    return signal.lfilter(b, a, x)


def bandpass(x: np.ndarray, lo_hz: float, hi_hz: float, sr: int, order: int = 3) -> np.ndarray:
    nyq = sr * 0.5
    lo = min(0.92, max(0.005, lo_hz / nyq))
    hi = min(0.96, max(lo + 0.01, hi_hz / nyq))
    b, a = signal.butter(order, [lo, hi], btype="band")
    return signal.lfilter(b, a, x)


def midi_to_hz(note: float) -> float:
    return 440.0 * (2.0 ** ((note - 69.0) / 12.0))


def gen_sfx():
    sr = 44100

    # 1. Seamless phase-locked Engine Low/Mid Loop (exact integer cycles over 1.0s at 88 Hz base)
    dur = 1.0
    t = np.arange(int(sr * dur), dtype=np.float64) / sr
    f0 = 88.0  # Exact integer Hz -> perfect seamless loop over 1.0s!
    sig = (
        0.55 * np.sin(2 * math.pi * f0 * t)
        + 0.45 * np.sin(2 * math.pi * f0 * 2 * t + 0.4)
        + 0.30 * np.sin(2 * math.pi * f0 * 3 * t + 1.1)
        + 0.22 * np.sin(2 * math.pi * f0 * 4 * t + 2.0)
        + 0.14 * np.sin(2 * math.pi * f0 * 6 * t)
        + 0.08 * np.sin(2 * math.pi * f0 * 8 * t)
    )
    # Subtle cyclic exhaust growl modulation (11 Hz integer)
    mod = 0.85 + 0.15 * np.sin(2 * math.pi * 11.0 * t)
    sig = np.tanh(sig * mod * 1.45)
    write_wav(os.path.join(SFX_DIR, "engine_loop.wav"), sig, sr, peak=0.80)

    # 2. Seamless phase-locked High-RPM Sport/Turbo Layer (176 Hz fundamental)
    f1 = 176.0
    sig_hi = (
        0.40 * np.sin(2 * math.pi * f1 * t)
        + 0.38 * np.sin(2 * math.pi * f1 * 2 * t + 0.3)
        + 0.26 * np.sin(2 * math.pi * f1 * 3 * t + 0.8)
        + 0.18 * np.sin(2 * math.pi * f1 * 5 * t)
        + 0.12 * np.sin(2 * math.pi * 1320.0 * t)  # turbo spool shimmer
    )
    sig_hi = np.tanh(sig_hi * 1.35)
    write_wav(os.path.join(SFX_DIR, "engine_high.wav"), sig_hi, sr, peak=0.72)

    # 3. Seamless Tire Drift Screech (crossfade looped dual-band resonant noise)
    dur_s = 1.5
    n_s = int(sr * dur_s)
    noise = RNG.normal(0.0, 1.0, n_s + sr // 2)
    screech_a = bandpass(noise, 1450.0, 1950.0, sr, order=4)
    screech_b = bandpass(noise, 2750.0, 3400.0, sr, order=4)
    raw = screech_a * 0.72 + screech_b * 0.45
    # Crossfade head/tail for seamless looping
    xf = sr // 4
    body = raw[xf:xf + n_s].copy()
    fade = np.linspace(0.0, 1.0, xf)
    body[:xf] = body[:xf] * fade + raw[n_s:n_s + xf] * (1.0 - fade)
    t_s = np.arange(n_s) / sr
    body *= (0.88 + 0.12 * np.sin(2 * math.pi * 4.0 * t_s))
    write_wav(os.path.join(SFX_DIR, "tire_screech.wav"), body, sr, peak=0.75)

    # 4. Seamless Nitro Afterburner Roar
    dur_n = 1.5
    n_n = int(sr * dur_n)
    wn = RNG.normal(0.0, 1.0, n_n + sr // 2)
    roar = lowpass(wn, 780.0, sr, order=3) * 0.9 + bandpass(wn, 900.0, 2600.0, sr, order=3) * 0.35
    xf = sr // 4
    nb = roar[xf:xf + n_n].copy()
    fade = np.linspace(0.0, 1.0, xf)
    nb[:xf] = nb[:xf] * fade + roar[n_n:n_n + xf] * (1.0 - fade)
    t_n = np.arange(n_n) / sr
    nb += 0.14 * np.sin(2 * math.pi * 220.0 * t_n) + 0.08 * np.sin(2 * math.pi * 660.0 * t_n)
    write_wav(os.path.join(SFX_DIR, "nitro_loop.wav"), nb, sr, peak=0.82)

    # 5. Drift Boost Mini-Turbo Burst
    t_b = np.arange(int(sr * 0.65)) / sr
    freq_sweep = 190.0 * (2.0 ** (t_b * 2.7))
    phase = 2.0 * math.pi * np.cumsum(freq_sweep) / sr
    env = np.exp(-t_b * 3.8) * np.minimum(1.0, t_b / 0.025)
    burst = (np.sin(phase) * 0.6 + np.sin(phase * 1.5) * 0.35 + lowpass(RNG.normal(0, 1, len(t_b)), 1800, sr) * 0.45) * env
    write_wav(os.path.join(SFX_DIR, "drift_boost.wav"), burst, sr, peak=0.88)

    # 6. Collision Impact Thud + Metallic Scrape
    t_c = np.arange(int(sr * 0.38)) / sr
    thud_f = 130.0 * np.exp(-t_c * 14.0) + 38.0
    thud = np.sin(2 * math.pi * np.cumsum(thud_f) / sr) * np.exp(-t_c * 9.5)
    crunch = bandpass(RNG.normal(0, 1, len(t_c)), 320.0, 2400.0, sr) * np.exp(-t_c * 13.0)
    write_wav(os.path.join(SFX_DIR, "collision.wav"), thud * 0.85 + crunch * 0.55, sr, peak=0.92)

    # 7. Countdown Beep (3, 2, 1)
    t_cd = np.arange(int(sr * 0.28)) / sr
    env_cd = np.minimum(1.0, t_cd / 0.008) * np.exp(-t_cd * 10.5)
    beep = (np.sin(2 * math.pi * 523.25 * t_cd) + 0.32 * np.sin(2 * math.pi * 1046.5 * t_cd)) * env_cd
    write_wav(os.path.join(SFX_DIR, "countdown_beep.wav"), beep, sr, peak=0.82)

    # 8. Countdown GO!
    t_go = np.arange(int(sr * 0.58)) / sr
    env_go = np.minimum(1.0, t_go / 0.01) * np.exp(-t_go * 4.5)
    go_sig = (
        np.sin(2 * math.pi * 783.99 * t_go)
        + 0.7 * np.sin(2 * math.pi * 1046.5 * t_go)
        + 0.5 * np.sin(2 * math.pi * 1567.98 * t_go)
    ) * env_go
    write_wav(os.path.join(SFX_DIR, "countdown_go.wav"), go_sig, sr, peak=0.88)

    # 9. Lap Completed Chime
    t_lap = np.arange(int(sr * 0.60)) / sr
    lap = np.zeros_like(t_lap)
    for idx, hz in enumerate([523.25, 659.25, 783.99, 1046.5]):
        st = int(idx * 0.08 * sr)
        tt = np.arange(len(t_lap) - st) / sr
        lap[st:] += (np.sin(2 * math.pi * hz * tt) + 0.25 * np.sin(2 * math.pi * hz * 2 * tt)) * np.exp(-tt * 7.0) * 0.45
    write_wav(os.path.join(SFX_DIR, "lap_chime.wav"), lap, sr, peak=0.84)

    # 10. Race Finish Fanfare
    t_fin = np.arange(int(sr * 1.45)) / sr
    fin = np.zeros_like(t_fin)
    notes = [(0.0, 523.25), (0.14, 659.25), (0.28, 783.99), (0.44, 1046.5), (0.44, 783.99), (0.44, 659.25)]
    for start_s, hz in notes:
        st = int(start_s * sr)
        tt = np.arange(len(t_fin) - st) / sr
        saw = (2.0 * ((hz * tt) % 1.0) - 1.0)
        tone = lowpass(saw, hz * 4.5, sr) * np.exp(-tt * 2.6) * np.minimum(1.0, tt / 0.015)
        fin[st:] += tone * 0.35
    write_wav(os.path.join(SFX_DIR, "finish_fanfare.wav"), fin, sr, peak=0.86)

    # 11. UI Hover, Click & Unlock
    t_uh = np.arange(int(sr * 0.06)) / sr
    write_wav(os.path.join(SFX_DIR, "ui_hover.wav"), np.sin(2 * math.pi * 920.0 * t_uh) * np.exp(-t_uh * 55.0), sr, peak=0.45)

    t_uc = np.arange(int(sr * 0.11)) / sr
    uc = (np.sin(2 * math.pi * 640.0 * t_uc) + 0.5 * np.sin(2 * math.pi * 960.0 * t_uc)) * np.exp(-t_uc * 32.0)
    write_wav(os.path.join(SFX_DIR, "ui_click.wav"), uc, sr, peak=0.65)

    t_ul = np.arange(int(sr * 0.90)) / sr
    ul = np.zeros_like(t_ul)
    for idx, hz in enumerate([440.0, 554.37, 659.25, 880.0, 1108.73]):
        st = int(idx * 0.09 * sr)
        tt = np.arange(len(t_ul) - st) / sr
        ul[st:] += (np.sin(2 * math.pi * hz * tt) + 0.3 * np.sin(2 * math.pi * hz * 2 * tt)) * np.exp(-tt * 5.0) * 0.4
    write_wav(os.path.join(SFX_DIR, "ui_unlock.wav"), ul, sr, peak=0.85)


def synth_track(
    filename: str,
    bpm: float,
    chords: list,
    bass_pattern: list,
    lead_pattern: list,
    arp_notes: list,
    bars: int = 8,
    dark_style: bool = False,
):
    """Synthesizes an energetic seamless looping 8-bar electronic racing track."""
    sr = 22050  # Compact, warm, crisp retro-modern synthwave fidelity (~650KB-950KB/track)
    beat_sec = 60.0 / bpm
    step_sec = beat_sec / 4.0  # 16th-note grid
    total_steps = bars * 16
    total_samples = int(round(total_steps * step_sec * sr))
    mix = np.zeros(total_samples, dtype=np.float64)

    def add_seg(start_idx: int, seg: np.ndarray):
        n = len(seg)
        # Wrap around end seamlessly so reverb/decay tails loop without clicks!
        if start_idx + n <= total_samples:
            mix[start_idx:start_idx + n] += seg
        else:
            first = total_samples - start_idx
            mix[start_idx:] += seg[:first]
            rem = n - first
            mix[:min(rem, total_samples)] += seg[first:first + min(rem, total_samples)]

    # 1. Punchy Four-on-the-Floor Kick + Crisp Snare + Driving Hi-Hats
    for step in range(total_steps):
        st = int(round(step * step_sec * sr))
        # Kick on 0, 4, 8, 12
        if step % 4 == 0:
            tk = np.arange(int(sr * 0.19)) / sr
            kf = 145.0 * np.exp(-tk * 26.0) + 46.0
            kick = np.sin(2 * math.pi * np.cumsum(kf) / sr) * np.exp(-tk * 12.0) * 0.52
            add_seg(st, kick)
        # Snare on 4, 12
        if step % 16 in (4, 12):
            ts = np.arange(int(sr * 0.16)) / sr
            sn = (
                bandpass(RNG.normal(0, 1, len(ts)), 900.0, 5500.0, sr) * 0.34 * np.exp(-ts * 18.0)
                + np.sin(2 * math.pi * 195.0 * ts) * 0.22 * np.exp(-ts * 22.0)
            )
            add_seg(st, sn)
        # Hi-hat on off-beats & 16th grooves
        if step % 2 == 0 or (dark_style and step % 4 == 3):
            th = np.arange(int(sr * 0.045)) / sr
            amp = 0.12 if step % 4 == 2 else 0.06
            hh = bandpass(RNG.normal(0, 1, len(th)), 5000.0, 9500.0, sr) * np.exp(-th * 65.0) * amp
            add_seg(st, hh)

    # 2. Warm Lush Pad Chords (1 chord per 2 bars = 32 steps)
    chord_len = int(round(32 * step_sec * sr))
    tp = np.arange(chord_len) / sr
    pad_env = np.minimum(1.0, tp / 0.08) * np.minimum(1.0, (tp[-1] - tp) / 0.12 + 0.05)
    for c_idx, chord in enumerate(chords):
        st = int(round(c_idx * 32 * step_sec * sr)) % total_samples
        pad = np.zeros(chord_len, dtype=np.float64)
        for note in chord:
            hz = midi_to_hz(note)
            # Detuned supersaw pair
            saw1 = 2.0 * ((hz * tp) % 1.0) - 1.0
            saw2 = 2.0 * ((hz * 1.005 * tp) % 1.0) - 1.0
            pad += (saw1 + saw2) * 0.14
        pad = lowpass(pad, 1350.0 if not dark_style else 1050.0, sr, order=3) * pad_env * 0.36
        add_seg(st, pad)

    # 3. Rolling Driving Synth Bass (16th notes)
    b_dur = int(round(step_sec * 0.92 * sr))
    tb = np.arange(b_dur) / sr
    b_env = np.minimum(1.0, tb / 0.006) * np.exp(-tb * 8.5)
    for step in range(total_steps):
        offset = bass_pattern[step % len(bass_pattern)]
        if offset is None:
            continue
        chord = chords[(step // 32) % len(chords)]
        note = chord[0] - 12 + offset
        hz = midi_to_hz(note)
        saw = (2.0 * ((hz * tb) % 1.0) - 1.0) * 0.7 + np.sin(2 * math.pi * hz * tb) * 0.5
        bass = lowpass(saw, 620.0 if not dark_style else 880.0, sr, order=3) * b_env * 0.42
        st = int(round(step * step_sec * sr))
        add_seg(st, bass)

    # 4. Shimmering Synth Arpeggiator
    a_dur = int(round(step_sec * 1.2 * sr))
    ta = np.arange(a_dur) / sr
    a_env = np.minimum(1.0, ta / 0.005) * np.exp(-ta * 11.0)
    for step in range(total_steps):
        if step % 2 != 0:
            continue
        chord = chords[(step // 32) % len(chords)]
        idx = arp_notes[(step // 2) % len(arp_notes)]
        note = chord[idx % len(chord)] + (12 if idx >= len(chord) else 0)
        hz = midi_to_hz(note)
        sq = np.sign(np.sin(2 * math.pi * hz * ta)) * 0.5 + np.sin(2 * math.pi * hz * 2 * ta) * 0.25
        arp = lowpass(sq, 2400.0, sr, order=2) * a_env * 0.16
        st = int(round(step * step_sec * sr))
        add_seg(st, arp)

    # 5. Memorable Arcade Lead Melody
    for step_idx, note_len, midi_n in lead_pattern:
        st = int(round(step_idx * step_sec * sr)) % total_samples
        ld = int(round(note_len * step_sec * sr))
        tl = np.arange(ld) / sr
        hz = midi_to_hz(midi_n)
        vib = 1.0 + 0.004 * np.sin(2 * math.pi * 5.8 * tl)
        ph = 2.0 * math.pi * np.cumsum(hz * vib) / sr
        lead = (
            np.sin(ph) * 0.35
            + (2.0 * ((ph / (2 * math.pi)) % 1.0) - 1.0) * 0.55
            + (2.0 * ((ph * 1.006 / (2 * math.pi)) % 1.0) - 1.0) * 0.45
        )
        l_env = np.minimum(1.0, tl / 0.015) * np.minimum(1.0, (tl[-1] - tl) / 0.04 + 0.05) * np.exp(-tl * 1.4)
        lead = lowpass(lead, 3400.0, sr, order=3) * l_env * 0.26
        add_seg(st, lead)

    # Gentle warm master bus saturation
    mix = np.tanh(mix * 1.08)
    write_wav(os.path.join(MUS_DIR, filename), mix, sr, peak=0.84)


def gen_music():
    # 1. Menu Theme — Golden Sunset Synthwave (A Minor / F / C / G, 116 BPM)
    synth_track(
        "music_menu.wav",
        bpm=116.0,
        chords=[[57, 60, 64], [53, 57, 60], [48, 52, 55], [55, 59, 62]],
        bass_pattern=[0, None, 0, 12, 0, None, 7, None, 0, None, 0, 12, 0, 7, 12, None],
        arp_notes=[0, 1, 2, 3, 2, 1, 0, 2],
        lead_pattern=[
            (0, 6, 76), (6, 2, 79), (8, 4, 81), (12, 4, 79),
            (16, 6, 76), (22, 2, 74), (24, 8, 72),
            (32, 6, 77), (38, 2, 76), (40, 4, 72), (44, 4, 69),
            (48, 8, 72), (56, 8, 76),
            (64, 6, 79), (70, 2, 81), (72, 4, 84), (76, 4, 79),
            (80, 6, 76), (86, 2, 74), (88, 8, 72),
            (96, 6, 74), (102, 2, 76), (104, 4, 79), (108, 4, 76),
            (112, 12, 74),
        ],
    )

    # 2. Coastal Sunset — Bright OutRun Arcade Synth-Rock (134 BPM, D Minor -> Bb -> F -> C)
    synth_track(
        "music_coastal.wav",
        bpm=134.0,
        chords=[[50, 53, 57], [46, 50, 53], [53, 57, 60], [48, 52, 55]],
        bass_pattern=[0, 0, 12, 0, 0, 12, 0, 7, 0, 0, 12, 0, 0, 10, 12, 7],
        arp_notes=[0, 2, 1, 3, 2, 3, 1, 2],
        lead_pattern=[
            (0, 3, 74), (4, 3, 77), (8, 4, 81), (12, 4, 79),
            (16, 3, 77), (20, 3, 74), (24, 6, 72),
            (32, 3, 70), (36, 3, 74), (40, 4, 77), (44, 4, 74),
            (48, 6, 77), (56, 6, 81),
            (64, 4, 81), (68, 4, 84), (72, 4, 86), (76, 4, 84),
            (80, 4, 81), (84, 4, 77), (88, 6, 79),
            (96, 3, 79), (100, 3, 77), (104, 4, 76), (108, 4, 72),
            (112, 10, 74),
        ],
    )

    # 3. Alpine & Canyon — High-Octane Turbo Electro (140 BPM, E Minor -> C -> D -> B7)
    synth_track(
        "music_alpine_canyon.wav",
        bpm=140.0,
        chords=[[52, 55, 59], [48, 52, 55], [50, 54, 57], [47, 51, 54]],
        bass_pattern=[0, 12, 0, 12, 0, 0, 7, 12, 0, 12, 0, 12, 10, 7, 5, 3],
        arp_notes=[0, 1, 2, 1, 3, 2, 1, 0],
        lead_pattern=[
            (0, 2, 76), (3, 2, 79), (6, 2, 83), (8, 4, 81), (12, 4, 79),
            (16, 4, 76), (20, 2, 74), (22, 2, 76), (24, 6, 79),
            (32, 4, 79), (36, 4, 84), (40, 4, 83), (44, 4, 79),
            (48, 6, 76), (56, 6, 79),
            (64, 4, 78), (68, 4, 81), (72, 4, 86), (76, 4, 83),
            (80, 4, 81), (84, 4, 78), (88, 6, 74),
            (96, 4, 75), (100, 4, 78), (104, 4, 83), (108, 4, 81),
            (112, 4, 79), (116, 4, 78), (120, 6, 76),
        ],
    )

    # 4. Neon Metro — Cyberpunk Tokyo Darksynth / Eurobeat Rush (148 BPM, F# Minor)
    synth_track(
        "music_neon.wav",
        bpm=148.0,
        chords=[[54, 57, 61], [50, 54, 57], [52, 56, 59], [49, 53, 56]],
        bass_pattern=[0, 12, 0, 12, 0, 12, 7, 12, 0, 12, 0, 12, 0, 7, 10, 12],
        arp_notes=[0, 2, 3, 2, 1, 3, 2, 0],
        lead_pattern=[
            (0, 2, 78), (2, 2, 81), (4, 2, 85), (6, 2, 81), (8, 4, 85), (12, 4, 83),
            (16, 2, 81), (18, 2, 78), (20, 4, 76), (24, 6, 78),
            (32, 2, 74), (34, 2, 78), (36, 2, 81), (38, 2, 78), (40, 4, 86), (44, 4, 85),
            (48, 4, 81), (52, 4, 78), (56, 6, 81),
            (64, 2, 76), (66, 2, 80), (68, 2, 83), (70, 2, 80), (72, 4, 88), (76, 4, 85),
            (80, 4, 83), (84, 4, 80), (88, 6, 83),
            (96, 4, 85), (100, 4, 83), (104, 4, 80), (108, 4, 77),
            (112, 4, 80), (116, 4, 83), (120, 6, 85),
        ],
        dark_style=True,
    )


def main():
    gen_sfx()
    gen_music()
    print("Generated all SFX and Music tracks successfully!")


if __name__ == "__main__":
    main()
