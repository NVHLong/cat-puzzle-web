#!/usr/bin/env python3
"""Extract per-frame anatomical anchors (head, neck, body, back) for all 5 cats.

Preserves the approved calico_1x2 entries in data/frame_anchors.json verbatim and
generates full 33-frame gameplay anchor tracks (idle:12, to_sleep:11, to_react:10)
for cream_1x1, white_1x3, black_2x2, and orange_l3 using local template tracking
and solid-core centroid tracking.

Also writes a visual QA verification sheet to docs/visual/phase5_anti/frame_anchors_qa.png.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
ANCHORS_PATH = ROOT / "data" / "frame_anchors.json"
QA_DIR = ROOT / "docs" / "visual" / "phase5_anti"
CLIPS = ["idle", "to_sleep", "to_react"]

# Anatomically measured F00 (idle) reference anchors and head ROI [x0, y0, x1, y1]
CAT_SPECS = {
    "cream_1x1": {
        "dir": ROOT / "assets" / "cats" / "1x1" / "cream_1x1",
        "head_xy": (108.0, 72.0),
        "head_rot": 0.0,
        "neck_xy": (106.0, 174.0),
        "neck_rot": 0.0,
        "body_xy": (132.0, 118.0),
        "back_xy": (142.0, 42.0),
        "head_roi": (38, 48, 180, 178),
        "bindings": {
            "cozy_pajama/0/cream_knit_cap": {"anchor": "head", "offset": [0, -8], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "starry_pajama/0/cream_nightcap": {"anchor": "head", "offset": [0, -10], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "cozy_pajama/1/cream_knit_scarf": {"anchor": "neck", "offset": [0, -2], "rotation": 0, "scale": [1, 1], "z_index": 2, "occlusion": "none"},
        },
    },
    "white_1x3": {
        "dir": ROOT / "assets" / "cats" / "1x3" / "white_1x3",
        "head_xy": (106.0, 66.0),
        "head_rot": -90.0,
        "neck_xy": (126.0, 66.0),
        "neck_rot": -90.0,
        "body_xy": (196.0, 66.0),
        "back_xy": (198.0, 66.0),
        "head_roi": (30, 14, 134, 120),
        "bindings": {
            "cozy_pajama/0/white_sleep_cap": {"anchor": "head", "offset": [0, -6], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "cozy_pajama/1/white_quilt_blanket": {"anchor": "back", "offset": [0, 0], "rotation": 0, "scale": [1, 1], "z_index": 2, "occlusion": "none"},
        },
    },
    "black_2x2": {
        "dir": ROOT / "assets" / "cats" / "2x2" / "black_2x2",
        "head_xy": (288.0, 46.0),
        "head_rot": 0.0,
        "neck_xy": (286.0, 146.0),
        "neck_rot": 0.0,
        "body_xy": (256.0, 200.0),
        "back_xy": (288.0, 94.0),
        "head_roi": (208, 18, 376, 156),
        "bindings": {
            "cozy_pajama/0/black_beanie_cap": {"anchor": "head", "offset": [0, -4], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "starry_pajama/0/black_moon_headband": {"anchor": "head", "offset": [0, -8], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "cozy_pajama/1/black_sailor_collar": {"anchor": "neck", "offset": [0, 4], "rotation": 0, "scale": [1, 1], "z_index": 2, "occlusion": "none"},
        },
    },
    "orange_l3": {
        "dir": ROOT / "assets" / "cats" / "L-3" / "orange_l3",
        "head_xy": (78.0, 52.0),
        "head_rot": -18.0,
        "neck_xy": (114.0, 144.0),
        "neck_rot": -12.0,
        "body_xy": (118.0, 208.0),
        "back_xy": (66.0, 210.0),
        "head_roi": (16, 14, 162, 152),
        "bindings": {
            "cozy_pajama/0/orange_knit_cap": {"anchor": "head", "offset": [0, -8], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "starry_pajama/0/orange_nightcap_left": {"anchor": "head", "offset": [-4, -8], "rotation": 0, "scale": [1, 1], "z_index": 3, "occlusion": "none"},
            "cozy_pajama/1/orange_teal_scarf": {"anchor": "neck", "offset": [0, 2], "rotation": 0, "scale": [1, 1], "z_index": 2, "occlusion": "none"},
        },
    },
}


def load_clip_frames(cat_dir: Path, clip: str) -> tuple[list[np.ndarray], tuple[int, int]]:
    meta = json.loads((cat_dir / f"{clip}_meta.json").read_text(encoding="utf-8"))
    fw, fh = int(meta["frame_w"]), int(meta["frame_h"])
    cols = int(meta["cols"])
    count = int(meta["frame_count"])
    sheet = np.array(Image.open(cat_dir / f"{clip}_sheet.webp").convert("RGBA"))
    frames = []
    for idx in range(count):
        c = idx % cols
        r = idx // cols
        frames.append(sheet[r * fh : (r + 1) * fh, c * fw : (c + 1) * fw])
    return frames, (fw, fh)


def frame_gray_masked(rgba: np.ndarray) -> np.ndarray:
    gray = cv2.cvtColor(rgba[:, :, :3], cv2.COLOR_RGB2GRAY).astype(np.float32)
    alpha = (rgba[:, :, 3] >= 64).astype(np.float32)
    return (gray * alpha).astype(np.uint8)


def core_stats(rgba: np.ndarray) -> tuple[float, float, float, float]:
    """Return (cx, cy, bw, bh) of the solid body core (A >= 128)."""
    ys, xs = np.where(rgba[:, :, 3] >= 128)
    if len(ys) == 0:
        h, w = rgba.shape[:2]
        return w * 0.5, h * 0.5, float(w), float(h)
    return float(xs.mean()), float(ys.mean()), float(xs.max() - xs.min() + 1), float(ys.max() - ys.min() + 1)


def track_head_shift(
    ref_gray: np.ndarray,
    cur_gray: np.ndarray,
    roi: tuple[int, int, int, int],
    max_shift: int = 22,
) -> tuple[float, float]:
    h, w = ref_gray.shape[:2]
    x0, y0, x1, y1 = roi
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(w, x1), min(h, y1)
    tmpl = ref_gray[y0:y1, x0:x1]
    th, tw = tmpl.shape[:2]

    sx0 = max(0, x0 - max_shift)
    sy0 = max(0, y0 - max_shift)
    sx1 = min(w, x1 + max_shift)
    sy1 = min(h, y1 + max_shift)
    search = cur_gray[sy0:sy1, sx0:sx1]
    if search.shape[0] < th or search.shape[1] < tw:
        return 0.0, 0.0

    res = cv2.matchTemplate(search, tmpl, cv2.TM_CCOEFF_NORMED)
    _min_v, max_v, _min_l, max_l = cv2.minMaxLoc(res)
    if max_v < 0.35:
        return 0.0, 0.0
    dx = float(sx0 + max_l[0] - x0)
    dy = float(sy0 + max_l[1] - y0)
    return dx, dy


def build_cat_anchors(cat_id: str, spec: dict) -> tuple[dict, dict]:
    cat_dir: Path = spec["dir"]
    idle_frames, (fw, fh) = load_clip_frames(cat_dir, "idle")
    ref_frame = idle_frames[0]
    ref_gray = frame_gray_masked(ref_frame)
    ref_cx, ref_cy, ref_bw, ref_bh = core_stats(ref_frame)

    clips_out: dict = {}
    qa_snaps: dict = {}

    for clip in CLIPS:
        frames, (cfw, cfh) = load_clip_frames(cat_dir, clip)
        raw_head_shifts = []
        raw_body_stats = []
        for fr in frames:
            cur_gray = frame_gray_masked(fr)
            dx_h, dy_h = track_head_shift(ref_gray, cur_gray, spec["head_roi"])
            cx, cy, bw, bh = core_stats(fr)
            raw_head_shifts.append((dx_h, dy_h))
            raw_body_stats.append((cx - ref_cx, cy - ref_cy, bw / max(1.0, ref_bw), bh / max(1.0, ref_bh)))

        # Light 3-tap temporal smoothing on head shifts to prevent 1-px jitter
        smooth_shifts = []
        n = len(raw_head_shifts)
        for i in range(n):
            if i == 0 or i == n - 1:
                smooth_shifts.append(raw_head_shifts[i])
            else:
                sx = 0.25 * raw_head_shifts[i - 1][0] + 0.5 * raw_head_shifts[i][0] + 0.25 * raw_head_shifts[i + 1][0]
                sy = 0.25 * raw_head_shifts[i - 1][1] + 0.5 * raw_head_shifts[i][1] + 0.25 * raw_head_shifts[i + 1][1]
                smooth_shifts.append((sx, sy))

        frames_out = []
        for idx in range(n):
            dx_h, dy_h = smooth_shifts[idx]
            dx_b, dy_b, sc_x, sc_y = raw_body_stats[idx]
            sc_x = round(float(np.clip(sc_x, 0.90, 1.10)), 3)
            sc_y = round(float(np.clip(sc_y, 0.90, 1.10)), 3)

            hx = round(float(np.clip(spec["head_xy"][0] + dx_h, 4.0, cfw - 4.0)), 1)
            hy = round(float(np.clip(spec["head_xy"][1] + dy_h, 4.0, cfh - 4.0)), 1)
            nx = round(float(np.clip(spec["neck_xy"][0] + dx_h * 0.75 + dx_b * 0.25, 4.0, cfw - 4.0)), 1)
            ny = round(float(np.clip(spec["neck_xy"][1] + dy_h * 0.75 + dy_b * 0.25, 4.0, cfh - 4.0)), 1)
            bx = round(float(np.clip(spec["body_xy"][0] + dx_b, 4.0, cfw - 4.0)), 1)
            by = round(float(np.clip(spec["body_xy"][1] + dy_b, 4.0, cfh - 4.0)), 1)
            bkx = round(float(np.clip(spec["back_xy"][0] + dx_b, 4.0, cfw - 4.0)), 1)
            bky = round(float(np.clip(spec["back_xy"][1] + dy_b, 4.0, cfh - 4.0)), 1)

            f_entry = {
                "index": idx,
                "head": {"xy": [hx, hy], "rotation": spec["head_rot"], "scale": [1.0, 1.0]},
                "neck": {"xy": [nx, ny], "rotation": spec["neck_rot"], "scale": [1.0, 1.0]},
                "body": {"xy": [bx, by], "rotation": 0.0, "scale": [sc_x, sc_y]},
                "back": {"xy": [bkx, bky], "rotation": 0.0, "scale": [sc_x, sc_y]},
            }
            frames_out.append(f_entry)

        clips_out[clip] = {
            "frame_size": [cfw, cfh],
            "frame_count": n,
            "frames": frames_out,
        }

        if clip == "idle":
            qa_snaps["idle F00"] = (frames[0], frames_out[0])
        elif clip == "to_sleep":
            qa_snaps["to_sleep F10"] = (frames[-1], frames_out[-1])
        elif clip == "to_react":
            qa_snaps["to_react F09"] = (frames[-1], frames_out[-1])

    view_obj = {
        "views": {
            "gameplay": {
                "bindings": spec["bindings"],
                "clips": clips_out,
            }
        }
    }
    return view_obj, qa_snaps


def draw_cross(draw: ImageDraw.ImageDraw, xy: tuple[float, float], col: tuple[int, int, int], r: int = 8) -> None:
    x, y = int(round(xy[0])), int(round(xy[1]))
    draw.line([(x - r, y), (x + r, y)], fill=(255, 255, 255), width=4)
    draw.line([(x, y - r), (x, y + r)], fill=(255, 255, 255), width=4)
    draw.line([(x - r, y), (x + r, y)], fill=col, width=2)
    draw.line([(x, y - r), (x, y + r)], fill=col, width=2)


def make_qa_image(all_snaps: dict, out_path: Path) -> None:
    cols = ["idle F00", "to_sleep F10", "to_react F09"]
    cats = list(all_snaps.keys())
    cell_w, cell_h = 330, 270
    pad = 14
    hdr_h = 56
    lbl_w = 115
    W = pad + lbl_w + len(cols) * (cell_w + pad)
    H = hdr_h + len(cats) * (cell_h + pad) + pad

    canvas = Image.new("RGB", (W, H), (28, 22, 40))
    draw = ImageDraw.Draw(canvas)
    try:
        ft = ImageFont.truetype("arial.ttf", 19)
        fl = ImageFont.truetype("arial.ttf", 14)
        fs = ImageFont.truetype("arial.ttf", 12)
    except Exception:
        ft = fl = fs = ImageFont.load_default()

    draw.text(
        (pad, 14),
        "Frame Anchors QA (4 cats x 3 states)  |  RED: head   GOLD: neck   GREEN: body   PURPLE: back",
        fill=(255, 246, 232),
        font=ft,
    )

    for r_idx, cid in enumerate(cats):
        y0 = hdr_h + r_idx * (cell_h + pad)
        draw.text((pad, y0 + 16), cid, fill=(255, 240, 220), font=fl)
        for c_idx, cname in enumerate(cols):
            x0 = pad + lbl_w + c_idx * (cell_w + pad)
            rgba, entry = all_snaps[cid][cname]
            fh, fw = rgba.shape[:2]
            bg = Image.new("RGBA", (fw, fh), (255, 248, 234, 255))
            bg.alpha_composite(Image.fromarray(rgba, mode="RGBA"))
            d = ImageDraw.Draw(bg)
            draw_cross(d, tuple(entry["back"]["xy"]), (155, 95, 225), r=7)
            draw_cross(d, tuple(entry["body"]["xy"]), (40, 175, 95), r=8)
            draw_cross(d, tuple(entry["neck"]["xy"]), (235, 165, 20), r=8)
            draw_cross(d, tuple(entry["head"]["xy"]), (230, 55, 75), r=9)

            sc = min((cell_w - 10) / fw, (cell_h - 32) / fh)
            nw, nh = max(1, int(round(fw * sc))), max(1, int(round(fh * sc)))
            disp = bg.convert("RGB").resize((nw, nh), Image.Resampling.LANCZOS)
            tile = Image.new("RGB", (cell_w, cell_h), (246, 238, 224))
            tile.paste(disp, ((cell_w - nw) // 2, 22 + (cell_h - 28 - nh) // 2))
            td = ImageDraw.Draw(tile)
            hxy = entry["head"]["xy"]
            nxy = entry["neck"]["xy"]
            td.text((6, 4), f"{cname} | H({hxy[0]},{hxy[1]}) N({nxy[0]},{nxy[1]})", fill=(70, 48, 42), font=fs)
            canvas.paste(tile, (x0, y0))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    data = json.loads(ANCHORS_PATH.read_text(encoding="utf-8"))
    chars = data.setdefault("characters", {})
    all_snaps = {}

    for cid, spec in CAT_SPECS.items():
        view_obj, qa_snaps = build_cat_anchors(cid, spec)
        chars[cid] = view_obj
        all_snaps[cid] = qa_snaps
        c_counts = {k: v["frame_count"] for k, v in view_obj["views"]["gameplay"]["clips"].items()}
        print(f"[ANCHORS] {cid:<12} clips={c_counts}")

    ANCHORS_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    qa_path = QA_DIR / "frame_anchors_qa.png"
    make_qa_image(all_snaps, qa_path)
    print(f"Updated: {ANCHORS_PATH} (total characters: {len(chars)})")
    print(f"Saved QA: {qa_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
