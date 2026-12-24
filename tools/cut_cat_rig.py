#!/usr/bin/env python3
"""
Cat Puzzle Web - Nano Banana Parts Sheet Cutout & Auto-Aligner for calico_1x2 (horiz + vert)
Reads:
  - raw_assets/calico_1x2_parts_horiz.jpg (body, tail, ear_l, ear_r; paws omitted as body has integrated paws)
  - raw_assets/calico_1x2_parts_vert.jpg  (vertical 1x2 body, tail, ear_l, ear_r)
  - raw_assets/calico_1x2_faces_2x2.jpg   (2x2 grid: face_awake, face_blink, face_sleep, face_judge)

Outputs same-canvas RGBA PNGs + parts_manifest.json + dual-BG QA previews:
  - assets/cats/1x2/calico_1x2/parts/       (horiz, 384x230)
  - assets/cats/1x2/calico_1x2/parts_vert/  (vert,  230x384)
  - raw_assets/_preview_calico_horiz.png
  - raw_assets/_preview_calico_vert.png
"""

from __future__ import annotations

import json
from pathlib import Path
from typing import Dict, List, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw


def remove_white_bg_clean(img: Image.Image, white_dist_thr: float = 28.0) -> Image.Image:
    """Exterior flood-fill pure white #FFFFFF removal + 0.75px soft alpha + color decontamination."""
    rgb = np.array(img.convert("RGB"), dtype=np.uint8)
    h, w = rgb.shape[:2]
    rgb_f = rgb.astype(np.float32)
    dist_white = np.sqrt(np.sum((255.0 - rgb_f) ** 2, axis=2))
    is_barrier = dist_white > white_dist_thr

    non_barrier = (~is_barrier).astype(np.uint8)
    _n, labels = cv2.connectedComponents(non_barrier, connectivity=4)
    edge_labels = set(np.unique(labels[0, :]).tolist())
    edge_labels.update(np.unique(labels[-1, :]).tolist())
    edge_labels.update(np.unique(labels[:, 0]).tolist())
    edge_labels.update(np.unique(labels[:, -1]).tolist())
    edge_labels.discard(0)

    fg_mask = (~np.isin(labels, list(edge_labels))).astype(np.uint8)
    kernel3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg_mask, kernel3, iterations=1)
    outer_rim = (fg_mask == 1) & (eroded1 == 0)

    alpha_f = fg_mask.astype(np.float32) * 255.0
    if np.any(outer_rim):
        rim_a = np.clip((dist_white - 10.0) / 40.0, 0.0, 1.0) * 255.0
        alpha_f[outer_rim] = rim_a[outer_rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.7, sigmaY=0.7)
    alpha_final = np.where(eroded1 == 1, 255.0, alpha_blur)
    alpha_final = np.where(alpha_final < 14.0, 0.0, alpha_final)
    alpha_u8 = np.clip(np.round(alpha_final), 0, 255).astype(np.uint8)

    # Color decontamination on semi-transparent outer edge
    solid_mask = (alpha_u8 >= 245).astype(np.float32)
    decon = rgb_f.copy()
    semi = (alpha_u8 > 0) & (alpha_u8 < 245)
    if np.any(semi):
        k5 = cv2.getGaussianKernel(5, 1.2)
        k5_2d = k5 @ k5.T
        wsum = cv2.filter2D(solid_mask, cv2.CV_32F, k5_2d)
        for ch in range(3):
            csum = cv2.filter2D(rgb_f[:, :, ch] * solid_mask, cv2.CV_32F, k5_2d)
            valid = semi & (wsum > 1e-4)
            decon[:, :, ch][valid] = csum[valid] / wsum[valid]

    out = np.dstack([np.clip(np.round(decon), 0, 255).astype(np.uint8), alpha_u8])
    return Image.fromarray(out, mode="RGBA")


def crop_rgba(im: Image.Image) -> Image.Image:
    bbox = im.getbbox()
    return im.crop(bbox) if bbox else im


def place_centered(
    canvas_size: Tuple[int, int],
    part: Image.Image,
    center_xy: Tuple[float, float],
    scale: float = 1.0,
    rot_deg: float = 0.0,
) -> Image.Image:
    """Scale, rotate, and paste part onto full same-size RGBA canvas centered at center_xy."""
    nw = max(1, int(round(part.width * scale)))
    nh = max(1, int(round(part.height * scale)))
    p = part.resize((nw, nh), Image.Resampling.LANCZOS)
    if abs(rot_deg) > 0.01:
        p = p.rotate(-rot_deg, resample=Image.Resampling.BICUBIC, expand=True)
    canvas = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    ox = int(round(center_xy[0] - p.width * 0.5))
    oy = int(round(center_xy[1] - p.height * 0.5))
    canvas.alpha_composite(p, (ox, oy))
    return canvas


def extract_faces_2x2(faces_path: Path) -> Dict[str, Image.Image]:
    """Extract all 4 face expressions preserving exact shared nose/eye alignment across quadrants."""
    src = Image.open(faces_path).convert("RGB")
    w, h = src.size
    hw, hh = w // 2, h // 2
    quads = {
        "face_awake": src.crop((0, 0, hw, hh)),
        "face_blink": src.crop((hw, 0, w, hh)),
        "face_sleep": src.crop((0, hh, hw, h)),
        "face_judge": src.crop((hw, hh, w, h)),
    }
    cleaned = {k: remove_white_bg_clean(v, white_dist_thr=30.0) for k, v in quads.items()}
    # Use union bbox of all 4 quadrants so eye/nose alignment never jitters between expressions!
    boxes = [im.getbbox() for im in cleaned.values() if im.getbbox() is not None]
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes)
    y1 = max(b[3] for b in boxes)
    return {k: im.crop((x0, y0, x1, y1)) for k, im in cleaned.items()}


def rotate_around_pivot(part: Image.Image, angle_deg: float, pivot: Tuple[float, float]) -> Image.Image:
    return part.rotate(-angle_deg, resample=Image.Resampling.BICUBIC, center=pivot)


def build_rig_preview(
    parts: Dict[str, Image.Image],
    manifest: dict,
    out_path: Path,
) -> None:
    w, h = manifest["canvas_size"]
    pad = 16
    label_h = 22
    part_order = ["body", "tail", "ear_l", "ear_r", "face_awake", "face_blink", "face_sleep", "face_judge"]
    cols = 4
    total_rows = 4
    cw = pad + cols * (w + pad)
    ch = pad + total_rows * (h + label_h + pad)
    canvas = Image.new("RGBA", (cw, ch), (22, 19, 40, 255))
    draw = ImageDraw.Draw(canvas)

    # Top 2 rows: individual layers on #1E1A3D with pivot dots
    for idx, pname in enumerate(part_order):
        col = idx % cols
        row = idx // cols
        ox = pad + col * (w + pad)
        oy = pad + row * (h + label_h + pad)
        draw.text((ox, oy), f"{pname}.png", fill=(235, 228, 255, 255))
        by = oy + label_h
        draw.rectangle([ox, by, ox + w - 1, by + h - 1], fill=(30, 26, 61, 255), outline=(120, 110, 180, 180))
        canvas.alpha_composite(parts[pname], (ox, by))
        pinfo = manifest["parts"].get(pname, {})
        if "pivot_px" in pinfo:
            px, py = pinfo["pivot_px"]
            draw.ellipse([ox + px - 4, by + py - 4, ox + px + 4, by + py + 4], fill=(255, 90, 150, 255), outline=(255, 255, 255, 255))

    # Bottom 2 rows: assembled poses honoring manifest z_order on Dark & Cream BG
    tail_p = tuple(manifest["parts"]["tail"]["pivot_px"])
    ear_l_p = tuple(manifest["parts"]["ear_l"]["pivot_px"])
    ear_r_p = tuple(manifest["parts"]["ear_r"]["pivot_px"])
    z_list = sorted(
        [(manifest["parts"][k]["z_order"], k) for k in ("body", "tail", "ear_l", "ear_r")],
        key=lambda x: x[0],
    )

    tests = [
        ("Awake Tail -15", -15.0, 7.0, "face_awake"),
        ("Blink Neutral", 0.0, 0.0, "face_blink"),
        ("Judge Tail +15", 15.0, -8.0, "face_judge"),
        ("Sleep + Ears", 6.0, -6.0, "face_sleep"),
    ]
    for bg_row, (bg_name, bg_col) in enumerate([("Dark", (30, 26, 61, 255)), ("Cream", (242, 223, 196, 255))]):
        row = 2 + bg_row
        for col, (tlabel, t_ang, e_ang, f_key) in enumerate(tests):
            ox = pad + col * (w + pad)
            oy = pad + row * (h + label_h + pad)
            draw.text((ox, oy), f"{tlabel} ({bg_name})", fill=(235, 228, 255, 255))
            by = oy + label_h
            draw.rectangle([ox, by, ox + w - 1, by + h - 1], fill=bg_col, outline=(140, 130, 190, 180))
            comp = Image.new("RGBA", (w, h), (0, 0, 0, 0))
            for _z, k in z_list:
                if k == "tail":
                    comp.alpha_composite(rotate_around_pivot(parts["tail"], t_ang, tail_p))
                elif k == "ear_l":
                    comp.alpha_composite(rotate_around_pivot(parts["ear_l"], e_ang, ear_l_p))
                elif k == "ear_r":
                    comp.alpha_composite(rotate_around_pivot(parts["ear_r"], -e_ang, ear_r_p))
                else:
                    comp.alpha_composite(parts[k])
            comp.alpha_composite(parts[f_key])
            canvas.alpha_composite(comp, (ox, by))

    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


def build_horiz_rig(root: Path, faces: Dict[str, Image.Image]) -> None:
    sheet_path = root / "raw_assets" / "calico_1x2_parts_horiz.jpg"
    src = Image.open(sheet_path).convert("RGB")
    sw, sh = src.size

    # Crop 4 regions from user's uploaded calico_1x2_parts_horiz.jpg (omit separate paws)
    body_raw = crop_rgba(remove_white_bg_clean(src.crop((0, 0, int(sw * 0.62), sh))))
    tail_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.64), 0, sw, int(sh * 0.36)))))
    ear_l_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.62), int(sh * 0.36), int(sw * 0.80), int(sh * 0.72)))))
    ear_r_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.80), int(sh * 0.36), sw, int(sh * 0.72)))))

    # Canvas 384x230 (matches 1x2 horizontal ratio with comfy headroom for ears & wagging tail)
    cw, ch = 384, 230
    body_scale = 342.0 / max(1, body_raw.width)
    body_cx, body_cy = cw * 0.50, ch * 0.56

    parts: Dict[str, Image.Image] = {}
    parts["body"] = place_centered((cw, ch), body_raw, (body_cx, body_cy), scale=body_scale)
    # Tail tucked on bottom-right flank (z_order=2 in front of flank, cream root overlaps right haunch)
    parts["tail"] = place_centered((cw, ch), tail_raw, (cw * 0.74, ch * 0.77), scale=body_scale * 0.90, rot_deg=4.0)
    # Trim lower cheek flap off ear_r_raw so only the clean ear triangle + soft overlap base remains
    ear_r_arr = np.array(ear_r_raw, dtype=np.uint8)
    eh, ew = ear_r_arr.shape[:2]
    ear_r_arr[int(eh * 0.72):, :, 3] = 0
    ear_r_clean = crop_rgba(Image.fromarray(ear_r_arr, mode="RGBA"))

    # ear_l behind head (z=0), ear_r cleanly perched at upper-right brow (z=3)
    parts["ear_l"] = place_centered((cw, ch), ear_l_raw, (cw * 0.165, ch * 0.255), scale=body_scale * 0.82, rot_deg=-4.0)
    parts["ear_r"] = place_centered((cw, ch), ear_r_clean, (cw * 0.405, ch * 0.260), scale=body_scale * 0.82, rot_deg=-4.0)

    # Align all 4 faces onto the left head dome (center ~(108, 122), width ~134px)
    face_scale = 136.0 / max(1, faces["face_awake"].width)
    for fname, fim in faces.items():
        parts[fname] = place_centered((cw, ch), fim, (cw * 0.285, ch * 0.535), scale=face_scale)

    out_dir = root / "assets" / "cats" / "1x2" / "calico_1x2" / "parts"
    out_dir.mkdir(parents=True, exist_ok=True)
    for k, im in parts.items():
        im.save(out_dir / f"{k}.png", format="PNG", optimize=True)

    def uv(px: int, py: int) -> List[float]:
        return [round(px / cw, 4), round(py / ch, 4)]

    manifest = {
        "skin_id": "calico_1x2",
        "shape_id": "1x2",
        "orientation": "horiz",
        "canvas_size": [cw, ch],
        "outline_hex": "#4B2B28",
        "paws_separated": False,
        "paws_note": "Omitted separate paws per spec because body.png already includes clean tucked loaf paws.",
        "parts": {
            "ear_l": {"file": "ear_l.png", "pivot_px": [64, 72], "pivot_uv": uv(64, 72), "z_order": 0},
            "body": {"file": "body.png", "pivot_px": [cw // 2, ch], "pivot_uv": uv(cw // 2, ch), "z_order": 1},
            "tail": {"file": "tail.png", "pivot_px": [324, 152], "pivot_uv": uv(324, 152), "z_order": 2},
            "ear_r": {"file": "ear_r.png", "pivot_px": [158, 86], "pivot_uv": uv(158, 86), "z_order": 3},
            "face_awake": {"file": "face_awake.png", "pivot_px": [110, 123], "pivot_uv": uv(110, 123), "z_order": 4},
            "face_blink": {"file": "face_blink.png", "pivot_px": [110, 123], "pivot_uv": uv(110, 123), "z_order": 4},
            "face_sleep": {"file": "face_sleep.png", "pivot_px": [110, 123], "pivot_uv": uv(110, 123), "z_order": 4},
            "face_judge": {"file": "face_judge.png", "pivot_px": [110, 123], "pivot_uv": uv(110, 123), "z_order": 4},
        },
    }
    with (out_dir / "parts_manifest.json").open("w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    build_rig_preview(parts, manifest, root / "raw_assets" / "_preview_calico_horiz.png")
    print(f"[OK] calico_1x2 HORIZ: {len(parts)} layers -> {out_dir} ({cw}x{ch})")


def build_vert_rig(root: Path, faces: Dict[str, Image.Image]) -> None:
    sheet_path = root / "raw_assets" / "calico_1x2_parts_vert.jpg"
    src = Image.open(sheet_path).convert("RGB")
    sw, sh = src.size

    body_raw = crop_rgba(remove_white_bg_clean(src.crop((0, 0, int(sw * 0.52), sh))))
    tail_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.54), 0, sw, int(sh * 0.45)))))
    ear_l_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.52), int(sh * 0.45), int(sw * 0.74), int(sh * 0.74)))))
    ear_r_raw = crop_rgba(remove_white_bg_clean(src.crop((int(sw * 0.74), int(sh * 0.45), sw, int(sh * 0.74)))))

    # Canvas 230x384 (1x2 vertical portrait: head at top cell, body down to bottom cell)
    cw, ch = 230, 384
    body_scale = 330.0 / max(1, body_raw.height)
    body_cx, body_cy = cw * 0.46, ch * 0.535

    parts: Dict[str, Image.Image] = {}
    parts["body"] = place_centered((cw, ch), body_raw, (body_cx, body_cy), scale=body_scale)
    # Tail tucked behind lower-right hip (z_order=0), wagging cheerfully out to the right
    parts["tail"] = place_centered((cw, ch), tail_raw, (cw * 0.78, ch * 0.77), scale=body_scale * 0.52, rot_deg=6.0)
    # Ears tucked BEHIND top head dome (z_order=0)
    parts["ear_l"] = place_centered((cw, ch), ear_l_raw, (cw * 0.24, ch * 0.14), scale=body_scale * 0.54, rot_deg=-8.0)
    parts["ear_r"] = place_centered((cw, ch), ear_r_raw, (cw * 0.68, ch * 0.14), scale=body_scale * 0.54, rot_deg=8.0)

    # Align all 4 faces cleanly onto the upper head dome (center ~(106, 108), width ~116px)
    face_scale = 114.0 / max(1, faces["face_awake"].width)
    for fname, fim in faces.items():
        parts[fname] = place_centered((cw, ch), fim, (cw * 0.46, ch * 0.285), scale=face_scale)

    out_dir = root / "assets" / "cats" / "1x2" / "calico_1x2" / "parts_vert"
    out_dir.mkdir(parents=True, exist_ok=True)
    for k, im in parts.items():
        im.save(out_dir / f"{k}.png", format="PNG", optimize=True)

    def uv(px: int, py: int) -> List[float]:
        return [round(px / cw, 4), round(py / ch, 4)]

    manifest = {
        "skin_id": "calico_1x2",
        "shape_id": "1x2",
        "orientation": "vert",
        "canvas_size": [cw, ch],
        "outline_hex": "#4B2B28",
        "paws_separated": False,
        "paws_note": "Tucked loaf paws integrated cleanly on vertical body.png.",
        "parts": {
            "tail": {"file": "tail.png", "pivot_px": [152, 326], "pivot_uv": uv(152, 326), "z_order": 0},
            "ear_l": {"file": "ear_l.png", "pivot_px": [62, 68], "pivot_uv": uv(62, 68), "z_order": 0},
            "ear_r": {"file": "ear_r.png", "pivot_px": [150, 68], "pivot_uv": uv(150, 68), "z_order": 0},
            "body": {"file": "body.png", "pivot_px": [cw // 2, ch], "pivot_uv": uv(cw // 2, ch), "z_order": 1},
            "face_awake": {"file": "face_awake.png", "pivot_px": [106, 110], "pivot_uv": uv(106, 110), "z_order": 4},
            "face_blink": {"file": "face_blink.png", "pivot_px": [106, 110], "pivot_uv": uv(106, 110), "z_order": 4},
            "face_sleep": {"file": "face_sleep.png", "pivot_px": [106, 110], "pivot_uv": uv(106, 110), "z_order": 4},
            "face_judge": {"file": "face_judge.png", "pivot_px": [106, 110], "pivot_uv": uv(106, 110), "z_order": 4},
        },
    }
    with (out_dir / "parts_manifest.json").open("w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)

    build_rig_preview(parts, manifest, root / "raw_assets" / "_preview_calico_vert.png")
    print(f"[OK] calico_1x2 VERT:  {len(parts)} layers -> {out_dir} ({cw}x{ch})")


def main() -> int:
    root = Path(__file__).resolve().parent.parent
    faces = extract_faces_2x2(root / "raw_assets" / "calico_1x2_faces_2x2.jpg")
    build_horiz_rig(root, faces)
    build_vert_rig(root, faces)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
