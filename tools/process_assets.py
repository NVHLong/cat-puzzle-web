#!/usr/bin/env python3
"""
Cat Puzzle Web - Asset Processing Pipeline (Pillow)
Features:
- Exterior flood-fill white (#FFFFFF) background removal from 4 outer edges
  (preserves internal white fur and white eye highlights).
- Connected-component splitting for 2-4 sprite sheets.
- Auto-crop tight bounding box.
- Optional 3-4px white sticker outline.
- Resize & center onto multiples of 128px per grid cell with 6-8% margin
  so jelly vertex wobble never clips.
- Export PNG or WebP (quality=88) into res://assets/ (project assets/).
"""

from __future__ import annotations

import argparse
from collections import deque
from pathlib import Path
from typing import List, Tuple

try:
    from PIL import Image, ImageFilter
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


def remove_white_bg_exterior(img: Image.Image, threshold: int = 242) -> Image.Image:
    """Flood-fill from the 4 outer edges removing near-white pixels only."""
    rgba = img.convert("RGBA")
    w, h = rgba.size
    px = rgba.load()

    def is_bg(r: int, g: int, b: int, a: int) -> bool:
        return a == 0 or (r >= threshold and g >= threshold and b >= threshold)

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

    return rgba


def split_connected_components(
    rgba: Image.Image, min_area: int = 400
) -> List[Image.Image]:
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
    crops: List[Image.Image] = []
    for _, x0, y0, x1, y1 in boxes:
        crops.append(rgba.crop((x0, y0, x1, y1)))
    return crops


def auto_crop(rgba: Image.Image) -> Image.Image:
    bbox = rgba.getbbox()
    return rgba.crop(bbox) if bbox else rgba


def add_sticker_outline(rgba: Image.Image, outline_px: int = 4) -> Image.Image:
    """Add a clean white sticker outline around opaque pixels."""
    if outline_px <= 0:
        return rgba
    pad = outline_px + 2
    w, h = rgba.size
    canvas = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))
    canvas.paste(rgba, (pad, pad), rgba)

    alpha = canvas.getchannel("A")
    # Dilate alpha via MaxFilter
    kernel = outline_px * 2 + 1
    dilated = alpha.filter(ImageFilter.MaxFilter(kernel))
    outline_layer = Image.new("RGBA", canvas.size, (255, 255, 255, 255))
    outline_layer.putalpha(dilated)

    out = Image.alpha_composite(outline_layer, canvas)
    return auto_crop(out)


def fit_to_grid_canvas(
    rgba: Image.Image,
    cells_w: int,
    cells_h: int,
    cell_px: int = 128,
    margin_ratio: float = 0.07,
) -> Image.Image:
    """Resize and center sprite onto (cells_w * cell_px, cells_h * cell_px) with margin."""
    target_w = cells_w * cell_px
    target_h = cells_h * cell_px
    inner_w = max(1, int(round(target_w * (1.0 - margin_ratio * 2.0))))
    inner_h = max(1, int(round(target_h * (1.0 - margin_ratio * 2.0))))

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


def save_output(img: Image.Image, out_path: Path, fmt: str, quality: int = 88) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if fmt == "webp":
        img.save(out_path, format="WEBP", quality=quality, method=6)
    else:
        img.save(out_path, format="PNG", optimize=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Process cat/prop sprites for Cat Puzzle Web.")
    parser.add_argument("input", type=Path, help="Input image path (single sprite or 2-4 sprite sheet)")
    parser.add_argument("output", type=Path, help="Output file path (or output dir when --split is used)")
    parser.add_argument("--shape", default="1x1", choices=list(SHAPE_GRID.keys()), help="Target shape grid")
    parser.add_argument("--cell-px", type=int, default=128, help="Pixels per grid cell (default: 128)")
    parser.add_argument("--margin", type=float, default=0.07, help="Margin ratio 0.06-0.08 (default: 0.07)")
    parser.add_argument("--threshold", type=int, default=242, help="White flood-fill threshold (default: 242)")
    parser.add_argument("--outline", type=int, default=0, help="Optional white sticker outline px (e.g. 3 or 4)")
    parser.add_argument("--split", action="store_true", help="Split multi-sprite sheet via connected components")
    parser.add_argument("--format", choices=("webp", "png"), default="webp", help="Output format (default: webp)")
    parser.add_argument("--quality", type=int, default=88, help="WebP quality (default: 88)")
    args = parser.parse_args()

    cells_w, cells_h = SHAPE_GRID[args.shape]
    src = Image.open(args.input)
    cleaned = remove_white_bg_exterior(src, threshold=args.threshold)

    sprites = split_connected_components(cleaned) if args.split else [auto_crop(cleaned)]
    if not sprites:
        raise SystemExit("No opaque sprite found after background removal.")

    if args.split:
        args.output.mkdir(parents=True, exist_ok=True)
        for idx, sp in enumerate(sprites, start=1):
            sp = auto_crop(sp)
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
