#!/usr/bin/env python3
"""Despill green fringe on Midnight (white_1x3) gameplay sprite sheets.

Follows docs/CHARACTER_VISUAL_STANDARD.md (Despill · ưu tiên Midnight):
- Backs up original sheets to raw_assets/backup_white_1x3/ before overwriting.
- Works on unpremultiplied RGBA per frame (33 frames across idle/to_sleep/to_react).
- Protects interior core (eroded 2 px from A >= 128), cyan eyes, highlights, and alpha.
- Pulls excess green in the outer fringe band toward the nearest clean solid border
  color along the surface normal while preserving luminance and alpha 100%.
- Re-measures green fringe AFTER WebP re-encoding and writes QA images + report
  under docs/visual/phase5_anti/.
"""

from __future__ import annotations

import csv
import json
import shutil
import statistics
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
CAT_DIR = ROOT / "assets" / "cats" / "1x3" / "white_1x3"
BACKUP_DIR = ROOT / "raw_assets" / "backup_white_1x3"
QA_DIR = ROOT / "docs" / "visual" / "phase5_anti"

CLIPS = ["idle", "to_sleep", "to_react"]


def measure_frame_fringe(rgba: np.ndarray) -> tuple[int, float, np.ndarray]:
    """Measure green fringe on a single RGBA frame using the Phase 2 audit formula."""
    r = rgba[:, :, 0].astype(np.float32)
    g = rgba[:, :, 1].astype(np.float32)
    b = rgba[:, :, 2].astype(np.float32)
    a = rgba[:, :, 3].astype(np.float32)

    opaque = (rgba[:, :, 3] >= 128).astype(np.uint8)
    kernel = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    core = cv2.erode(opaque, kernel, iterations=1)
    edge_band = (rgba[:, :, 3] > 0) & (core == 0)

    green_excess = (g - np.maximum(r, b)) * (a / 255.0)
    fringe_mask = edge_band & (green_excess >= 12.0)

    count = int(np.count_nonzero(fringe_mask))
    peak = float(green_excess[edge_band].max()) if np.any(edge_band) else 0.0
    return count, peak, fringe_mask


def despill_frame(rgba: np.ndarray) -> np.ndarray:
    """Remove green chroma-key fringe in the outer edge band without altering alpha or core."""
    out = rgba.copy()
    h, w = out.shape[:2]

    r = out[:, :, 0].astype(np.float32)
    g = out[:, :, 1].astype(np.float32)
    b = out[:, :, 2].astype(np.float32)
    a = out[:, :, 3]

    # Outer edge band: A > 0 and outside core (A >= 128 eroded by 2 px)
    opaque = (a >= 128).astype(np.uint8)
    k_erode = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    core = cv2.erode(opaque, k_erode, iterations=1)
    edge_band = (a > 0) & (core == 0)

    # Slightly wider soft band (3 px from outside) to catch faint green tint right next to border
    k_erode3 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    deep_core = cv2.erode(opaque, k_erode3, iterations=1)
    work_band = (a > 0) & (deep_core == 0)

    # Clean reference border pixels: solid (A >= 220), inside core, non-green, not cyan eye
    # Midnight's cyan eye has high B & G (B > 130, G > 130); outline/fur is dark indigo/plum.
    max_rb = np.maximum(r, b)
    is_cyan_eye = (b > 115.0) & (g > 115.0) & ((b + g) - 2.0 * r > 90.0)
    clean_ref = (a >= 220) & (core > 0) & ((g - max_rb) <= 2.0) & (~is_cyan_eye)

    # Fallback if a frame has very few clean_ref pixels
    if int(np.count_nonzero(clean_ref)) < 10:
        clean_ref = (a >= 200) & ((g - max_rb) <= 4.0) & (~is_cyan_eye)

    # Nearest clean border pixel along surface normal via distance transform with labels
    inv_ref = (~clean_ref).astype(np.uint8)
    _dist, labels = cv2.distanceTransformWithLabels(
        inv_ref, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL
    )
    ref_ys, ref_xs = np.where(clean_ref)
    # OpenCV 1-based labels map in row-major order of zero pixels (clean_ref == True)
    label_idx = np.clip(labels - 1, 0, len(ref_ys) - 1)
    ny = ref_ys[label_idx]
    nx = ref_xs[label_idx]

    ref_r = r[ny, nx]
    ref_g = g[ny, nx]
    ref_b = b[ny, nx]

    # Pixels in work_band that have any green spill (G > max(R, B) + 1)
    spill_raw = g - max_rb
    target = work_band & (spill_raw > 1.0) & (~is_cyan_eye)

    if np.any(target):
        # Strength ramps smoothly from 0 at spill=1 to 1.0 at spill>=8
        t_weight = np.clip((spill_raw - 1.0) / 7.0, 0.0, 1.0)
        # In semi-transparent outer fringe (A < 235), pull strongly toward nearest clean outline color
        alpha_factor = np.clip((245.0 - a.astype(np.float32)) / 120.0, 0.0, 1.0)
        blend = np.clip(np.maximum(t_weight * 0.92, alpha_factor * 0.95), 0.0, 1.0)

        # Target color: blend toward nearest solid outline while preserving original luminance
        cand_r = r * (1.0 - blend) + ref_r * blend
        cand_g = g * (1.0 - blend) + ref_g * blend
        cand_b = b * (1.0 - blend) + ref_b * blend

        # Hard clamp green so G never exceeds max(R, B) on despilled edge pixels
        cand_g = np.minimum(cand_g, np.maximum(cand_r, cand_b) - 1.0)

        # Preserve approximate perceived luma on opaque edge pixels (A >= 200) so border stays crisp
        luma_orig = 0.299 * r + 0.587 * g + 0.114 * b
        luma_new = 0.299 * cand_r + 0.587 * cand_g + 0.114 * cand_b
        # For semi-transparent pixels, green spill artificially inflated luma -> trust ref outline luma
        keep_luma = np.clip((a.astype(np.float32) - 180.0) / 75.0, 0.0, 1.0) * 0.35
        scale = np.where(luma_new > 1.0, (luma_orig * keep_luma + luma_new * (1.0 - keep_luma)) / luma_new, 1.0)
        scale = np.clip(scale, 0.75, 1.15)

        out_r = np.clip(cand_r * scale, 0.0, 255.0)
        out_g = np.clip(cand_g * scale, 0.0, 255.0)
        out_b = np.clip(cand_b * scale, 0.0, 255.0)
        # Final guarantee: no residual green excess in edge band
        out_g = np.minimum(out_g, np.maximum(out_r, out_b))

        out[:, :, 0] = np.where(target, np.round(out_r), out[:, :, 0]).astype(np.uint8)
        out[:, :, 1] = np.where(target, np.round(out_g), out[:, :, 1]).astype(np.uint8)
        out[:, :, 2] = np.where(target, np.round(out_b), out[:, :, 2]).astype(np.uint8)

    # Alpha is NEVER modified (preserves silhouette & whiskers 100%)
    return out


def composite_on_bg(rgba: np.ndarray, bg_hex: str) -> Image.Image:
    h, w = rgba.shape[:2]
    bg_rgb = tuple(int(bg_hex.lstrip("#")[i : i + 2], 16) for i in (0, 2, 4))
    bg = Image.new("RGBA", (w, h), bg_rgb + (255,))
    fg = Image.fromarray(rgba, mode="RGBA")
    bg.alpha_composite(fg)
    return bg.convert("RGB")


def make_qa_sheet(samples: list[dict], out_path: Path) -> None:
    """Create a 1x + 6x before/after comparison on #FFF8EA (light) and #241E33 (dark)."""
    pad = 16
    hdr_h = 56
    row_h = 260
    col_1x_w = 390
    col_6x_w = 240
    total_w = pad + 120 + (col_1x_w + pad) * 2 + (col_6x_w + pad) * 2
    total_h = hdr_h + len(samples) * (row_h + pad) + pad

    canvas = Image.new("RGB", (total_w, total_h), (28, 22, 40))
    draw = ImageDraw.Draw(canvas)
    try:
        ft = ImageFont.truetype("arial.ttf", 20)
        fl = ImageFont.truetype("arial.ttf", 14)
        fs = ImageFont.truetype("arial.ttf", 12)
    except Exception:
        ft = fl = fs = ImageFont.load_default()

    draw.text(
        (pad, 14),
        "Midnight (white_1x3) Despill QA  |  Top: BEFORE (source)  /  Bottom: AFTER (despilled WebP)  |  #FFF8EA & #241E33 at 1x and 6x",
        fill=(255, 246, 232),
        font=ft,
    )

    for idx, s in enumerate(samples):
        y0 = hdr_h + idx * (row_h + pad)
        draw.text(
            (pad, y0 + 18),
            f"{s['clip']}\nF{s['frame']:02d}\n\nBefore:\n{s['before_px']} px\n({s['before_pk']:.1f})\n\nAfter:\n{s['after_px']} px\n({s['after_pk']:.1f})",
            fill=(242, 234, 248),
            font=fl,
        )

        # Find densest fringe crop box (40x20) on BEFORE frame for 6x zoom
        ys, xs = np.where(s["before_mask"])
        fh, fw = s["before_rgba"].shape[:2]
        if len(ys) > 0:
            # Pick the actual pixel on the fringe with highest green excess (not centroid in middle of body)
            r0 = s["before_rgba"][:, :, 0].astype(np.float32)
            g0 = s["before_rgba"][:, :, 1].astype(np.float32)
            b0 = s["before_rgba"][:, :, 2].astype(np.float32)
            a0 = s["before_rgba"][:, :, 3].astype(np.float32)
            ge = (g0 - np.maximum(r0, b0)) * (a0 / 255.0)
            best_i = int(np.argmax(ge[ys, xs]))
            cy = int(ys[best_i])
            cx = int(xs[best_i])
        else:
            cy, cx = fh - 22, fw // 3
        crop_w, crop_h = 40, 20
        x1 = max(0, min(fw - crop_w, cx - crop_w // 2))
        y1 = max(0, min(fh - crop_h, cy - crop_h // 2))

        x_cur = pad + 120
        for bg_hex, bg_lbl in [("#FFF8EA", "Light #FFF8EA"), ("#241E33", "Dark #241E33")]:
            b_img = composite_on_bg(s["before_rgba"], bg_hex)
            a_img = composite_on_bg(s["after_rgba"], bg_hex)
            # Mark 6x crop box on 1x before
            bd = ImageDraw.Draw(b_img)
            bd.rectangle([x1, y1, x1 + crop_w - 1, y1 + crop_h - 1], outline=(235, 85, 110), width=1)
            canvas.paste(b_img, (x_cur, y0))
            canvas.paste(a_img, (x_cur, y0 + fh + 6))
            draw.text((x_cur + 4, y0 + 2), f"BEFORE ({bg_lbl})", fill=(180, 50, 70) if bg_hex == "#FFF8EA" else (255, 180, 190), font=fs)
            draw.text((x_cur + 4, y0 + fh + 8), f"AFTER ({bg_lbl})", fill=(40, 120, 70) if bg_hex == "#FFF8EA" else (150, 240, 180), font=fs)
            x_cur += col_1x_w + pad

        for bg_hex, bg_lbl in [("#FFF8EA", "6x Light"), ("#241E33", "6x Dark")]:
            b_crop = composite_on_bg(s["before_rgba"], bg_hex).crop((x1, y1, x1 + crop_w, y1 + crop_h))
            a_crop = composite_on_bg(s["after_rgba"], bg_hex).crop((x1, y1, x1 + crop_w, y1 + crop_h))
            b_zoom = b_crop.resize((crop_w * 6, crop_h * 6), Image.Resampling.NEAREST)
            a_zoom = a_crop.resize((crop_w * 6, crop_h * 6), Image.Resampling.NEAREST)
            canvas.paste(b_zoom, (x_cur, y0))
            canvas.paste(a_zoom, (x_cur, y0 + crop_h * 6 + 10))
            draw.text((x_cur + 4, y0 + 2), f"BEFORE {bg_lbl}", fill=(180, 50, 70) if bg_hex == "#FFF8EA" else (255, 180, 190), font=fs)
            draw.text((x_cur + 4, y0 + crop_h * 6 + 12), f"AFTER {bg_lbl}", fill=(40, 120, 70) if bg_hex == "#FFF8EA" else (150, 240, 180), font=fs)
            x_cur += col_6x_w + pad

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    BACKUP_DIR.mkdir(parents=True, exist_ok=True)
    QA_DIR.mkdir(parents=True, exist_ok=True)

    # 1. Backup original WebP sheets once (keep untouched originals in raw_assets/backup_white_1x3/)
    for clip in CLIPS:
        src = CAT_DIR / f"{clip}_sheet.webp"
        bak = BACKUP_DIR / f"{clip}_sheet.webp"
        if not bak.exists():
            shutil.copy2(src, bak)
            print(f"[BACKUP] {src.name} -> {bak}")

    all_rows = []
    qa_samples = []
    highlight_keys = {("to_sleep", 2), ("idle", 11), ("to_react", 2)}

    for clip in CLIPS:
        meta = json.loads((CAT_DIR / f"{clip}_meta.json").read_text(encoding="utf-8"))
        cols = int(meta["cols"])
        frame_count = int(meta["frame_count"])
        fw = int(meta["frame_w"])
        fh = int(meta["frame_h"])

        bak_path = BACKUP_DIR / f"{clip}_sheet.webp"
        out_path = CAT_DIR / f"{clip}_sheet.webp"

        before_sheet = np.array(Image.open(bak_path).convert("RGBA"))
        after_sheet = before_sheet.copy()

        # Process each frame independently
        for f_idx in range(frame_count):
            c = f_idx % cols
            r = f_idx // cols
            y0, y1 = r * fh, (r + 1) * fh
            x0, x1 = c * fw, (c + 1) * fw
            frame_rgba = before_sheet[y0:y1, x0:x1]
            after_sheet[y0:y1, x0:x1] = despill_frame(frame_rgba)

        # Save lossless WebP or high-quality WebP without YUV green bleed; check size
        out_im = Image.fromarray(after_sheet, mode="RGBA")
        # Lossless WebP avoids YUV 4:2:0 chroma subsampling re-introducing green fringe at dark borders
        out_im.save(out_path, format="WEBP", lossless=True, quality=100, method=6)
        size_kb = out_path.stat().st_size / 1024.0
        bak_kb = bak_path.stat().st_size / 1024.0

        # Re-read encoded WebP from disk to measure real runtime pixels!
        reloaded = np.array(Image.open(out_path).convert("RGBA"))
        alpha_diff = int(np.count_nonzero(before_sheet[:, :, 3] != reloaded[:, :, 3]))

        print(f"[{clip}] {bak_kb:.1f} KB -> {size_kb:.1f} KB | alpha_diff_px={alpha_diff}")

        for f_idx in range(frame_count):
            c = f_idx % cols
            r = f_idx // cols
            y0, y1 = r * fh, (r + 1) * fh
            x0, x1 = c * fw, (c + 1) * fw
            b_fr = before_sheet[y0:y1, x0:x1]
            a_fr = reloaded[y0:y1, x0:x1]
            b_cnt, b_pk, b_mask = measure_frame_fringe(b_fr)
            a_cnt, a_pk, _a_mask = measure_frame_fringe(a_fr)
            all_rows.append(
                {
                    "clip": clip,
                    "frame": f_idx,
                    "before_px": b_cnt,
                    "before_peak": round(b_pk, 1),
                    "after_px": a_cnt,
                    "after_peak": round(a_pk, 1),
                }
            )
            if (clip, f_idx) in highlight_keys:
                qa_samples.append(
                    {
                        "clip": clip,
                        "frame": f_idx,
                        "before_rgba": b_fr,
                        "after_rgba": a_fr,
                        "before_mask": b_mask,
                        "before_px": b_cnt,
                        "before_pk": b_pk,
                        "after_px": a_cnt,
                        "after_pk": a_pk,
                    }
                )

    before_counts = [r["before_px"] for r in all_rows]
    after_counts = [r["after_px"] for r in all_rows]
    med_before = statistics.median(before_counts)
    med_after = statistics.median(after_counts)
    max_before = max(before_counts)
    max_after = max(after_counts)
    tot_before = sum(before_counts)
    tot_after = sum(after_counts)
    med_reduction_pct = (1.0 - med_after / med_before) * 100.0 if med_before > 0 else 100.0
    tot_reduction_pct = (1.0 - tot_after / tot_before) * 100.0 if tot_before > 0 else 100.0

    print("\n=== MIDNIGHT (white_1x3) DESPILL SUMMARY (33 frames, post-WebP) ===")
    print(f"Median green edge px: {med_before:.1f} -> {med_after:.1f}  (reduction: {med_reduction_pct:.2f}%)")
    print(f"Peak   green edge px: {max_before} -> {max_after}")
    print(f"Total  green edge px: {tot_before} -> {tot_after}  (reduction: {tot_reduction_pct:.2f}%)")

    # Write CSV & QA image
    csv_path = QA_DIR / "midnight_despill_metrics.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["clip", "frame", "before_px", "before_peak", "after_px", "after_peak"])
        w.writeheader()
        w.writerows(all_rows)

    qa_img_path = QA_DIR / "midnight_despill_qa.png"
    make_qa_sheet(qa_samples, qa_img_path)
    print(f"Saved QA image: {qa_img_path}")
    print(f"Saved metrics:  {csv_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
