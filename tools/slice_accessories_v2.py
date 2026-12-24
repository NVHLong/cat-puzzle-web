import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

# Mapping: source PNG -> (left_name, right_name)
PAIR_SPECS = [
    ("cream_acc.png", "cream_knit_cap", "cream_knit_scarf"),
    ("calico_acc.png", "calico_sleep_mask", "calico_bell_collar"),
    ("white_acc.png", "white_sleep_cap", "white_quilt_blanket"),
    ("orange_acc.png", "orange_knit_cap", "orange_teal_scarf"),
    ("black_acc.png", "black_beanie_cap", "black_sailor_collar"),
]

MAX_DIM_OVERRIDE = {
    "white_quilt_blanket": 260,
}


def chroma_key_sheet(bgr: np.ndarray) -> np.ndarray:
    """Pixel-level #00FF00 chroma-key (keeps interior ear holes & loops transparent)
    with soft anti-aliased alpha edge and rim-only 2px despill."""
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

    # Strict pure #00FF00 mask: protects muted sage/teal yarn on cream_knit_scarf & orange_teal_scarf
    is_green = (g_dom > 32.0) & (H >= 40) & (H <= 82) & (S >= 65) & (V >= 55)
    fg = (~is_green).astype(np.uint8)

    # Remove bottom-right star watermark safely
    wx0, wy0 = int(w * 0.87), int(h * 0.76)
    fg[wy0:h, wx0:w] = 0

    k3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg, k3, iterations=1)
    rim = (fg == 1) & (eroded1 == 0)

    alpha_f = fg.astype(np.float32) * 255.0
    if np.any(rim):
        rim_a = np.clip((34.0 - g_dom) / 34.0, 0.0, 1.0) * 255.0
        alpha_f[rim] = rim_a[rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.65, sigmaY=0.65)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 16.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Green despill STRICTLY restricted to 2px outer/inner rim (never touches solid interior alpha==255!)
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 6.0) & (H >= 35) & (H <= 90)
    if np.any(spill_mask):
        out_g[spill_mask] = np.minimum(out_g[spill_mask], max_rb[spill_mask] * 0.96 + 4.0)

    # Color-bleed solid interior color into semi-transparent edge pixels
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


def extract_pair(rgba: np.ndarray) -> Tuple[np.ndarray, np.ndarray]:
    """Extract the 2 largest connected components (left, right), preserving interior holes."""
    mask = (rgba[:, :, 3] > 20).astype(np.uint8)
    # Only light close (3px) so we NEVER seal ear holes, while grouping any tiny detached stroke
    k_grp = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (3, 3))
    grouped = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k_grp)
    n_cc, labels, stats, centroids = cv2.connectedComponentsWithStats(grouped, connectivity=8)

    comps = []
    for idx in range(1, n_cc):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        if area < 500:
            continue
        x = int(stats[idx, cv2.CC_STAT_LEFT])
        y = int(stats[idx, cv2.CC_STAT_TOP])
        bw = int(stats[idx, cv2.CC_STAT_WIDTH])
        bh = int(stats[idx, cv2.CC_STAT_HEIGHT])
        cx = float(centroids[idx][0])
        comps.append((area, idx, (x, y, bw, bh), cx))

    comps.sort(key=lambda c: c[0], reverse=True)
    if len(comps) < 2:
        raise RuntimeError(f"Expected 2 components, found {len(comps)}")
    top2 = sorted(comps[:2], key=lambda c: c[3])  # sort left -> right by cx

    out_crops = []
    for _area, idx, (x, y, bw, bh), _cx in top2:
        crop = rgba[y:y + bh, x:x + bw].copy()
        comp_mask = (labels[y:y + bh, x:x + bw] == idx)
        # Keep only pixels belonging to this component AND preserve original alpha (so interior holes stay 0!)
        crop[~comp_mask, 3] = 0
        ys, xs = np.where(crop[:, :, 3] > 0)
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        out_crops.append(crop[y0:y1, x0:x1])
    return out_crops[0], out_crops[1]


def count_interior_holes(rgba: np.ndarray) -> int:
    """Count enclosed transparent holes inside an accessory alpha mask."""
    bg = (rgba[:, :, 3] < 20).astype(np.uint8)
    h, w = bg.shape
    padded = np.ones((h + 2, w + 2), dtype=np.uint8)
    padded[1:h + 1, 1:w + 1] = bg
    n_cc, labels, stats, _ = cv2.connectedComponentsWithStats(padded, connectivity=4)
    ext_label = labels[0, 0]
    holes = 0
    for i in range(1, n_cc):
        if i == ext_label:
            continue
        if int(stats[i, cv2.CC_STAT_AREA]) >= 80:
            holes += 1
    return holes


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


def save_qa_sheet(items: List[Tuple[str, Image.Image, float, int]], out_path: pathlib.Path) -> None:
    cell_w, cell_h = 285, 290
    cols = 5
    rows = 4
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

    draw.text((20, 14), "Cozy Pajama v2 Accessories QA (Top 2 rows: Light Checker | Bottom 2 rows: Dark Checker)", fill=(55, 42, 62), font=title_font)

    light_bg = make_checker(cell_w - 16, cell_h - 46, (242, 242, 242), (222, 222, 222))
    dark_bg = make_checker(cell_w - 16, cell_h - 46, (38, 34, 58), (54, 48, 78))

    for theme_i, bg_tile in enumerate([light_bg, dark_bg]):
        for idx, (name, im, kb, holes) in enumerate(items):
            r = theme_i * 2 + (idx // 5)
            c = idx % 5
            x0 = 20 + c * cell_w
            y0 = 56 + r * cell_h
            canvas.paste(bg_tile, (x0 + 8, y0 + 6))
            px = x0 + 8 + (bg_tile.width - im.width) // 2
            py = y0 + 6 + (bg_tile.height - im.height) // 2
            canvas.paste(im, (px, py), im)
            hole_tag = f" h={holes}" if holes > 0 else ""
            label = f"{name} ({im.width}x{im.height}, {kb:.1f}KB{hole_tag})"
            draw.text((x0 + 10, y0 + cell_h - 32), label, fill=(55, 42, 62), font=font)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    root = pathlib.Path(__file__).resolve().parent.parent
    src_dir = root / "raw_assets" / "accessories_src" / "cozy_pajama"
    out_dir = root / "assets" / "accessories" / "cozy_pajama"
    out_dir.mkdir(parents=True, exist_ok=True)

    pil_items: List[Tuple[str, Image.Image, int]] = []
    for fname, left_name, right_name in PAIR_SPECS:
        p = src_dir / fname
        if not p.exists():
            raise FileNotFoundError(f"Missing source file: {p}")
        pil_src = Image.open(p).convert("RGB")
        bgr = cv2.cvtColor(np.array(pil_src), cv2.COLOR_RGB2BGR)
        rgba = chroma_key_sheet(bgr)
        left_crop, right_crop = extract_pair(rgba)

        for name, crop in ((left_name, left_crop), (right_name, right_crop)):
            holes = count_interior_holes(crop)
            max_dim = MAX_DIM_OVERRIDE.get(name, 210)
            im = resize_with_pad(crop, max_dim=max_dim, pad=4)
            pil_items.append((name, im, holes))

    # Try lossless first; keep if total <= 350 KB, else quality=94, alpha_quality=100
    total_lossless_kb = 0.0
    for name, im, _holes in pil_items:
        out_p = out_dir / f"{name}.webp"
        im.save(out_p, format="WEBP", lossless=True, method=6)
        total_lossless_kb += out_p.stat().st_size / 1024.0

    used_mode = "lossless"
    if total_lossless_kb > 350.0:
        used_mode = "q=94, alpha_q=100"
        for name, im, _holes in pil_items:
            out_p = out_dir / f"{name}.webp"
            im.save(out_p, format="WEBP", quality=94, alpha_quality=100, method=6)

    qa_items: List[Tuple[str, Image.Image, float, int]] = []
    total_kb = 0.0
    print(f"Exported 10 cozy_pajama accessories ({used_mode}) -> {out_dir}")
    print(f"{'File':<28} | {'Size':<9} | {'KB':>7} | {'Holes':>5}")
    print("-" * 58)
    for name, im, holes in pil_items:
        out_p = out_dir / f"{name}.webp"
        kb = out_p.stat().st_size / 1024.0
        total_kb += kb
        qa_items.append((name, im, kb, holes))
        print(f"{name + '.webp':<28} | {im.width}x{im.height:<5d} | {kb:>6.1f} | {holes:>5d}")
    print("-" * 58)
    print(f"{'TOTAL':<40} | {total_kb:>6.1f} KB")

    for name, _im, _kb, holes in qa_items:
        if name == "orange_teal_scarf" and holes > 0:
            print("\n[NOTE] orange_teal_scarf STILL HAS its closed back loop (1 interior transparent hole detected). Kept intact for your visual review.")

    qa_path = root / "raw_assets" / "anim_qa" / "cozy_pajama_acc_qa.png"
    save_qa_sheet(qa_items, qa_path)
    print(f"QA preview saved: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
