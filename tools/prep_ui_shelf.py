import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

# 4x2 grid in shelf_ui_sheet.png: (name, max_dim_px)
UI_SHEET_SPECS = [
    # Top row (L -> R)
    ("plaque_lvl_cat_ear", 300),
    ("lamp_pendant", 160),
    ("decor_sprout_pot", 140),
    ("tag_shelf_blank", 180),
    # Bottom row (L -> R)
    ("tool_hint_bulb", 190),
    ("tool_wand_cup", 190),
    ("tool_nip_jar", 190),
    ("btn_pause_round", 128),
]


def chroma_key_strict_green(bgr: np.ndarray) -> np.ndarray:
    """Chroma-key pure #00FF00 while preserving muted sage/mint leaves on sprout pot & catnip jar."""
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

    is_green_raw = (g_dom > 42.0) & (H >= 42) & (H <= 80) & (S >= 110) & (V >= 70)
    # Exterior flood-fill only: keep interior greens (like the catnip leaf logo inside the glass jar) 100% intact!
    n_g, g_labels = cv2.connectedComponents(is_green_raw.astype(np.uint8), connectivity=4)
    border_labels = set()
    border_labels.update(np.unique(g_labels[0, :]).tolist())
    border_labels.update(np.unique(g_labels[h - 1, :]).tolist())
    border_labels.update(np.unique(g_labels[:, 0]).tolist())
    border_labels.update(np.unique(g_labels[:, w - 1]).tolist())
    border_labels.discard(0)
    is_green = np.isin(g_labels, list(border_labels)) if border_labels else is_green_raw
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

    # Green despill STRICTLY restricted to 2px outer rim
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 8.0) & (H >= 38) & (H <= 88)
    if np.any(spill_mask):
        out_g[spill_mask] = np.minimum(out_g[spill_mask], max_rb[spill_mask] * 0.96 + 4.0)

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


def extract_grid_items(rgba: np.ndarray, rows: int, cols: int, close_px: int = 11) -> List[np.ndarray]:
    mask = (rgba[:, :, 3] > 20).astype(np.uint8)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close_px, close_px))
    grouped = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k)
    n_cc, labels, stats, centroids = cv2.connectedComponentsWithStats(grouped, connectivity=8)

    comps = []
    for idx in range(1, n_cc):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        if area < 600:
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
        raise RuntimeError(f"Expected {expected} UI items, found {len(comps)}")
    comps = comps[:expected]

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


def resize_with_pad(rgba: np.ndarray, max_dim: int, pad: int = 4) -> Image.Image:
    h, w = rgba.shape[:2]
    inner_max = max(16, max_dim - pad * 2)
    scale = min(1.0, inner_max / float(max(w, h)))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    resized = cv2.resize(rgba, (nw, nh), interpolation=cv2.INTER_AREA) if scale < 1.0 else rgba
    canvas = np.zeros((nh + pad * 2, nw + pad * 2, 4), dtype=np.uint8)
    canvas[pad:pad + nh, pad:pad + nw] = resized
    return Image.fromarray(canvas, mode="RGBA")


def make_checker(w: int, h: int, c1: Tuple[int, int, int], c2: Tuple[int, int, int], sq: int = 12) -> Image.Image:
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    yy, xx = np.indices((h, w))
    pat = ((xx // sq) + (yy // sq)) % 2
    arr[pat == 0] = c1
    arr[pat == 1] = c2
    return Image.fromarray(arr, mode="RGB")


def save_qa_sheet(
    ledge_im: Image.Image,
    ledge_kb: float,
    items: List[Tuple[str, Image.Image, float]],
    out_path: pathlib.Path,
) -> None:
    cols = 4
    cell_w, cell_h = 285, 250
    W = cols * cell_w + 40
    # Top banner for ledge (light & dark) + 4 rows for 8 UI items (2 light, 2 dark)
    H = 260 + 4 * cell_h + 70
    canvas = Image.new("RGB", (W, H), (245, 240, 234))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("arial.ttf", 13)
        title_font = ImageFont.truetype("arial.ttf", 18)
    except Exception:
        font = ImageFont.load_default()
        title_font = font

    draw.text((20, 14), "UI Shelf Cutout QA: shelf_ledge + 8 Shelf UI Assets on Light & Dark Checker", fill=(55, 42, 62), font=title_font)

    # Shelf ledge light & dark preview
    lw_tile = W - 40
    l_light = make_checker(lw_tile, 92, (242, 242, 242), (222, 222, 222))
    l_dark = make_checker(lw_tile, 92, (38, 34, 58), (54, 48, 78))
    fit_l = min((lw_tile - 20) / float(ledge_im.width), 82.0 / float(ledge_im.height), 1.0)
    l_disp = ledge_im.resize((max(1, int(ledge_im.width * fit_l)), max(1, int(ledge_im.height * fit_l))), Image.Resampling.LANCZOS)
    canvas.paste(l_light, (20, 50))
    canvas.paste(l_disp, (20 + (lw_tile - l_disp.width) // 2, 50 + (92 - l_disp.height) // 2), l_disp)
    canvas.paste(l_dark, (20, 150))
    canvas.paste(l_disp, (20 + (lw_tile - l_disp.width) // 2, 150 + (92 - l_disp.height) // 2), l_disp)
    draw.text((24, 246), f"shelf_ledge.webp ({ledge_im.width}x{ledge_im.height}, {ledge_kb:.1f}KB)", fill=(55, 42, 62), font=font)

    light_bg = make_checker(cell_w - 16, cell_h - 44, (242, 242, 242), (222, 222, 222))
    dark_bg = make_checker(cell_w - 16, cell_h - 44, (38, 34, 58), (54, 48, 78))

    for theme_i, bg_tile in enumerate([light_bg, dark_bg]):
        for idx, (nm, im, kb) in enumerate(items):
            r = theme_i * 2 + (idx // 4)
            c = idx % 4
            x0 = 20 + c * cell_w
            y0 = 276 + r * cell_h
            canvas.paste(bg_tile, (x0 + 8, y0 + 6))
            fit_sc = min((bg_tile.width - 14) / float(im.width), (bg_tile.height - 14) / float(im.height), 1.0)
            disp = im.resize((max(1, int(im.width * fit_sc)), max(1, int(im.height * fit_sc))), Image.Resampling.LANCZOS) if fit_sc < 1.0 else im
            px = x0 + 8 + (bg_tile.width - disp.width) // 2
            py = y0 + 6 + (bg_tile.height - disp.height) // 2
            canvas.paste(disp, (px, py), disp)
            draw.text((x0 + 10, y0 + cell_h - 30), f"{nm} ({im.width}x{im.height}, {kb:.1f}KB)", fill=(55, 42, 62), font=font)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    src_dir = root / "raw_assets" / "ui_shelf_src"
    out_dir = root / "assets" / "ui" / "shelf"
    out_dir.mkdir(parents=True, exist_ok=True)

    summary: List[Tuple[str, str, float, str]] = []

    # 1) wall_stripe_base.png -> seamless 512x512 WebP (using clean top 70% to avoid bottom-right watermark)
    wall_p = src_dir / "wall_stripe_base.png"
    wall_rgb = np.array(Image.open(wall_p).convert("RGB"))
    wh, ww = wall_rgb.shape[:2]
    clean_band = wall_rgb[0:int(wh * 0.70), :, :]
    # Tile clean vertical band to square, resize to 512x512, and check horizontal stripe seam
    wall_sq = cv2.resize(clean_band, (512, 512), interpolation=cv2.INTER_AREA).astype(np.float32)
    # Soft 10px L-R & T-B blend for seamless repeat
    for i in range(10):
        t = 0.5 * (1.0 - i / 10.0)
        l_col, r_col = wall_sq[:, i].copy(), wall_sq[:, 511 - i].copy()
        wall_sq[:, i] = l_col * (1.0 - t) + r_col * t
        wall_sq[:, 511 - i] = r_col * (1.0 - t) + l_col * t
        t_row, b_row = wall_sq[i, :].copy(), wall_sq[511 - i, :].copy()
        wall_sq[i, :] = t_row * (1.0 - t) + b_row * t
        wall_sq[511 - i, :] = b_row * (1.0 - t) + t_row * t
    wall_im = Image.fromarray(np.clip(np.round(wall_sq), 0, 255).astype(np.uint8), mode="RGB")
    wall_out = out_dir / "wall_stripe_base.webp"
    wall_im.save(wall_out, format="WEBP", quality=84, method=6)
    summary.append(("wall_stripe_base.webp", "512x512", wall_out.stat().st_size / 1024.0, "seamless tile, wm removed"))

    # 2) shelf_ledge_tile.png -> chroma-key, keep full horizontal span, 2px top/bottom pad, target h=136px
    ledge_p = src_dir / "shelf_ledge_tile.png"
    ledge_bgr = cv2.cvtColor(np.array(Image.open(ledge_p).convert("RGB")), cv2.COLOR_RGB2BGR)
    ledge_rgba = chroma_key_strict_green(ledge_bgr)
    ys = np.where(ledge_rgba[:, :, 3] > 16)[0]
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    strip = ledge_rgba[y0:y1, :, :]
    sh, sw = strip.shape[:2]
    # Measure raw L-R seam diff on opaque shelf pixels before horizontal blend
    op_lr = (strip[:, 0, 3] > 200) & (strip[:, -1, 3] > 200)
    raw_lr = float(np.mean(np.abs(strip[op_lr, 0, :3].astype(np.float32) - strip[op_lr, -1, :3].astype(np.float32)))) if np.any(op_lr) else 0.0

    target_inner_h = 132
    sc = target_inner_h / float(sh)
    nw = max(16, int(round(sw * sc)))
    resized_strip = cv2.resize(strip, (nw, target_inner_h), interpolation=cv2.INTER_AREA).astype(np.float32)

    # Gentle 14px horizontal wrap blend so horizontal tiling on 16:9 has zero visible seam
    for i in range(14):
        t = 0.5 * (1.0 - i / 14.0)
        lc = resized_strip[:, i, :].copy()
        rc = resized_strip[:, nw - 1 - i, :].copy()
        resized_strip[:, i, :] = lc * (1.0 - t) + rc * t
        resized_strip[:, nw - 1 - i, :] = rc * (1.0 - t) + lc * t

    ledge_canvas = np.zeros((target_inner_h + 4, nw, 4), dtype=np.uint8)
    ledge_canvas[2:2 + target_inner_h, :, :] = np.clip(np.round(resized_strip), 0, 255).astype(np.uint8)
    ledge_im = Image.fromarray(ledge_canvas, mode="RGBA")
    ledge_out = out_dir / "shelf_ledge.webp"
    ledge_im.save(ledge_out, format="WEBP", quality=90, alpha_quality=100, method=6)
    ledge_kb = ledge_out.stat().st_size / 1024.0
    summary.append(("shelf_ledge.webp", f"{ledge_im.width}x{ledge_im.height}", ledge_kb, f"full-width tile, raw L-R={raw_lr:.1f}->blended"))

    # 3) shelf_ui_sheet.png (4x2 grid)
    sheet_p = src_dir / "shelf_ui_sheet.png"
    sheet_bgr = cv2.cvtColor(np.array(Image.open(sheet_p).convert("RGB")), cv2.COLOR_RGB2BGR)
    sheet_rgba = chroma_key_strict_green(sheet_bgr)
    crops = extract_grid_items(sheet_rgba, rows=2, cols=4, close_px=11)

    qa_items: List[Tuple[str, Image.Image, float]] = []
    for (nm, max_dim), crop in zip(UI_SHEET_SPECS, crops):
        im = resize_with_pad(crop, max_dim=max_dim, pad=4)
        p_out = out_dir / f"{nm}.webp"
        im.save(p_out, format="WEBP", quality=92, alpha_quality=100, method=6)
        kb = p_out.stat().st_size / 1024.0
        qa_items.append((nm, im, kb))
        summary.append((f"{nm}.webp", f"{im.width}x{im.height}", kb, "4x2 chroma-key"))

    qa_path = root / "raw_assets" / "anim_qa" / "ui_shelf_qa.png"
    save_qa_sheet(ledge_im, ledge_kb, qa_items, qa_path)

    print(f"\n{'File':<28} | {'Size':<10} | {'KB':>7} | Notes")
    print("-" * 82)
    total_kb = 0.0
    for f_rel, sz, kb, note in summary:
        total_kb += kb
        print(f"{f_rel:<28} | {sz:<10} | {kb:>6.1f} | {note}")
    print("-" * 82)
    print(f"{'TOTAL':<41} | {total_kb:>6.1f} KB ({len(summary)} files)")
    print(f"QA sheet saved: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
