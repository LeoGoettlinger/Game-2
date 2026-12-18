#!/usr/bin/env python3
"""
RACING LEGENDS — Procedural Texture & Platform Icon Generator
Generates seamless 3D track/world textures, particle sprites, banners,
and properly formatted multi-platform icons (PNG, ICO, ICNS).
"""

import os
import struct
import math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
TEX_DIR = os.path.join(ROOT, "game", "assets", "textures")
UI_DIR = os.path.join(ROOT, "game", "assets", "ui")
ICON_DIR = os.path.join(ROOT, "packaging", "icons")
GAME_DIR = os.path.join(ROOT, "game")

os.makedirs(TEX_DIR, exist_ok=True)
os.makedirs(UI_DIR, exist_ok=True)
os.makedirs(ICON_DIR, exist_ok=True)

RNG = np.random.default_rng(42)


def tileable_noise(size: int, scales=(4, 8, 16, 32), weights=(0.45, 0.30, 0.15, 0.10), rng=None) -> np.ndarray:
    """Generates smooth seamless tileable multi-octave value noise in [0, 1]."""
    generator = RNG if rng is None else rng
    out = np.zeros((size, size), dtype=np.float32)
    ys = np.arange(size, dtype=np.float32)
    xs = np.arange(size, dtype=np.float32)
    for freq, w in zip(scales, weights):
        grid = generator.random((freq, freq), dtype=np.float32)
        gy = ys * (freq / size)
        gx = xs * (freq / size)
        y0 = np.floor(gy).astype(int) % freq
        x0 = np.floor(gx).astype(int) % freq
        y1 = (y0 + 1) % freq
        x1 = (x0 + 1) % freq
        ty = gy - np.floor(gy)
        tx = gx - np.floor(gx)
        # Smoothstep
        ty = ty * ty * (3.0 - 2.0 * ty)
        tx = tx * tx * (3.0 - 2.0 * tx)
        c00 = grid[np.ix_(y0, x0)]
        c10 = grid[np.ix_(y0, x1)]
        c01 = grid[np.ix_(y1, x0)]
        c11 = grid[np.ix_(y1, x1)]
        top = c00 * (1.0 - tx[None, :]) + c10 * tx[None, :]
        bot = c01 * (1.0 - tx[None, :]) + c11 * tx[None, :]
        out += w * (top * (1.0 - ty[:, None]) + bot * ty[:, None])
    out = (out - out.min()) / max(1e-6, (out.max() - out.min()))
    return out


def save_rgb(arr: np.ndarray, path: str):
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGB")
    img.save(path, optimize=True)


def save_rgba(arr: np.ndarray, path: str):
    img = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGBA")
    img.save(path, optimize=True)


def make_asphalt(filename: str, neon: bool = False):
    size = 512
    n_coarse = tileable_noise(size, (4, 8, 16), (0.5, 0.3, 0.2))
    n_fine = RNG.normal(0.0, 1.0, (size, size)).astype(np.float32)
    n_fine = np.clip(n_fine * 0.14 + 0.5, 0.0, 1.0)

    if neon:
        base = np.array([22.0, 24.0, 36.0], dtype=np.float32)
        var = 14.0
    else:
        base = np.array([48.0, 50.0, 56.0], dtype=np.float32)
        var = 18.0

    rgb = np.zeros((size, size, 3), dtype=np.float32)
    grain = (n_coarse * 0.65 + n_fine * 0.35 - 0.5) * var
    for c in range(3):
        rgb[:, :, c] = base[c] + grain

    # Subtle twin rubber tire wear grooves along vertical U=0.28 and U=0.72
    u = np.linspace(0.0, 1.0, size, dtype=np.float32)[None, :]
    wear = np.exp(-((u - 0.30) ** 2) / 0.008) + np.exp(-((u - 0.70) ** 2) / 0.008)
    rgb -= wear[:, :, None] * (8.0 if not neon else 4.0)

    if neon:
        # Wet-road reflective cyan/magenta sheen streaks
        sheen = np.exp(-((u - 0.25) ** 2) / 0.025) * n_coarse
        rgb[:, :, 2] += sheen * 22.0
        rgb[:, :, 0] += np.exp(-((u - 0.75) ** 2) / 0.025) * n_coarse * 18.0

    # Solid crisp outer lane lines near u=0.045 and u=0.955
    edge_mask = (np.abs(u - 0.045) < 0.014) | (np.abs(u - 0.955) < 0.014)
    edge_col = np.array([0.0, 235.0, 255.0]) if neon else np.array([240.0, 242.0, 246.0])
    rgb[np.broadcast_to(edge_mask, (size, size))] = edge_col

    # Dashed center line at u=0.5
    v = np.linspace(0.0, 1.0, size, dtype=np.float32)[:, None]
    center_mask = (np.abs(u - 0.5) < 0.009) & (((v * 4.0) % 1.0) < 0.52)
    center_col = np.array([255.0, 60.0, 190.0]) if neon else np.array([245.0, 215.0, 95.0])
    rgb[center_mask] = center_col

    save_rgb(rgb, os.path.join(TEX_DIR, filename))


def make_start_line():
    size = 512
    img = Image.open(os.path.join(TEX_DIR, "asphalt_day.png")).convert("RGB")
    arr = np.array(img, dtype=np.float32)
    # 4 rows x 16 columns crisp checkered band across middle
    rows, cols = 4, 16
    y_start, y_end = 160, 352
    cell_h = (y_end - y_start) // rows
    cell_w = size // cols
    for r in range(rows):
        for c in range(cols):
            y0 = y_start + r * cell_h
            x0 = c * cell_w
            is_white = (r + c) % 2 == 0
            col = [245, 247, 250] if is_white else [18, 20, 26]
            arr[y0:y0 + cell_h, x0:x0 + cell_w] = col
    # Crisp white borders above and below checker
    arr[y_start - 10:y_start, :] = [245, 245, 250]
    arr[y_end:y_end + 10, :] = [245, 245, 250]
    save_rgb(arr, os.path.join(TEX_DIR, "asphalt_start.png"))


def make_curb(filename: str, color_a, color_b):
    size = 256
    rgb = np.zeros((size, size, 3), dtype=np.float32)
    n = tileable_noise(size, (8, 16), (0.6, 0.4))
    stripes = 4
    sh = size // stripes
    for i in range(stripes):
        col = np.array(color_a if i % 2 == 0 else color_b, dtype=np.float32)
        rgb[i * sh:(i + 1) * sh, :, :] = col
    # Subtle bevel shadow on edges + wear
    u = np.linspace(0.0, 1.0, size, dtype=np.float32)[None, :]
    bevel = 0.84 + 0.16 * np.sin(u * math.pi)
    rgb = rgb * bevel[:, :, None] + (n[:, :, None] - 0.5) * 14.0
    save_rgb(rgb, os.path.join(TEX_DIR, filename))


def make_ground(filename: str, col_a, col_b, col_c):
    size = 1024
    seed = sum((index + 1) * ord(char) for index, char in enumerate(filename))
    local_rng = np.random.default_rng(seed)
    n1 = tileable_noise(size, (4, 8, 16, 32), (0.42, 0.29, 0.18, 0.11), local_rng)
    n2 = tileable_noise(size, (8, 16, 32, 64), (0.34, 0.30, 0.22, 0.14), local_rng)
    n_detail = tileable_noise(size, (64, 128, 256), (0.44, 0.34, 0.22), local_rng)
    micro = local_rng.normal(0.0, 1.0, (size, size, 1)).astype(np.float32)
    a = np.array(col_a, dtype=np.float32)
    b = np.array(col_b, dtype=np.float32)
    c = np.array(col_c, dtype=np.float32)
    rgb = a * (1.0 - n1[:, :, None]) + b * n1[:, :, None]
    blend_c = np.clip((n2 - 0.59) * 2.5, 0.0, 1.0)[:, :, None]
    rgb = rgb * (1.0 - blend_c) + c * blend_c
    # Fine soil, grass and stone variation breaks up the smooth, painted look
    # while keeping the broad biome colors and the texture perfectly tileable.
    fine = (n_detail[:, :, None] - 0.5) * 22.0 + micro * 3.0
    rgb = np.clip(rgb + fine, 0.0, 255.0)
    save_rgb(rgb, os.path.join(TEX_DIR, filename))


def _normal_from_height(height: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * 0.5 * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * 0.5 * strength
    nx = -dx
    ny = -dy
    nz = np.ones_like(height)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.stack((nx * inv_len, ny * inv_len, nz * inv_len), axis=2)
    return (normal * 0.5 + 0.5) * 255.0


def make_surface_maps():
    size = 512
    local_rng = np.random.default_rng(84021)
    asphalt_height = tileable_noise(size, (32, 64, 128, 256), (0.24, 0.30, 0.30, 0.16), local_rng)
    asphalt_height += local_rng.normal(0.0, 0.035, (size, size)).astype(np.float32)
    asphalt_height = np.clip(asphalt_height, 0.0, 1.0)
    save_rgb(_normal_from_height(asphalt_height, 4.0), os.path.join(TEX_DIR, "asphalt_normal.png"))
    asphalt_rough = np.clip(184.0 + (asphalt_height - 0.5) * 48.0, 120.0, 235.0)
    # Repeated tire paths polish the asphalt slightly without making it mirror-like.
    u = np.linspace(0.0, 1.0, size, dtype=np.float32)[None, :]
    tire_wear = np.exp(-((u - 0.30) ** 2) / 0.006) + np.exp(-((u - 0.70) ** 2) / 0.006)
    asphalt_rough -= tire_wear * 18.0
    save_rgb(np.repeat(asphalt_rough[:, :, None], 3, axis=2), os.path.join(TEX_DIR, "asphalt_roughness.png"))

    ground_height = tileable_noise(size, (16, 32, 64, 128, 256), (0.20, 0.24, 0.25, 0.19, 0.12), local_rng)
    ground_height += local_rng.normal(0.0, 0.025, (size, size)).astype(np.float32)
    ground_height = np.clip(ground_height, 0.0, 1.0)
    save_rgb(_normal_from_height(ground_height, 4.5), os.path.join(TEX_DIR, "ground_normal.png"))
    ground_rough = np.clip(220.0 + (ground_height - 0.5) * 54.0, 170.0, 255.0)
    save_rgb(np.repeat(ground_rough[:, :, None], 3, axis=2), os.path.join(TEX_DIR, "ground_roughness.png"))

    water_height = tileable_noise(size, (4, 8, 16, 32), (0.38, 0.30, 0.20, 0.12), local_rng)
    save_rgb(_normal_from_height(water_height, 2.5), os.path.join(TEX_DIR, "water_normal.png"))

    paint_height = tileable_noise(256, (32, 64, 128), (0.38, 0.36, 0.26), local_rng)
    paint_height += local_rng.normal(0.0, 0.018, (256, 256)).astype(np.float32)
    paint_height = np.clip(paint_height, 0.0, 1.0)
    save_rgb(_normal_from_height(paint_height, 2.8), os.path.join(TEX_DIR, "car_paint_normal.png"))
    paint_rough = np.clip(82.0 + (paint_height - 0.5) * 26.0, 58.0, 112.0)
    save_rgb(np.repeat(paint_rough[:, :, None], 3, axis=2), os.path.join(TEX_DIR, "car_paint_roughness.png"))


def make_chevron(filename: str, bg_col, fg_col):
    w, h = 512, 256
    img = Image.new("RGB", (w, h), bg_col)
    draw = ImageDraw.Draw(img)
    # 3 bold right-pointing chevrons
    for idx in range(3):
        ox = 45 + idx * 150
        pts = [
            (ox, 28),
            (ox + 72, 28),
            (ox + 132, h // 2),
            (ox + 72, h - 28),
            (ox, h - 28),
            (ox + 60, h // 2),
        ]
        draw.polygon(pts, fill=fg_col)
    # Outer metallic border
    draw.rectangle([4, 4, w - 5, h - 5], outline=(235, 240, 248), width=6)
    img.save(os.path.join(TEX_DIR, filename), optimize=True)


def make_boost_pad():
    w, h = 256, 512
    img = Image.new("RGBA", (w, h), (10, 22, 42, 235))
    draw = ImageDraw.Draw(img)
    # Border rails
    draw.rectangle([8, 0, 24, h], fill=(0, 235, 255, 255))
    draw.rectangle([w - 24, 0, w - 8, h], fill=(0, 235, 255, 255))
    # 3 glowing forward-pointing chevrons (pointing toward -Y / up in UV)
    colors = [(0, 210, 255, 255), (60, 245, 255, 255), (170, 255, 255, 255)]
    for i, col in enumerate(colors):
        oy = 40 + i * 155
        pts = [
            (w // 2, oy),
            (w - 38, oy + 90),
            (w - 38, oy + 135),
            (w // 2, oy + 52),
            (38, oy + 135),
            (38, oy + 90),
        ]
        draw.polygon(pts, fill=col)
    img = img.filter(ImageFilter.GaussianBlur(radius=1.0))
    img.save(os.path.join(TEX_DIR, "boost_pad.png"), optimize=True)


def make_start_banner():
    w, h = 1024, 256
    img = Image.new("RGB", (w, h), (18, 22, 34))
    draw = ImageDraw.Draw(img)
    # Checkered left & right accent blocks
    sq = 32
    for r in range(h // sq):
        for c in range(4):
            col = (242, 245, 250) if (r + c) % 2 == 0 else (24, 28, 40)
            draw.rectangle([c * sq, r * sq, (c + 1) * sq, (r + 1) * sq], fill=col)
            rx = w - (c + 1) * sq
            draw.rectangle([rx, r * sq, rx + sq, (r + 1) * sq], fill=col)
    # Top/bottom red racing accent strips
    draw.rectangle([128, 0, w - 128, 22], fill=(235, 38, 52))
    draw.rectangle([128, h - 22, w - 128, h], fill=(235, 38, 52))
    # Bold geometric stripes & title text
    try:
        font = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 76)
    except Exception:
        font = ImageFont.load_default()
    text = "RACING LEGENDS"
    bbox = draw.textbbox((0, 0), text, font=font)
    tw, th = bbox[2] - bbox[0], bbox[3] - bbox[1]
    draw.text(((w - tw) // 2 + 4, (h - th) // 2 - 4), text, fill=(235, 45, 65), font=font)
    draw.text(((w - tw) // 2, (h - th) // 2 - 8), text, fill=(248, 250, 255), font=font)
    img.save(os.path.join(TEX_DIR, "start_banner.png"), optimize=True)


def make_building_windows():
    w, h = 256, 512
    img = Image.new("RGB", (w, h), (16, 18, 34))
    draw = ImageDraw.Draw(img)
    palette = [
        (0, 235, 255),
        (255, 65, 185),
        (255, 200, 95),
        (110, 165, 255),
        (28, 32, 54),
        (28, 32, 54),
        (22, 26, 44),
    ]
    rows, cols = 28, 10
    cw, ch = w // cols, h // rows
    for r in range(rows):
        for c in range(cols):
            col = palette[int(RNG.integers(0, len(palette)))]
            x0, y0 = c * cw + 3, r * ch + 3
            draw.rectangle([x0, y0, x0 + cw - 6, y0 + ch - 6], fill=col)
    img.save(os.path.join(TEX_DIR, "building_windows.png"), optimize=True)


def make_particles():
    # Soft circular smoke puff
    size = 128
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    nx = (x - size / 2.0) / (size / 2.0)
    ny = (y - size / 2.0) / (size / 2.0)
    dist = np.sqrt(nx * nx + ny * ny)
    noise = tileable_noise(size, (4, 8), (0.65, 0.35))
    alpha = np.clip(1.0 - dist * (0.92 + 0.16 * noise), 0.0, 1.0)
    alpha = (alpha ** 1.4) * 255.0
    smoke = np.zeros((size, size, 4), dtype=np.float32)
    smoke[:, :, :3] = 240.0
    smoke[:, :, 3] = alpha
    save_rgba(smoke, os.path.join(TEX_DIR, "particle_smoke.png"))

    # Glowing spark
    spark = np.zeros((size, size, 4), dtype=np.float32)
    d_spark = np.sqrt((nx * 1.8) ** 2 + (ny * 0.9) ** 2)
    glow = np.clip(1.0 - d_spark, 0.0, 1.0) ** 2.0
    spark[:, :, 0] = 255.0
    spark[:, :, 1] = 245.0
    spark[:, :, 2] = 225.0
    spark[:, :, 3] = glow * 255.0
    save_rgba(spark, os.path.join(TEX_DIR, "particle_spark.png"))

    # Nitro flame plume
    flame = np.zeros((size, size, 4), dtype=np.float32)
    d_flame = np.sqrt((nx * 1.45) ** 2 + (ny * 0.95) ** 2)
    core = np.clip(1.0 - d_flame * 1.5, 0.0, 1.0) ** 1.6
    outer = np.clip(1.0 - d_flame, 0.0, 1.0) ** 1.5
    flame[:, :, 0] = 100.0 + 155.0 * core
    flame[:, :, 1] = 210.0 + 45.0 * core
    flame[:, :, 2] = 255.0
    flame[:, :, 3] = outer * 255.0
    save_rgba(flame, os.path.join(TEX_DIR, "particle_flame.png"))

    # Tire skidmark
    skid = np.zeros((64, 64, 4), dtype=np.float32)
    u = np.linspace(-1.0, 1.0, 64, dtype=np.float32)[None, :]
    v = np.linspace(-1.0, 1.0, 64, dtype=np.float32)[:, None]
    edge = np.clip(1.0 - np.abs(u) ** 3, 0.0, 1.0) * np.clip(1.0 - np.abs(v) ** 4, 0.0, 1.0)
    skid[:, :, :3] = 16.0
    skid[:, :, 3] = edge * 185.0
    save_rgba(skid, os.path.join(TEX_DIR, "skidmark.png"))


def build_icns(png_map: dict, out_path: str):
    """Packs PNG images into a valid macOS .icns container."""
    # Icon types that natively embed PNG payloads on macOS:
    # ic07 (128), ic08 (256), ic09 (512), ic10 (1024)
    chunks = []
    for tag, size in [(b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024)]:
        if size in png_map:
            data = png_map[size]
            chunks.append(tag + struct.pack(">I", 8 + len(data)) + data)
    body = b"".join(chunks)
    header = b"icns" + struct.pack(">I", 8 + len(body))
    with open(out_path, "wb") as f:
        f.write(header + body)


def process_icons_and_art():
    raw_icon = os.path.join(ICON_DIR, "icon_raw.png")
    if os.path.exists(raw_icon):
        im = Image.open(raw_icon).convert("RGBA")
        w, h = im.size
        s = min(w, h)
        # Center square crop
        im = im.crop(((w - s) // 2, (h - s) // 2, (w + s) // 2, (h + s) // 2))
        im = im.resize((1024, 1024), Image.Resampling.LANCZOS)

        # Clean rounded squircle alpha mask (removes any bright white outer corners)
        mask = Image.new("L", (1024, 1024), 0)
        mdraw = ImageDraw.Draw(mask)
        mdraw.rounded_rectangle([14, 14, 1010, 1010], radius=210, fill=255)
        im.putalpha(mask)

        # Save platform PNG sizes
        png_bytes_map = {}
        for sz in (32, 64, 128, 256, 512, 1024):
            resized = im.resize((sz, sz), Image.Resampling.LANCZOS)
            out_png = os.path.join(ICON_DIR, f"icon_{sz}.png")
            resized.save(out_png, optimize=True)
            with open(out_png, "rb") as f:
                png_bytes_map[sz] = f.read()

        # Copy 512px icon as Godot project icon
        im.resize((512, 512), Image.Resampling.LANCZOS).save(
            os.path.join(GAME_DIR, "icon.png"), optimize=True
        )
        im.resize((256, 256), Image.Resampling.LANCZOS).save(
            os.path.join(ICON_DIR, "icon.png"), optimize=True
        )

        # Build Windows .ico (multi-size)
        im.save(
            os.path.join(ICON_DIR, "icon.ico"),
            format="ICO",
            sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)],
        )

        # Build macOS .icns
        build_icns(png_bytes_map, os.path.join(ICON_DIR, "icon.icns"))

        # Remove raw unmasked icon so repo stays tidy
        os.remove(raw_icon)
        print("Processed transparent rounded platform icons (PNG, ICO, ICNS).")

    # Optimize key art & thumbnails to crisp game-ready sizes
    title_path = os.path.join(UI_DIR, "title_bg.png")
    if os.path.exists(title_path):
        im = Image.open(title_path).convert("RGB")
        if im.width > 1280:
            im = im.resize((1280, 720), Image.Resampling.LANCZOS)
            im.save(title_path, optimize=True)

    for name in (
        "thumb_coastal.png",
        "thumb_alpine.png",
        "thumb_canyon.png",
        "thumb_neon.png",
        "thumb_sakura.png",
        "thumb_volcano.png",
    ):
        p = os.path.join(TEX_DIR, name)
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            if im.width > 640:
                im = im.resize((640, 360), Image.Resampling.LANCZOS)
                im.save(p, optimize=True)


def make_weather_particles():
    # Crisp vertical rain streak
    rain = Image.new("RGBA", (32, 64), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rain)
    for y in range(64):
        a = int(210 * math.sin((y / 63.0) * math.pi))
        rd.rectangle([14, y, 17, y], fill=(205, 232, 255, a))
    rain.save(os.path.join(TEX_DIR, "particle_rain.png"), optimize=True)

    # Soft snowflake dot
    snow = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    px = snow.load()
    for y in range(64):
        for x in range(64):
            d = math.hypot((x - 31.5) / 28.0, (y - 31.5) / 28.0)
            a = int(max(0.0, 1.0 - d * d) * 235)
            px[x, y] = (242, 248, 255, a)
    snow.save(os.path.join(TEX_DIR, "particle_snow.png"), optimize=True)

    # Pink sakura cherry blossom petal
    petal = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
    pd = ImageDraw.Draw(petal)
    pd.ellipse([10, 18, 54, 46], fill=(255, 148, 198, 235))
    pd.ellipse([18, 22, 48, 42], fill=(255, 200, 226, 245))
    petal.save(os.path.join(TEX_DIR, "particle_petal.png"), optimize=True)

    # Bright white square confetti sprite (tinted per particle color)
    conf = Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    cd = ImageDraw.Draw(conf)
    cd.rectangle([4, 8, 28, 24], fill=(255, 255, 255, 250))
    conf.save(os.path.join(TEX_DIR, "particle_confetti.png"), optimize=True)


def main():
    make_asphalt("asphalt_day.png", neon=False)
    make_asphalt("asphalt_neon.png", neon=True)
    make_start_line()
    make_curb("curb_red_white.png", (222, 32, 42), (242, 244, 248))
    make_curb("curb_orange_white.png", (236, 112, 26), (246, 240, 232))
    make_curb("curb_neon.png", (0, 225, 255), (255, 42, 168))
    make_curb("curb_pink_white.png", (245, 76, 152), (252, 244, 248))
    make_curb("curb_lava_black.png", (255, 96, 18), (28, 24, 30))
    make_ground("ground_coastal.png", (76, 142, 68), (104, 168, 76), (168, 146, 102))
    make_ground("ground_alpine.png", (82, 134, 72), (218, 228, 240), (242, 248, 255))
    make_ground("ground_canyon.png", (212, 132, 68), (186, 94, 48), (232, 166, 98))
    make_ground("ground_neon.png", (18, 20, 34), (26, 28, 48), (38, 32, 68))
    make_ground("ground_sakura.png", (72, 116, 86), (104, 132, 102), (242, 152, 198))
    make_ground("ground_volcano.png", (28, 24, 28), (44, 34, 34), (245, 94, 22))
    make_surface_maps()
    make_chevron("chevron_sign.png", (24, 26, 36), (245, 52, 52))
    make_chevron("chevron_neon.png", (16, 14, 34), (0, 240, 255))
    make_boost_pad()
    make_start_banner()
    make_building_windows()
    make_particles()
    make_weather_particles()
    process_icons_and_art()
    print("All textures and icons generated successfully!")


if __name__ == "__main__":
    main()
