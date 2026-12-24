#!/usr/bin/env python3
"""
Cat Puzzle Web - Multi-Radius Pillow Normal Map Generator
Generates tangent-space RGB pillow normal maps from sprite alpha channels via
multi-radius Gaussian Distance Transform, suppressing slope on dark comic outlines.

Outputs:
  - assets/cats/1x2/calico_1x2/parts/normals/{body,tail,ear_l,ear_r}_normal.png
  - With --all-base:
      * assets/cats/{shape}/{skin}/awake_normal.png for all 5 base cats
      * raw_assets/_compare_shading_v1.png (Flat vs 2.5D KeyArt Shaded + Flip-Safe -1.0 proof)
"""

from __future__ import annotations

import argparse
from pathlib import Path
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw


def generate_pillow_normal(rgba_im: Image.Image, strength: float = 1.65) -> Image.Image:
    """Compute multi-radius Gaussian distance-transform pillow normal map (same canvas size)."""
    arr = np.array(rgba_im.convert("RGBA"), dtype=np.uint8)
    h, w = arr.shape[:2]
    alpha = arr[:, :, 3]
    mask = (alpha > 16).astype(np.uint8)

    if not np.any(mask):
        flat = np.zeros((h, w, 3), dtype=np.uint8)
        flat[:, :, 0] = 128
        flat[:, :, 1] = 128
        flat[:, :, 2] = 255
        return Image.fromarray(flat, mode="RGB")

    # Distance transform from alpha boundary inward
    dist = cv2.distanceTransform(mask, cv2.DIST_L2, 5).astype(np.float32)
    max_d = max(1.0, float(dist.max()))
    norm_d = dist / max_d

    # Multi-radius height field: wide pillow dome + narrow beveled edge
    dome = np.sqrt(np.clip(norm_d, 0.0, 1.0))
    sigma_wide = max(4.0, min(w, h) * 0.085)
    sigma_narrow = max(1.5, min(w, h) * 0.022)
    h_wide = cv2.GaussianBlur(dome, (0, 0), sigmaX=sigma_wide, sigmaY=sigma_wide)
    h_narrow = cv2.GaussianBlur(np.clip(norm_d * 2.4, 0.0, 1.0), (0, 0), sigmaX=sigma_narrow, sigmaY=sigma_narrow)
    height = (h_wide * 0.72 + h_narrow * 0.28) * mask.astype(np.float32)

    # Sobel gradients -> tangent-space normal
    gx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3) * strength * max_d * 0.22
    gy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3) * strength * max_d * 0.22

    # Suppress steep normal on dark comic outline pixels so outlines stay crisp
    rgb_f = arr[:, :, :3].astype(np.float32) / 255.0
    lum = rgb_f[:, :, 0] * 0.299 + rgb_f[:, :, 1] * 0.587 + rgb_f[:, :, 2] * 0.114
    outline_guard = np.clip((lum - 0.18) / 0.20, 0.0, 1.0)
    gx *= (0.25 + 0.75 * outline_guard)
    gy *= (0.25 + 0.75 * outline_guard)

    nx = -gx
    ny = -gy
    nz = np.ones_like(nx, dtype=np.float32)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-6)
    nx *= inv_len
    ny *= inv_len
    nz *= inv_len

    # Neutral (128, 128, 255) outside opaque area
    nx = np.where(mask > 0, nx, 0.0)
    ny = np.where(mask > 0, ny, 0.0)
    nz = np.where(mask > 0, nz, 1.0)

    out = np.zeros((h, w, 3), dtype=np.uint8)
    out[:, :, 0] = np.clip(np.round((nx * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    out[:, :, 1] = np.clip(np.round((ny * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    out[:, :, 2] = np.clip(np.round((nz * 0.5 + 0.5) * 255.0), 0, 255).astype(np.uint8)
    return Image.fromarray(out, mode="RGB")


def simulate_keyart_shader(
    color_im: Image.Image,
    normal_im: Image.Image,
    flip_sign: float = 1.0,
    shade_strength: float = 0.85,
) -> Image.Image:
    """Exact CPU mirror of shaders/cat_soft_keyart_shade.gdshader for visual QA comparison."""
    c_arr = np.array(color_im.convert("RGBA"), dtype=np.float32) / 255.0
    n_arr = np.array(normal_im.convert("RGB"), dtype=np.float32) / 255.0 * 2.0 - 1.0
    if flip_sign < 0.0:
        c_arr = c_arr[:, ::-1, :]
        n_arr = n_arr[:, ::-1, :]

    rgb = c_arr[:, :, :3]
    a = c_arr[:, :, 3]
    nx = n_arr[:, :, 0] * flip_sign
    ny = n_arr[:, :, 1]
    nz = np.maximum(n_arr[:, :, 2], 0.05)
    inv_l = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-6)
    nx *= inv_l
    ny *= inv_l
    nz *= inv_l

    key = np.array([-0.62, -0.72, 0.55], dtype=np.float32)
    key /= np.linalg.norm(key)
    ndl = nx * key[0] + ny * key[1] + nz * key[2]

    lum = rgb[:, :, 0] * 0.299 + rgb[:, :, 1] * 0.587 + rgb[:, :, 2] * 0.114
    outline_guard = np.clip((lum - 0.18) / (0.36 - 0.18), 0.0, 1.0)

    def smoothstep(e0: float, e1: float, x: np.ndarray) -> np.ndarray:
        t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
        return t * t * (3.0 - 2.0 * t)

    hi_band = smoothstep(0.45, 0.92, ndl) * 0.18 * shade_strength * outline_guard
    sh_band = smoothstep(0.28, -0.38, ndl) * 0.30 * shade_strength
    rim_edge = np.power(np.clip(1.0 - nz, 0.0, 1.0), 1.65)
    rim_dir = smoothstep(0.10, 0.72, ndl)
    rim = rim_edge * rim_dir * 0.26 * outline_guard

    shadow_tint = np.array([0.54, 0.48, 0.66], dtype=np.float32)
    hi_col = np.array([1.0, 0.96, 0.86], dtype=np.float32)
    rim_col = np.array([1.0, 0.97, 0.90], dtype=np.float32)

    sh_w = (sh_band * (0.45 + 0.55 * outline_guard))[:, :, None]
    shaded = rgb * (1.0 - sh_w) + (rgb * shadow_tint * 1.12) * sh_w
    hi_w = hi_band[:, :, None]
    shaded = shaded * (1.0 - hi_w) + (shaded * 0.38 + hi_col * 0.62) * hi_w
    shaded = np.clip(shaded + rim_col * (rim * 0.42)[:, :, None], 0.0, 1.0)

    out = np.dstack([shaded, a])
    return Image.fromarray(np.clip(np.round(out * 255.0), 0, 255).astype(np.uint8), mode="RGBA")


def build_shading_compare(rows: List[Tuple[str, Image.Image, Image.Image]], out_path: Path) -> None:
    """Compare FLAT vs SHADED on Lavender-Cream (#EADFE6) and Dark Indigo (#1E1A3D)."""
    pad = 18
    label_h = 22
    slot_w = 270
    slot_h = 190

    cols = 4  # Flat Cream | Shaded Cream | Flat Dark | Shaded Dark
    cw = pad + cols * (slot_w + pad)
    ch = pad + len(rows) * (slot_h + label_h + pad)
    canvas = Image.new("RGBA", (cw, ch), (22, 19, 40, 255))
    draw = ImageDraw.Draw(canvas)

    col_defs = [
        ("FLAT (Cream)", (234, 223, 230, 255), False),
        ("2.5D SHADED (Cream)", (234, 223, 230, 255), True),
        ("FLAT (Dark #1E1A3D)", (30, 26, 61, 255), False),
        ("2.5D SHADED (Dark)", (30, 26, 61, 255), True),
    ]

    for r_idx, (title, flat_im, shaded_im) in enumerate(rows):
        ry = pad + r_idx * (slot_h + label_h + pad)
        for c_idx, (clbl, bg_col, use_shaded) in enumerate(col_defs):
            rx = pad + c_idx * (slot_w + pad)
            draw.text((rx, ry), f"{title} - {clbl}", fill=(240, 234, 255, 255))
            by = ry + label_h
            draw.rectangle([rx, by, rx + slot_w - 1, by + slot_h - 1], fill=bg_col, outline=(130, 120, 180, 180))
            sp = shaded_im if use_shaded else flat_im
            scale = min((slot_w - 20) / max(1, sp.width), (slot_h - 20) / max(1, sp.height))
            nw, nh = max(1, int(round(sp.width * scale))), max(1, int(round(sp.height * scale)))
            sp_r = sp.resize((nw, nh), Image.Resampling.LANCZOS)
            canvas.alpha_composite(sp_r, (rx + (slot_w - nw) // 2, by + (slot_h - nh) // 2))

    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


def main() -> int:
    parser = argparse.ArgumentParser(description="Generate pillow normal maps for Cat Puzzle Web.")
    parser.add_argument("--all-base", action="store_true", help="Also generate normals for all 5 base awake.webp and _compare_shading_v1.png")
    args = parser.parse_args()

    root = Path(__file__).resolve().parent.parent
    parts_dir = root / "assets" / "cats" / "1x2" / "calico_1x2" / "parts"
    normals_dir = parts_dir / "normals"
    normals_dir.mkdir(parents=True, exist_ok=True)

    # 1. Generate normals for calico_1x2 rig parts (both horiz parts/ and vert parts_vert/)
    part_names = ["body", "tail", "ear_l", "ear_r"]
    for sub in ("parts", "parts_vert"):
        pdir = root / "assets" / "cats" / "1x2" / "calico_1x2" / sub
        if not pdir.exists():
            continue
        ndir = pdir / "normals"
        ndir.mkdir(parents=True, exist_ok=True)
        for pname in part_names:
            pfile = pdir / f"{pname}.png"
            if not pfile.exists():
                continue
            im = Image.open(pfile).convert("RGBA")
            nrm = generate_pillow_normal(im)
            out_p = ndir / f"{pname}_normal.png"
            nrm.save(out_p, format="PNG", optimize=True)
            print(f"[OK] Part normal ({sub}): {out_p.relative_to(root)} ({nrm.size[0]}x{nrm.size[1]})")

    # 2. Optional --all-base: 5 base awake.webp + comparison sheet
    if args.all_base:
        base_specs = [
            ("1x1 cream_1x1", root / "assets/cats/1x1/cream_1x1/awake.webp"),
            ("1x2 calico_1x2", root / "assets/cats/1x2/calico_1x2/awake.webp"),
            ("1x3 white_1x3", root / "assets/cats/1x3/white_1x3/awake.webp"),
            ("2x2 black_2x2", root / "assets/cats/2x2/black_2x2/awake.webp"),
            ("L-3 orange_l3", root / "assets/cats/L-3/orange_l3/awake.webp"),
        ]
        compare_rows: List[Tuple[str, Image.Image, Image.Image]] = []
        calico_pair = None
        for label, wpath in base_specs:
            if not wpath.exists():
                continue
            im = Image.open(wpath).convert("RGBA")
            nrm = generate_pillow_normal(im)
            nrm_out = wpath.with_name("awake_normal.png")
            nrm.save(nrm_out, format="PNG", optimize=True)
            print(f"[OK] Base normal: {nrm_out.relative_to(root)} ({nrm.size[0]}x{nrm.size[1]})")
            shaded = simulate_keyart_shader(im, nrm, flip_sign=1.0)
            compare_rows.append((label, im, shaded))
            if "calico_1x2" in label:
                calico_pair = (im, nrm)

        # Add Flip-Safe proof row: calico_1x2 at flip_sign = -1.0 (light stays TOP-LEFT!)
        if calico_pair is not None:
            cim, cnrm = calico_pair
            flipped_flat = cim.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
            flipped_shaded = simulate_keyart_shader(cim, cnrm, flip_sign=-1.0)
            compare_rows.append(("calico_1x2 FLIP(-1)", flipped_flat, flipped_shaded))

        cmp_out = root / "raw_assets" / "_compare_shading_v1.png"
        build_shading_compare(compare_rows, cmp_out)
        print(f"[OK] Shading comparison saved: {cmp_out}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
