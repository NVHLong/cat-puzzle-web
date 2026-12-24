#!/usr/bin/env python3
"""
Cat Puzzle Web - Asset Processing Pipeline (Pillow)
Supports both single-file CLI mode and --batch-art-slice mode for the 6 Art Slice sheets:
  - props_sheet_2x2 (2x2: TL=sunbeam, TR=cushion, BL=fish_bowl, BR=yarn_ball -> 128x128)
  - cream_1x1_sheet (left=awake, right=sleep -> 128x128)
  - calico_1x2_sheet (top=awake, bottom=sleep -> 256x128)
  - white_1x3_sheet (top=awake, bottom=sleep -> 384x128)
  - black_2x2_sheet (left=awake, right=sleep -> 256x256)
  - orange_l3_sheet (left=awake, right=sleep -> 256x256, preserves L-shape ratio & empty TR)

Features:
- Exterior flood-fill white (#FFFFFF) background removal from 4 outer edges with JPEG tolerance
  and gentle anti-aliasing white halo defringing (preserves interior white fur & eyes).
- Grid/half slicing BEFORE small-speckle filtering so whiskers/ears/yarn tufts stay intact.
- Auto-crop + center onto multiples of 128px with 6-8% margin (default 7%) for jelly wobble.
- Exports WebP (quality=88) or PNG + diagnostic preview sheet raw_assets/_preview_cut.png.
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import cv2
import numpy as np

try:
    from PIL import Image, ImageDraw, ImageFilter
except ImportError as exc:
    raise SystemExit(
        "Pillow is required for tools/process_assets.py. Install with: pip install pillow"
    ) from exc


SHAPE_GRID = {
    "1x1": (1, 1),
    "1x2": (2, 1),
    "1x3": (3, 1),
    "2x2": (2, 2),
    "L-3": (2, 2),
    "prop": (1, 1),
}

SUPPORTED_EXTS = (".png", ".jpg", ".jpeg", ".webp")


def remove_white_bg_exterior(
    img: Image.Image,
    threshold: int = 236,
    chroma_tol: int = 22,
    defringe: bool = True,
) -> Image.Image:
    """
    Flood-fill from the 4 outer edges removing near-white background pixels only.
    Uses luminance + low-chroma check to handle JPEG compression artifacts cleanly
    without eating interior white fur or white eye highlights.
    """
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    def is_bg(r: int, g: int, b: int, a: int) -> bool:
        if a <= 8:
            return True
        if r >= threshold and g >= threshold and b >= threshold:
            return (max(r, g, b) - min(r, g, b)) <= chroma_tol
        return False

    visited = bytearray(w * h)
    q: deque[Tuple[int, int]] = deque()

    for x in range(w):
        for y in (0, h - 1):
            idx = y * w + x
            if not visited[idx] and is_bg(*px[x, y]):
                visited[idx] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx] and is_bg(*px[x, y]):
                visited[idx] = 1
                q.append((x, y))

    while q:
        cx, cy = q.popleft()
        px[cx, cy] = (0, 0, 0, 0)
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                nidx = ny * w + nx
                if not visited[nidx] and is_bg(*px[nx, ny]):
                    visited[nidx] = 1
                    q.append((nx, ny))

    # Gentle 1px white anti-aliasing halo defringe on newly exposed exterior edges
    if defringe:
        edge_fade: List[Tuple[int, int, Tuple[int, int, int, int]]] = []
        for y in range(1, h - 1):
            for x in range(1, w - 1):
                r, g, b, a = px[x, y]
                if a == 0:
                    continue
                # Touching exterior transparent pixel?
                if (
                    px[x - 1, y][3] == 0
                    or px[x + 1, y][3] == 0
                    or px[x, y - 1][3] == 0
                    or px[x, y + 1][3] == 0
                ):
                    lum = (r + g + b) // 3
                    chroma = max(r, g, b) - min(r, g, b)
                    if lum >= 225 and chroma <= 28:
                        edge_fade.append((x, y, (r, g, b, 0)))
                    elif lum >= 205 and chroma <= 26:
                        edge_fade.append((x, y, (r, g, b, int(a * 0.45))))
        for x, y, col in edge_fade:
            px[x, y] = col

    return rgba


def filter_small_noise(rgba: Image.Image, min_speckle_px: int = 24) -> Image.Image:
    """Remove tiny stray dust/JPEG speckles far from the subject while preserving whiskers/tufts."""
    w, h = rgba.size
    px = rgba.load()
    visited = bytearray(w * h)
    components: List[Tuple[int, List[Tuple[int, int]]]] = []

    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if visited[idx] or px[x, y][3] <= 12:
                continue
            visited[idx] = 1
            q = deque([(x, y)])
            pts: List[Tuple[int, int]] = []
            while q:
                cx, cy = q.popleft()
                pts.append((cx, cy))
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        nidx = ny * w + nx
                        if not visited[nidx] and px[nx, ny][3] > 12:
                            visited[nidx] = 1
                            q.append((nx, ny))
            components.append((len(pts), pts))

    if not components:
        return rgba

    max_area = max(c[0] for c in components)
    # Only drop tiny isolated noise specks (< min_speckle_px and < 0.2% of main subject)
    cutoff = min(min_speckle_px, max(4, int(max_area * 0.002)))
    for area, pts in components:
        if area < cutoff:
            for cx, cy in pts:
                px[cx, cy] = (0, 0, 0, 0)
    return rgba


def split_connected_components(rgba: Image.Image, min_area: int = 400) -> List[Image.Image]:
    """Split an RGBA sprite sheet into individual sprites via 4-connected components."""
    w, h = rgba.size
    alpha = rgba.getchannel("A")
    apx = alpha.load()
    visited = bytearray(w * h)
    boxes: List[Tuple[int, int, int, int, int]] = []

    for y in range(h):
        for x in range(w):
            idx = y * w + x
            if visited[idx] or apx[x, y] <= 12:
                continue
            visited[idx] = 1
            q = deque([(x, y)])
            min_x = max_x = x
            min_y = max_y = y
            area = 0
            while q:
                cx, cy = q.popleft()
                area += 1
                if cx < min_x:
                    min_x = cx
                if cx > max_x:
                    max_x = cx
                if cy < min_y:
                    min_y = cy
                if cy > max_y:
                    max_y = cy
                for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
                    if 0 <= nx < w and 0 <= ny < h:
                        nidx = ny * w + nx
                        if not visited[nidx] and apx[nx, ny] > 12:
                            visited[nidx] = 1
                            q.append((nx, ny))
            if area >= min_area:
                boxes.append((min_y // 64, min_x, min_y, max_x + 1, max_y + 1))

    boxes.sort()
    return [rgba.crop((x0, y0, x1, y1)) for _, x0, y0, x1, y1 in boxes]


def auto_crop(rgba: Image.Image) -> Optional[Image.Image]:
    bbox = rgba.getbbox()
    return rgba.crop(bbox) if bbox else None


def add_sticker_outline(rgba: Image.Image, outline_px: int = 4) -> Image.Image:
    if outline_px <= 0:
        return rgba
    pad = outline_px + 2
    w, h = rgba.size
    canvas = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    canvas.paste(rgba, (pad, pad), rgba)
    alpha = canvas.getchannel("A")
    dilated = alpha.filter(ImageFilter.MaxFilter(outline_px * 2 + 1))
    outline_layer = Image.new("RGBA", canvas.size, (255, 255, 255, 255))
    outline_layer.putalpha(dilated)
    out = Image.alpha_composite(outline_layer, canvas)
    cropped = auto_crop(out)
    return cropped if cropped is not None else out


def fit_to_grid_canvas(
    rgba: Image.Image,
    cells_w: int,
    cells_h: int,
    cell_px: int = 128,
    margin_ratio: float = 0.07,
) -> Image.Image:
    """Resize preserving aspect ratio and center onto (cells_w * cell_px, cells_h * cell_px) with 6-8% margin."""
    target_w = cells_w * cell_px
    target_h = cells_h * cell_px
    margin_x = max(1, int(round(target_w * margin_ratio)))
    margin_y = max(1, int(round(target_h * margin_ratio)))
    inner_w = max(1, target_w - margin_x * 2)
    inner_h = max(1, target_h - margin_y * 2)

    src_w, src_h = rgba.size
    scale = min(inner_w / max(1, src_w), inner_h / max(1, src_h))
    new_w = max(1, int(round(src_w * scale)))
    new_h = max(1, int(round(src_h * scale)))

    resized = rgba.resize((new_w, new_h), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    ox = (target_w - new_w) // 2
    oy = (target_h - new_h) // 2
    canvas.paste(resized, (ox, oy), resized)
    return canvas


def save_output(img: Image.Image, out_path: Path, fmt: str = "webp", quality: int = 88) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if fmt == "webp":
        img.save(out_path, format="WEBP", quality=quality, method=6)
    else:
        img.save(out_path, format="PNG", optimize=True)


def measure_sprite(img: Image.Image, check_tr_quadrant: bool = False) -> Dict[str, object]:
    w, h = img.size
    alpha = img.getchannel("A")
    apx = alpha.load()
    trans_count = 0
    for y in range(h):
        for x in range(w):
            if apx[x, y] <= 12:
                trans_count += 1
    trans_pct = (trans_count / max(1, w * h)) * 100.0
    bbox = img.getbbox()
    if bbox is None:
        min_margin = 0
    else:
        x0, y0, x1, y1 = bbox
        min_margin = min(x0, y0, w - x1, h - y1)

    tr_pct = None
    if check_tr_quadrant:
        qx0, qy0 = w // 2, 0
        qx1, qy1 = w, h // 2
        q_trans = 0
        q_total = max(1, (qx1 - qx0) * (qy1 - qy0))
        for y in range(qy0, qy1):
            for x in range(qx0, qx1):
                if apx[x, y] <= 12:
                    q_trans += 1
        tr_pct = (q_trans / q_total) * 100.0

    return {
        "size": f"{w}x{h}",
        "trans_pct": trans_pct,
        "min_margin": min_margin,
        "empty": bbox is None,
        "tr_pct": tr_pct,
    }


def find_sheet(raw_dir: Path, stem_key: str) -> Optional[Path]:
    for p in sorted(raw_dir.iterdir()):
        if not p.is_file() or p.suffix.lower() not in SUPPORTED_EXTS:
            continue
        if p.name.startswith("_"):
            continue
        if stem_key.lower() in p.stem.lower():
            return p
    return None


def build_preview_sheet(
    items: List[Tuple[str, Image.Image, bool]],
    out_path: Path,
) -> None:
    """Render all 14 sprites onto deep indigo #1E1A3D with subtle 128px grid lines."""
    pad = 24
    label_h = 22
    cols = 4
    cell_slot_w = 408
    cell_slot_h = 286
    rows = (len(items) + cols - 1) // cols

    canvas_w = pad + cols * (cell_slot_w + pad)
    canvas_h = pad + rows * (cell_slot_h + label_h + pad)
    bg = Image.new("RGBA", (canvas_w, canvas_h), (30, 26, 61, 255))
    draw = ImageDraw.Draw(bg)

    for idx, (label, sp, is_l3) in enumerate(items):
        col = idx % cols
        row = idx // cols
        sx = pad + col * (cell_slot_w + pad)
        sy = pad + row * (cell_slot_h + label_h + pad)

        draw.text((sx, sy), label, fill=(235, 226, 255, 255))
        box_y = sy + label_h
        w, h = sp.size
        ox = sx + (cell_slot_w - w) // 2
        oy = box_y + (cell_slot_h - h) // 2

        # Draw 128px cell guides
        grid_col = (140, 130, 200, 120)
        draw.rectangle([ox, oy, ox + w - 1, oy + h - 1], outline=(190, 175, 255, 180), width=1)
        for gx in range(128, w, 128):
            draw.line([(ox + gx, oy), (ox + gx, oy + h)], fill=grid_col, width=1)
        for gy in range(128, h, 128):
            draw.line([(ox, oy + gy), (ox + w, oy + gy)], fill=grid_col, width=1)

        if is_l3:
            # Highlight TR quadrant for L-3 empty-corner inspection
            draw.rectangle([ox + w // 2, oy, ox + w - 1, oy + h // 2 - 1], outline=(255, 110, 160, 200), width=2)

        bg.alpha_composite(sp, (ox, oy))

    bg.convert("RGB").save(out_path, format="PNG", optimize=True)


def run_batch_art_slice(
    project_root: Path,
    threshold: int = 236,
    margin: float = 0.07,
    outline: int = 0,
    quality: int = 88,
    allow_empty: bool = False,
) -> int:
    raw_dir = project_root / "raw_assets"
    assets_dir = project_root / "assets"

    specs = [
        {
            "key": "props_sheet",
            "mode": "grid_2x2",
            "targets": [
                ("props/sunbeam.webp", "prop", False),
                ("props/cushion.webp", "prop", False),
                ("props/fish_bowl.webp", "prop", False),
                ("props/yarn_ball.webp", "prop", False),
            ],
        },
        {
            "key": "cream_1x1",
            "mode": "lr",
            "targets": [
                ("cats/1x1/cream_1x1/awake.webp", "1x1", False),
                ("cats/1x1/cream_1x1/sleep.webp", "1x1", False),
            ],
        },
        {
            "key": "calico_1x2",
            "mode": "tb",
            "targets": [
                ("cats/1x2/calico_1x2/awake.webp", "1x2", False),
                ("cats/1x2/calico_1x2/sleep.webp", "1x2", False),
            ],
        },
        {
            "key": "white_1x3",
            "mode": "tb",
            "targets": [
                ("cats/1x3/white_1x3/awake.webp", "1x3", False),
                ("cats/1x3/white_1x3/sleep.webp", "1x3", False),
            ],
        },
        {
            "key": "black_2x2",
            "mode": "lr",
            "targets": [
                ("cats/2x2/black_2x2/awake.webp", "2x2", False),
                ("cats/2x2/black_2x2/sleep.webp", "2x2", False),
            ],
        },
        {
            "key": "orange_l3",
            "mode": "lr",
            "targets": [
                ("cats/L-3/orange_l3/awake.webp", "L-3", True),
                ("cats/L-3/orange_l3/sleep.webp", "L-3", True),
            ],
        },
    ]

    preview_items: List[Tuple[str, Image.Image, bool]] = []
    empty_count = 0

    print(f"{'File':<36} | {'Size':<7} | {'% Trans':<8} | {'MinMargin':<9} | Cảnh báo")
    print("-" * 102)

    for spec in specs:
        src_path = find_sheet(raw_dir, spec["key"])
        if src_path is None:
            for rel_out, shape_id, is_l3 in spec["targets"]:
                print(f"{rel_out:<36} | {'N/A':<7} | {'N/A':<8} | {'N/A':<9} | MISSING raw sheet ({spec['key']})")
                empty_count += 1
            continue

        src = Image.open(src_path).convert("RGBA")
        sw, sh = src.size
        mode = spec["mode"]
        if mode == "grid_2x2":
            crops = [
                src.crop((0, 0, sw // 2, sh // 2)),
                src.crop((sw // 2, 0, sw, sh // 2)),
                src.crop((0, sh // 2, sw // 2, sh)),
                src.crop((sw // 2, sh // 2, sw, sh)),
            ]
        elif mode == "lr":
            crops = [
                src.crop((0, 0, sw // 2, sh)),
                src.crop((sw // 2, 0, sw, sh)),
            ]
        else:  # tb
            crops = [
                src.crop((0, 0, sw, sh // 2)),
                src.crop((0, sh // 2, sw, sh)),
            ]

        for crop_img, (rel_out, shape_id, is_l3) in zip(crops, spec["targets"]):
            cw, ch = SHAPE_GRID[shape_id]
            cleaned = remove_white_bg_exterior(crop_img, threshold=threshold)
            cleaned = filter_small_noise(cleaned)
            cropped = auto_crop(cleaned)

            warnings: List[str] = []
            if cropped is None:
                empty_count += 1
                final = Image.new("RGBA", (cw * 128, ch * 128), (0, 0, 0, 0))
                warnings.append("ẢNH RỖNG (100% trắng #FFFFFF - chưa ghi đè .webp)")
                if allow_empty:
                    save_output(final, assets_dir / rel_out, "webp", quality)
            else:
                if outline > 0:
                    cropped = add_sticker_outline(cropped, outline)
                final = fit_to_grid_canvas(cropped, cw, ch, 128, margin)
                save_output(final, assets_dir / rel_out, "webp", quality)

            stats = measure_sprite(final, check_tr_quadrant=is_l3)
            if not stats["empty"]:
                if int(stats["min_margin"]) < 6:
                    warnings.append(f"Lề mỏng ({stats['min_margin']}px < 6px)")
                if float(stats["trans_pct"]) < 8.0:
                    warnings.append("Ít trong suốt (kiểm tra tách nền)")
                if is_l3 and stats["tr_pct"] is not None:
                    tr_val = float(stats["tr_pct"])
                    warnings.append(f"TR-quad trans: {tr_val:.1f}%")
                    if tr_val < 75.0:
                        warnings.append("Góc TR chữ L chưa đủ trống!")

            warn_str = "; ".join(warnings) if warnings else "OK"
            print(
                f"{rel_out:<36} | {stats['size']:<7} | {float(stats['trans_pct']):>6.1f}%  | "
                f"{int(stats['min_margin']):>6d} px | {warn_str}"
            )
            preview_items.append((rel_out, final, is_l3))

    if preview_items:
        preview_path = raw_dir / "_preview_cut.png"
        build_preview_sheet(preview_items, preview_path)
        print(f"\nPreview sheet saved: {preview_path}")

    if empty_count > 0:
        print(f"\n[WARNING] {empty_count}/14 sprite đầu vào đang là ảnh trắng rỗng (chưa xuất .webp để không ghi đè placeholder).")
        return 2
    print("\nAll 14/14 Art Slice sprites exported successfully!")
    return 0


def remove_cream_bg_and_shadow(
    img: Image.Image,
    shape_id: str = "1x1",
    sticker_border: int = 0,
) -> Image.Image:
    """
    Outline-Barrier Flood-Fill in CIE Lab + Soft Alpha Matte + Color Decontamination.
    - Samples each crop's own background (bg_L, bg_a, bg_b) from its outer border.
    - Flood-fills neutral background AND floor drop shadows from the 4 outer edges,
      stopping strictly at the closed comic outline barrier (dark L OR high Lab chroma
      relative to the neutral background).
    - Preserves 100% of interior fur/eyes and full comic outline thickness.
    - Applies ~0.9px soft alpha edge + color decontamination from adjacent solid outline
      pixels to eliminate white/grey halos without eroding the outline.
    """
    rgb = np.array(img.convert("RGB"), dtype=np.uint8)
    h, w = rgb.shape[:2]
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float32)
    L = lab[:, :, 0]
    a = lab[:, :, 1]
    b = lab[:, :, 2]

    # Sample neutral background from top & side borders of this crop
    border_pts = np.concatenate([
        lab[:6, :, :].reshape(-1, 3),
        lab[:, :6, :].reshape(-1, 3),
        lab[:, -6:, :].reshape(-1, 3),
    ], axis=0)
    bg_L = float(np.median(border_pts[:, 0]))
    bg_a = float(np.median(border_pts[:, 1]))
    bg_b = float(np.median(border_pts[:, 2]))

    # Chroma distance in (a, b) from this crop's neutral warm-cream background
    da = a - bg_a
    db = b - bg_b
    chroma_bg = np.sqrt(da * da + db * db)

    # Detect if this is a clean pure-white background (no floor shadows)
    rgb_border = np.concatenate([
        rgb[:6, :, :].reshape(-1, 3),
        rgb[:, :6, :].reshape(-1, 3),
        rgb[:, -6:, :].reshape(-1, 3),
    ], axis=0).astype(np.float32)
    bg_rgb = np.median(rgb_border, axis=0)
    is_pure_white_bg = bool(np.all(bg_rgb >= 250.0))

    if is_pure_white_bg:
        # Pure #FFFFFF background with clean anti-aliased comic outlines:
        # Treat near-white pixels (close to #FFFFFF) as exterior background, stopping strictly at the comic outline.
        rgb_f = rgb.astype(np.float32)
        dist_white = np.sqrt(np.sum((255.0 - rgb_f) ** 2, axis=2))
        is_barrier = dist_white > 24.0
        dark_L = 110.0
        chroma_thr = 12.0
    else:
        # Adaptive per-shape outline-barrier thresholds for cream + floor-shadow sheets:
        if shape_id == "1x1":
            dark_L = 110.0
            chroma_thr = 15.0
            max_out_L = 212.0
        elif shape_id == "2x2":
            dark_L = 108.0
            chroma_thr = 9.5
            max_out_L = 185.0
        elif shape_id == "L-3":
            dark_L = 105.0
            chroma_thr = 15.0
            max_out_L = 195.0
        elif shape_id == "1x3":
            dark_L = 105.0
            chroma_thr = 13.0
            max_out_L = 175.0
        else:
            dark_L = 108.0
            chroma_thr = 12.5
            max_out_L = 185.0

        is_barrier = (L <= dark_L) | ((chroma_bg >= chroma_thr) & (L <= max_out_L))
        if shape_id == "2x2":
            is_barrier = is_barrier | ((da <= -4.5) & (L <= 205.0))

    # Exterior flood-fill on non-barrier pixels starting from the 4 outer edges
    non_barrier = (~is_barrier).astype(np.uint8)
    num_labels, labels = cv2.connectedComponents(non_barrier, connectivity=4)

    edge_labels = set(np.unique(labels[0, :]).tolist())
    edge_labels.update(np.unique(labels[-1, :]).tolist())
    edge_labels.update(np.unique(labels[:, 0]).tolist())
    edge_labels.update(np.unique(labels[:, -1]).tolist())
    edge_labels.discard(0)

    is_exterior_bg = np.isin(labels, list(edge_labels))
    fg_mask = (~is_exterior_bg).astype(np.uint8)

    # Keep only main connected component(s) >= 2% of largest (drops stray watermarks/specks)
    n_fg, fg_labels, fg_stats, _ = cv2.connectedComponentsWithStats(fg_mask, connectivity=8)
    if n_fg > 1:
        areas = fg_stats[1:, cv2.CC_STAT_AREA]
        max_area = int(areas.max())
        keep = np.zeros_like(fg_mask)
        for lbl_idx in range(1, n_fg):
            if fg_stats[lbl_idx, cv2.CC_STAT_AREA] >= max(30, int(max_area * 0.02)):
                keep[fg_labels == lbl_idx] = 1
        fg_mask = keep

    # Soft alpha matte: preserve 100% solid interior + outline, gently anti-alias only the 1px outer rim
    kernel3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg_mask, kernel3, iterations=1)
    outer_rim = (fg_mask == 1) & (eroded1 == 0)

    # Continuous coverage on the 1px outer rim based on how strong the barrier signal is
    alpha_f = fg_mask.astype(np.float32) * 255.0
    if np.any(outer_rim):
        # Measure how close each rim pixel is to neutral bright bg vs outline
        lum_ratio = np.clip((bg_L - L) / max(1.0, bg_L - dark_L), 0.0, 1.0)
        chr_ratio = np.clip(chroma_bg / max(1.0, chroma_thr * 1.25), 0.0, 1.0)
        rim_strength = np.maximum(lum_ratio, chr_ratio)
        rim_alpha = np.clip((rim_strength - 0.18) / 0.65, 0.0, 1.0) * 255.0
        alpha_f[outer_rim] = rim_alpha[outer_rim]

    # Subtle 0.75px Gaussian edge smoothing strictly on the outer transition zone (never softens solid interior)
    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.75, sigmaY=0.75)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 14.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Color Decontamination: pull clean outline RGB from adjacent solid pixels onto semi-transparent rim
    solid_mask = (alpha_u8 >= 245).astype(np.float32)
    decon_rgb = rgb.astype(np.float32).copy()
    semi_mask = (alpha_u8 > 0) & (alpha_u8 < 245)
    if np.any(semi_mask):
        # 5x5 weighted average of nearby solid pixels
        k5 = cv2.getGaussianKernel(5, 1.2)
        k5_2d = k5 @ k5.T
        weight_sum = cv2.filter2D(solid_mask, cv2.CV_32F, k5_2d)
        for ch in range(3):
            chan_sum = cv2.filter2D(rgb[:, :, ch].astype(np.float32) * solid_mask, cv2.CV_32F, k5_2d)
            valid = semi_mask & (weight_sum > 1e-4)
            decon_rgb[:, :, ch][valid] = chan_sum[valid] / weight_sum[valid]

    out_rgba = np.dstack([np.clip(np.round(decon_rgb), 0, 255).astype(np.uint8), alpha_u8])
    pil_out = Image.fromarray(out_rgba, mode="RGBA")

    if sticker_border > 0:
        pil_out = add_smooth_sticker_border(pil_out, border_px=sticker_border)
    return pil_out


def add_smooth_sticker_border(rgba: Image.Image, border_px: int = 3) -> Image.Image:
    """Add a smooth anti-aliased warm cream-white sticker outline around an RGBA sprite."""
    if border_px <= 0:
        return rgba
    pad = border_px + 4
    w, h = rgba.size
    canvas = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    canvas.paste(rgba, (pad, pad), rgba)

    arr = np.array(canvas, dtype=np.uint8)
    alpha = arr[:, :, 3]
    k_size = border_px * 2 + 1
    ellipse_k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (k_size, k_size))
    dilated = cv2.dilate(alpha, ellipse_k, iterations=1)
    smooth_a = cv2.GaussianBlur(dilated.astype(np.float32), (0, 0), sigmaX=0.8)
    smooth_a = np.clip(np.round(smooth_a), 0, 255).astype(np.uint8)

    border_arr = np.zeros_like(arr)
    border_arr[:, :, 0] = 255
    border_arr[:, :, 1] = 253
    border_arr[:, :, 2] = 248
    border_arr[:, :, 3] = smooth_a
    border_img = Image.fromarray(border_arr, mode="RGBA")
    out = Image.alpha_composite(border_img, canvas)
    cropped = auto_crop(out)
    return cropped if cropped is not None else out


def build_dual_bg_preview(
    items: List[Tuple[str, Image.Image, bool]],
    out_path: Path,
) -> None:
    """
    Render each cat zoomed (2x) side-by-side on TWO backgrounds:
      Left:  Dark Indigo #1E1A3D (exposes any white halo / leftover shadow)
      Right: Warm Cream  #F2DFC4 (exposes any dark fringe / thin outline)
    With 128px grid guides (scaled 2x) and pink TR box for orange_l3.
    """
    scale = 2
    pad = 24
    label_h = 26
    gap = 18

    row_heights: List[int] = []
    max_row_w = 0
    for _lbl, sp, _is_l3 in items:
        zw, zh = sp.width * scale, sp.height * scale
        row_w = zw * 2 + gap
        max_row_w = max(max_row_w, row_w)
        row_heights.append(zh + label_h)

    canvas_w = pad * 2 + max_row_w
    canvas_h = pad + sum(rh + pad for rh in row_heights)
    canvas = Image.new("RGBA", (canvas_w, canvas_h), (20, 18, 38, 255))
    draw = ImageDraw.Draw(canvas)

    cur_y = pad
    for label, sp, is_l3 in items:
        zw, zh = sp.width * scale, sp.height * scale
        zoomed = sp.resize((zw, zh), Image.Resampling.NEAREST)
        draw.text((pad, cur_y), f"{label}  (Left: #1E1A3D dark | Right: #F2DFC4 cream | 2x zoom)", fill=(240, 232, 255, 255))
        by = cur_y + label_h

        for side_idx, bg_col in enumerate([(30, 26, 61, 255), (242, 223, 196, 255)]):
            ox = pad + side_idx * (zw + gap)
            draw.rectangle([ox, by, ox + zw - 1, by + zh - 1], fill=bg_col)
            grid_col = (145, 135, 210, 140) if side_idx == 0 else (165, 130, 95, 140)
            draw.rectangle([ox, by, ox + zw - 1, by + zh - 1], outline=grid_col, width=1)
            step = 128 * scale
            for gx in range(step, zw, step):
                draw.line([(ox + gx, by), (ox + gx, by + zh)], fill=grid_col, width=1)
            for gy in range(step, zh, step):
                draw.line([(ox, by + gy), (ox + zw, by + gy)], fill=grid_col, width=1)
            if is_l3:
                draw.rectangle([ox + zw // 2, by, ox + zw - 1, by + zh // 2 - 1], outline=(255, 95, 150, 220), width=2)
            canvas.alpha_composite(zoomed, (ox, by))

        cur_y += label_h + zh + pad

    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


def run_batch_concept_lineup(
    project_root: Path,
    margin: float = 0.07,
    quality: int = 88,
    sticker_border: int = 0,
) -> int:
    raw_dir = project_root / "raw_assets"
    refs_dir = raw_dir / "refs"
    assets_dir = project_root / "assets"
    refs_dir.mkdir(parents=True, exist_ok=True)

    candidates = [
        p for p in raw_dir.glob("concept_lineup_flat.*")
        if p.is_file() and p.suffix.lower() in SUPPORTED_EXTS
    ]
    if not candidates:
        raise SystemExit(f"Missing concept_lineup_flat.* in {raw_dir}")
    # Pick the most recently modified file when multiple extensions exist
    candidates.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    lineup_path = candidates[0]
    print(f"Using newest lineup sheet: {lineup_path.name} (found {len(candidates)} candidate(s))")

    src = Image.open(lineup_path).convert("RGBA")
    sw, sh = src.size

    specs = [
        ("cats/1x1/cream_1x1/awake.webp", "ref_1x1.png", "1x1", (0.00, 0.00, 0.24, 0.45), False),
        ("cats/1x2/calico_1x2/awake.webp", "ref_1x2.png", "1x2", (0.23, 0.00, 0.57, 0.45), False),
        ("cats/1x3/white_1x3/awake.webp", "ref_1x3.png", "1x3", (0.56, 0.00, 1.00, 0.45), False),
        ("cats/2x2/black_2x2/awake.webp", "ref_2x2.png", "2x2", (0.00, 0.44, 0.50, 1.00), False),
        ("cats/L-3/orange_l3/awake.webp", "ref_l3.png", "L-3", (0.49, 0.44, 1.00, 1.00), True),
    ]

    preview_items: List[Tuple[str, Image.Image, bool]] = []
    print(f"{'File':<36} | {'Size':<9} | {'% Trans':<8} | {'MinMargin':<9} | Method & Cảnh báo")
    print("-" * 112)

    for rel_out, ref_name, shape_id, (rx0, ry0, rx1, ry1), is_l3 in specs:
        box = (int(sw * rx0), int(sh * ry0), int(sw * rx1), int(sh * ry1))
        crop_img = src.crop(box)
        cleaned = remove_cream_bg_and_shadow(crop_img, shape_id=shape_id, sticker_border=sticker_border)
        cropped = auto_crop(cleaned)
        if cropped is None:
            print(f"{rel_out:<36} | {'ERR':<9} | {'100.0%':<8} | {'0 px':<9} | EMPTY CROP")
            continue

        # Save full-resolution transparent reference PNG for Google Flow
        ref_out = refs_dir / ref_name
        cropped.save(ref_out, format="PNG", optimize=True)

        cw, ch = SHAPE_GRID[shape_id]
        final = fit_to_grid_canvas(cropped, cw, ch, 128, margin)
        save_output(final, assets_dir / rel_out, "webp", quality)

        stats = measure_sprite(final, check_tr_quadrant=is_l3)
        notes: List[str] = ["Lab-Barrier+Decon"]
        if sticker_border > 0:
            notes.append(f"sticker={sticker_border}px")
        if int(stats["min_margin"]) < 6:
            notes.append(f"Lề mỏng ({stats['min_margin']}px)")
        if is_l3 and stats["tr_pct"] is not None:
            tr_val = float(stats["tr_pct"])
            notes.append(f"TR-quad trans: {tr_val:.1f}%")
            if tr_val < 70.0:
                notes.append("Góc TR chữ L hơi chật")
        print(
            f"{rel_out:<36} | {stats['size']:<9} | {float(stats['trans_pct']):>6.1f}%  | "
            f"{int(stats['min_margin']):>6d} px | {'; '.join(notes)}"
        )
        preview_items.append((rel_out, final, is_l3))

    # Process Key Art (concept_keyart_iso.jpg -> assets/ui/keyart_splash.webp, cleanly erase BR star)
    keyart_path = raw_dir / "concept_keyart_iso.jpg"
    if keyart_path.exists():
        ka = Image.open(keyart_path).convert("RGB")
        kw, kh = ka.size
        px = ka.load()
        sx0, sy0 = int(kw * 0.87), int(kh * 0.78)
        for y in range(sy0, kh):
            ref_l = px[max(0, sx0 - 4), y]
            for x in range(sx0, kw):
                ref_t = px[x, max(0, sy0 - 4)]
                wx = (x - sx0) / max(1, kw - sx0)
                wy = (y - sy0) / max(1, kh - sy0)
                w_sum = wx + wy + 1e-5
                r = int((ref_l[0] * wy + ref_t[0] * wx) / w_sum)
                g = int((ref_l[1] * wy + ref_t[1] * wx) / w_sum)
                b = int((ref_l[2] * wy + ref_t[2] * wx) / w_sum)
                px[x, y] = (r, g, b)
        ka_crop = ka
        if ka_crop.width > 1280:
            new_h = int(round(ka_crop.height * (1280.0 / ka_crop.width)))
            ka_crop = ka_crop.resize((1280, new_h), Image.Resampling.LANCZOS)
        ka_out = assets_dir / "ui" / "keyart_splash.webp"
        ka_out.parent.mkdir(parents=True, exist_ok=True)
        ka_crop.save(ka_out, format="WEBP", quality=86, method=6)
        print(f"{'ui/keyart_splash.webp':<36} | {f'{ka_crop.width}x{ka_crop.height}':<9} | {'0.0%':>7}  | {'N/A':>9} | OK (cleaned BR star, q=86)")

    if preview_items:
        prev_v3 = raw_dir / "_preview_cut_v3.png"
        build_dual_bg_preview(preview_items, prev_v3)
        print(f"\nDual-BG 2x preview saved: {prev_v3}")
        print(f"Full-res refs saved in: {refs_dir}")

    return 0


def find_flat_torso_band(rgba: Image.Image, search_start_ratio: float = 0.43, search_end_ratio: float = 0.68) -> Tuple[int, int]:
    """Automatically detect the flattest horizontal torso band [x1, x2] avoiding head/ears & hind legs."""
    arr = np.array(rgba.convert("RGBA"), dtype=np.float32)
    h, w = arr.shape[:2]
    alpha = arr[:, :, 3] > 20
    s0 = max(2, int(w * search_start_ratio))
    s1 = min(w - 3, int(w * search_end_ratio))

    tops = np.zeros(w, dtype=np.int32)
    bots = np.zeros(w, dtype=np.int32)
    for x in range(s0, s1 + 1):
        ys = np.where(alpha[:, x])[0]
        if len(ys) > 0:
            tops[x] = int(ys[0])
            bots[x] = int(ys[-1])

    med_top = int(np.median(tops[s0:s1 + 1]))
    med_bot = int(np.median(bots[s0:s1 + 1]))
    col_diff = np.mean(np.abs(arr[:, 1:, :3] - arr[:, :-1, :3]), axis=(0, 2))

    flat = np.zeros(w, dtype=bool)
    for x in range(s0, s1):
        if abs(tops[x] - med_top) <= 1 and abs(bots[x] - med_bot) <= 1 and col_diff[x] < 1.35:
            flat[x] = True

    # Find longest contiguous flat run
    best_x1, best_x2 = int(w * 0.46), int(w * 0.60)
    cur_start = -1
    best_len = 0
    for x in range(s0, s1 + 1):
        if flat[x]:
            if cur_start < 0:
                cur_start = x
        else:
            if cur_start >= 0 and (x - cur_start) > best_len:
                best_len = x - cur_start
                best_x1, best_x2 = cur_start, x
            cur_start = -1
    if cur_start >= 0 and (s1 + 1 - cur_start) > best_len:
        best_x1, best_x2 = cur_start, s1 + 1

    # Inset slightly by 3px on each side to stay strictly inside the flattest interior
    if best_x2 - best_x1 > 16:
        best_x1 += 3
        best_x2 -= 3
    return best_x1, best_x2


def stretch_torso_3slice(
    rgba: Image.Image,
    target_ratio: float = 2.90,
    blend_px: int = 5,
) -> Tuple[Image.Image, Tuple[int, int], float, float]:
    """
    Horizontal 3-slice stretch: preserves 100% of left (head/ears/front paws) and
    right (hind paws/tail), stretching ONLY the flat middle torso band with smooth seam blending.
    """
    cropped = auto_crop(rgba) or rgba
    w, h = cropped.size
    ratio_before = w / max(1, h)
    x1, x2 = find_flat_torso_band(cropped)

    target_w = max(w, int(round(h * target_ratio)))
    extra_w = target_w - w
    if extra_w <= 0:
        return cropped, (x1, x2), ratio_before, ratio_before

    arr = np.array(cropped.convert("RGBA"), dtype=np.float32)
    left_arr = arr[:, :x1, :]
    mid_arr = arr[:, x1:x2, :]
    right_arr = arr[:, x2:, :]

    mid_w_new = (x2 - x1) + extra_w
    mid_img = Image.fromarray(np.clip(mid_arr, 0, 255).astype(np.uint8), mode="RGBA")
    mid_stretched = np.array(
        mid_img.resize((mid_w_new, h), Image.Resampling.LANCZOS), dtype=np.float32
    )

    out = np.concatenate([left_arr, mid_stretched, right_arr], axis=1)

    # Smooth cosine feather blend across blend_px at both seams (x1 and x1 + mid_w_new)
    bp = min(blend_px, x1 - 1, mid_w_new // 4, (w - x2) - 1)
    if bp >= 2:
        # Left seam around x1: blend stretched edge gently into left edge
        for i in range(bp):
            t = 0.5 * (1.0 - np.cos(np.pi * (i + 1) / (bp + 1)))
            col_l = arr[:, x1 - bp + i, :]
            col_m = mid_stretched[:, i, :]
            out[:, x1 - bp + i, :] = col_l * (1.0 - t * 0.5) + col_m * (t * 0.5)
        # Right seam around x1 + mid_w_new
        r_seam = x1 + mid_w_new
        for i in range(bp):
            t = 0.5 * (1.0 - np.cos(np.pi * (i + 1) / (bp + 1)))
            col_m = mid_stretched[:, mid_w_new - bp + i, :]
            col_r = arr[:, x2 + i, :]
            out[:, r_seam + i, :] = col_m * ((1.0 - t) * 0.5) + col_r * (1.0 - (1.0 - t) * 0.5)

    out_img = Image.fromarray(np.clip(np.round(out), 0, 255).astype(np.uint8), mode="RGBA")
    ratio_after = out_img.width / max(1, out_img.height)
    return out_img, (x1, x2), ratio_before, ratio_after


def fit_1x3_balanced(rgba: Image.Image, margin_x: float = 0.065, margin_y: float = 0.085) -> Image.Image:
    """Fit 1x3 cat into 384x128 keeping balanced horizontal & 8-10% vertical margins so it stays chunky."""
    target_w, target_h = 384, 128
    inner_w = int(round(target_w * (1.0 - margin_x * 2.0)))
    inner_h = int(round(target_h * (1.0 - margin_y * 2.0)))
    sw, sh = rgba.size
    scale = min(inner_w / max(1, sw), inner_h / max(1, sh))
    nw = max(1, int(round(sw * scale)))
    nh = max(1, int(round(sh * scale)))
    resized = rgba.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (target_w, target_h), (0, 0, 0, 0))
    canvas.paste(resized, ((target_w - nw) // 2, (target_h - nh) // 2), resized)
    return canvas


def run_stretch_1x3(project_root: Path, target_ratio: float = 2.90, quality: int = 88) -> int:
    refs_dir = project_root / "raw_assets" / "refs"
    ref_src = refs_dir / "ref_1x3.png"
    if not ref_src.exists():
        raise SystemExit(f"Missing {ref_src}")

    orig = Image.open(ref_src).convert("RGBA")
    orig_crop = auto_crop(orig) or orig
    stretched, (x1, x2), r_before, r_after = stretch_torso_3slice(orig_crop, target_ratio=target_ratio)

    # Save full-res stretched ref without overwriting ref_1x3.png
    long_ref_path = refs_dir / "ref_1x3_long.png"
    stretched.save(long_ref_path, format="PNG", optimize=True)

    before_384 = fit_to_grid_canvas(orig_crop, 3, 1, 128, 0.07)
    after_384 = fit_1x3_balanced(stretched, margin_x=0.065, margin_y=0.085)

    out_webp = project_root / "assets" / "cats" / "1x3" / "white_1x3" / "awake.webp"
    save_output(after_384, out_webp, "webp", quality)

    bbox = after_384.getbbox() or (0, 0, 384, 128)
    ml, mt, mr, mb = bbox[0], bbox[1], 384 - bbox[2], 128 - bbox[3]

    # Build comparison preview (BEFORE vs AFTER on #1E1A3D and #F2DFC4, 2x zoom)
    compare_path = project_root / "raw_assets" / "_compare_1x3_stretch.png"
    build_dual_bg_preview(
        [
            (f"BEFORE (w/h={r_before:.2f}, {orig_crop.width}x{orig_crop.height})", before_384, False),
            (f"AFTER  (w/h={r_after:.2f}, {stretched.width}x{stretched.height}, slice x={x1}..{x2})", after_384, False),
        ],
        compare_path,
    )

    print(f"Source:        {ref_src.name} ({orig_crop.width}x{orig_crop.height})")
    print(f"Ratio w/h:     {r_before:.3f} -> {r_after:.3f} (target {target_ratio:.2f})")
    print(f"Torso slice:   x = {x1}..{x2} ({x1 / orig_crop.width * 100:.1f}%..{x2 / orig_crop.width * 100:.1f}%)")
    print(f"Stretched ref: {long_ref_path} ({stretched.width}x{stretched.height})")
    print(f"Output WebP:   {out_webp} (384x128, q={quality})")
    print(f"Margins 384x128: Left={ml}px, Right={mr}px, Top={mt}px, Bottom={mb}px")
    print(f"Compare PNG:   {compare_path}")
    return 0


def main() -> None:
    parser = argparse.ArgumentParser(description="Process cat/prop sprites for Cat Puzzle Web.")
    parser.add_argument("--batch-art-slice", action="store_true", help="Process all 6 Art Slice sheets in raw_assets/")
    parser.add_argument("--batch-concept-lineup", action="store_true", help="Extract 5 cats + refs + keyart from concept_lineup_flat.* & concept_keyart_iso.jpg")
    parser.add_argument("--stretch-1x3", type=float, default=0.0, help="Horizontal 3-slice torso stretch for ref_1x3.png to target w/h ratio (e.g. 2.85 or 2.90)")
    parser.add_argument("input", nargs="?", type=Path, help="Input image path (single sprite or sheet)")
    parser.add_argument("output", nargs="?", type=Path, help="Output file path (or dir with --split)")
    parser.add_argument("--shape", default="1x1", choices=list(SHAPE_GRID.keys()), help="Target shape grid")
    parser.add_argument("--cell-px", type=int, default=128, help="Pixels per grid cell (default: 128)")
    parser.add_argument("--margin", type=float, default=0.07, help="Margin ratio 0.06-0.08 (default: 0.07)")
    parser.add_argument("--threshold", type=int, default=236, help="White flood-fill threshold (default: 236)")
    parser.add_argument("--outline", type=int, default=0, help="Optional white sticker outline px (3-4)")
    parser.add_argument("--sticker-border", type=int, default=0, help="Optional smooth cream-white sticker border px (default: 0)")
    parser.add_argument("--split", action="store_true", help="Split multi-sprite sheet via connected components")
    parser.add_argument("--format", choices=("webp", "png"), default="webp", help="Output format (default: webp)")
    parser.add_argument("--quality", type=int, default=88, help="WebP quality (default: 88)")
    args = parser.parse_args()

    if args.stretch_1x3 > 0.0:
        root = Path(__file__).resolve().parent.parent
        raise SystemExit(run_stretch_1x3(root, target_ratio=args.stretch_1x3, quality=args.quality))

    if args.batch_concept_lineup:
        root = Path(__file__).resolve().parent.parent
        raise SystemExit(
            run_batch_concept_lineup(
                root,
                margin=args.margin,
                quality=args.quality,
                sticker_border=args.sticker_border,
            )
        )

    if args.batch_art_slice:
        root = Path(__file__).resolve().parent.parent
        raise SystemExit(
            run_batch_art_slice(
                root,
                threshold=args.threshold,
                margin=args.margin,
                outline=args.outline,
                quality=args.quality,
            )
        )

    if args.input is None or args.output is None:
        parser.error("Provide input and output paths, or use --batch-art-slice.")

    cells_w, cells_h = SHAPE_GRID[args.shape]
    src = Image.open(args.input)
    cleaned = remove_white_bg_exterior(src, threshold=args.threshold)
    cleaned = filter_small_noise(cleaned)

    sprites = split_connected_components(cleaned) if args.split else [c for c in [auto_crop(cleaned)] if c is not None]
    if not sprites:
        raise SystemExit("No opaque sprite found after background removal.")

    if args.split:
        args.output.mkdir(parents=True, exist_ok=True)
        for idx, sp in enumerate(sprites, start=1):
            sp = auto_crop(sp) or sp
            if args.outline > 0:
                sp = add_sticker_outline(sp, args.outline)
            final = fit_to_grid_canvas(sp, cells_w, cells_h, args.cell_px, args.margin)
            out_file = args.output / f"{args.input.stem}_{idx:02d}.{args.format}"
            save_output(final, out_file, args.format, args.quality)
            print(f"[OK] Saved {out_file} ({final.size[0]}x{final.size[1]})")
    else:
        sp = sprites[0]
        if args.outline > 0:
            sp = add_sticker_outline(sp, args.outline)
        final = fit_to_grid_canvas(sp, cells_w, cells_h, args.cell_px, args.margin)
        out_file = args.output
        if out_file.suffix.lower() not in (".png", ".webp"):
            out_file = out_file.with_suffix(f".{args.format}")
        save_output(final, out_file, args.format, args.quality)
        print(f"[OK] Saved {out_file} ({final.size[0]}x{final.size[1]})")


if __name__ == "__main__":
    main()
