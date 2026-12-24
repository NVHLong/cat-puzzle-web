import argparse
import pathlib
import sys
from typing import List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

EXPECTED_NAMES = [
    # Top row (left -> right)
    "cream_nightcap",
    "calico_sleep_mask",
    "white_star_crown",
    "black_moon_headband",
    "orange_nightcap_left",
    # Bottom row (left -> right)
    "cream_moon_bow",
    "calico_star_bow",
    "white_cloud_blanket",
    "black_star_bowtie",
    "orange_cloud_bow",
]


def find_source_image(root: pathlib.Path, explicit: str | None) -> pathlib.Path:
    if explicit:
        p = pathlib.Path(explicit)
        if not p.is_absolute():
            p = root / p
        if p.exists():
            return p
        raise FileNotFoundError(f"Source image not found: {p}")

    direct = root / "raw_assets" / "accessories_src" / "starry_pajama_sheet.png"
    if direct.exists():
        return direct

    folder = root / "raw_assets" / "accessories_src" / "starry_pajama_sheet"
    if folder.is_dir():
        imgs = sorted(
            [p for p in folder.iterdir() if p.suffix.lower() in (".png", ".webp", ".jpg", ".jpeg")],
            key=lambda p: p.stat().st_mtime,
            reverse=True,
        )
        if imgs:
            return imgs[0]
    raise FileNotFoundError("Could not find starry_pajama_sheet image under raw_assets/accessories_src/")


def chroma_key_sheet(bgr: np.ndarray) -> np.ndarray:
    """Chroma-key #00FF00 with soft anti-aliased alpha edge and rim-only 2px despill."""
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

    # Strict pure-green background mask (preserves pastel mint star tip on orange_nightcap_left!)
    is_green = (g_dom > 28.0) & (H >= 38) & (H <= 84) & (S >= 50) & (V >= 45)
    fg = (~is_green).astype(np.uint8)

    # Clear bottom-right watermark ROI safely
    wx0, wy0 = int(w * 0.87), int(h * 0.76)
    fg[wy0:h, wx0:w] = 0

    k3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg, k3, iterations=1)
    rim = (fg == 1) & (eroded1 == 0)

    alpha_f = fg.astype(np.float32) * 255.0
    if np.any(rim):
        rim_a = np.clip((30.0 - g_dom) / 30.0, 0.0, 1.0) * 255.0
        alpha_f[rim] = rim_a[rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.65, sigmaY=0.65)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 16.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Green despill STRICTLY restricted to 2px outer rim (never touches solid interior alpha==255!)
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 6.0) & (H >= 35) & (H <= 90)
    if np.any(spill_mask):
        out_g[spill_mask] = np.minimum(out_g[spill_mask], max_rb[spill_mask] * 0.96 + 4.0)

    # Color-bleed solid interior color into semi-transparent edge pixels for clean linear filtering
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


def extract_10_components(rgba: np.ndarray) -> List[Tuple[np.ndarray, Tuple[int, int, int, int], float, float]]:
    """Extract 10 accessory components, grouped top/bottom row and sorted left->right."""
    mask = (rgba[:, :, 3] > 20).astype(np.uint8)
    # Small morphological close (5px) only for grouping nearby detached parts of same accessory if any
    k_grp = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    grouped = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k_grp)
    n_cc, labels, stats, centroids = cv2.connectedComponentsWithStats(grouped, connectivity=8)

    comps = []
    for idx in range(1, n_cc):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        if area < 400:
            continue
        x = int(stats[idx, cv2.CC_STAT_LEFT])
        y = int(stats[idx, cv2.CC_STAT_TOP])
        bw = int(stats[idx, cv2.CC_STAT_WIDTH])
        bh = int(stats[idx, cv2.CC_STAT_HEIGHT])
        cx, cy = float(centroids[idx][0]), float(centroids[idx][1])
        comps.append((area, idx, (x, y, bw, bh), cx, cy))

    # Keep top 10 by area
    comps.sort(key=lambda c: c[0], reverse=True)
    if len(comps) < 10:
        raise RuntimeError(f"Expected 10 accessories, found only {len(comps)}")
    comps = comps[:10]

    # Split into top 5 and bottom 5 by cy
    comps.sort(key=lambda c: c[4])
    top_row = sorted(comps[:5], key=lambda c: c[3])
    bot_row = sorted(comps[5:], key=lambda c: c[3])
    ordered = top_row + bot_row

    results = []
    for _area, idx, (x, y, bw, bh), cx, cy in ordered:
        crop = rgba[y:y + bh, x:x + bw].copy()
        comp_mask = (labels[y:y + bh, x:x + bw] == idx)
        crop[~comp_mask, 3] = 0
        # Tight auto-crop on actual non-zero alpha
        ys, xs = np.where(crop[:, :, 3] > 0)
        y0, y1 = int(ys.min()), int(ys.max()) + 1
        x0, x1 = int(xs.min()), int(xs.max()) + 1
        tight = crop[y0:y1, x0:x1]
        results.append((tight, (x + x0, y + y0, x1 - x0, y1 - y0), cx, cy))
    return results


def resize_with_pad(rgba: np.ndarray, max_dim: int, pad: int) -> Image.Image:
    h, w = rgba.shape[:2]
    inner_max = max(16, max_dim - pad * 2)
    scale = min(1.0, inner_max / float(max(w, h)))
    nw = max(1, int(round(w * scale)))
    nh = max(1, int(round(h * scale)))
    if scale < 1.0:
        resized = cv2.resize(rgba, (nw, nh), interpolation=cv2.INTER_AREA)
    else:
        resized = rgba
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


def save_qa_sheet(items: List[Tuple[str, Image.Image, float]], out_path: pathlib.Path) -> None:
    cell_w, cell_h = 250, 260
    cols = 5
    rows = 4  # 2 rows on light checker + 2 rows on dark checker
    W = cols * cell_w + 40
    H = rows * cell_h + 90
    canvas = Image.new("RGB", (W, H), (245, 240, 234))
    draw = ImageDraw.Draw(canvas)
    try:
        font = ImageFont.truetype("arial.ttf", 14)
        title_font = ImageFont.truetype("arial.ttf", 18)
    except Exception:
        font = ImageFont.load_default()
        title_font = font

    draw.text((20, 14), "Starry Pajama Accessories QA (Top 2 rows: Light Checker | Bottom 2 rows: Dark Checker)", fill=(55, 42, 62), font=title_font)

    light_bg = make_checker(cell_w - 16, cell_h - 46, (242, 242, 242), (222, 222, 222))
    dark_bg = make_checker(cell_w - 16, cell_h - 46, (38, 34, 58), (54, 48, 78))

    for theme_i, bg_tile in enumerate([light_bg, dark_bg]):
        for idx, (name, im, kb) in enumerate(items):
            r = theme_i * 2 + (idx // 5)
            c = idx % 5
            x0 = 20 + c * cell_w
            y0 = 56 + r * cell_h
            canvas.paste(bg_tile, (x0 + 8, y0 + 6))
            px = x0 + 8 + (bg_tile.width - im.width) // 2
            py = y0 + 6 + (bg_tile.height - im.height) // 2
            canvas.paste(im, (px, py), im)
            label = f"{name}.webp ({im.width}x{im.height}, {kb:.1f}KB)"
            draw.text((x0 + 10, y0 + cell_h - 32), label, fill=(55, 42, 62), font=font)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    parser = argparse.ArgumentParser(description="Slice 5x2 green-screen accessory sheet into clean WebP sprites.")
    parser.add_argument("--input", type=str, default=None, help="Path to source sheet PNG")
    parser.add_argument("--max-dim", type=int, default=200, help="Max width/height in pixels (default 200)")
    parser.add_argument("--pad", type=int, default=4, help="Transparent padding per side in pixels (default 4)")
    args = parser.parse_args()

    root = pathlib.Path(__file__).resolve().parent.parent
    src_path = find_source_image(root, args.input)
    print(f"Source sheet: {src_path}")

    # Open via Pillow to safely handle Unicode filenames on Windows
    pil_src = Image.open(src_path).convert("RGB")
    bgr = cv2.cvtColor(np.array(pil_src), cv2.COLOR_RGB2BGR)
    rgba = chroma_key_sheet(bgr)
    comps = extract_10_components(rgba)

    out_dir = root / "assets" / "accessories" / "starry_pajama"
    out_dir.mkdir(parents=True, exist_ok=True)

    pil_items: List[Tuple[str, Image.Image]] = []
    for name, (tight, _bbox, _cx, _cy) in zip(EXPECTED_NAMES, comps):
        pil_items.append((name, resize_with_pad(tight, args.max_dim, args.pad)))

    # Try lossless first; if total <= 200 KB keep lossless, else use quality=94, alpha_quality=100
    total_lossless_kb = 0.0
    for name, im in pil_items:
        out_p = out_dir / f"{name}.webp"
        im.save(out_p, format="WEBP", lossless=True, method=6)
        total_lossless_kb += out_p.stat().st_size / 1024.0

    used_mode = "lossless"
    if total_lossless_kb > 200.0:
        used_mode = "q=94, alpha_q=100"
        for name, im in pil_items:
            out_p = out_dir / f"{name}.webp"
            im.save(out_p, format="WEBP", quality=94, alpha_quality=100, method=6)

    qa_items: List[Tuple[str, Image.Image, float]] = []
    total_kb = 0.0
    print(f"\nExported 10 accessories ({used_mode}) -> {out_dir}")
    print(f"{'File':<28} | {'Size':<9} | {'KB':>7}")
    print("-" * 50)
    for name, im in pil_items:
        out_p = out_dir / f"{name}.webp"
        kb = out_p.stat().st_size / 1024.0
        total_kb += kb
        qa_items.append((name, im, kb))
        print(f"{name + '.webp':<28} | {im.width}x{im.height:<5d} | {kb:>6.1f}")
    print("-" * 50)
    print(f"{'TOTAL':<40} | {total_kb:>6.1f} KB")

    qa_path = root / "raw_assets" / "anim_qa" / "starry_pajama_acc_qa.png"
    save_qa_sheet(qa_items, qa_path)
    print(f"\nQA preview saved: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
