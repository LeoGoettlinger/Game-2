#!/usr/bin/env python3
"""
RACING LEGENDS — Procedural 3D glTF 2.0 (.glb) Model Generator
Builds sculpted multi-material 3D vehicles, racing wheels, and biome scenery props.
Godot 4 coordinate system: Right-Handed Y-Up, -Z = Forward, +X = Right.
"""

import os
import json
import math
import struct
import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_DIR = os.path.join(ROOT, "game", "assets", "models")
os.makedirs(MODEL_DIR, exist_ok=True)


class MeshPart:
    """Collects triangles (pos, normal, uv) for a named mesh/material node."""

    def __init__(self, name: str, material: dict):
        self.name = name
        self.material = material
        self.positions = []
        self.normals = []
        self.uvs = []
        self.indices = []

    def add_tri(self, p0, p1, p2, uv0=(0, 0), uv1=(1, 0), uv2=(1, 1), flat=True):
        v0 = np.asarray(p0, dtype=np.float32)
        v1 = np.asarray(p1, dtype=np.float32)
        v2 = np.asarray(p2, dtype=np.float32)
        e1 = v1 - v0
        e2 = v2 - v0
        n = np.cross(e1, e2)
        nl = np.linalg.norm(n)
        if nl < 1e-8:
            return
        n = n / nl
        base = len(self.positions)
        self.positions.extend([v0, v1, v2])
        self.normals.extend([n, n, n])
        self.uvs.extend([
            np.asarray(uv0, dtype=np.float32),
            np.asarray(uv1, dtype=np.float32),
            np.asarray(uv2, dtype=np.float32),
        ])
        self.indices.extend([base, base + 1, base + 2])

    def add_quad(self, p0, p1, p2, p3, uv0=(0, 0), uv1=(1, 0), uv2=(1, 1), uv3=(0, 1)):
        """Counter-clockwise quad p0 -> p1 -> p2 -> p3."""
        self.add_tri(p0, p1, p2, uv0, uv1, uv2)
        self.add_tri(p0, p2, p3, uv0, uv2, uv3)

    def add_box(self, center, size, rot_x=0.0, rot_y=0.0, rot_z=0.0):
        cx, cy, cz = center
        hx, hy, hz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        corners = np.array([
            [-hx, -hy, -hz],
            [+hx, -hy, -hz],
            [+hx, +hy, -hz],
            [-hx, +hy, -hz],
            [-hx, -hy, +hz],
            [+hx, -hy, +hz],
            [+hx, +hy, +hz],
            [-hx, +hy, +hz],
        ], dtype=np.float32)
        corners = transform_pts(corners, rot_x, rot_y, rot_z) + np.array([cx, cy, cz], dtype=np.float32)
        # CCW outward-facing faces
        faces = [
            (0, 3, 2, 1),  # -Z front
            (4, 5, 6, 7),  # +Z back
            (0, 4, 7, 3),  # -X left
            (1, 2, 6, 5),  # +X right
            (3, 7, 6, 2),  # +Y top
            (0, 1, 5, 4),  # -Y bottom
        ]
        for a, b, c, d in faces:
            self.add_quad(corners[a], corners[b], corners[c], corners[d])

    def add_loft(self, rings, cap_start=True, cap_end=True):
        """
        Lofts a closed hull from a list of rings going from -Z (front) to +Z (rear).
        Each ring is ordered CCW in the XY plane when viewed from +Z:
        bottom-left -> bottom-right -> mid-right -> top-right -> top-left -> mid-left.
        Outward normal on bottom edge (+X) x (+Z) = -Y (outward).
        """
        n_rings = len(rings)
        n_pts = len(rings[0])
        for r in range(n_rings - 1):
            r0 = rings[r]
            r1 = rings[r + 1]
            v0 = r / max(1, n_rings - 1)
            v1 = (r + 1) / max(1, n_rings - 1)
            for i in range(n_pts):
                j = (i + 1) % n_pts
                u0 = i / n_pts
                u1 = (i + 1) / n_pts
                self.add_quad(r0[i], r0[j], r1[j], r1[i], (u0, v0), (u1, v0), (u1, v1), (u0, v1))
        if cap_start:
            c = np.mean(rings[0], axis=0)
            for i in range(n_pts):
                j = (i + 1) % n_pts
                self.add_tri(c, rings[0][j], rings[0][i])
        if cap_end:
            c = np.mean(rings[-1], axis=0)
            for i in range(n_pts):
                j = (i + 1) % n_pts
                self.add_tri(c, rings[-1][i], rings[-1][j])

    def add_cylinder(self, p0, p1, r0, r1, segs=12, cap0=True, cap1=True):
        p0 = np.asarray(p0, dtype=np.float32)
        p1 = np.asarray(p1, dtype=np.float32)
        axis = p1 - p0
        length = np.linalg.norm(axis)
        if length < 1e-6:
            return
        d = axis / length
        ref = np.array([0.0, 1.0, 0.0], dtype=np.float32) if abs(d[1]) < 0.9 else np.array([1.0, 0.0, 0.0], dtype=np.float32)
        u = np.cross(d, ref)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        ring0, ring1 = [], []
        for i in range(segs):
            ang = 2.0 * math.pi * i / segs
            ca, sa = math.cos(ang), math.sin(ang)
            radial = u * ca + v * sa
            ring0.append(p0 + radial * r0)
            ring1.append(p1 + radial * r1)
        for i in range(segs):
            j = (i + 1) % segs
            # Since u x v = d, ring goes CCW around +d; outward side quad is (r0[i], r0[j], r1[j], r1[i])
            # Check: (r0[j]-r0[i]) ~ +tangent, (r1[i]-r0[i]) ~ +d => tangent x d = outward!
            self.add_quad(ring0[i], ring0[j], ring1[j], ring1[i])
        if cap0 and r0 > 1e-5:
            for i in range(segs):
                j = (i + 1) % segs
                self.add_tri(p0, ring0[j], ring0[i])
        if cap1 and r1 > 1e-5:
            for i in range(segs):
                j = (i + 1) % segs
                self.add_tri(p1, ring1[i], ring1[j])

    def add_cone(self, base_center, apex, radius, segs=8):
        self.add_cylinder(base_center, apex, radius, 0.001, segs=segs, cap0=True, cap1=False)

    def add_icosphere_rock(self, center, radii, seed=1, jagged=0.22):
        rng = np.random.default_rng(seed)
        phi = (1.0 + math.sqrt(5.0)) / 2.0
        verts = np.array([
            [-1, phi, 0], [1, phi, 0], [-1, -phi, 0], [1, -phi, 0],
            [0, -1, phi], [0, 1, phi], [0, -1, -phi], [0, 1, -phi],
            [phi, 0, -1], [phi, 0, 1], [-phi, 0, -1], [-phi, 0, 1],
        ], dtype=np.float32)
        verts /= np.linalg.norm(verts, axis=1, keepdims=True)
        # Perturb vertices for low-poly faceted rock aesthetic
        scales = 1.0 + rng.uniform(-jagged, jagged, (len(verts), 1)).astype(np.float32)
        verts = verts * scales * np.asarray(radii, dtype=np.float32) + np.asarray(center, dtype=np.float32)
        # Flatten bottom slightly so rock grounds naturally
        min_y = center[1] - radii[1] * 0.65
        verts[:, 1] = np.maximum(verts[:, 1], min_y)
        faces = [
            (0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11),
            (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8),
            (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9),
            (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1),
        ]
        for a, b, c in faces:
            self.add_tri(verts[a], verts[b], verts[c])


def transform_pts(pts, rx=0.0, ry=0.0, rz=0.0):
    arr = pts.copy()
    if abs(rx) > 1e-6:
        c, s = math.cos(rx), math.sin(rx)
        m = np.array([[1, 0, 0], [0, c, -s], [0, s, c]], dtype=np.float32)
        arr = arr @ m.T
    if abs(ry) > 1e-6:
        c, s = math.cos(ry), math.sin(ry)
        m = np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]], dtype=np.float32)
        arr = arr @ m.T
    if abs(rz) > 1e-6:
        c, s = math.cos(rz), math.sin(rz)
        m = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]], dtype=np.float32)
        arr = arr @ m.T
    return arr


def mat(color, metallic=0.1, roughness=0.5, emissive=None, alpha=1.0):
    m = {
        "pbrMetallicRoughness": {
            "baseColorFactor": [float(color[0]), float(color[1]), float(color[2]), float(alpha)],
            "metallicFactor": float(metallic),
            "roughnessFactor": float(roughness),
        }
    }
    if emissive is not None:
        m["emissiveFactor"] = [float(emissive[0]), float(emissive[1]), float(emissive[2])]
    if alpha < 0.999:
        m["alphaMode"] = "BLEND"
    return m


def export_glb(parts: list, filepath: str):
    """Exports a list of MeshPart objects to a valid binary glTF 2.0 (.glb) file."""
    valid_parts = [p for p in parts if len(p.indices) > 0]
    bin_blob = bytearray()
    buffer_views = []
    accessors = []
    materials = []
    meshes = []
    nodes = []

    def append_bytes(data: bytes, target: int = None):
        while len(bin_blob) % 4 != 0:
            bin_blob.append(0)
        offset = len(bin_blob)
        bin_blob.extend(data)
        bv = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target is not None:
            bv["target"] = target
        bv_idx = len(buffer_views)
        buffer_views.append(bv)
        return bv_idx

    for idx, part in enumerate(valid_parts):
        pos_arr = np.asarray(part.positions, dtype=np.float32)
        nrm_arr = np.asarray(part.normals, dtype=np.float32)
        uv_arr = np.asarray(part.uvs, dtype=np.float32)
        idx_arr = np.asarray(part.indices, dtype=np.uint32)

        bv_pos = append_bytes(pos_arr.tobytes(), 34962)
        bv_nrm = append_bytes(nrm_arr.tobytes(), 34962)
        bv_uv = append_bytes(uv_arr.tobytes(), 34962)
        bv_idx = append_bytes(idx_arr.tobytes(), 34963)

        acc_pos = len(accessors)
        accessors.append({
            "bufferView": bv_pos,
            "componentType": 5126,
            "count": len(pos_arr),
            "type": "VEC3",
            "min": [float(x) for x in pos_arr.min(axis=0)],
            "max": [float(x) for x in pos_arr.max(axis=0)],
        })
        acc_nrm = len(accessors)
        accessors.append({
            "bufferView": bv_nrm,
            "componentType": 5126,
            "count": len(nrm_arr),
            "type": "VEC3",
        })
        acc_uv = len(accessors)
        accessors.append({
            "bufferView": bv_uv,
            "componentType": 5126,
            "count": len(uv_arr),
            "type": "VEC2",
        })
        acc_idx = len(accessors)
        accessors.append({
            "bufferView": bv_idx,
            "componentType": 5125,
            "count": len(idx_arr),
            "type": "SCALAR",
            "min": [int(idx_arr.min())],
            "max": [int(idx_arr.max())],
        })

        mat_idx = len(materials)
        m_dict = dict(part.material)
        m_dict["name"] = f"Mat_{part.name}"
        materials.append(m_dict)

        mesh_idx = len(meshes)
        meshes.append({
            "name": part.name,
            "primitives": [{
                "attributes": {
                    "POSITION": acc_pos,
                    "NORMAL": acc_nrm,
                    "TEXCOORD_0": acc_uv,
                },
                "indices": acc_idx,
                "material": mat_idx,
            }],
        })
        nodes.append({"name": part.name, "mesh": mesh_idx})

    while len(bin_blob) % 4 != 0:
        bin_blob.append(0)

    gltf = {
        "asset": {"version": "2.0", "generator": "RACING LEGENDS Procedural 3D Builder"},
        "scene": 0,
        "scenes": [{"name": "Root", "nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": materials,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(bin_blob)}],
    }
    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4 != 0:
        json_bytes += b" "

    total_len = 12 + 8 + len(json_bytes) + 8 + len(bin_blob)
    with open(filepath, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total_len))
        f.write(struct.pack("<II", len(json_bytes), 0x4E4F534A))
        f.write(json_bytes)
        f.write(struct.pack("<II", len(bin_blob), 0x004E4942))
        f.write(bin_blob)


def make_cross_section(z, w_bot, w_mid, w_top, y_bot, y_mid, y_top):
    """8-point aerodynamic car cross-section ordered CCW around the hull looking from -Z."""
    return [
        np.array([-w_bot, y_bot, z], dtype=np.float32),
        np.array([+w_bot, y_bot, z], dtype=np.float32),
        np.array([+w_mid, y_mid, z], dtype=np.float32),
        np.array([+w_top, y_top, z], dtype=np.float32),
        np.array([-w_top, y_top, z], dtype=np.float32),
        np.array([-w_mid, y_mid, z], dtype=np.float32),
    ]


def build_car(
    filename: str,
    primary_color,
    accent_color,
    body_sections,
    cabin_sections,
    wing_cfg,
    style: str = "gt",
):
    paint = MeshPart("PaintBody", mat(primary_color, metallic=0.65, roughness=0.22))
    accent = MeshPart("PaintAccent", mat(accent_color, metallic=0.35, roughness=0.25))
    glass = MeshPart("Glass", mat((0.035, 0.055, 0.085), metallic=0.02, roughness=0.12))
    carbon = MeshPart("DarkTrim", mat((0.10, 0.11, 0.13), metallic=0.25, roughness=0.55))
    chrome = MeshPart("Chrome", mat((0.86, 0.88, 0.92), metallic=0.95, roughness=0.12))
    headlight = MeshPart("Headlight", mat((1.0, 0.96, 0.84), metallic=0.1, roughness=0.1, emissive=(1.0, 0.92, 0.72)))
    taillight = MeshPart("Taillight", mat((0.95, 0.08, 0.10), metallic=0.1, roughness=0.15, emissive=(1.0, 0.08, 0.08)))

    # 1. Sculpted Main Chassis Hull
    rings = [make_cross_section(*sec) for sec in body_sections]
    paint.add_loft(rings, cap_start=True, cap_end=True)

    # 2. Cabin Greenhouse (dark tinted windshield/windows + painted roof cap)
    cab_rings = [make_cross_section(*sec) for sec in cabin_sections]
    glass.add_loft(cab_rings, cap_start=True, cap_end=True)
    # Painted roof panel cleanly above cabin top
    mid_c = cabin_sections[1]
    rear_c = cabin_sections[2]
    roof_z = (mid_c[0] + rear_c[0]) * 0.5
    roof_len = abs(rear_c[0] - mid_c[0]) * 0.90
    roof_y = max(mid_c[6], rear_c[6]) + 0.025
    paint.add_box((0.0, roof_y, roof_z), (mid_c[3] * 1.82, 0.04, roof_len))

    # 3. Racing Twin Stripes conformed cleanly along hood slope and roof
    s0, s1, s2 = body_sections[0], body_sections[1], body_sections[2]
    for sx in (-0.15, 0.15):
        sw = 0.075
        # Front nose stripe segment (s0 -> s1)
        accent.add_quad(
            (sx - sw, s0[6] + 0.014, s0[0] + 0.06),
            (sx - sw, s1[6] + 0.014, s1[0]),
            (sx + sw, s1[6] + 0.014, s1[0]),
            (sx + sw, s0[6] + 0.014, s0[0] + 0.06),
        )
        # Main hood stripe segment (s1 -> s2)
        accent.add_quad(
            (sx - sw, s1[6] + 0.014, s1[0]),
            (sx - sw, s2[6] + 0.014, s2[0]),
            (sx + sw, s2[6] + 0.014, s2[0]),
            (sx + sw, s1[6] + 0.014, s1[0]),
        )
        # Roof stripes cleanly on top of painted roof
        accent.add_box((sx, roof_y + 0.026, roof_z), (sw * 2.0, 0.014, roof_len * 0.94))

    # 4. Side Skirts, Front Splitter & Rear Diffuser
    z_min = body_sections[0][0]
    z_max = body_sections[-1][0]
    max_w = max(s[2] for s in body_sections)
    # Front aero splitter
    carbon.add_box((0.0, 0.20, z_min - 0.05), (max_w * 1.88, 0.06, 0.34))
    # Left & right side skirts & mirrors
    for side in (-1.0, 1.0):
        carbon.add_box((side * (max_w - 0.02), 0.21, 0.0), (0.12, 0.09, 1.72))
        # Side mirrors
        paint.add_box((side * (mid_c[2] + 0.14), mid_c[5] + 0.04, cabin_sections[0][0] + 0.28), (0.20, 0.08, 0.13))
    # Rear diffuser + fins
    carbon.add_box((0.0, 0.26, z_max - 0.06), (max_w * 1.72, 0.18, 0.26))
    for fx in (-0.45, -0.15, 0.15, 0.45):
        carbon.add_box((fx, 0.24, z_max + 0.03), (0.04, 0.15, 0.22))

    # Front Intake Grille with separate machined slats for realistic depth
    carbon.add_box((0.0, 0.34, z_min - 0.01), (max_w * 1.08, 0.18, 0.08))
    for grille_y in (0.31, 0.36, 0.41):
        chrome.add_box((0.0, grille_y, z_min - 0.058), (max_w * 0.72, 0.018, 0.014))

    # Fine body shut-lines, flush door handles and window pillars add scale cues
    # that keep the sculpted silhouettes from reading as single-piece toys.
    side_width = max(s[2] for s in body_sections)
    for side in (-1.0, 1.0):
        carbon.add_box((side * (side_width + 0.004), 0.46, 0.12), (0.012, 0.012, 1.02))
        carbon.add_box((side * (side_width + 0.004), 0.46, -0.42), (0.012, 0.34, 0.014))
        carbon.add_box((side * (side_width + 0.004), 0.46, 0.66), (0.012, 0.34, 0.014))
        chrome.add_box((side * (side_width + 0.018), 0.66, 0.20), (0.022, 0.035, 0.14))
        # B-pillar and A-pillar trim frame the dark tinted glass.
        carbon.add_box((side * 0.70, 0.93, 0.28), (0.042, 0.32, 0.065), rot_x=-0.08)
        carbon.add_box((side * 0.66, 0.84, -0.52), (0.045, 0.25, 0.075), rot_x=0.22)

    # Twin windshield wipers sit at the base of the steeply raked front glass.
    for wiper_x in (-0.20, 0.20):
        carbon.add_box((wiper_x, 0.865, -0.61), (0.018, 0.018, 0.44), rot_y=0.16 if wiper_x > 0 else -0.16)

    # 5. Headlights & Taillights (flush into front nose & rear fascia)
    y_hl = (body_sections[0][5] + body_sections[0][6]) * 0.52
    for side in (-1.0, 1.0):
        if style == "hyper" or style == "lmp":
            headlight.add_box((side * (body_sections[0][2] * 0.72), y_hl, z_min + 0.08), (0.34, 0.065, 0.22), rot_x=0.22, rot_y=side * 0.16)
        else:
            headlight.add_box((side * (body_sections[0][2] * 0.72), y_hl, z_min + 0.06), (0.32, 0.095, 0.18), rot_x=0.14, rot_y=side * 0.12)

    y_tl = body_sections[-1][5] + 0.05
    if style == "muscle":
        for side in (-1.0, 1.0):
            for bar in (-0.15, 0.0, 0.15):
                taillight.add_box((side * 0.60 + bar * 0.52, y_tl, z_max + 0.01), (0.065, 0.15, 0.06))
    elif style == "drifter" or style == "hyper":
        taillight.add_box((0.0, y_tl, z_max + 0.01), (body_sections[-1][2] * 1.72, 0.085, 0.065))
    else:
        for side in (-1.0, 1.0):
            taillight.add_box((side * 0.54, y_tl, z_max + 0.01), (0.36, 0.13, 0.065))

    # 6. Exhaust Pipes
    if style == "muscle":
        ex_xs = (-0.54, -0.38, 0.38, 0.54)
    else:
        ex_xs = (-0.42, 0.42)
    for ex in ex_xs:
        chrome.add_cylinder((ex, 0.27, z_max - 0.18), (ex, 0.27, z_max + 0.14), 0.065, 0.065, segs=10)

    # 7. Style-Specific Signature Aero Parts
    if style == "muscle":
        # V8 Supercharger Hood Scoop
        carbon.add_box((0.0, body_sections[2][6] + 0.11, -1.05), (0.56, 0.16, 0.85))
        chrome.add_box((0.0, body_sections[2][6] + 0.12, -1.48), (0.50, 0.12, 0.06))
    elif style == "lmp":
        # Le Mans Dorsal Shark Fin
        paint.add_box((0.0, 1.06, 0.96), (0.06, 0.44, 1.38))
        # Glowing cyber cyan accent strips on front wheel pods
        accent_glow = MeshPart("CyberTrim", mat((0.0, 0.9, 1.0), metallic=0.2, roughness=0.2, emissive=(0.0, 0.85, 1.0)))
        for side in (-1.0, 1.0):
            accent_glow.add_box((side * (max_w - 0.01), 0.46, 0.0), (0.04, 0.05, 3.2))
        extra_parts = [accent_glow]
    else:
        extra_parts = []

    if style != "lmp":
        extra_parts = []

    # 8. Rear Spoiler / GT Wing
    if wing_cfg:
        wy, wz, ww, wd, endplate_h = wing_cfg
        # Wing blade
        carbon.add_box((0.0, wy, wz), (ww, 0.055, wd), rot_x=0.10)
        # Dual struts
        deck_y = body_sections[-2][6] - 0.04
        strut_h = max(0.08, wy - deck_y)
        for sx in (-ww * 0.28, ww * 0.28):
            carbon.add_box((sx, deck_y + strut_h * 0.5, wz - 0.02), (0.055, strut_h, 0.18))
        # Endplates painted in accent color
        for side in (-1.0, 1.0):
            accent.add_box((side * (ww * 0.5 + 0.01), wy, wz), (0.04, endplate_h, wd * 1.18))

    all_parts = [paint, accent, glass, carbon, chrome, headlight, taillight] + extra_parts
    export_glb(all_parts, os.path.join(MODEL_DIR, filename))


def build_all_cars():
    # 1. SOLARIS GT — Balanced Italian-style Sports Coupe
    build_car(
        "car_solaris_gt.glb",
        primary_color=(0.86, 0.12, 0.16),
        accent_color=(0.95, 0.96, 0.98),
        body_sections=[
            (-2.18, 0.72, 0.82, 0.68, 0.22, 0.42, 0.52),
            (-1.68, 0.88, 0.96, 0.84, 0.22, 0.56, 0.74),
            (-0.82, 0.90, 0.98, 0.88, 0.22, 0.62, 0.84),
            (+0.80, 0.90, 0.99, 0.90, 0.22, 0.66, 0.88),
            (+1.72, 0.88, 0.97, 0.86, 0.24, 0.68, 0.86),
            (+2.16, 0.78, 0.88, 0.76, 0.30, 0.62, 0.78),
        ],
        cabin_sections=[
            (-0.68, 0.76, 0.76, 0.64, 0.78, 0.84, 0.88),
            (-0.12, 0.76, 0.76, 0.58, 0.80, 1.02, 1.24),
            (+0.78, 0.76, 0.76, 0.56, 0.82, 1.02, 1.22),
            (+1.55, 0.74, 0.74, 0.54, 0.82, 0.86, 0.90),
        ],
        wing_cfg=(1.04, 1.98, 1.76, 0.28, 0.22),
        style="gt",
    )

    # 2. KAZE DRIFTER — Widebody JDM Drift Tuner
    build_car(
        "car_kaze_drifter.glb",
        primary_color=(0.06, 0.72, 0.92),
        accent_color=(0.12, 0.14, 0.18),
        body_sections=[
            (-2.14, 0.80, 0.90, 0.80, 0.20, 0.48, 0.62),
            (-1.55, 0.94, 1.04, 0.92, 0.20, 0.62, 0.78),
            (-0.70, 0.94, 1.04, 0.92, 0.20, 0.66, 0.84),
            (+0.92, 0.94, 1.05, 0.94, 0.20, 0.68, 0.86),
            (+1.75, 0.92, 1.02, 0.90, 0.22, 0.66, 0.84),
            (+2.14, 0.84, 0.94, 0.84, 0.26, 0.60, 0.78),
        ],
        cabin_sections=[
            (-0.62, 0.78, 0.78, 0.66, 0.80, 0.86, 0.90),
            (-0.10, 0.78, 0.78, 0.62, 0.82, 1.06, 1.28),
            (+0.86, 0.78, 0.78, 0.60, 0.82, 1.06, 1.26),
            (+1.52, 0.76, 0.76, 0.58, 0.82, 0.86, 0.90),
        ],
        wing_cfg=(1.22, 2.02, 2.02, 0.34, 0.32),
        style="drifter",
    )

    # 3. TITAN V8 — Muscular Heavy Interceptor
    build_car(
        "car_titan_v8.glb",
        primary_color=(0.94, 0.62, 0.08),
        accent_color=(0.14, 0.14, 0.16),
        body_sections=[
            (-2.24, 0.84, 0.94, 0.88, 0.24, 0.54, 0.74),
            (-1.60, 0.94, 1.02, 0.94, 0.24, 0.66, 0.86),
            (-0.65, 0.94, 1.02, 0.94, 0.24, 0.68, 0.88),
            (+0.85, 0.94, 1.04, 0.96, 0.24, 0.72, 0.92),
            (+1.80, 0.92, 1.00, 0.92, 0.26, 0.70, 0.88),
            (+2.22, 0.86, 0.94, 0.86, 0.30, 0.66, 0.84),
        ],
        cabin_sections=[
            (-0.52, 0.80, 0.80, 0.68, 0.84, 0.90, 0.94),
            (+0.02, 0.80, 0.80, 0.64, 0.86, 1.12, 1.32),
            (+0.94, 0.80, 0.80, 0.62, 0.86, 1.10, 1.28),
            (+1.68, 0.78, 0.78, 0.60, 0.86, 0.90, 0.94),
        ],
        wing_cfg=(0.98, 2.06, 1.82, 0.24, 0.14),
        style="muscle",
    )

    # 4. AERO VECTOR — Low-Slung Mid-Engine Track Supercar
    build_car(
        "car_aero_vector.glb",
        primary_color=(0.08, 0.78, 0.44),
        accent_color=(0.96, 0.98, 0.98),
        body_sections=[
            (-2.26, 0.68, 0.84, 0.62, 0.18, 0.36, 0.46),
            (-1.65, 0.92, 1.02, 0.86, 0.18, 0.52, 0.68),
            (-0.85, 0.92, 1.02, 0.90, 0.18, 0.58, 0.76),
            (+0.82, 0.94, 1.04, 0.92, 0.18, 0.64, 0.84),
            (+1.78, 0.92, 1.02, 0.88, 0.22, 0.66, 0.84),
            (+2.22, 0.80, 0.92, 0.78, 0.28, 0.58, 0.74),
        ],
        cabin_sections=[
            (-0.86, 0.74, 0.74, 0.60, 0.70, 0.76, 0.80),
            (-0.18, 0.74, 0.74, 0.54, 0.72, 0.96, 1.14),
            (+0.62, 0.74, 0.74, 0.50, 0.74, 0.96, 1.12),
            (+1.58, 0.72, 0.72, 0.48, 0.78, 0.82, 0.86),
        ],
        wing_cfg=(1.10, 2.08, 1.98, 0.34, 0.28),
        style="hyper",
    )

    # 5. APEX PROTOTYPE — Le Mans Cyber Hypercar
    build_car(
        "car_apex_prototype.glb",
        primary_color=(0.36, 0.12, 0.76),
        accent_color=(1.0, 0.18, 0.66),
        body_sections=[
            (-2.32, 0.74, 0.94, 0.76, 0.16, 0.38, 0.52),
            (-1.60, 0.96, 1.06, 0.94, 0.16, 0.58, 0.74),
            (-0.78, 0.90, 1.00, 0.86, 0.16, 0.52, 0.68),
            (+0.86, 0.96, 1.06, 0.94, 0.16, 0.62, 0.78),
            (+1.82, 0.94, 1.04, 0.90, 0.20, 0.64, 0.80),
            (+2.28, 0.82, 0.94, 0.80, 0.26, 0.56, 0.72),
        ],
        cabin_sections=[
            (-0.82, 0.62, 0.62, 0.48, 0.66, 0.76, 0.84),
            (-0.15, 0.62, 0.62, 0.44, 0.68, 0.96, 1.12),
            (+0.64, 0.62, 0.62, 0.40, 0.68, 0.94, 1.10),
            (+1.42, 0.58, 0.58, 0.34, 0.74, 0.80, 0.84),
        ],
        wing_cfg=(1.16, 2.12, 2.08, 0.38, 0.36),
        style="lmp",
    )


    # 6. TEMPEST RALLY — compact all-weather rally coupe
    build_car(
        "car_tempest_rally.glb",
        primary_color=(0.92, 0.28, 0.06),
        accent_color=(0.98, 0.86, 0.20),
        body_sections=[
            (-2.10, 0.76, 0.86, 0.74, 0.24, 0.46, 0.60),
            (-1.55, 0.90, 0.98, 0.86, 0.24, 0.62, 0.80),
            (-0.72, 0.92, 1.00, 0.90, 0.24, 0.66, 0.86),
            (+0.78, 0.92, 1.00, 0.90, 0.24, 0.68, 0.88),
            (+1.58, 0.90, 0.98, 0.86, 0.26, 0.66, 0.84),
            (+2.08, 0.82, 0.90, 0.80, 0.30, 0.62, 0.80),
        ],
        cabin_sections=[
            (-0.82, 0.74, 0.74, 0.62, 0.80, 0.90, 0.94),
            (-0.24, 0.74, 0.74, 0.58, 0.82, 1.10, 1.30),
            (+0.68, 0.74, 0.74, 0.56, 0.82, 1.10, 1.28),
            (+1.48, 0.72, 0.72, 0.54, 0.84, 0.92, 0.96),
        ],
        wing_cfg=(1.12, 1.96, 1.88, 0.30, 0.24),
        style="gt",
    )

    # 7. BOREALIS E — low-drag electric grand tourer
    build_car(
        "car_borealis_electric.glb",
        primary_color=(0.08, 0.56, 0.88),
        accent_color=(0.70, 0.95, 1.0),
        body_sections=[
            (-2.30, 0.68, 0.82, 0.62, 0.18, 0.36, 0.48),
            (-1.62, 0.90, 1.00, 0.84, 0.18, 0.50, 0.66),
            (-0.80, 0.92, 1.02, 0.88, 0.18, 0.56, 0.74),
            (+0.84, 0.94, 1.02, 0.90, 0.18, 0.62, 0.82),
            (+1.72, 0.90, 0.98, 0.86, 0.22, 0.64, 0.82),
            (+2.24, 0.78, 0.88, 0.76, 0.28, 0.58, 0.74),
        ],
        cabin_sections=[
            (-0.86, 0.72, 0.72, 0.58, 0.70, 0.76, 0.82),
            (-0.16, 0.72, 0.72, 0.52, 0.72, 0.98, 1.16),
            (+0.66, 0.72, 0.72, 0.48, 0.74, 0.98, 1.14),
            (+1.54, 0.70, 0.70, 0.46, 0.78, 0.82, 0.86),
        ],
        wing_cfg=(1.02, 2.08, 1.94, 0.30, 0.24),
        style="hyper",
    )

    # 8. AURORA GT — long-nose grand touring coupe, sculpted independently.
    build_car(
        "car_aurora_gt.glb",
        primary_color=(0.48, 0.20, 0.88),
        accent_color=(0.15, 0.92, 0.90),
        body_sections=[
            (-2.28, 0.68, 0.80, 0.62, 0.20, 0.38, 0.48),
            (-1.70, 0.88, 0.98, 0.82, 0.20, 0.52, 0.66),
            (-0.82, 0.92, 1.00, 0.86, 0.22, 0.60, 0.80),
            (+0.78, 0.92, 1.00, 0.88, 0.22, 0.64, 0.86),
            (+1.66, 0.88, 0.96, 0.82, 0.24, 0.62, 0.82),
            (+2.20, 0.76, 0.86, 0.72, 0.28, 0.56, 0.72),
        ],
        cabin_sections=[
            (-0.72, 0.72, 0.72, 0.60, 0.76, 0.82, 0.86),
            (-0.10, 0.72, 0.72, 0.54, 0.78, 1.00, 1.20),
            (+0.72, 0.72, 0.72, 0.52, 0.80, 1.00, 1.18),
            (+1.48, 0.70, 0.70, 0.50, 0.80, 0.84, 0.88),
        ],
        wing_cfg=(1.02, 2.00, 1.82, 0.26, 0.20),
        style="gt",
    )

    # 9. FALCON R — raised rally coupe with wide track and rally aero.
    build_car(
        "car_falcon_r.glb",
        primary_color=(0.90, 0.42, 0.08),
        accent_color=(0.94, 0.97, 1.0),
        body_sections=[
            (-2.16, 0.76, 0.88, 0.72, 0.26, 0.44, 0.56),
            (-1.56, 0.96, 1.08, 0.92, 0.28, 0.58, 0.76),
            (-0.72, 0.98, 1.10, 0.94, 0.28, 0.64, 0.84),
            (+0.90, 0.98, 1.10, 0.94, 0.28, 0.66, 0.86),
            (+1.72, 0.94, 1.06, 0.90, 0.30, 0.64, 0.84),
            (+2.14, 0.84, 0.96, 0.82, 0.32, 0.58, 0.76),
        ],
        cabin_sections=[
            (-0.64, 0.78, 0.78, 0.66, 0.82, 0.88, 0.92),
            (-0.12, 0.78, 0.78, 0.62, 0.84, 1.08, 1.30),
            (+0.78, 0.78, 0.78, 0.60, 0.86, 1.08, 1.28),
            (+1.54, 0.76, 0.76, 0.58, 0.84, 0.90, 0.94),
        ],
        wing_cfg=(1.10, 2.00, 1.96, 0.32, 0.26),
        style="rally",
    )

    # 10. VORTEX X — low, wide mid-engine hypercar with an aggressive nose.
    build_car(
        "car_vortex_x.glb",
        primary_color=(0.10, 0.78, 0.62),
        accent_color=(0.06, 0.10, 0.16),
        body_sections=[
            (-2.38, 0.62, 0.78, 0.56, 0.18, 0.34, 0.44),
            (-1.72, 0.90, 1.00, 0.82, 0.18, 0.48, 0.62),
            (-0.78, 0.96, 1.06, 0.90, 0.18, 0.58, 0.76),
            (+0.88, 0.98, 1.08, 0.92, 0.20, 0.62, 0.82),
            (+1.72, 0.92, 1.02, 0.86, 0.22, 0.60, 0.80),
            (+2.30, 0.78, 0.90, 0.74, 0.28, 0.54, 0.70),
        ],
        cabin_sections=[
            (-0.92, 0.70, 0.70, 0.56, 0.70, 0.76, 0.82),
            (-0.16, 0.70, 0.70, 0.50, 0.72, 0.94, 1.12),
            (+0.70, 0.70, 0.70, 0.48, 0.74, 0.94, 1.10),
            (+1.46, 0.68, 0.68, 0.46, 0.76, 0.80, 0.84),
        ],
        wing_cfg=(1.05, 2.10, 1.90, 0.28, 0.22),
        style="hyper",
    )

    # 11. ZENITH E — futuristic electric prototype with a dorsal fin and cyan aero.
    build_car(
        "car_zenith_e.glb",
        primary_color=(0.78, 0.86, 0.96),
        accent_color=(0.08, 0.74, 0.96),
        body_sections=[
            (-2.44, 0.60, 0.76, 0.54, 0.18, 0.32, 0.42),
            (-1.72, 0.88, 0.98, 0.80, 0.18, 0.46, 0.60),
            (-0.76, 0.94, 1.04, 0.88, 0.20, 0.56, 0.76),
            (+0.86, 0.96, 1.06, 0.90, 0.20, 0.60, 0.82),
            (+1.68, 0.90, 1.00, 0.84, 0.24, 0.58, 0.78),
            (+2.28, 0.76, 0.88, 0.72, 0.28, 0.52, 0.68),
        ],
        cabin_sections=[
            (-0.88, 0.70, 0.70, 0.56, 0.68, 0.74, 0.80),
            (-0.12, 0.70, 0.70, 0.50, 0.70, 0.92, 1.10),
            (+0.68, 0.70, 0.70, 0.48, 0.72, 0.92, 1.08),
            (+1.44, 0.68, 0.68, 0.46, 0.74, 0.78, 0.82),
        ],
        wing_cfg=(1.02, 2.10, 1.84, 0.30, 0.24),
        style="lmp",
    )

    # 12. MONARCH 69 — classic long-hood V8 muscle car, broad shoulders and scoop.
    build_car(
        "car_monarch_69.glb",
        primary_color=(0.72, 0.08, 0.12),
        accent_color=(0.94, 0.76, 0.24),
        body_sections=[
            (-2.34, 0.72, 0.86, 0.68, 0.28, 0.42, 0.54),
            (-1.74, 0.94, 1.04, 0.88, 0.30, 0.56, 0.74),
            (-0.78, 0.98, 1.10, 0.94, 0.30, 0.62, 0.82),
            (+0.86, 0.98, 1.10, 0.94, 0.30, 0.64, 0.84),
            (+1.72, 0.96, 1.08, 0.92, 0.32, 0.62, 0.82),
            (+2.26, 0.84, 0.98, 0.82, 0.34, 0.56, 0.74),
        ],
        cabin_sections=[
            (-0.64, 0.80, 0.80, 0.68, 0.80, 0.86, 0.90),
            (-0.08, 0.80, 0.80, 0.64, 0.82, 1.06, 1.28),
            (+0.78, 0.80, 0.80, 0.62, 0.84, 1.06, 1.26),
            (+1.52, 0.78, 0.78, 0.60, 0.82, 0.88, 0.92),
        ],
        wing_cfg=(1.02, 2.05, 1.80, 0.26, 0.20),
        style="muscle",
    )


def build_wheel():
    """3D racing wheel centered at origin, rotating around X axis, radius = 0.34, width = 0.28."""
    tire = MeshPart("Tire", mat((0.075, 0.078, 0.085), metallic=0.0, roughness=0.92))
    tread = MeshPart("TreadBlocks", mat((0.055, 0.058, 0.064), metallic=0.0, roughness=0.96))
    sidewall = MeshPart("SidewallGrooves", mat((0.045, 0.047, 0.052), metallic=0.0, roughness=0.94))
    rim = MeshPart("Rim", mat((0.82, 0.85, 0.90), metallic=0.90, roughness=0.18))
    caliper = MeshPart("Caliper", mat((0.92, 0.12, 0.14), metallic=0.35, roughness=0.30))

    # Main rubber tire cylinder (slightly beveled edges)
    tire.add_cylinder((-0.14, 0, 0), (+0.14, 0, 0), 0.34, 0.34, segs=24, cap0=True, cap1=True)
    # Fine transverse tread blocks and subtle sidewall channels improve wheel read at race speed.
    for i in range(40):
        ang = 2.0 * math.pi * i / 40.0
        cy = math.cos(ang) * 0.343
        cz = math.sin(ang) * 0.343
        tread.add_box((0.0, cy, cz), (0.22, 0.025, 0.012), rot_x=ang)
    sidewall.add_cylinder((-0.146, 0, 0), (-0.142, 0, 0), 0.292, 0.292, segs=28, cap0=False, cap1=False)
    sidewall.add_cylinder((0.142, 0, 0), (0.146, 0, 0), 0.292, 0.292, segs=28, cap0=False, cap1=False)
    # Recessed alloy rim barrel on both sides
    rim.add_cylinder((-0.145, 0, 0), (+0.145, 0, 0), 0.22, 0.22, segs=16, cap0=True, cap1=True)
    # Center hub cap
    rim.add_cylinder((-0.155, 0, 0), (+0.155, 0, 0), 0.07, 0.07, segs=10, cap0=True, cap1=True)
    # 5 sculpted spokes sticking slightly proud on outer face
    for i in range(5):
        ang = 2.0 * math.pi * i / 5.0
        cy = math.cos(ang) * 0.115
        cz = math.sin(ang) * 0.115
        rim.add_box((0.0, cy, cz), (0.31, 0.19, 0.045), rot_x=-ang)
    # Red brake caliper accent
    caliper.add_box((0.0, 0.11, -0.10), (0.16, 0.10, 0.12))

    export_glb([tire, tread, sidewall, rim, caliper], os.path.join(MODEL_DIR, "wheel_sport.glb"))


def build_props():
    # 1. Palm Tree (Coastal Sunset)
    trunk = MeshPart("Trunk", mat((0.48, 0.33, 0.20), metallic=0.0, roughness=0.88))
    leaves = MeshPart("Leaves", mat((0.22, 0.62, 0.22), metallic=0.0, roughness=0.65))
    pts = [(0, 0, 0), (0.15, 2.2, 0.08), (0.42, 4.6, 0.16), (0.78, 7.0, 0.24), (1.05, 9.0, 0.28)]
    rads = [0.42, 0.35, 0.29, 0.23, 0.18]
    for i in range(len(pts) - 1):
        trunk.add_cylinder(pts[i], pts[i + 1], rads[i], rads[i + 1], segs=7)
    top = np.array(pts[-1], dtype=np.float32)
    for i in range(7):
        ang = 2.0 * math.pi * i / 7.0
        dx, dz = math.cos(ang), math.sin(ang)
        mid = top + np.array([dx * 1.9, 0.65, dz * 1.9], dtype=np.float32)
        tip = top + np.array([dx * 3.8, -0.85, dz * 3.8], dtype=np.float32)
        side = np.array([-dz, 0.0, dx], dtype=np.float32) * 0.55
        leaves.add_quad(top, mid + side, tip, mid - side)
        leaves.add_quad(top, mid - side, tip, mid + side)  # double-sided
    export_glb([trunk, leaves], os.path.join(MODEL_DIR, "prop_palm_tree.glb"))

    # 2. Snow-Dusted Pine Tree (Alpine Pass)
    trunk = MeshPart("Trunk", mat((0.36, 0.24, 0.15), metallic=0.0, roughness=0.9))
    needles = MeshPart("Needles", mat((0.12, 0.36, 0.20), metallic=0.0, roughness=0.75))
    snow = MeshPart("Snow", mat((0.92, 0.96, 1.0), metallic=0.0, roughness=0.5))
    trunk.add_cylinder((0, 0, 0), (0, 2.4, 0), 0.38, 0.26, segs=6)
    tiers = [(1.8, 5.2, 2.6), (3.8, 7.2, 2.1), (5.6, 9.0, 1.5), (7.2, 10.6, 0.95)]
    for y0, y1, r in tiers:
        needles.add_cone((0, y0, 0), (0, y1, 0), r, segs=7)
        snow.add_cone((0, y0 + (y1 - y0) * 0.52, 0), (0, y1 + 0.08, 0), r * 0.52, segs=7)
    export_glb([trunk, needles, snow], os.path.join(MODEL_DIR, "prop_pine_tree.glb"))

    # 3. Desert Saguaro Cactus (Canyon Rush)
    cactus = MeshPart("Cactus", mat((0.24, 0.56, 0.24), metallic=0.0, roughness=0.78))
    cactus.add_cylinder((0, 0, 0), (0, 6.2, 0), 0.45, 0.38, segs=8)
    cactus.add_cylinder((0.2, 2.6, 0), (1.45, 2.9, 0), 0.30, 0.28, segs=7)
    cactus.add_cylinder((1.45, 2.8, 0), (1.45, 5.1, 0), 0.28, 0.25, segs=7)
    cactus.add_cylinder((-0.2, 3.3, 0), (-1.35, 3.6, 0), 0.28, 0.26, segs=7)
    cactus.add_cylinder((-1.35, 3.5, 0), (-1.35, 5.5, 0), 0.26, 0.23, segs=7)
    export_glb([cactus], os.path.join(MODEL_DIR, "prop_cactus.glb"))

    # 4. Faceted Low-Poly Rock / Mesa Boulder (recolorable per biome!)
    rock = MeshPart("Rock", mat((0.68, 0.46, 0.34), metallic=0.0, roughness=0.88))
    rock.add_icosphere_rock((0, 1.8, 0), (3.4, 2.8, 2.9), seed=7, jagged=0.28)
    rock.add_icosphere_rock((2.2, 1.0, 1.4), (2.0, 1.6, 1.8), seed=19, jagged=0.25)
    export_glb([rock], os.path.join(MODEL_DIR, "prop_rock_mesa.glb"))

    # 5. Mediterranean Coastal Villa
    wall = MeshPart("Walls", mat((0.96, 0.94, 0.88), metallic=0.0, roughness=0.75))
    roof = MeshPart("Roof", mat((0.78, 0.34, 0.20), metallic=0.0, roughness=0.7))
    win = MeshPart("Windows", mat((0.14, 0.38, 0.72), metallic=0.2, roughness=0.3))
    wall.add_box((0, 2.4, 0), (7.0, 4.8, 5.4))
    wall.add_box((2.4, 5.4, -0.5), (3.0, 1.8, 3.4))
    roof.add_box((0, 5.0, 0), (7.6, 0.55, 6.0))
    roof.add_box((2.4, 6.5, -0.5), (3.5, 0.45, 3.9))
    for wx in (-2.0, 0.0, 2.0):
        win.add_box((wx, 2.8, 2.74), (0.95, 1.25, 0.12))
        win.add_box((wx, 2.8, -2.74), (0.95, 1.25, 0.12))
    export_glb([wall, roof, win], os.path.join(MODEL_DIR, "prop_villa.glb"))

    # 6. Bavarian Alpine Chalet
    base = MeshPart("StoneBase", mat((0.90, 0.88, 0.82), metallic=0.0, roughness=0.82))
    wood = MeshPart("Timber", mat((0.46, 0.28, 0.14), metallic=0.0, roughness=0.82))
    snow_roof = MeshPart("SnowRoof", mat((0.94, 0.97, 1.0), metallic=0.0, roughness=0.45))
    warm_win = MeshPart("WarmWindows", mat((1.0, 0.82, 0.42), metallic=0.1, roughness=0.2, emissive=(0.95, 0.72, 0.28)))
    base.add_box((0, 1.5, 0), (8.0, 3.0, 6.2))
    wood.add_box((0, 4.0, 0), (8.4, 2.2, 6.6))
    # Pitched chalet roof (two slanted slabs)
    snow_roof.add_box((-2.5, 6.2, 0), (5.8, 0.55, 7.6), rot_z=0.44)
    snow_roof.add_box((+2.5, 6.2, 0), (5.8, 0.55, 7.6), rot_z=-0.44)
    for wx in (-2.2, 0.0, 2.2):
        warm_win.add_box((wx, 4.0, 3.35), (1.0, 1.0, 0.12))
        warm_win.add_box((wx, 1.8, 3.15), (1.0, 1.0, 0.12))
    export_glb([base, wood, snow_roof, warm_win], os.path.join(MODEL_DIR, "prop_chalet.glb"))

    # 7. Cyberpunk Neon Skyscraper Tower (Neon Metro)
    tower = MeshPart("TowerBody", mat((0.08, 0.09, 0.17), metallic=0.45, roughness=0.35))
    neon_c = MeshPart("NeonCyan", mat((0.0, 0.92, 1.0), metallic=0.1, roughness=0.2, emissive=(0.0, 0.95, 1.0)))
    neon_m = MeshPart("NeonMagenta", mat((1.0, 0.16, 0.68), metallic=0.1, roughness=0.2, emissive=(1.0, 0.18, 0.72)))
    tower.add_box((0, 18.0, 0), (11.0, 36.0, 11.0))
    tower.add_box((0, 38.5, 0), (7.0, 5.0, 7.0))
    # Vertical glowing neon edge strips
    for sx in (-5.56, 5.56):
        neon_c.add_box((sx, 18.0, 5.56), (0.35, 35.5, 0.35))
        neon_m.add_box((sx, 18.0, -5.56), (0.35, 35.5, 0.35))
    # Horizontal lit window floor bands
    for fy in range(4, 34, 4):
        band = neon_c if (fy // 4) % 2 == 0 else neon_m
        band.add_box((0, float(fy), 5.54), (9.4, 0.45, 0.15))
        band.add_box((0, float(fy), -5.54), (9.4, 0.45, 0.15))
        band.add_box((5.54, float(fy), 0), (0.15, 0.45, 9.4))
        band.add_box((-5.54, float(fy), 0), (0.15, 0.45, 9.4))
    # Rooftop antenna
    neon_m.add_cylinder((0, 41.0, 0), (0, 48.0, 0), 0.25, 0.06, segs=6)
    export_glb([tower, neon_c, neon_m], os.path.join(MODEL_DIR, "prop_skyscraper.glb"))

    # 8. Neon Highway Overhead Arch (Neon Metro)
    steel = MeshPart("ArchSteel", mat((0.12, 0.14, 0.22), metallic=0.65, roughness=0.35))
    glow_c = MeshPart("ArchCyan", mat((0.0, 0.92, 1.0), metallic=0.1, roughness=0.15, emissive=(0.0, 0.95, 1.0)))
    glow_m = MeshPart("ArchMagenta", mat((1.0, 0.16, 0.66), metallic=0.1, roughness=0.15, emissive=(1.0, 0.18, 0.68)))
    span = 19.0
    h = 9.0
    for side in (-1.0, 1.0):
        steel.add_box((side * (span * 0.5), h * 0.5, 0), (1.1, h, 1.4))
        glow_c.add_box((side * (span * 0.5 - 0.62), h * 0.5, 0), (0.24, h - 0.8, 0.65))
    steel.add_box((0, h + 0.4, 0), (span + 1.2, 1.1, 1.5))
    glow_m.add_box((0, h - 0.22, 0), (span - 0.8, 0.30, 0.72))
    export_glb([steel, glow_c, glow_m], os.path.join(MODEL_DIR, "prop_neon_arch.glb"))

    # 9. Modern Racing Streetlamp
    pole = MeshPart("Pole", mat((0.24, 0.26, 0.32), metallic=0.75, roughness=0.35))
    lamp = MeshPart("LampGlow", mat((0.95, 0.98, 1.0), metallic=0.1, roughness=0.1, emissive=(0.85, 0.95, 1.0)))
    pole.add_cylinder((0, 0, 0), (0, 8.2, 0), 0.18, 0.11, segs=6)
    pole.add_box((1.2, 8.1, 0), (2.6, 0.16, 0.18))
    lamp.add_box((2.3, 7.92, 0), (0.95, 0.16, 0.45))
    export_glb([pole, lamp], os.path.join(MODEL_DIR, "prop_streetlamp.glb"))

    # 10. Spectator Grandstand (Start/Finish)
    struct_m = MeshPart("Structure", mat((0.20, 0.22, 0.28), metallic=0.35, roughness=0.6))
    canopy = MeshPart("Canopy", mat((0.92, 0.94, 0.98), metallic=0.2, roughness=0.4))
    accent_r = MeshPart("StandAccent", mat((0.90, 0.16, 0.22), metallic=0.2, roughness=0.4))
    crowd_a = MeshPart("CrowdA", mat((0.18, 0.66, 0.96), metallic=0.0, roughness=0.7))
    crowd_b = MeshPart("CrowdB", mat((0.98, 0.76, 0.16), metallic=0.0, roughness=0.7))
    # Tiered steps
    for tier in range(5):
        struct_m.add_box((0, 0.6 + tier * 0.95, tier * 1.1), (18.0, 0.9, 1.2))
        for seat in range(-8, 9, 2):
            c_part = crowd_a if (seat + tier) % 2 == 0 else crowd_b
            c_part.add_box((seat * 0.95, 1.35 + tier * 0.95, tier * 1.1), (0.55, 0.75, 0.45))
    # Rear pillars & overhanging canopy
    for px in (-8.2, 0.0, 8.2):
        struct_m.add_box((px, 4.4, 5.2), (0.55, 8.8, 0.55))
    canopy.add_box((0, 8.8, 2.2), (19.0, 0.45, 7.2), rot_x=-0.12)
    accent_r.add_box((0, 8.4, -1.4), (19.0, 0.55, 0.35))
    export_glb([struct_m, canopy, accent_r, crowd_a, crowd_b], os.path.join(MODEL_DIR, "prop_grandstand.glb"))

    # 11. Sailboat (Coastal Sunset Ocean)
    hull = MeshPart("Hull", mat((0.95, 0.95, 0.98), metallic=0.1, roughness=0.4))
    sail = MeshPart("Sail", mat((1.0, 0.98, 0.92), metallic=0.0, roughness=0.6))
    stripe = MeshPart("HullStripe", mat((0.10, 0.42, 0.82), metallic=0.1, roughness=0.4))
    hull.add_box((0, 0.5, 0), (2.4, 1.0, 6.2))
    stripe.add_box((0, 0.65, 0), (2.48, 0.25, 6.28))
    hull.add_cylinder((0, 1.0, 0.2), (0, 8.2, 0.2), 0.12, 0.07, segs=6)
    # Main triangular sail (double-sided)
    p_top = (0, 8.0, 0.2)
    p_bot1 = (0, 1.6, 0.2)
    p_bot2 = (0, 1.8, -2.8)
    sail.add_tri(p_top, p_bot1, p_bot2)
    sail.add_tri(p_top, p_bot2, p_bot1)
    export_glb([hull, stripe, sail], os.path.join(MODEL_DIR, "prop_sailboat.glb"))

    # 12. Sakura Cherry Blossom Tree (Sakura Harbor)
    trunk = MeshPart("SakuraTrunk", mat((0.32, 0.20, 0.16), metallic=0.0, roughness=0.88))
    blossom_a = MeshPart("BlossomPink", mat((0.98, 0.48, 0.72), metallic=0.0, roughness=0.72))
    blossom_b = MeshPart("BlossomLight", mat((1.0, 0.72, 0.85), metallic=0.0, roughness=0.68))
    trunk.add_cylinder((0, 0, 0), (0.35, 3.6, 0.15), 0.42, 0.24, segs=7)
    trunk.add_cylinder((0.2, 2.5, 0.1), (-1.4, 4.4, -0.7), 0.22, 0.11, segs=6)
    trunk.add_cylinder((0.25, 2.8, 0.1), (1.6, 4.6, 0.8), 0.20, 0.10, segs=6)
    for cx, cy, cz, r, part in [
        (0.3, 5.4, 0.1, 2.2, blossom_a),
        (-1.4, 4.8, -0.8, 1.7, blossom_b),
        (1.6, 5.0, 0.8, 1.75, blossom_a),
        (-0.5, 5.9, 1.0, 1.5, blossom_b),
        (0.9, 4.5, -1.1, 1.45, blossom_b),
    ]:
        part.add_box((cx, cy, cz), (r * 1.55, r * 1.05, r * 1.45), rot_y=cx * 0.4)
    export_glb([trunk, blossom_a, blossom_b], os.path.join(MODEL_DIR, "prop_sakura_tree.glb"))

    # 13. Traditional Vermilion Torii Gate (Sakura Harbor)
    torii_red = MeshPart("ToriiRed", mat((0.88, 0.14, 0.12), metallic=0.08, roughness=0.45))
    torii_dark = MeshPart("ToriiCap", mat((0.12, 0.12, 0.16), metallic=0.1, roughness=0.5))
    for sx in (-3.6, 3.6):
        torii_dark.add_cylinder((sx, 0.0, 0.0), (sx, 0.9, 0.0), 0.62, 0.56, segs=8)
        torii_red.add_cylinder((sx, 0.9, 0.0), (sx * 0.92, 8.6, 0.0), 0.46, 0.38, segs=8)
    torii_red.add_box((0.0, 7.1, 0.0), (8.6, 0.55, 0.52))
    torii_red.add_box((0.0, 8.75, 0.0), (10.6, 0.72, 0.78))
    torii_dark.add_box((0.0, 9.25, 0.0), (11.2, 0.36, 0.92))
    torii_dark.add_box((0.0, 7.9, 0.0), (0.85, 1.15, 0.42))
    export_glb([torii_red, torii_dark], os.path.join(MODEL_DIR, "prop_torii_gate.glb"))

    # 14. Coastal Harbor Lighthouse (Sakura Harbor)
    lh_white = MeshPart("TowerWhite", mat((0.95, 0.96, 0.98), metallic=0.05, roughness=0.52))
    lh_red = MeshPart("TowerRed", mat((0.88, 0.16, 0.22), metallic=0.1, roughness=0.45))
    lh_glow = MeshPart("BeaconGlow", mat((1.0, 0.94, 0.65), emissive=(1.0, 0.88, 0.45), metallic=0.0, roughness=0.2))
    lh_white.add_cylinder((0, 0, 0), (0, 14.0, 0), 2.5, 1.45, segs=10)
    lh_red.add_cylinder((0, 4.5, 0), (0, 7.0, 0), 2.25, 2.02, segs=10)
    lh_red.add_cylinder((0, 13.8, 0), (0, 14.6, 0), 1.95, 1.95, segs=10)
    lh_glow.add_cylinder((0, 14.6, 0), (0, 16.6, 0), 1.28, 1.28, segs=10)
    lh_red.add_cone((0, 16.6, 0), (0, 18.6, 0), 1.65, segs=10)
    export_glb([lh_white, lh_red, lh_glow], os.path.join(MODEL_DIR, "prop_lighthouse.glb"))

    # 15. Obsidian Basalt Volcano Spire with Molten Fissures (Volcano Caldera)
    basalt = MeshPart("Basalt", mat((0.15, 0.13, 0.16), metallic=0.12, roughness=0.82))
    magma = MeshPart("MagmaGlow", mat((1.0, 0.36, 0.05), emissive=(1.0, 0.34, 0.04), metallic=0.0, roughness=0.25))
    basalt.add_cone((0, 0, 0), (0.6, 16.5, -0.4), 4.6, segs=6)
    basalt.add_cone((-2.8, 0, 1.6), (-2.1, 10.2, 1.2), 2.9, segs=5)
    basalt.add_cone((2.9, 0, -1.5), (3.4, 8.8, -1.1), 2.5, segs=5)
    magma.add_box((0.2, 4.8, 1.6), (0.55, 7.8, 0.65), rot_z=0.14)
    magma.add_box((-1.5, 3.2, -1.1), (0.48, 5.4, 0.55), rot_z=-0.18)
    export_glb([basalt, magma], os.path.join(MODEL_DIR, "prop_volcano_spire.glb"))

    # 16. Monumental Lava Caldera Track Arch (spans over road on Volcano Caldera)
    arch_rock = MeshPart("LavaArchRock", mat((0.14, 0.12, 0.15), metallic=0.12, roughness=0.85))
    arch_glow = MeshPart("LavaArchGlow", mat((1.0, 0.38, 0.06), emissive=(1.0, 0.35, 0.04), metallic=0.0, roughness=0.22))
    # Left & right inclined basalt pillars spanning 25m across the road
    arch_rock.add_box((-13.2, 5.5, 0.0), (3.4, 12.0, 3.4), rot_z=-0.18)
    arch_rock.add_box((13.2, 5.5, 0.0), (3.4, 12.0, 3.4), rot_z=0.18)
    arch_rock.add_box((-7.2, 12.4, 0.0), (11.5, 2.8, 3.1), rot_z=0.24)
    arch_rock.add_box((7.2, 12.4, 0.0), (11.5, 2.8, 3.1), rot_z=-0.24)
    arch_rock.add_box((0.0, 14.0, 0.0), (7.5, 2.9, 3.3))
    # Glowing molten lava ribs along the inner span
    arch_glow.add_box((-11.8, 5.8, 0.0), (0.65, 10.6, 1.4), rot_z=-0.18)
    arch_glow.add_box((11.8, 5.8, 0.0), (0.65, 10.6, 1.4), rot_z=0.18)
    arch_glow.add_box((0.0, 12.7, 0.0), (16.5, 0.65, 1.3))
    export_glb([arch_rock, arch_glow], os.path.join(MODEL_DIR, "prop_lava_arch.glb"))


def main():
    build_all_cars()
    build_wheel()
    build_props()
    print(f"Generated all .glb models in {MODEL_DIR}")


if __name__ == "__main__":
    main()
