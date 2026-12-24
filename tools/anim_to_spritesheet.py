#!/usr/bin/env python3
"""
Cat Puzzle Web - Video Animation to WebP Sprite Sheet Pipeline (v2: Core-Body Alignment & Body-Anchored Fit)
Converts green-screen (#00FF00) MP4 clips in raw_assets/anim_src/ into WebGL2-safe
WebP sprite sheets + JSON metadata under assets/cats/<shape>/<skin_id>/.

Upgrades in v2:
- Fixes 0/1 mask threshold bug so per-clip multi-scale IoU alignment (scale in [0.60, 1.60])
  accurately normalizes zoomed-in/zoomed-out clips (e.g., cream/to_react & cream/to_sleep).
- Uses stable Core Body Mask (>=70% frame occupancy) for alignment so wagging tails never skew scale.
- Detects & trims single-frame start zoom outliers automatically (or via trim_start_frame in anim_config.json).
- Computes body_rect_in_frame & body_center_in_frame from core body mask so CatPiece.gd scales the
  body to fill the logical grid while allowing tails/paws to naturally overflow into adjacent cells!
- Draws 2px RED body_rect_in_frame + 1px YELLOW logical cell box on QA previews.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw

CAT_SPECS = {
    "cream": {"shape": "1x1", "skin_id": "cream_1x1", "grid": (1, 1)},
    "calico": {"shape": "1x2", "skin_id": "calico_1x2", "grid": (2, 1)},
    "white": {"shape": "1x3", "skin_id": "white_1x3", "grid": (3, 1)},
    "black": {"shape": "2x2", "skin_id": "black_2x2", "grid": (2, 2)},
    "orange_l3": {"shape": "L-3", "skin_id": "orange_l3", "grid": (2, 2)},
}

CLIP_ALIASES = {
    "idle": ["{cat}_idle.mp4"],
    "to_sleep": ["{cat}_to_sleep.mp4", "{cat}_sleep.mp4"],
    "to_react": ["{cat}_to_react.mp4", "{cat}_react.mp4"],
}


def load_config(root: Path) -> dict:
    cfg_path = root / "tools" / "anim_config.json"
    if cfg_path.exists():
        with cfg_path.open("r", encoding="utf-8") as f:
            return json.load(f)
    return {"defaults": {}, "cats": {}}


def discover_sources(root: Path) -> Tuple[Dict[str, Dict[str, Optional[Path]]], Dict[str, List[Path]]]:
    src_root = root / "raw_assets" / "anim_src"
    all_mp4s: List[Path] = []
    if src_root.exists():
        for p in sorted(src_root.rglob("*.mp4")):
            if any(part.lower() == "_discard" for part in p.parts):
                continue
            all_mp4s.append(p)

    by_name = {p.name.lower(): p for p in all_mp4s}
    found: Dict[str, Dict[str, Optional[Path]]] = {}
    used: set[Path] = set()

    for cat_key in CAT_SPECS:
        found[cat_key] = {}
        for clip_key, patterns in CLIP_ALIASES.items():
            matched: Optional[Path] = None
            for pat in patterns:
                fname = pat.format(cat=cat_key).lower()
                if fname in by_name:
                    matched = by_name[fname]
                    used.add(matched)
                    break
            found[cat_key][clip_key] = matched

    unmatched_by_cat: Dict[str, List[Path]] = {}
    for p in all_mp4s:
        if p not in used:
            unmatched_by_cat.setdefault(p.parent.name, []).append(p)

    return found, unmatched_by_cat


def print_discovery_table(
    found: Dict[str, Dict[str, Optional[Path]]],
    unmatched: Dict[str, List[Path]],
    root: Path,
) -> int:
    missing = 0
    print(f"{'Cat':<10} | {'idle':<24} | {'to_sleep':<24} | {'to_react':<24}")
    print("-" * 92)
    for cat_key in CAT_SPECS:
        cols = []
        for ck in ("idle", "to_sleep", "to_react"):
            p = found[cat_key][ck]
            if p is None:
                cols.append("MISSING!")
                missing += 1
            else:
                cols.append(p.name[:24])
        print(f"{cat_key:<10} | {cols[0]:<24} | {cols[1]:<24} | {cols[2]:<24}")
    if unmatched:
        print("\n[WARN] Unmatched .mp4 file(s):")
        for plist in unmatched.values():
            for p in plist:
                print(f"   - {p.relative_to(root)}")
    if missing > 0:
        print(f"\n[WARN] Missing {missing}/15 expected clip(s).")
    else:
        print("\n[OK] Found all 15/15 expected clips.")
    return missing


def chroma_key_frame(
    bgr: np.ndarray,
    watermark_roi_norm: List[float],
    cat_key: str,
) -> Tuple[np.ndarray, bool, bool]:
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

    is_green = (g_dom > 24.0) & (H >= 36) & (H <= 88) & (S >= 42) & (V >= 40)
    if cat_key == "orange_l3":
        is_green = is_green | ((g_dom > 16.0) & (H >= 40) & (H <= 84) & (S >= 36) & (V >= 70))

    fg = (~is_green).astype(np.uint8)
    wx0 = int(w * watermark_roi_norm[0])
    wy0 = int(h * watermark_roi_norm[1])
    wx1 = int(w * watermark_roi_norm[2])
    wy1 = int(h * watermark_roi_norm[3])

    n_cc, labels, stats, _ = cv2.connectedComponentsWithStats(fg, connectivity=8)
    main_fg = np.zeros_like(fg)
    if n_cc > 1:
        areas = stats[1:, cv2.CC_STAT_AREA]
        max_area = int(areas.max())
        for idx in range(1, n_cc):
            if stats[idx, cv2.CC_STAT_AREA] >= max(80, int(max_area * 0.015)):
                cx0 = stats[idx, cv2.CC_STAT_LEFT]
                cy0 = stats[idx, cv2.CC_STAT_TOP]
                if cx0 >= wx0 and cy0 >= wy0 and stats[idx, cv2.CC_STAT_AREA] < max_area * 0.10:
                    continue
                main_fg[labels == idx] = 1

    touched_wm = bool(np.any(main_fg[wy0:wy1, wx0:wx1] > 0))
    if not touched_wm:
        main_fg[wy0:wy1, wx0:wx1] = 0

    bdr = 8
    touched_edge = bool(
        np.any(main_fg[:bdr, :] > 0)
        or np.any(main_fg[-bdr:, :] > 0)
        or np.any(main_fg[:, :bdr] > 0)
        or np.any(main_fg[:, -bdr:] > 0)
    )

    k3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(main_fg, k3, iterations=1)
    rim = (main_fg == 1) & (eroded1 == 0)

    alpha_f = main_fg.astype(np.float32) * 255.0
    if np.any(rim):
        rim_a = np.clip((26.0 - g_dom) / 26.0, 0.0, 1.0) * 255.0
        alpha_f[rim] = rim_a[rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.65, sigmaY=0.65)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 16.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Green Despill: STRICTLY limited to the 2px outer rim (NEVER touches solid interior alpha==255!)
    out_r, out_g, out_b = r.copy(), g.copy(), b.copy()
    eroded2 = cv2.erode(main_fg, k3, iterations=2)
    outer_rim_2px = (alpha_u8 > 0) & (eroded2 == 0)
    spill_mask = outer_rim_2px & (g_dom > 6.0) & (H >= 35) & (H <= 90)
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

    rgba = np.dstack([
        np.clip(np.round(out_r), 0, 255).astype(np.uint8),
        np.clip(np.round(out_g), 0, 255).astype(np.uint8),
        np.clip(np.round(out_b), 0, 255).astype(np.uint8),
        alpha_u8,
    ])
    return rgba, touched_edge, touched_wm


def decode_and_key_clip(
    video_path: Path,
    watermark_roi_norm: List[float],
    cat_key: str,
) -> Tuple[List[np.ndarray], float, bool, bool]:
    cap = cv2.VideoCapture(str(video_path))
    if not cap.isOpened():
        raise RuntimeError(f"Failed to open video: {video_path}")
    src_fps = float(cap.get(cv2.CAP_PROP_FPS) or 24.0)
    frames: List[np.ndarray] = []
    any_edge = False
    any_wm = False
    while True:
        ok, bgr = cap.read()
        if not ok:
            break
        rgba, edge_hit, wm_hit = chroma_key_frame(bgr, watermark_roi_norm, cat_key)
        frames.append(rgba)
        any_edge = any_edge or edge_hit
        any_wm = any_wm or wm_hit
    cap.release()
    return frames, src_fps, any_edge, any_wm


def compute_motion_profile(frames: List[np.ndarray]) -> np.ndarray:
    n = len(frames)
    if n <= 1:
        return np.zeros(n, dtype=np.float32)
    small = [cv2.resize(f, (160, 90), interpolation=cv2.INTER_AREA).astype(np.float32) for f in frames]
    diffs = np.zeros(n, dtype=np.float32)
    for i in range(1, n):
        d = np.abs(small[i] - small[i - 1])
        mask = (small[i][:, :, 3] > 20) | (small[i - 1][:, :, 3] > 20)
        if np.any(mask):
            diffs[i] = float(np.mean(d[mask]))
    return diffs


def mask_bbox_and_centroid(mask: np.ndarray, threshold: int = 20) -> Tuple[Tuple[int, int, int, int], Tuple[float, float], int]:
    ys, xs = np.where(mask > threshold)
    if len(xs) == 0:
        return (0, 0, 1, 1), (0.0, 0.0), 0
    x0, x1 = int(xs.min()), int(xs.max()) + 1
    y0, y1 = int(ys.min()), int(ys.max()) + 1
    return (x0, y0, x1, y1), (float(xs.mean()), float(ys.mean())), len(xs)


def trim_and_sample_frames(
    frames: List[np.ndarray],
    clip_type: str,
    target_frames: int,
    clip_cfg: dict,
) -> Tuple[List[np.ndarray], int, int]:
    n = len(frames)
    if n <= target_frames:
        return frames, 0, n - 1

    # Detect single-frame start zoom outlier (e.g. frame 0 noticeably larger/smaller than median)
    areas = [int((f[:, :, 3] > 24).sum()) for f in frames]
    med_area = float(np.median(areas[2:])) if n > 4 else float(np.median(areas))
    min_start = int(clip_cfg.get("trim_start_frame", 0))
    if min_start == 0 and med_area > 0:
        for idx in range(min(3, n - target_frames)):
            if abs(math.sqrt(areas[idx] / med_area) - 1.0) > 0.045:
                min_start = idx + 1
            else:
                break

    diffs = compute_motion_profile(frames)
    max_d = float(diffs[min_start:].max()) if n > min_start + 1 else 0.0
    thr = max(0.35, max_d * 0.08)
    active = np.where(diffs[min_start:] >= thr)[0] + min_start

    if len(active) == 0:
        start_idx, end_idx = min_start, n - 1
    else:
        start_idx = max(min_start, int(active[0]) - 1)
        end_idx = min(n - 1, int(active[-1]) + 1)

    if clip_type == "idle":
        span = end_idx - start_idx
        if span >= target_frames:
            f0 = cv2.resize(frames[start_idx], (160, 90), interpolation=cv2.INTER_AREA).astype(np.float32)
            cand_start = start_idx + max(target_frames, int(span * 0.65))
            best_end = end_idx
            best_dist = 1e9
            for idx in range(cand_start, end_idx + 1):
                fi = cv2.resize(frames[idx], (160, 90), interpolation=cv2.INTER_AREA).astype(np.float32)
                dist = float(np.mean(np.abs(fi - f0)))
                if dist < best_dist:
                    best_dist = dist
                    best_end = idx
            end_idx = best_end
        idxs = np.linspace(start_idx, end_idx, target_frames, endpoint=False)
        return [frames[int(round(i))] for i in idxs], start_idx, end_idx

    elif clip_type == "to_react":
        return_mode = str(clip_cfg.get("return_mode", "hold_and_reverse"))
        if return_mode == "forward_to_idle":
            # Full forward arc returning naturally to idle at the end
            idxs = np.linspace(start_idx, end_idx, target_frames, endpoint=True)
            return [frames[int(round(i))] for i in idxs], start_idx, end_idx
        peak_idx = int(np.argmax(diffs[start_idx:end_idx + 1])) + start_idx
        burst_end = min(end_idx, max(peak_idx + 10, start_idx + int((end_idx - start_idx) * 0.72)))
        idxs = np.linspace(start_idx, burst_end, target_frames, endpoint=True)
        return [frames[int(round(i))] for i in idxs], start_idx, burst_end

    else:  # to_sleep
        idxs = np.linspace(start_idx, end_idx, target_frames, endpoint=True)
        return [frames[int(round(i))] for i in idxs], start_idx, end_idx


def compute_core_body_mask(frames: List[np.ndarray], occupancy_ratio: float = 0.70) -> np.ndarray:
    """Return 0/255 mask of pixels opaque in >= occupancy_ratio of frames (excludes transient wagging tails)."""
    acc = np.zeros(frames[0].shape[:2], dtype=np.float32)
    for f in frames:
        acc += (f[:, :, 3] > 24).astype(np.float32)
    core = (acc >= len(frames) * occupancy_ratio).astype(np.uint8) * 255
    if not np.any(core):
        core = (frames[0][:, :, 3] > 24).astype(np.uint8) * 255
    return core


def warp_rgba(rgba: np.ndarray, scale: float, dx: float, dy: float, out_wh: Tuple[int, int]) -> np.ndarray:
    w, h = out_wh
    cx, cy = w * 0.5, h * 0.5
    M = np.array([
        [scale, 0.0, (1.0 - scale) * cx + dx],
        [0.0, scale, (1.0 - scale) * cy + dy],
    ], dtype=np.float32)
    interp = cv2.INTER_AREA if scale < 1.0 else cv2.INTER_LANCZOS4
    return cv2.warpAffine(rgba, M, (w, h), flags=interp, borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))


def find_best_clip_alignment(
    ref_core_255: np.ndarray,
    clip_core_255: np.ndarray,
    clip_cfg: dict,
) -> Tuple[float, float, float, float, float, float]:
    """
    Multi-scale IoU core-body alignment (scale in [0.60, 1.60]).
    Returns: (scale, dx, dy, raw_bbox_ratio_vs_idle, iou_before, iou_after)
    """
    h, w = ref_core_255.shape[:2]
    (rx0, ry0, rx1, ry1), (rcx, rcy), r_area = mask_bbox_and_centroid(ref_core_255, threshold=127)
    (cx0, cy0, cx1, cy1), (ccx, ccy), c_area = mask_bbox_and_centroid(clip_core_255, threshold=127)
    if r_area == 0 or c_area == 0:
        return 1.0, 0.0, 0.0, 1.0, 1.0, 1.0

    r_dim = max(rx1 - rx0, ry1 - ry0)
    c_dim = max(cx1 - cx0, cy1 - cy0)
    raw_ratio = math.sqrt(c_area / max(1.0, float(r_area)))

    dw, dh = w // 4, h // 4
    ref_s = cv2.resize(ref_core_255, (dw, dh), interpolation=cv2.INTER_NEAREST) > 127
    cli_s = cv2.resize(clip_core_255, (dw, dh), interpolation=cv2.INTER_NEAREST)
    cli_b = cli_s > 127
    iou_before = float(np.logical_and(ref_s, cli_b).sum()) / max(1, int(np.logical_or(ref_s, cli_b).sum()))

    if not bool(clip_cfg.get("auto_align", True)):
        s_man = float(clip_cfg.get("scale_mult", 1.0))
        dx_man = float(clip_cfg.get("offset_x", 0.0))
        dy_man = float(clip_cfg.get("offset_y", 0.0))
        return s_man, dx_man, dy_man, raw_ratio, iou_before, iou_before

    s_area = math.sqrt(r_area / max(1.0, float(c_area)))
    s_dim = r_dim / max(1.0, float(c_dim))
    s_init = max(0.60, min(1.60, (s_area * 0.65 + s_dim * 0.35)))

    def eval_iou(sc: float) -> Tuple[float, float, float]:
        cx_s, cy_s = dw * 0.5, dh * 0.5
        dx_full = rcx - (cx_s * 4.0 + (ccx - cx_s * 4.0) * sc)
        dy_full = rcy - (cy_s * 4.0 + (ccy - cy_s * 4.0) * sc)
        M = np.array([
            [sc, 0.0, (1.0 - sc) * cx_s + dx_full * 0.25],
            [0.0, sc, (1.0 - sc) * cy_s + dy_full * 0.25],
        ], dtype=np.float32)
        warped = cv2.warpAffine(cli_s, M, (dw, dh), flags=cv2.INTER_NEAREST) > 127
        inter = int(np.logical_and(ref_s, warped).sum())
        union = int(np.logical_or(ref_s, warped).sum())
        return (inter / max(1, union)), dx_full, dy_full

    best_iou = -1.0
    best_sc, best_dx, best_dy = s_init, 0.0, 0.0

    # Coarse search across wide [0.60, 1.60] around s_init
    lo = max(0.60, s_init - 0.16)
    hi = min(1.60, s_init + 0.16)
    for sc in np.linspace(lo, hi, 33):
        iou, dx, dy = eval_iou(float(sc))
        if iou > best_iou:
            best_iou, best_sc, best_dx, best_dy = iou, float(sc), dx, dy

    # Fine search around best_sc
    for sc in np.linspace(max(0.60, best_sc - 0.03), min(1.60, best_sc + 0.03), 15):
        iou, dx, dy = eval_iou(float(sc))
        if iou > best_iou:
            best_iou, best_sc, best_dx, best_dy = iou, float(sc), dx, dy

    best_sc *= float(clip_cfg.get("scale_mult", 1.0))
    best_dx += float(clip_cfg.get("offset_x", 0.0))
    best_dy += float(clip_cfg.get("offset_y", 0.0))
    return best_sc, best_dx, best_dy, raw_ratio, iou_before, best_iou


def make_checkerboard(w: int, h: int, cell: int = 16, dark: bool = True) -> Image.Image:
    c1 = (32, 28, 58) if dark else (238, 224, 202)
    c2 = (44, 39, 76) if dark else (248, 238, 222)
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    yy, xx = np.indices((h, w))
    pat = ((xx // cell) + (yy // cell)) % 2 == 0
    arr[pat] = c1
    arr[~pat] = c2
    return Image.fromarray(arr, mode="RGB")


def save_align_check(
    cat_key: str,
    ref_core_255: np.ndarray,
    pairs: List[Tuple[str, np.ndarray, np.ndarray, float, float, float, float, float]],
    out_path: Path,
) -> None:
    h, w = ref_core_255.shape[:2]
    (rx0, ry0, rx1, ry1), _, _ = mask_bbox_and_centroid(ref_core_255, threshold=127)
    pad = 90
    bx0, by0 = max(0, rx0 - pad), max(0, ry0 - pad)
    bx1, by1 = min(w, rx1 + pad), min(h, ry1 + pad)
    bw, bh = max(1, bx1 - bx0), max(1, by1 - by0)
    disp_w = 340
    disp_h = max(120, int(round(bh * (disp_w / bw))))

    def make_overlay(a_255: np.ndarray, b_255: np.ndarray) -> Image.Image:
        ca = cv2.resize(a_255[by0:by1, bx0:bx1], (disp_w, disp_h), interpolation=cv2.INTER_AREA)
        cb = cv2.resize(b_255[by0:by1, bx0:bx1], (disp_w, disp_h), interpolation=cv2.INTER_AREA)
        vis = np.zeros((disp_h, disp_w, 3), dtype=np.uint8)
        vis[:, :, :] = (26, 22, 48)
        ma = ca > 127
        mb = cb > 127
        vis[ma] = (235, 75, 95)
        vis[mb] = (75, 225, 130)
        vis[ma & mb] = (250, 235, 120)
        return Image.fromarray(vis, mode="RGB")

    margin = 16
    lbl_h = 22
    cw = margin + 2 * (disp_w + margin)
    ch = margin + len(pairs) * (disp_h + lbl_h + margin)
    canvas = Image.new("RGB", (cw, ch), (18, 16, 34))
    draw = ImageDraw.Draw(canvas)

    for r_idx, (cname, before_m, after_m, sc, dx, dy, iou0, iou1) in enumerate(pairs):
        ry = margin + r_idx * (disp_h + lbl_h + margin)
        draw.text((margin, ry), f"{cat_key} {cname} BEFORE (IoU={iou0:.3f})", fill=(240, 235, 255))
        canvas.paste(make_overlay(ref_core_255, before_m), (margin, ry + lbl_h))
        x2 = margin * 2 + disp_w
        draw.text((x2, ry), f"AFTER (sc={sc:.3f}, dx={dx:+.0f}, dy={dy:+.0f}, IoU={iou1:.3f})", fill=(150, 255, 185))
        canvas.paste(make_overlay(ref_core_255, after_m), (x2, ry + lbl_h))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)


def pack_spritesheet(
    frames_rgba: List[np.ndarray],
    padding: int,
    max_sheet_dim: int,
    webp_quality: int,
    out_webp: Path,
) -> Tuple[int, int, int, int, int, int, float]:
    n = len(frames_rgba)
    fh, fw = frames_rgba[0].shape[:2]

    best_cols = min(n, 4)
    best_rows = math.ceil(n / best_cols)
    for cols in range(1, n + 1):
        rows = math.ceil(n / cols)
        sw = cols * fw + (cols + 1) * padding
        sh = rows * fh + (rows + 1) * padding
        if sw <= max_sheet_dim and sh <= max_sheet_dim:
            if max(sw, sh) < max(best_cols * fw + (best_cols + 1) * padding, best_rows * fh + (best_rows + 1) * padding):
                best_cols, best_rows = cols, rows

    cols, rows = best_cols, best_rows
    sheet_w = cols * fw + (cols + 1) * padding
    sheet_h = rows * fh + (rows + 1) * padding

    if sheet_w > max_sheet_dim or sheet_h > max_sheet_dim:
        shrink = min((max_sheet_dim - (cols + 1) * padding) / (cols * fw), (max_sheet_dim - (rows + 1) * padding) / (rows * fh))
        fw = max(16, int(fw * shrink))
        fh = max(16, int(fh * shrink))
        frames_rgba = [cv2.resize(f, (fw, fh), interpolation=cv2.INTER_AREA) for f in frames_rgba]
        sheet_w = cols * fw + (cols + 1) * padding
        sheet_h = rows * fh + (rows + 1) * padding

    sheet = Image.new("RGBA", (sheet_w, sheet_h), (0, 0, 0, 0))
    for i, f in enumerate(frames_rgba):
        c = i % cols
        r = i // cols
        ox = padding + c * (fw + padding)
        oy = padding + r * (fh + padding)
        sheet.alpha_composite(Image.fromarray(f, mode="RGBA"), (ox, oy))

    out_webp.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_webp, format="WEBP", quality=webp_quality, method=6)
    kb = out_webp.stat().st_size / 1024.0
    return cols, rows, fw, fh, sheet_w, sheet_h, kb


def save_qa_preview(
    cat_key: str,
    packed_clips: Dict[str, List[np.ndarray]],
    body_rect: List[int],
    body_fill: float,
    enforce_tr_empty: bool,
    out_path: Path,
) -> Optional[float]:
    """Save QA filmstrip with 2px RED body_rect_in_frame & 1px YELLOW logical cell box."""
    strips: List[Tuple[str, List[np.ndarray]]] = [(k, packed_clips[k]) for k in ("idle", "to_sleep", "to_react") if k in packed_clips]
    if not strips:
        return None
    fh, fw = strips[0][1][0].shape[:2]
    scale = min(1.0, 160.0 / max(fw, fh))
    dw, dh = max(32, int(round(fw * scale))), max(32, int(round(fh * scale)))
    max_cols = max(len(flist) for _, flist in strips)

    # Compute scaled RED body_rect & YELLOW logical grid footprint box inside preview cell
    bx, by, bw, bh = body_rect
    rx0, ry0 = int(round(bx * scale)), int(round(by * scale))
    rx1, ry1 = int(round((bx + bw) * scale)) - 1, int(round((by + bh) * scale)) - 1

    gw, gh = CAT_SPECS[cat_key]["grid"]
    # Logical cell box centered on body_center, sized so body_rect fits at body_fill
    fit_cell = max((bw / max(1, gw)) / max(0.5, body_fill), (bh / max(1, gh)) / max(0.5, body_fill))
    lw_px, lh_px = fit_cell * gw * scale, fit_cell * gh * scale
    bcx_s, bcy_s = (bx + bw * 0.5) * scale, (by + bh * 0.5) * scale
    yx0, yy0 = int(round(bcx_s - lw_px * 0.5)), int(round(bcy_s - lh_px * 0.5))
    yx1, yy1 = int(round(bcx_s + lw_px * 0.5)) - 1, int(round(bcy_s + lh_px * 0.5)) - 1

    pad = 12
    lbl_h = 22
    cw = pad + max_cols * (dw + 6) + pad
    ch = pad + len(strips) * (dh * 2 + lbl_h + pad)
    canvas = Image.new("RGB", (cw, ch), (18, 16, 34))
    draw = ImageDraw.Draw(canvas)

    tr_pct_min: Optional[float] = None
    for s_idx, (cname, flist) in enumerate(strips):
        sy = pad + s_idx * (dh * 2 + lbl_h + pad)
        draw.text((pad, sy), f"{cat_key} / {cname} ({len(flist)}f, {fw}x{fh}, RED=body_rect, YEL=grid)", fill=(240, 232, 255))
        by_dark = sy + lbl_h
        by_light = by_dark + dh
        for f_idx, f_arr in enumerate(flist):
            ox = pad + f_idx * (dw + 6)
            sp = Image.fromarray(f_arr, mode="RGBA").resize((dw, dh), Image.Resampling.LANCZOS)
            bg_d = make_checkerboard(dw, dh, 12, dark=True).convert("RGBA")
            bg_d.alpha_composite(sp)
            bg_l = make_checkerboard(dw, dh, 12, dark=False).convert("RGBA")
            bg_l.alpha_composite(sp)

            for bg_im in (bg_d, bg_l):
                d_ov = ImageDraw.Draw(bg_im)
                d_ov.rectangle([yx0, yy0, yx1, yy1], outline=(255, 235, 110, 210), width=1)
                d_ov.rectangle([rx0, ry0, rx1, ry1], outline=(255, 65, 65, 240), width=2)
                if enforce_tr_empty:
                    d_ov.rectangle([dw // 2, 0, dw - 1, dh // 2 - 1], outline=(255, 95, 180, 200), width=1)

            if enforce_tr_empty:
                a = f_arr[:, :, 3]
                tr_q = a[: fh // 2, fw // 2 :]
                tr_trans = float((tr_q <= 16).sum()) / max(1, tr_q.size) * 100.0
                tr_pct_min = tr_trans if tr_pct_min is None else min(tr_pct_min, tr_trans)

            canvas.paste(bg_d.convert("RGB"), (ox, by_dark))
            canvas.paste(bg_l.convert("RGB"), (ox, by_light))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="PNG", optimize=True)
    return tr_pct_min


def process_cat(
    root: Path,
    cat_key: str,
    clip_paths: Dict[str, Optional[Path]],
    cfg: dict,
    summary_rows: List[dict],
) -> None:
    defaults = cfg.get("defaults", {})
    cat_cfg = cfg.get("cats", {}).get(cat_key, {})
    spec = CAT_SPECS[cat_key]
    shape = spec["shape"]
    skin_id = spec["skin_id"]
    wm_roi = defaults.get("watermark_roi_norm", [0.90, 0.86, 1.0, 1.0])
    padding = int(defaults.get("padding", 2))
    webp_q = int(cat_cfg.get("webp_quality", defaults.get("webp_quality", 92)))
    max_sheet_dim = int(defaults.get("max_sheet_dim", 2048))
    frame_max_dim = int(cat_cfg.get("frame_max_dim", 320))
    body_fill = float(cat_cfg.get("body_fill", defaults.get("body_fill", 1.0)))
    enforce_tr = bool(cat_cfg.get("enforce_tr_empty", False))

    print(f"\n=== Processing {cat_key} ({shape}/{skin_id}, body_fill={body_fill:.2f}) ===")
    decoded: Dict[str, List[np.ndarray]] = {}
    trim_info: Dict[str, Tuple[int, int, int, int]] = {}
    clip_defs: Dict[str, dict] = {}

    for ck in ("idle", "to_sleep", "to_react"):
        vpath = clip_paths.get(ck)
        if vpath is None:
            print(f"  [SKIP] {cat_key}/{ck}: file missing.")
            continue
        c_def = dict(defaults.get("clips", {}).get(ck, {}))
        c_def.update(cat_cfg.get("clips", {}).get(ck, {}))
        clip_defs[ck] = c_def
        raw_frames, _src_fps, hit_edge, hit_wm = decode_and_key_clip(vpath, wm_roi, cat_key)
        if hit_edge:
            print(f"  [WARN] {vpath.name}: cat alpha touches within 8px of raw video border!")
        if hit_wm:
            print(f"  [WARN] {vpath.name}: cat alpha overlaps bottom-right watermark ROI!")
        sampled, s_idx, e_idx = trim_and_sample_frames(raw_frames, ck, int(c_def.get("target_frames", 12)), c_def)
        decoded[ck] = sampled
        trim_info[ck] = (len(raw_frames), e_idx - s_idx + 1, len(sampled), s_idx)

    if "idle" not in decoded:
        print(f"  [ERROR] {cat_key}: missing idle clip, cannot align.")
        return

    # Step A: Core-body per-clip scale & position normalization against idle core body mask
    idle_core = compute_core_body_mask(decoded["idle"], occupancy_ratio=0.70)
    _, _, idle_core_area = mask_bbox_and_centroid(idle_core, threshold=127)
    h_vid, w_vid = idle_core.shape[:2]

    align_info: Dict[str, Tuple[float, float, float, float, float]] = {"idle": (1.0, 0.0, 0.0, 1.0, 0.0)}
    align_pairs: List[Tuple[str, np.ndarray, np.ndarray, float, float, float, float, float]] = []

    for ck in ("to_sleep", "to_react"):
        if ck not in decoded:
            continue
        clip_core_before = compute_core_body_mask(decoded[ck], occupancy_ratio=0.70)
        sc, dx, dy, raw_ratio, iou0, iou1 = find_best_clip_alignment(idle_core, clip_core_before, clip_defs[ck])
        decoded[ck] = [warp_rgba(f, sc, dx, dy, (w_vid, h_vid)) for f in decoded[ck]]
        clip_core_after = compute_core_body_mask(decoded[ck], occupancy_ratio=0.70)
        _, _, after_area = mask_bbox_and_centroid(clip_core_after, threshold=127)
        diff_pct = abs(math.sqrt(after_area / max(1.0, float(idle_core_area))) - 1.0) * 100.0
        align_info[ck] = (sc, dx, dy, raw_ratio, diff_pct)

        flag = " [WARN >10% scale]" if (sc < 0.90 or sc > 1.10) else ""
        flag2 = " [WARN >3% residual]" if diff_pct > 3.0 else ""
        print(
            f"  [ALIGN] {cat_key}/{ck}: scale={sc:.3f}, dx={dx:+.1f}, dy={dy:+.1f} | "
            f"IoU {iou0:.3f}->{iou1:.3f} | body_diff={diff_pct:.1f}%{flag}{flag2}"
        )
        align_pairs.append((ck, clip_core_before, clip_core_after, sc, dx, dy, iou0, iou1))

    qa_dir = root / "raw_assets" / "anim_qa"
    if align_pairs:
        save_align_check(cat_key, idle_core, align_pairs, qa_dir / f"{cat_key}_align_check.png")

    # Step B: Shared union bounding box across ALL aligned clips (never cuts tails/ears/paws!)
    ux0, uy0, ux1, uy1 = w_vid, h_vid, 0, 0
    for flist in decoded.values():
        for f in flist:
            (fx0, fy0, fx1, fy1), _, area = mask_bbox_and_centroid(f[:, :, 3], threshold=20)
            if area > 0:
                ux0 = min(ux0, fx0)
                uy0 = min(uy0, fy0)
                ux1 = max(ux1, fx1)
                uy1 = max(uy1, fy1)

    bw, bh = max(1, ux1 - ux0), max(1, uy1 - uy0)
    mx, my = int(round(bw * 0.04)), int(round(bh * 0.04))
    ux0, uy0 = max(0, ux0 - mx), max(0, uy0 - my)
    ux1, uy1 = min(w_vid, ux1 + mx), min(h_vid, uy1 + my)
    crop_w, crop_h = ux1 - ux0, uy1 - uy0

    scale_out = min(1.0, frame_max_dim / max(1, max(crop_w, crop_h)))
    out_fw = max(16, int(round(crop_w * scale_out)))
    out_fh = max(16, int(round(crop_h * scale_out)))
    out_fw += out_fw % 2
    out_fh += out_fh % 2

    # Step C: Compute stable Core Body Rect & Center inside the final frame_w x frame_h!
    core_source_frames = list(decoded["idle"]) + list(decoded.get("to_sleep", []))
    stable_core_full = compute_core_body_mask(core_source_frames, occupancy_ratio=0.72)
    (cbx0, cby0, cbx1, cby1), _, _ = mask_bbox_and_centroid(stable_core_full, threshold=127)
    sx = out_fw / max(1.0, float(crop_w))
    sy = out_fh / max(1.0, float(crop_h))
    bx = max(0, int(round((cbx0 - ux0) * sx)))
    by = max(0, int(round((cby0 - uy0) * sy)))
    b_w = max(8, int(round((cbx1 - cbx0) * sx)))
    b_h = max(8, int(round((cby1 - cby0) * sy)))
    body_rect = [bx, by, b_w, b_h]
    body_center = [round(bx + b_w * 0.5, 2), round(by + b_h * 0.5, 2)]
    body_fill_ratio = round((b_w * b_h) / max(1.0, float(out_fw * out_fh)), 4)

    out_dir = root / "assets" / "cats" / shape / skin_id
    out_dir.mkdir(parents=True, exist_ok=True)
    packed_clips: Dict[str, List[np.ndarray]] = {}

    for ck in ("idle", "to_sleep", "to_react"):
        if ck not in decoded:
            continue
        c_def = clip_defs[ck]
        cropped_frames = [cv2.resize(f[uy0:uy1, ux0:ux1], (out_fw, out_fh), interpolation=cv2.INTER_AREA) for f in decoded[ck]]
        packed_clips[ck] = cropped_frames

        webp_path = out_dir / f"{ck}_sheet.webp"
        cols, rows, fw, fh, sw, sh, kb = pack_spritesheet(cropped_frames, padding, max_sheet_dim, webp_q, webp_path)
        sc, dx, dy, raw_ratio, diff_pct = align_info[ck]
        raw_n, trimmed_n, final_n, s_idx = trim_info[ck]

        meta = {
            "cols": cols,
            "rows": rows,
            "frame_count": final_n,
            "frame_w": fw,
            "frame_h": fh,
            "padding": padding,
            "fps": int(c_def.get("fps", 12)),
            "loop": bool(c_def.get("loop", ck == "idle")),
            "hold_last": bool(c_def.get("hold_last", ck == "to_sleep")),
            "hold_last_ms": int(c_def.get("hold_last_ms", 0)),
            "return_mode": str(c_def.get("return_mode", "loop")),
            "source_file": clip_paths[ck].name if clip_paths.get(ck) else "",
            "bbox_union_norm": [
                round(ux0 / w_vid, 4),
                round(uy0 / h_vid, 4),
                round(ux1 / w_vid, 4),
                round(uy1 / h_vid, 4),
            ],
            "body_rect_in_frame": body_rect,
            "body_center_in_frame": body_center,
            "body_fill_ratio": body_fill_ratio,
            "body_fill": body_fill,
            "size_kb": round(kb, 1),
            "align_scale": round(sc, 4),
            "align_dx": round(dx, 2),
            "align_dy": round(dy, 2),
            "clip_bbox_ratio_vs_idle": round(raw_ratio, 4),
            "body_ratio_diff_pct": round(diff_pct, 2),
        }
        if ck == "to_sleep":
            if "catnip_frame" in c_def:
                meta["catnip_frame"] = int(c_def["catnip_frame"])
            elif "catnip_frame" in cat_cfg:
                meta["catnip_frame"] = int(cat_cfg["catnip_frame"])
        elif ck == "to_react":
            if "react_peak_frame" in c_def:
                meta["react_peak_frame"] = int(c_def["react_peak_frame"])
            if "react_hold_range" in c_def:
                meta["react_hold_range"] = [int(v) for v in c_def["react_hold_range"]]
        with (out_dir / f"{ck}_meta.json").open("w", encoding="utf-8") as mf:
            json.dump(meta, mf, ensure_ascii=False, indent=2)

        summary_rows.append({
            "clip": f"{cat_key}/{ck}",
            "frames": f"{raw_n}->{trimmed_n}->{final_n}",
            "trim_s": s_idx,
            "scale": sc,
            "diff_pct": diff_pct,
            "ret": meta["return_mode"],
            "sheet": f"{sw}x{sh}",
            "kb": kb,
        })

    tr_pct = save_qa_preview(cat_key, packed_clips, body_rect, body_fill, enforce_tr, qa_dir / f"{cat_key}_preview.png")
    if enforce_tr and tr_pct is not None:
        print(f"  [QA] {cat_key} TR-quad min transparency across all frames: {tr_pct:.1f}%")


def main() -> int:
    parser = argparse.ArgumentParser(description="Convert cat green-screen MP4 clips to WebP sprite sheets.")
    parser.add_argument("--cat", choices=list(CAT_SPECS.keys()), help="Process a single cat")
    parser.add_argument("--batch", action="store_true", help="Process all 5 cats")
    parser.add_argument("--dry-run", action="store_true", help="Scan & report available/missing MP4s only")
    args = parser.parse_args()

    root = Path(__file__).resolve().parent.parent
    cfg = load_config(root)
    found, unmatched = discover_sources(root)
    print_discovery_table(found, unmatched, root)

    if args.dry_run:
        return 0

    targets = list(CAT_SPECS.keys()) if args.batch else ([args.cat] if args.cat else [])
    if not targets:
        print("\nSpecify --dry-run, --cat <name>, or --batch.")
        return 1

    summary_rows: List[dict] = []
    for cat_key in targets:
        process_cat(root, cat_key, found[cat_key], cfg, summary_rows)

    if summary_rows:
        print(f"\n{'Clip':<19} | {'Frames':<12} | {'Trim0':<5} | {'Scale':<6} | {'Diff%':<5} | {'ReturnMode':<16} | {'Sheet WxH':<10} | {'WebP KB':>8}")
        print("-" * 102)
        total_kb = 0.0
        for r in summary_rows:
            total_kb += r["kb"]
            print(
                f"{r['clip']:<19} | {r['frames']:<12} | {r['trim_s']:<5d} | {r['scale']:<6.3f} | "
                f"{r['diff_pct']:<5.1f} | {r['ret']:<16} | {r['sheet']:<10} | {r['kb']:>7.1f} KB"
            )
        print("-" * 102)
        print(f"{'TOTAL':<84} | {total_kb:>7.1f} KB ({len(summary_rows)} sheets)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
