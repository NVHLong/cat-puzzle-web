import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont


def chroma_key_exterior_green(bgr: np.ndarray) -> np.ndarray:
    """Exterior-only #00FF00 chroma-key + soft AA edge + 2px rim-only despill.
    Preserves interior sage/matcha green (status_check_ok) and mint sparkles (fx_zzz_cluster)."""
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

    is_green_raw = (g_dom > 40.0) & (H >= 40) & (H <= 82) & (S >= 105) & (V >= 70)

    # Exterior flood-fill from 4 image edges so interior green icons stay 100% opaque
    _n_g, g_labels = cv2.connectedComponents(is_green_raw.astype(np.uint8), connectivity=4)
    border_labels = set()
    border_labels.update(np.unique(g_labels[0, :]).tolist())
    border_labels.update(np.unique(g_labels[h - 1, :]).tolist())
    border_labels.update(np.unique(g_labels[:, 0]).tolist())
    border_labels.update(np.unique(g_labels[:, w - 1]).tolist())
    border_labels.discard(0)
    is_green = np.isin(g_labels, list(border_labels)) if border_labels else is_green_raw

    fg = (~is_green).astype(np.uint8)

    # Remove tiny bottom-right star watermark cleanly (well below fx_heart_pink)
    wx0, wy0 = int(w * 0.93), int(h * 0.87)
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

    # Rim-only green despill (strictly 2px outer rim; interior RGB untouched)
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 8.0) & (H >= 38) & (H <= 88)
    if np.any(spill_mask):
        out_g[spill_mask] = np.minimum(out_g[spill_mask], max_rb[spill_mask] * 0.96 + 4.0)

    # Color decontamination for semi-transparent AA edge pixels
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


def trim_and_scale(rgba: np.ndarray, max_dim: int, pad: int = 4) -> Image.Image:
    ys, xs = np.where(rgba[:, :, 3] > 18)
    if ys.size == 0 or xs.size == 0:
        raise RuntimeError("Empty ROI crop!")
    crop = rgba[int(ys.min()):int(ys.max()) + 1, int(xs.min()):int(xs.max()) + 1]
    im = Image.fromarray(crop, mode="RGBA")
    cw, ch = im.size
    inner_max = max(16, max_dim - pad * 2)
    scale = min(1.0, inner_max / max(cw, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    if nw != cw or nh != ch:
        im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    out = Image.new("RGBA", (nw + pad * 2, nh + pad * 2), (0, 0, 0, 0))
    out.paste(im, (pad, pad))
    return out


def make_checker(w: int, h: int, dark: bool) -> Image.Image:
    c1 = (38, 32, 54) if dark else (238, 232, 224)
    c2 = (50, 43, 70) if dark else (222, 214, 204)
    tile = 12
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    yy, xx = np.indices((h, w))
    mask = ((xx // tile) + (yy // tile)) % 2 == 0
    arr[mask] = c1
    arr[~mask] = c2
    return Image.fromarray(arr, mode="RGB")


def build_qa_sheet(items: List[Tuple[str, Image.Image, float]], qa_path: pathlib.Path) -> None:
    cols = 5
    rows_per_bg = 3
    cell_w, cell_h = 196, 176
    pad = 16
    hdr_h = 44
    W = pad + cols * (cell_w + pad)
    H = hdr_h + 2 * (rows_per_bg * (cell_h + pad) + 18) + pad

    canvas = Image.new("RGB", (W, H), (245, 240, 232))
    draw = ImageDraw.Draw(canvas)
    try:
        f_title = ImageFont.truetype("arial.ttf", 19)
        f_lbl = ImageFont.truetype("arial.ttf", 12)
    except Exception:
        f_title = ImageFont.load_default()
        f_lbl = ImageFont.load_default()

    draw.text(
        (pad, 12),
        "Status FX 2.5D Cutout QA (15 WebP sprites, Row1 Col5 sleep mask SKIPPED)",
        fill=(55, 40, 48),
        font=f_title,
    )

    y_base = hdr_h
    for dark in (False, True):
        for idx, (name, im, kb) in enumerate(items):
            r = idx // cols
            c = idx % cols
            x = pad + c * (cell_w + pad)
            y = y_base + r * (cell_h + pad)
            chk = make_checker(cell_w, cell_h - 24, dark)
            # Fit preview neatly inside checker
            pw, ph = im.size
            sc = min((cell_w - 20) / max(1, pw), (cell_h - 42) / max(1, ph), 1.25)
            disp = im.resize((max(1, int(pw * sc)), max(1, int(ph * sc))), Image.Resampling.LANCZOS)
            chk_rgba = chk.convert("RGBA")
            chk_rgba.alpha_composite(disp, ((cell_w - disp.width) // 2, (chk.height - disp.height) // 2))
            canvas.paste(chk_rgba.convert("RGB"), (x, y))
            lbl = f"{name} ({im.width}x{im.height}, {kb:.1f}KB)"
            draw.text((x + 2, y + chk.height + 4), lbl, fill=(55, 42, 48), font=f_lbl)
        y_base += rows_per_bg * (cell_h + pad) + 18

    qa_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(qa_path)


def main() -> int:
    root = pathlib.Path(r"D:\GameAI\cat-puzzle-web")
    src = root / "raw_assets" / "fx_src" / "status_fx_sheet.png"
    out_dir = root / "assets" / "ui" / "status_fx"
    qa_path = root / "raw_assets" / "anim_qa" / "status_fx_assets_qa.png"

    if not src.exists():
        print(f"ERROR: Missing {src}")
        return 1

    bgr = cv2.imread(str(src), cv2.IMREAD_COLOR)
    if bgr is None:
        print(f"ERROR: Failed to read {src}")
        return 1

    H, W = bgr.shape[:2]
    rgba = chroma_key_exterior_green(bgr)

    # ROI definitions (x0_frac, y0_frac, x1_frac, y1_frac, name, max_dim)
    # Row 1 Col 5 (sleep mask) intentionally SKIPPED!
    rois = [
        # Row 1 (0..33.5%)
        (0.00, 0.00, 0.20, 0.335, "fx_z_large", 96),
        (0.20, 0.00, 0.40, 0.335, "fx_z_medium", 80),
        (0.40, 0.00, 0.59, 0.335, "fx_z_small", 64),
        (0.59, 0.00, 0.79, 0.335, "fx_zzz_cluster", 128),
        # Row 2 (33.5..66.5%)
        (0.00, 0.335, 0.20, 0.665, "status_alert_bang", 96),
        (0.20, 0.335, 0.40, 0.665, "status_anger_vein", 96),
        (0.40, 0.335, 0.60, 0.665, "status_check_ok", 96),
        (0.60, 0.335, 0.79, 0.665, "status_cross_bad", 96),
        (0.79, 0.335, 1.00, 0.665, "status_question", 96),
        # Row 3 (66.5..100%)
        (0.00, 0.665, 0.205, 1.00, "bubble_blank", 140),
        (0.205, 0.665, 0.405, 1.00, "bubble_fish", 140),
        (0.405, 0.665, 0.598, 1.00, "bubble_sun", 140),
        (0.598, 0.665, 0.790, 1.00, "bubble_pillow", 140),
        # Row 3 Col 5 split cleanly into Star (left) and Heart (right)
        (0.790, 0.665, 0.885, 0.96, "fx_star_gold", 96),
        (0.885, 0.665, 0.990, 0.96, "fx_heart_pink", 96),
    ]

    out_dir.mkdir(parents=True, exist_ok=True)
    qa_items: List[Tuple[str, Image.Image, float]] = []
    total_kb = 0.0

    print(f"\nSource: {src.name} ({W}x{H})")
    print(f"{'File':<26} | {'Size':<10} | {'KB':>7}")
    print("-" * 52)

    for x0f, y0f, x1f, y1f, name, max_dim in rois:
        x0, x1 = int(round(W * x0f)), int(round(W * x1f))
        y0, y1 = int(round(H * y0f)), int(round(H * y1f))
        roi_rgba = rgba[y0:y1, x0:x1].copy()
        im = trim_and_scale(roi_rgba, max_dim=max_dim, pad=4)
        out_file = out_dir / f"{name}.webp"
        im.save(out_file, format="WEBP", quality=90, alpha_quality=100, method=6)
        kb = out_file.stat().st_size / 1024.0
        total_kb += kb
        qa_items.append((name, im, kb))
        print(f"{out_file.name:<26} | {f'{im.width}x{im.height}':<10} | {kb:7.1f}")

    print("-" * 52)
    print(f"{'TOTAL':<26} | {'15 files':<10} | {total_kb:7.1f} KB")

    build_qa_sheet(qa_items, qa_path)
    print(f"QA sheet saved: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
