#!/usr/bin/env python3
"""Despill green fringe on Calico (calico_1x2) and Orange (orange_l3) gameplay sheets.

Reuses the Phase 2/5 despill method proven on Midnight (white_1x3):
- Backs up untouched original WebP sheets to raw_assets/backup_calico_orange/.
- Works on unpremultiplied RGBA per frame (33 frames per cat across idle/to_sleep/to_react).
- Protects interior core (eroded 2 px from A >= 128) and preserves alpha 100% (alpha_diff_px = 0).
- Pulls excess green in the outer fringe band toward the nearest clean solid border pixel
  along the surface normal, keeping outline warmth (#5C403B) and whisker details intact.
- Saves lossless WebP to prevent YUV 4:2:0 subsampling from re-introducing green fringe.
- Re-measures green fringe AFTER WebP re-encoding and writes QA image + CSV under
  docs/visual/phase5_anti/.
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
BACKUP_ROOT = ROOT / "raw_assets" / "backup_calico_orange"
QA_DIR = ROOT / "docs" / "visual" / "phase5_anti"

TARGETS = [
    ("calico_1x2", ROOT / "assets" / "cats" / "1x2" / "calico_1x2", {("to_sleep", 5), ("to_react", 1)}),
    ("orange_l3", ROOT / "assets" / "cats" / "L-3" / "orange_l3", {("to_sleep", 2), ("to_react", 7)}),
]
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
    r = out[:, :, 0].astype(np.float32)
    g = out[:, :, 1].astype(np.float32)
    b = out[:, :, 2].astype(np.float32)
    a = out[:, :, 3]

    opaque = (a >= 128).astype(np.uint8)
    k_erode = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (5, 5))
    core = cv2.erode(opaque, k_erode, iterations=1)

    k_erode3 = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (7, 7))
    deep_core = cv2.erode(opaque, k_erode3, iterations=1)
    work_band = (a > 0) & (deep_core == 0)

    max_rb = np.maximum(r, b)
    clean_ref = (a >= 220) & (core > 0) & ((g - max_rb) <= 2.0)
    if int(np.count_nonzero(clean_ref)) < 10:
        clean_ref = (a >= 200) & ((g - max_rb) <= 4.0)

    inv_ref = (~clean_ref).astype(np.uint8)
    _dist, labels = cv2.distanceTransformWithLabels(
        inv_ref, cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL
    )
    ref_ys, ref_xs = np.where(clean_ref)
    label_idx = np.clip(labels - 1, 0, len(ref_ys) - 1)
    ny = ref_ys[label_idx]
    nx = ref_xs[label_idx]

    ref_r = r[ny, nx]
    ref_g = g[ny, nx]
    ref_b = b[ny, nx]

    spill_raw = g - max_rb
    target = work_band & (spill_raw > 1.0)

    if np.any(target):
        t_weight = np.clip((spill_raw - 1.0) / 7.0, 0.0, 1.0)
        alpha_factor = np.clip((245.0 - a.astype(np.float32)) / 120.0, 0.0, 1.0)
        blend = np.clip(np.maximum(t_weight * 0.92, alpha_factor * 0.95), 0.0, 1.0)

        cand_r = r * (1.0 - blend) + ref_r * blend
        cand_g = g * (1.0 - blend) + ref_g * blend
        cand_b = b * (1.0 - blend) + ref_b * blend
        cand_g = np.minimum(cand_g, np.maximum(cand_r, cand_b) - 1.0)

        luma_orig = 0.299 * r + 0.587 * g + 0.114 * b
        luma_new = 0.299 * cand_r + 0.587 * cand_g + 0.114 * cand_b
        keep_luma = np.clip((a.astype(np.float32) - 180.0) / 75.0, 0.0, 1.0) * 0.35
        scale = np.where(
            luma_new > 1.0,
            (luma_orig * keep_luma + luma_new * (1.0 - keep_luma)) / luma_new,
            1.0,
        )
        scale = np.clip(scale, 0.75, 1.15)

        out_r = np.clip(cand_r * scale, 0.0, 255.0)
        out_g = np.clip(cand_g * scale, 0.0, 255.0)
        out_b = np.clip(cand_b * scale, 0.0, 255.0)
        out_g = np.minimum(out_g, np.maximum(out_r, out_b))

        out[:, :, 0] = np.where(target, np.round(out_r), out[:, :, 0]).astype(np.uint8)
        out[:, :, 1] = np.where(target, np.round(out_g), out[:, :, 1]).astype(np.uint8)
        out[:, :, 2] = np.where(target, np.round(out_b), out[:, :, 2]).astype(np.uint8)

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
    hdr_h = 54
    col_1x_w = 290
    col_6x_w = 240
    row_heights = [max(250, s["before_rgba"].shape[0] * 2 + 16) for s in samples]
    total_w = pad + 135 + (col_1x_w + pad) * 2 + (col_6x_w + pad) * 2
    total_h = hdr_h + sum(row_heights) + pad * (len(samples) + 1)

    canvas = Image.new("RGB", (total_w, total_h), (28, 22, 40))
    draw = ImageDraw.Draw(canvas)
    try:
        ft = ImageFont.truetype("arial.ttf", 19)
        fl = ImageFont.truetype("arial.ttf", 14)
        fs = ImageFont.truetype("arial.ttf", 12)
    except Exception:
        ft = fl = fs = ImageFont.load_default()

    draw.text(
        (pad, 14),
        "Calico (calico_1x2) & Orange (orange_l3) Despill QA  |  Top: BEFORE  /  Bottom: AFTER  |  #FFF8EA & #241E33 (1x & 6x)",
        fill=(255, 246, 232),
        font=ft,
    )

    y0 = hdr_h
    for s, rh in zip(samples, row_heights):
        draw.text(
            (pad, y0 + 16),
            f"{s['cat_id']}\n{s['clip']} F{s['frame']:02d}\n\nBefore:\n{s['before_px']} px\n({s['before_pk']:.1f})\n\nAfter:\n{s['after_px']} px\n({s['after_pk']:.1f})",
            fill=(242, 234, 248),
            font=fl,
        )

        ys, xs = np.where(s["before_mask"])
        fh, fw = s["before_rgba"].shape[:2]
        if len(ys) > 0:
            r0 = s["before_rgba"][:, :, 0].astype(np.float32)
            g0 = s["before_rgba"][:, :, 1].astype(np.float32)
            b0 = s["before_rgba"][:, :, 2].astype(np.float32)
            a0 = s["before_rgba"][:, :, 3].astype(np.float32)
            ge = (g0 - np.maximum(r0, b0)) * (a0 / 255.0)
            best_i = int(np.argmax(ge[ys, xs]))
            cy, cx = int(ys[best_i]), int(xs[best_i])
        else:
            cy, cx = fh // 2, fw // 2

        crop_w, crop_h = 40, 20
        x1 = max(0, min(fw - crop_w, cx - crop_w // 2))
        y1 = max(0, min(fh - crop_h, cy - crop_h // 2))

        x_cur = pad + 135
        for bg_hex, bg_lbl in [("#FFF8EA", "Light"), ("#241E33", "Dark")]:
            b_img = composite_on_bg(s["before_rgba"], bg_hex)
            a_img = composite_on_bg(s["after_rgba"], bg_hex)
            bd = ImageDraw.Draw(b_img)
            bd.rectangle([x1, y1, x1 + crop_w - 1, y1 + crop_h - 1], outline=(235, 85, 110), width=1)
            # Fit cleanly in col_1x_w if wider than 290
            disp_w = min(fw, col_1x_w)
            disp_h = int(round(fh * (disp_w / fw)))
            if disp_w != fw:
                b_disp = b_img.resize((disp_w, disp_h), Image.Resampling.LANCZOS)
                a_disp = a_img.resize((disp_w, disp_h), Image.Resampling.LANCZOS)
            else:
                b_disp, a_disp = b_img, a_img
            canvas.paste(b_disp, (x_cur, y0))
            canvas.paste(a_disp, (x_cur, y0 + disp_h + 6))
            draw.text((x_cur + 4, y0 + 2), f"BEFORE ({bg_lbl})", fill=(180, 50, 70) if bg_hex == "#FFF8EA" else (255, 180, 190), font=fs)
            draw.text((x_cur + 4, y0 + disp_h + 8), f"AFTER ({bg_lbl})", fill=(40, 120, 70) if bg_hex == "#FFF8EA" else (150, 240, 180), font=fs)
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

        y0 += rh + pad

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    QA_DIR.mkdir(parents=True, exist_ok=True)
    all_rows = []
    qa_samples = []

    for cat_id, cat_dir, highlight_keys in TARGETS:
        bak_dir = BACKUP_ROOT / cat_id
        bak_dir.mkdir(parents=True, exist_ok=True)
        cat_rows = []
        print(f"\n=== Processing {cat_id} ===")

        for clip in CLIPS:
            src = cat_dir / f"{clip}_sheet.webp"
            bak = bak_dir / f"{clip}_sheet.webp"
            if not bak.exists():
                shutil.copy2(src, bak)
                print(f"[BACKUP] {cat_id}/{src.name} -> {bak}")

            meta = json.loads((cat_dir / f"{clip}_meta.json").read_text(encoding="utf-8"))
            cols = int(meta["cols"])
            frame_count = int(meta["frame_count"])
            fw = int(meta["frame_w"])
            fh = int(meta["frame_h"])

            before_sheet = np.array(Image.open(bak).convert("RGBA"))
            after_sheet = before_sheet.copy()

            for f_idx in range(frame_count):
                c = f_idx % cols
                r = f_idx // cols
                y0, y1 = r * fh, (r + 1) * fh
                x0, x1 = c * fw, (c + 1) * fw
                after_sheet[y0:y1, x0:x1] = despill_frame(before_sheet[y0:y1, x0:x1])

            out_im = Image.fromarray(after_sheet, mode="RGBA")
            out_im.save(src, format="WEBP", lossless=True, quality=100, method=6)

            reloaded = np.array(Image.open(src).convert("RGBA"))
            alpha_diff = int(np.count_nonzero(before_sheet[:, :, 3] != reloaded[:, :, 3]))
            print(
                f"[{cat_id}/{clip}] {bak.stat().st_size/1024:.1f} KB -> {src.stat().st_size/1024:.1f} KB | alpha_diff_px={alpha_diff}"
            )

            for f_idx in range(frame_count):
                c = f_idx % cols
                r = f_idx // cols
                y0, y1 = r * fh, (r + 1) * fh
                x0, x1 = c * fw, (c + 1) * fw
                b_fr = before_sheet[y0:y1, x0:x1]
                a_fr = reloaded[y0:y1, x0:x1]
                b_cnt, b_pk, b_mask = measure_frame_fringe(b_fr)
                a_cnt, a_pk, _ = measure_frame_fringe(a_fr)
                row = {
                    "id": cat_id,
                    "clip": clip,
                    "frame": f_idx,
                    "before_px": b_cnt,
                    "before_peak": round(b_pk, 1),
                    "after_px": a_cnt,
                    "after_peak": round(a_pk, 1),
                }
                cat_rows.append(row)
                all_rows.append(row)
                if (clip, f_idx) in highlight_keys:
                    qa_samples.append(
                        {
                            "cat_id": cat_id,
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

        bc = [r["before_px"] for r in cat_rows]
        ac = [r["after_px"] for r in cat_rows]
        mb, ma = statistics.median(bc), statistics.median(ac)
        tb, ta = sum(bc), sum(ac)
        red_m = (1.0 - ma / mb) * 100.0 if mb > 0 else 100.0
        red_t = (1.0 - ta / tb) * 100.0 if tb > 0 else 100.0
        print(f"SUMMARY {cat_id} (33 frames): median {mb:.1f} -> {ma:.1f} (-{red_m:.2f}%) | peak {max(bc)} -> {max(ac)} | total {tb} -> {ta} (-{red_t:.2f}%)")

    csv_path = QA_DIR / "calico_orange_despill_metrics.csv"
    with csv_path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=["id", "clip", "frame", "before_px", "before_peak", "after_px", "after_peak"])
        w.writeheader()
        w.writerows(all_rows)

    qa_path = QA_DIR / "calico_orange_despill_qa.png"
    make_qa_sheet(qa_samples, qa_path)
    print(f"\nSaved QA image: {qa_path}")
    print(f"Saved metrics:  {csv_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
