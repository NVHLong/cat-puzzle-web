import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

RUG_NAMES = [
    "rug_sunny_cream",
    "rug_cozy_lavender",
    "rug_matcha_balcony",
    "rug_starry_room",
]

PROP_NAMES = [
    "prop_monstera_leaves",
    "prop_fern_pot",
    "prop_cream_curtain",
    "prop_pink_slippers",
    "prop_folded_blanket",
    "prop_yarn_basket",
    "prop_moon_pillow",
    "prop_star_lamp",
]

# Fallback floor tints if individual floor_<theme>.png files are not provided yet
FLOOR_FALLBACK_TINTS = {
    "cozy_lavender": (0.93, 0.86, 0.96),   # soft lavender-cream wood
    "matcha_balcony": (0.89, 0.94, 0.84),  # soft sage-matcha wood
    "starry_room": (0.58, 0.61, 0.78),     # cozy twilight-indigo wood
}


def chroma_key_strict_green(bgr: np.ndarray) -> np.ndarray:
    """Chroma-key pure #00FF00 while preserving muted sage/fern green leaves!
    Includes soft anti-aliased alpha edge and rim-only 2px despill."""
    h, w = bgr.shape[:2]
    rgb = cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB)
    hsv = cv2.cvtColor(bgr, cv2.COLOR_BGR2HSV)
    H = hsv[:, :, 0].astype(np.int32)
    S = hsv[:, :, 1].astype(np.int32)
    V = hsv[:, :, 2].astype(np.int32)

    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    max_rb = np.maximum(r, b)
    g_dom = g - max_rb

    # Strict pure chroma #00FF00 mask: protects sage monstera & fern leaves (which have lower S and g_dom)
    is_green = (g_dom > 42.0) & (H >= 42) & (H <= 80) & (S >= 110) & (V >= 70)
    fg = (~is_green).astype(np.uint8)

    # Clear bottom-right star watermark safely
    wx0, wy0 = int(w * 0.74), int(h * 0.84)
    fg[wy0:h, wx0:w] = 0

    k3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg, k3, iterations=1)
    rim = (fg == 1) & (eroded1 == 0)

    alpha_f = fg.astype(np.float32) * 255.0
    if np.any(rim):
        rim_a = np.clip((44.0 - g_dom) / 44.0, 0.0, 1.0) * 255.0
        alpha_f[rim] = rim_a[rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.65, sigmaY=0.65)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 16.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Green despill STRICTLY restricted to 2px outer rim (never touches solid interior alpha==255!)
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 8.0) & (H >= 38) & (H <= 88)
    if np.any(spill_mask):
        out_g[spill_mask] = np.minimum(out_g[spill_mask], max_rb[spill_mask] * 0.96 + 4.0)

    # Bleed solid interior color into semi-transparent edge pixels
    solid = (alpha_u8 >= 245).astype(np.float32)
    semi = (alpha_u8 > 0) & (alpha_u8 < 245)
    if np.any(semi):
        k5 = cv2.getGaussianKernel(5, 1.1)
        k5_2d = k5 @ k5.T
        wsum = cv2.filter2D(solid, cv2.CV_32F, k5_2d)
        valid = semi & (wsum > 1e-4)
        for ch_arr in (out_r, out_g, out_b):
            csum = cv2.filter2D(ch_arr * solid, cv2.CV_32F, k5_2d)
            ch_arr[valid] = csum[valid] / wsum[valid]

    return np.dstack([
        np.clip(np.round(out_r), 0, 255).astype(np.uint8),
        np.clip(np.round(out_g), 0, 255).astype(np.uint8),
        np.clip(np.round(out_b), 0, 255).astype(np.uint8),
        alpha_u8,
    ])


def extract_grid_items(
    rgba: np.ndarray,
    rows: int,
    cols: int,
    close_px: int = 9,
) -> List[np.ndarray]:
    """Extract rows*cols items ordered top->bottom, left->right."""
    mask = (rgba[:, :, 3] > 20).astype(np.uint8)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close_px, close_px))
    grouped = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k)
    n_cc, labels, stats, centroids = cv2.connectedComponentsWithStats(grouped, connectivity=8)

    comps = []
    for idx in range(1, n_cc):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        if area < 800:
            continue
        x = int(stats[idx, cv2.CC_STAT_LEFT])
        y = int(stats[idx, cv2.CC_STAT_TOP])
        bw = int(stats[idx, cv2.CC_STAT_WIDTH])
        bh = int(stats[idx, cv2.CC_STAT_HEIGHT])
        cx, cy = float(centroids[idx][0]), float(centroids[idx][1])
        comps.append((area, idx, (x, y, bw, bh), cx, cy))

    expected = rows * cols
    comps.sort(key=lambda c: c[0], reverse=True)
    if len(comps) < expected:
        raise RuntimeError(f"Expected {expected} components, found {len(comps)}")
    comps = comps[:expected]

    # Sort into rows by cy, then within each row left->right by cx
    comps.sort(key=lambda c: c[4])
    ordered = []
    for r in range(rows):
        row_slice = sorted(comps[r * cols:(r + 1) * cols], key=lambda c: c[3])
        ordered.extend(row_slice)

    crops = []
    for _area, idx, (x, y, bw, bh), _cx, _cy in ordered:
        crop = rgba[y:y + bh, x:x + bw].copy()
        comp_mask = (labels[y:y + bh, x:x + bw] == idx)
        crop[~comp_mask, 3] = 0
        ys, xs = np.where(crop[:, :, 3] > 0)
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        crops.append(crop[y0:y1, x0:x1])
    return crops


def resize_with_pad(rgba: np.ndarray, max_dim: int, pad: int = 6) -> Image.Image:
    h, w = rgba.shape[:2]
    inner_max = max(16, max_dim - pad * 2)
    scale = min(1.0, inner_max / float(max(w, h)))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    resized = cv2.resize(rgba, (nw, nh), interpolation=cv2.INTER_AREA) if scale < 1.0 else rgba
    canvas = np.zeros((nh + pad * 2, nw + pad * 2, 4), dtype=np.uint8)
    canvas[pad:pad + nh, pad:pad + nw] = resized
    return Image.fromarray(canvas, mode="RGBA")


def make_seamless_floor_tile(rgb: np.ndarray, size: int = 512) -> Tuple[Image.Image, float, float]:
    """Crop a square tile aligned to horizontal plank grooves and softly cross-blend edges for zero seam."""
    h, w = rgb.shape[:2]
    # Take a square crop near top-center, aligned to plank rows by minimizing row-edge diff
    sq = min(w, h)
    best_y0 = 0
    best_diff = 1e9
    for y0 in range(0, min(h - sq, 300), 4):
        d = float(np.mean(np.abs(rgb[y0, :sq].astype(np.float32) - rgb[y0 + sq - 1, :sq].astype(np.float32))))
        if d < best_diff:
            best_diff = d
            best_y0 = y0
    crop = rgb[best_y0:best_y0 + sq, :sq]
    tile = cv2.resize(crop, (size, size), interpolation=cv2.INTER_AREA).astype(np.float32)

    # Gentle 24px edge cross-blend on top/bottom & left/right so tiling is 100% invisible
    b = 20
    # Vertical wrap blend
    for i in range(b):
        t = 0.5 * (1.0 - i / float(b))
        top_row = tile[i].copy()
        bot_row = tile[size - 1 - i].copy()
        tile[i] = top_row * (1.0 - t) + bot_row * t
        tile[size - 1 - i] = bot_row * (1.0 - t) + top_row * t
    # Horizontal wrap blend
    for i in range(b):
        t = 0.5 * (1.0 - i / float(b))
        l_col = tile[:, i].copy()
        r_col = tile[:, size - 1 - i].copy()
        tile[:, i] = l_col * (1.0 - t) + r_col * t
        tile[:, size - 1 - i] = r_col * (1.0 - t) + l_col * t

    tile_u8 = np.clip(np.round(tile), 0, 255).astype(np.uint8)
    lr = float(np.mean(np.abs(tile_u8[:, 0].astype(np.float32) - tile_u8[:, -1].astype(np.float32))))
    tb = float(np.mean(np.abs(tile_u8[0, :].astype(np.float32) - tile_u8[-1, :].astype(np.float32))))
    return Image.fromarray(tile_u8, mode="RGB"), lr, tb


def make_checker(w: int, h: int, c1: Tuple[int, int, int], c2: Tuple[int, int, int], sq: int = 12) -> Image.Image:
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    yy, xx = np.indices((h, w))
    pat = ((xx // sq) + (yy // sq)) % 2
    arr[pat == 0] = c1
    arr[pat == 1] = c2
    return Image.fromarray(arr, mode="RGB")


def save_bg_qa_sheet(
    rugs: List[Tuple[str, Image.Image, float]],
    props: List[Tuple[str, Image.Image, float]],
    out_path: pathlib.Path,
) -> None:
    cols = 4
    cell_w, cell_h = 300, 280
    # 2 rows rugs (light + dark) + 4 rows props (2 light + 2 dark) = 6 rows
    rows = 6
    W = cols * cell_w + 40
    H = rows * cell_h + 90
    canvas = Image.new("RGB", (W, H), (245, 240, 234))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("arial.ttf", 13)
        title_font = ImageFont.truetype("arial.ttf", 18)
    except Exception:
        font = ImageFont.load_default()
        title_font = font

    draw.text((20, 14), "Background Cutout QA: 4 Rugs (Rows 1-2) & 8 Corner Props (Rows 3-6) on Light & Dark Checker", fill=(55, 42, 62), font=title_font)

    light_bg = make_checker(cell_w - 16, cell_h - 46, (242, 242, 242), (222, 222, 222))
    dark_bg = make_checker(cell_w - 16, cell_h - 46, (38, 34, 58), (54, 48, 78))

    def paste_item(r: int, c: int, bg_tile: Image.Image, name: str, im: Image.Image, kb: float):
        x0 = 20 + c * cell_w
        y0 = 56 + r * cell_h
        canvas.paste(bg_tile, (x0 + 8, y0 + 6))
        fit_sc = min((bg_tile.width - 14) / float(im.width), (bg_tile.height - 14) / float(im.height), 1.0)
        disp = im.resize((max(1, int(im.width * fit_sc)), max(1, int(im.height * fit_sc))), Image.Resampling.LANCZOS) if fit_sc < 1.0 else im
        px = x0 + 8 + (bg_tile.width - disp.width) // 2
        py = y0 + 6 + (bg_tile.height - disp.height) // 2
        canvas.paste(disp, (px, py), disp)
        draw.text((x0 + 10, y0 + cell_h - 32), f"{name} ({im.width}x{im.height}, {kb:.1f}KB)", fill=(55, 42, 62), font=font)

    for ci, (nm, im, kb) in enumerate(rugs):
        paste_item(0, ci, light_bg, nm, im, kb)
        paste_item(1, ci, dark_bg, nm, im, kb)

    for idx, (nm, im, kb) in enumerate(props):
        r_off = idx // 4
        ci = idx % 4
        paste_item(2 + r_off, ci, light_bg, nm, im, kb)
        paste_item(4 + r_off, ci, dark_bg, nm, im, kb)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    src_root = root / "raw_assets" / "bg_src"
    out_root = root / "assets" / "backgrounds"

    summary: List[Tuple[str, str, float, str]] = []

    # 1) FLOORS (L0)
    floors_out = out_root / "floors"
    floors_out.mkdir(parents=True, exist_ok=True)
    sunny_src = src_root / "floors" / "floor_sunny_cream.png"
    base_floor_tile = None
    if sunny_src.exists():
        rgb_s = np.array(Image.open(sunny_src).convert("RGB"))
        tile_s, lr, tb = make_seamless_floor_tile(rgb_s, size=512)
        base_floor_tile = tile_s
        p_out = floors_out / "floor_sunny_cream.webp"
        tile_s.save(p_out, format="WEBP", quality=84, method=6)
        summary.append(("floors/floor_sunny_cream.webp", f"{tile_s.width}x{tile_s.height}", p_out.stat().st_size / 1024.0, f"seam L-R={lr:.1f}, T-B={tb:.1f}"))

    for theme_id, tint_rgb in FLOOR_FALLBACK_TINTS.items():
        custom_p = src_root / "floors" / f"floor_{theme_id}.png"
        p_out = floors_out / f"floor_{theme_id}.webp"
        if custom_p.exists():
            rgb_c = np.array(Image.open(custom_p).convert("RGB"))
            tile_c, lr, tb = make_seamless_floor_tile(rgb_c, size=512)
            note = f"custom | seam L-R={lr:.1f}, T-B={tb:.1f}"
        elif base_floor_tile is not None:
            arr = np.array(base_floor_tile, dtype=np.float32)
            arr[:, :, 0] *= tint_rgb[0]
            arr[:, :, 1] *= tint_rgb[1]
            arr[:, :, 2] *= tint_rgb[2]
            tile_c = Image.fromarray(np.clip(np.round(arr), 0, 255).astype(np.uint8), mode="RGB")
            note = "tinted from sunny_cream (raw PNG missing)"
        else:
            continue
        tile_c.save(p_out, format="WEBP", quality=84, method=6)
        summary.append((f"floors/floor_{theme_id}.webp", f"{tile_c.width}x{tile_c.height}", p_out.stat().st_size / 1024.0, note))

    # 2) RUGS (L1, 2x2 grid)
    rugs_out = out_root / "rugs"
    rugs_out.mkdir(parents=True, exist_ok=True)
    rugs_src = src_root / "rugs" / "rugs_sheet.png"
    rug_qa: List[Tuple[str, Image.Image, float]] = []
    if rugs_src.exists():
        bgr = cv2.cvtColor(np.array(Image.open(rugs_src).convert("RGB")), cv2.COLOR_RGB2BGR)
        rgba = chroma_key_strict_green(bgr)
        crops = extract_grid_items(rgba, rows=2, cols=2, close_px=9)
        for nm, crop in zip(RUG_NAMES, crops):
            im = resize_with_pad(crop, max_dim=640, pad=6)
            p_out = rugs_out / f"{nm}.webp"
            im.save(p_out, format="WEBP", quality=90, alpha_quality=100, method=6)
            kb = p_out.stat().st_size / 1024.0
            rug_qa.append((nm, im, kb))
            summary.append((f"rugs/{nm}.webp", f"{im.width}x{im.height}", kb, "2x2 chroma-key"))

    # 3) CORNER PROPS (L2, 4x2 grid)
    props_out = out_root / "corner_props"
    props_out.mkdir(parents=True, exist_ok=True)
    props_src = src_root / "corner_props" / "corner_props_sheet.png"
    prop_qa: List[Tuple[str, Image.Image, float]] = []
    if props_src.exists():
        bgr = cv2.cvtColor(np.array(Image.open(props_src).convert("RGB")), cv2.COLOR_RGB2BGR)
        rgba = chroma_key_strict_green(bgr)
        # Use close_px=21 so paired slippers & clustered monstera leaves stay grouped cleanly
        crops = extract_grid_items(rgba, rows=2, cols=4, close_px=21)
        for nm, crop in zip(PROP_NAMES, crops):
            im = resize_with_pad(crop, max_dim=320, pad=6)
            p_out = props_out / f"{nm}.webp"
            im.save(p_out, format="WEBP", quality=90, alpha_quality=100, method=6)
            kb = p_out.stat().st_size / 1024.0
            prop_qa.append((nm, im, kb))
            summary.append((f"corner_props/{nm}.webp", f"{im.width}x{im.height}", kb, "4x2 chroma-key"))

    # 4) ATMOSPHERE (L3, pure RGB on #000000 for blend_add; remove bottom-right watermark)
    atmo_out = out_root / "atmosphere"
    atmo_out.mkdir(parents=True, exist_ok=True)
    atmo_dir = src_root / "atmosphere"
    if atmo_dir.is_dir():
        for src_f in sorted(atmo_dir.glob("*.png")):
            rgb = np.array(Image.open(src_f).convert("RGB"))
            ah, aw = rgb.shape[:2]
            # Zero out bottom-right star watermark cleanly to pure #000000
            rgb[int(ah * 0.84):ah, int(aw * 0.72):aw] = 0
            # Resize longest side to 1080px preserving aspect ratio
            sc = min(1.0, 1080.0 / float(max(aw, ah)))
            nw, nh = max(1, int(round(aw * sc))), max(1, int(round(ah * sc)))
            res = cv2.resize(rgb, (nw, nh), interpolation=cv2.INTER_AREA) if sc < 1.0 else rgb
            im = Image.fromarray(res, mode="RGB")
            out_name = src_f.stem + ".webp"
            p_out = atmo_out / out_name
            im.save(p_out, format="WEBP", quality=86, method=6)
            kb = p_out.stat().st_size / 1024.0
            summary.append((f"atmosphere/{out_name}", f"{im.width}x{im.height}", kb, "blend_add RGB, wm cleared"))

    # Save QA cutout sheet
    qa_path = root / "raw_assets" / "anim_qa" / "bg_assets_qa.png"
    save_bg_qa_sheet(rug_qa, prop_qa, qa_path)

    print(f"\n{'File':<42} | {'Size':<10} | {'KB':>7} | Notes")
    print("-" * 96)
    total_kb = 0.0
    for f_rel, sz, kb, note in summary:
        total_kb += kb
        print(f"{f_rel:<42} | {sz:<10} | {kb:>6.1f} | {note}")
    print("-" * 96)
    print(f"{'TOTAL':<55} | {total_kb:>6.1f} KB ({len(summary)} files)")
    if total_kb > 1536.0:
        print("[WARN] Total exceeds 1.5 MB!")
    else:
        print("[OK] Total well under 1.5 MB budget.")
    print(f"QA sheet saved: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
