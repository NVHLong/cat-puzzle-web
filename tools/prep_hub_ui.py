import json
import math
import pathlib
import sys
from typing import Dict, List, Optional, Tuple

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

UI_SRC = pathlib.Path(r"D:\GameAI\ui")
OUT_ROOT = pathlib.Path(r"D:\GameAI\cat-puzzle-web\assets\ui\hub")
QA_ROOT = pathlib.Path(r"D:\GameAI\cat-puzzle-web\raw_assets\anim_qa")


def chroma_key_exterior_green(
    bgr: np.ndarray,
    wm_rect_frac: Optional[Tuple[float, float, float, float]] = (0.88, 0.82, 1.0, 1.0),
    g_dom_thr: float = 42.0,
) -> np.ndarray:
    """Exterior-only #00FF00 chroma-key + soft AA edge + 2px rim-only despill.
    Preserves interior muted greens (nav_play, node_green, check, speaker, mint capsule, vines)."""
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

    # Strict neon chroma-key green
    is_green_raw = (g_dom > g_dom_thr) & (H >= 40) & (H <= 82) & (S >= 110) & (V >= 70)

    _n_g, g_labels = cv2.connectedComponents(is_green_raw.astype(np.uint8), connectivity=4)
    border_labels = set()
    border_labels.update(np.unique(g_labels[0, :]).tolist())
    border_labels.update(np.unique(g_labels[h - 1, :]).tolist())
    border_labels.update(np.unique(g_labels[:, 0]).tolist())
    border_labels.update(np.unique(g_labels[:, w - 1]).tolist())
    border_labels.discard(0)
    is_green = np.isin(g_labels, list(border_labels)) if border_labels else is_green_raw
    fg = (~is_green).astype(np.uint8)

    if wm_rect_frac is not None:
        x0 = int(round(w * wm_rect_frac[0]))
        y0 = int(round(h * wm_rect_frac[1]))
        x1 = int(round(w * wm_rect_frac[2]))
        y1 = int(round(h * wm_rect_frac[3]))
        fg[y0:y1, x0:x1] = 0

    k3 = np.ones((3, 3), np.uint8)
    eroded1 = cv2.erode(fg, k3, iterations=1)
    rim = (fg == 1) & (eroded1 == 0)

    alpha_f = fg.astype(np.float32) * 255.0
    if np.any(rim):
        rim_a = np.clip((g_dom_thr + 2.0 - g_dom) / (g_dom_thr + 2.0), 0.0, 1.0) * 255.0
        alpha_f[rim] = rim_a[rim]

    alpha_blur = cv2.GaussianBlur(alpha_f, (0, 0), sigmaX=0.6, sigmaY=0.6)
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

    solid = (alpha_u8 >= 245).astype(np.float32)
    semi = (alpha_u8 > 0) & (alpha_u8 < 245)
    if np.any(semi):
        k5 = cv2.getGaussianKernel(5, 1.05)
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


def punch_interior_green_holes(rgba: np.ndarray, g_dom_thr: float = 75.0) -> np.ndarray:
    """Also remove bright pure #00FF00 interior holes (like inside gacha rings or trophy handles)."""
    rgb = rgba[:, :, :3]
    alpha = rgba[:, :, 3].copy()
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    H = hsv[:, :, 0].astype(np.int32)
    S = hsv[:, :, 1].astype(np.int32)
    V = hsv[:, :, 2].astype(np.int32)
    r = rgb[:, :, 0].astype(np.float32)
    g = rgb[:, :, 1].astype(np.float32)
    b = rgb[:, :, 2].astype(np.float32)
    g_dom = g - np.maximum(r, b)
    pure_hole = (g_dom > g_dom_thr) & (H >= 48) & (H <= 72) & (S >= 180) & (V >= 150)
    if np.any(pure_hole):
        # Slight soft edge
        hole_u8 = pure_hole.astype(np.uint8)
        dil = cv2.dilate(hole_u8, np.ones((3, 3), np.uint8), iterations=1)
        rim = (dil == 1) & (hole_u8 == 0)
        alpha[pure_hole] = 0
        alpha[rim] = np.minimum(alpha[rim], 140)
        out = rgba.copy()
        out[:, :, 3] = alpha
        # Despill rim around hole
        out_r = out[:, :, 0].astype(np.float32)
        out_g = out[:, :, 1].astype(np.float32)
        out_b = out[:, :, 2].astype(np.float32)
        out_g[rim] = np.minimum(out_g[rim], np.maximum(out_r[rim], out_b[rim]) * 0.96 + 4.0)
        out[:, :, 1] = np.clip(np.round(out_g), 0, 255).astype(np.uint8)
        return out
    return rgba


def trim_and_save(
    rgba: np.ndarray,
    out_path: pathlib.Path,
    max_dim: int,
    pad: int = 4,
    quality: int = 90,
) -> Tuple[Image.Image, float]:
    ys, xs = np.where(rgba[:, :, 3] > 20)
    if ys.size == 0 or xs.size == 0:
        raise RuntimeError(f"Empty crop for {out_path.name}")
    crop = rgba[int(ys.min()):int(ys.max()) + 1, int(xs.min()):int(xs.max()) + 1]
    im = Image.fromarray(crop, mode="RGBA")
    cw, ch = im.size
    inner = max(16, max_dim - pad * 2)
    scale = min(1.0, inner / max(cw, ch))
    nw = max(1, int(round(cw * scale)))
    nh = max(1, int(round(ch * scale)))
    if nw != cw or nh != ch:
        im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (nw + pad * 2, nh + pad * 2), (0, 0, 0, 0))
    canvas.paste(im, (pad, pad))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path, format="WEBP", quality=quality, alpha_quality=100, method=6)
    return canvas, out_path.stat().st_size / 1024.0


def extract_components_sorted(
    rgba: np.ndarray,
    expected: int,
    row_breaks_frac: List[float],
    min_area: int = 1200,
    close_px: int = 9,
) -> List[np.ndarray]:
    """Extract connected components, drop watermark outliers automatically, sort by row then left->right."""
    mask = (rgba[:, :, 3] > 24).astype(np.uint8)
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close_px, close_px))
    grouped = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, k)
    n_cc, labels, stats, centroids = cv2.connectedComponentsWithStats(grouped, connectivity=8)

    comps = []
    for idx in range(1, n_cc):
        area = int(stats[idx, cv2.CC_STAT_AREA])
        if area < min_area:
            continue
        x = int(stats[idx, cv2.CC_STAT_LEFT])
        y = int(stats[idx, cv2.CC_STAT_TOP])
        bw = int(stats[idx, cv2.CC_STAT_WIDTH])
        bh = int(stats[idx, cv2.CC_STAT_HEIGHT])
        cx, cy = float(centroids[idx][0]), float(centroids[idx][1])
        comps.append((area, idx, (x, y, bw, bh), cx, cy))

    comps.sort(key=lambda c: c[0], reverse=True)
    if len(comps) < expected:
        raise RuntimeError(f"Expected {expected} components, found {len(comps)}")
    comps = comps[:expected]

    h = rgba.shape[0]
    row_bins: List[List] = [[] for _ in range(len(row_breaks_frac) + 1)]
    for item in comps:
        cy_f = item[4] / float(h)
        r_idx = 0
        for brk in row_breaks_frac:
            if cy_f > brk:
                r_idx += 1
        row_bins[r_idx].append(item)

    ordered: List[np.ndarray] = []
    for rbin in row_bins:
        rbin.sort(key=lambda c: c[3])
        for _area, idx, (x, y, bw, bh), _cx, _cy in rbin:
            crop = rgba[y:y + bh, x:x + bw].copy()
            cmask = (labels[y:y + bh, x:x + bw] == idx)
            crop[~cmask, 3] = 0
            ordered.append(crop)
    return ordered


def save_rgb_clean(
    src_path: pathlib.Path,
    out_path: pathlib.Path,
    max_w: int,
    max_h: int,
    crop_frac: Optional[Tuple[float, float, float, float]] = None,
    wm_blackout_frac: Optional[Tuple[float, float, float, float]] = None,
    quality: int = 86,
) -> Tuple[Tuple[int, int], float]:
    im = Image.open(src_path).convert("RGB")
    if wm_blackout_frac is not None:
        arr = np.array(im)
        hh, ww = arr.shape[:2]
        x0, y0 = int(ww * wm_blackout_frac[0]), int(hh * wm_blackout_frac[1])
        x1, y1 = int(ww * wm_blackout_frac[2]), int(hh * wm_blackout_frac[3])
        arr[y0:y1, x0:x1] = 0
        im = Image.fromarray(arr, mode="RGB")
    if crop_frac is not None:
        ww, hh = im.size
        im = im.crop((
            int(round(ww * crop_frac[0])),
            int(round(hh * crop_frac[1])),
            int(round(ww * crop_frac[2])),
            int(round(hh * crop_frac[3])),
        ))
    w, h = im.size
    sc = min(1.0, max_w / w, max_h / h)
    nw, nh = max(1, int(round(w * sc))), max(1, int(round(h * sc)))
    if nw != w or nh != h:
        im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    im.save(out_path, format="WEBP", quality=quality, method=6)
    return im.size, out_path.stat().st_size / 1024.0


def pack_static_ui() -> Tuple[List[Tuple[str, Image.Image, float]], float]:
    qa_items: List[Tuple[str, Image.Image, float]] = []
    total_kb = 0.0

    def record(name: str, im: Image.Image, kb: float):
        nonlocal total_kb
        total_kb += kb
        qa_items.append((name, im, kb))

    # 1. Home Floor (seamless tile, no watermark) & World Map 4-room BG
    sz_f, kb_f = save_rgb_clean(
        UI_SRC / "Wooden_plank_floor_texture_1b775e32.png",
        OUT_ROOT / "home" / "floor_home_wood.webp",
        max_w=512, max_h=512, quality=84,
    )
    total_kb += kb_f
    print(f"[RGB] floor_home_wood.webp       {sz_f[0]}x{sz_f[1]}  {kb_f:.1f} KB")

    sz_m, kb_m = save_rgb_clean(
        UI_SRC / "Gemini_Generated_Image_7ab70a4388fe0b73.png_bbc57ecd.png",
        OUT_ROOT / "map" / "map_bg_4rooms.webp",
        max_w=720, max_h=1280, quality=86,
    )
    total_kb += kb_m
    print(f"[RGB] map_bg_4rooms.webp         {sz_m[0]}x{sz_m[1]}  {kb_m:.1f} KB")

    # 2. Dark-BG blend_add effects (mask out bottom-right star watermark)
    sz_b, kb_b = save_rgb_clean(
        UI_SRC / "gacha" / "Game_reward_light_burst_effect_07ce2ccf.png",
        OUT_ROOT / "gacha" / "reward_burst.webp",
        max_w=640, max_h=360, wm_blackout_frac=(0.86, 0.72, 1.0, 1.0), quality=84,
    )
    total_kb += kb_b
    print(f"[RGB] reward_burst.webp          {sz_b[0]}x{sz_b[1]}  {kb_b:.1f} KB")

    sz_g, kb_g = save_rgb_clean(
        UI_SRC / "gacha" / "Glass_sphere_reflection_game_effect_cbc2c0a4.png",
        OUT_ROOT / "gacha" / "glass_reflection.webp",
        max_w=420, max_h=420, wm_blackout_frac=(0.76, 0.76, 1.0, 1.0), quality=88,
    )
    total_kb += kb_g
    print(f"[RGB] glass_reflection.webp      {sz_g[0]}x{sz_g[1]}  {kb_g:.1f} KB")

    # 3. Single chroma-key sheets
    rug_rgba = chroma_key_exterior_green(
        cv2.imread(str(UI_SRC / "sheet" / "Plush_oval_area_rug_7336e33c.png")),
        wm_rect_frac=(0.85, 0.78, 1.0, 1.0),
    )
    im, kb = trim_and_save(rug_rgba, OUT_ROOT / "home" / "rug_oval_lavender.webp", 640, pad=6, quality=90)
    record("rug_oval_lavender", im, kb)

    album_rgba = chroma_key_exterior_green(
        cv2.imread(str(UI_SRC / "sheet" / "Scrapbook_album_cover_mockup_375342b5.png")),
        wm_rect_frac=(0.77, 0.80, 1.0, 1.0),
    )
    im, kb = trim_and_save(album_rgba, OUT_ROOT / "album" / "album_book_open.webp", 720, pad=6, quality=90)
    record("album_book_open", im, kb)

    # 4. Component-based chroma-key sheets
    def cut_sheet(
        rel_path: str,
        names_and_specs: List[Tuple[str, pathlib.Path, int]],
        row_breaks: List[float],
        wm_rect: Optional[Tuple[float, float, float, float]] = (0.86, 0.80, 1.0, 1.0),
        punch_holes: bool = False,
        min_area: int = 1200,
    ):
        bgr = cv2.imread(str(UI_SRC / rel_path))
        rgba = chroma_key_exterior_green(bgr, wm_rect_frac=wm_rect)
        if punch_holes:
            rgba = punch_interior_green_holes(rgba)
        crops = extract_components_sorted(rgba, len(names_and_specs), row_breaks, min_area=min_area)
        for (nm, dest, mdim), crop in zip(names_and_specs, crops):
            im_c, kb_c = trim_and_save(crop, dest / f"{nm}.webp", mdim, pad=4, quality=90)
            record(nm, im_c, kb_c)

    # Gacha machine modular parts (3x2) - NO wm_rect (bottom-right ring extends to edge!), punch interior holes!
    cut_sheet(
        "gacha/Modular_gacha_machine_sprite_sheet_aab73155.png",
        [
            ("gacha_base", OUT_ROOT / "gacha", 360),
            ("gacha_lid", OUT_ROOT / "gacha", 340),
            ("gacha_ring_top", OUT_ROOT / "gacha", 240),
            ("gacha_knob", OUT_ROOT / "gacha", 160),
            ("gacha_door", OUT_ROOT / "gacha", 180),
            ("gacha_ring_bot", OUT_ROOT / "gacha", 280),
        ],
        row_breaks=[0.50],
        wm_rect=None,
        punch_holes=True,
    )

    # Gacha capsules (4 top + 3 bottom)
    cut_sheet(
        "gacha/Cat-ear_gacha_sprite_sheet_b85e2f68.png",
        [
            ("cap_mint", OUT_ROOT / "gacha", 128),
            ("cap_blue", OUT_ROOT / "gacha", 128),
            ("cap_pink", OUT_ROOT / "gacha", 128),
            ("cap_purple", OUT_ROOT / "gacha", 128),
            ("cap_gold", OUT_ROOT / "gacha", 144),
            ("cap_open_top", OUT_ROOT / "gacha", 220),
            ("cap_open_bot", OUT_ROOT / "gacha", 220),
        ],
        row_breaks=[0.49],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
    )

    # Card frames (2x2)
    cut_sheet(
        "gacha/Sprite_sheet_of_card_frames_e07e17b3.png",
        [
            ("card_r", OUT_ROOT / "gacha", 320),
            ("card_sr", OUT_ROOT / "gacha", 320),
            ("card_ssr", OUT_ROOT / "gacha", 340),
            ("banner_wood", OUT_ROOT / "gacha", 360),
        ],
        row_breaks=[0.50],
        wm_rect=(0.88, 0.78, 1.0, 1.0),
    )

    # Map UI sheet (4x2) - punch interior green hole inside padlock shackle; skip glowing node & open chest
    bgr_map = cv2.imread(str(UI_SRC / "map/Sprite_sheet_map_UI_design_d6af3a95.png"))
    rgba_map = chroma_key_exterior_green(bgr_map, wm_rect_frac=(0.87, 0.78, 1.0, 1.0))
    rgba_map = punch_interior_green_holes(rgba_map, g_dom_thr=70.0)
    crops_map = extract_components_sorted(rgba_map, 8, [0.49])
    map_specs = {
        0: ("node_green", 140),
        2: ("node_purple", 140),
        3: ("chest_closed", 150),
        5: ("icon_lock", 110),
        6: ("pin_cat_frame", 140),
        7: ("ribbon_cream", 220),
    }
    for idx, (nm, mdim) in map_specs.items():
        im_c, kb_c = trim_and_save(crops_map[idx], OUT_ROOT / "map" / f"{nm}.webp", mdim, pad=4, quality=90)
        record(nm, im_c, kb_c)

    # Clean replacement items + sleeping cat + silhouette (2x2)
    cut_sheet(
        "sheet/Game_sprite_sheet_of_items_e68ad5e9.png",
        [
            ("cat_sleep_cream_beret", OUT_ROOT / "cats", 280),
            ("cat_silhouette", OUT_ROOT / "album", 200),
            ("node_gold", OUT_ROOT / "map", 156),
            ("chest_open", OUT_ROOT / "map", 170),
        ],
        row_breaks=[0.50],
        wm_rect=(0.86, 0.78, 1.0, 1.0),
    )

    # Peeking cats (2x2)
    cut_sheet(
        "sheet/Chibi_cats_sprite_sheet_60e09193.png",
        [
            ("cat_peek_calico", OUT_ROOT / "cats", 280),
            ("cat_peek_grey", OUT_ROOT / "cats", 280),
            ("cat_peek_black", OUT_ROOT / "cats", 260),
            ("cat_peek_orange", OUT_ROOT / "cats", 260),
        ],
        row_breaks=[0.50],
        wm_rect=(0.88, 0.75, 1.0, 1.0),
    )

    # Bottom nav icons (keep 5a3a90c3, skip duplicate 04e6f844!) - punch tiny green hole inside shop stall
    cut_sheet(
        "sheet/Mobile_game_icon_sheet_design_5a3a90c3.png",
        [
            ("nav_shop", OUT_ROOT / "icons", 128),
            ("nav_gacha", OUT_ROOT / "icons", 128),
            ("nav_play", OUT_ROOT / "icons", 156),
            ("nav_cats", OUT_ROOT / "icons", 128),
            ("nav_rank", OUT_ROOT / "icons", 128),
        ],
        row_breaks=[0.49],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
        punch_holes=True,
    )

    # Wooden chrome sheet (2x2)
    cut_sheet(
        "sheet/Modular_UI_wooden_chrome_sheet_37840d65.png",
        [
            ("plaque_big", OUT_ROOT / "icons", 480),
            ("plaque_small", OUT_ROOT / "icons", 360),
            ("bar_wood_tile", OUT_ROOT / "icons", 480),
            ("bar_play_slot", OUT_ROOT / "icons", 280),
        ],
        row_breaks=[0.49],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
    )

    # Game icons sheet 1 (4x2)
    cut_sheet(
        "sheet/Game_icons_sprite_sheet_design_14aad08a.png",
        [
            ("coin_fish", OUT_ROOT / "icons", 96),
            ("coin_stack", OUT_ROOT / "icons", 112),
            ("icon_ticket", OUT_ROOT / "icons", 104),
            ("icon_yarn", OUT_ROOT / "icons", 96),
            ("btn_gear", OUT_ROOT / "icons", 112),
            ("btn_back", OUT_ROOT / "icons", 112),
            ("btn_close", OUT_ROOT / "icons", 112),
            ("btn_info", OUT_ROOT / "icons", 96),
        ],
        row_breaks=[0.49],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
    )

    # Game icons sheet 2 (4x2)
    cut_sheet(
        "sheet/Sprite_sheet_of_UI_icons_9372abdf.png",
        [
            ("icon_star_gold", OUT_ROOT / "icons", 112),
            ("icon_star_empty", OUT_ROOT / "icons", 112),
            ("paw_circle", OUT_ROOT / "icons", 88),
            ("icon_check", OUT_ROOT / "icons", 96),
            ("icon_music", OUT_ROOT / "icons", 96),
            ("icon_sound", OUT_ROOT / "icons", 96),
            ("icon_sun", OUT_ROOT / "icons", 96),
            ("icon_globe", OUT_ROOT / "icons", 96),
        ],
        row_breaks=[0.50],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
    )

    # Game props sheet (4x2) - punch interior holes for trophy handles!
    cut_sheet(
        "sheet/Sprite_sheet_of_game_props_b324f347.png",
        [
            ("awning_shop", OUT_ROOT / "icons", 360),
            ("rolled_rug", OUT_ROOT / "icons", 128),
            ("icon_crown", OUT_ROOT / "icons", 120),
            ("ring_binder_c", OUT_ROOT / "icons", 112),
            ("podium_wood", OUT_ROOT / "icons", 380),
            ("icon_trophy", OUT_ROOT / "icons", 160),
            ("icon_ad_clap", OUT_ROOT / "icons", 112),
            ("icon_yarn_pink", OUT_ROOT / "icons", 112),
        ],
        row_breaks=[0.49],
        wm_rect=(0.76, 0.80, 1.0, 1.0),
        punch_holes=True,
    )

    # Newly added reward icons sheet (4x2) - NO wm_rect touching ribbon_new!
    # Instead extract 9 components (8 real + 1 small star watermark) -> take top 8 by area!
    bgr_new = cv2.imread(str(UI_SRC / "sheet/Sprite_sheet_game_UI_icons_d7ddfde2.png"))
    rgba_new = chroma_key_exterior_green(bgr_new, wm_rect_frac=None)
    crops_new = extract_components_sorted(rgba_new, 8, [0.49], min_area=5000)
    new_specs = [
        ("icon_fish", OUT_ROOT / "icons", 112),
        ("bundle_hint_x3", OUT_ROOT / "icons", 160),
        ("badge_heart_r", OUT_ROOT / "icons", 96),
        ("badge_star_sr", OUT_ROOT / "icons", 96),
        ("medal_gold", OUT_ROOT / "icons", 120),
        ("medal_silver", OUT_ROOT / "icons", 108),
        ("medal_bronze", OUT_ROOT / "icons", 108),
        ("ribbon_new", OUT_ROOT / "icons", 160),
    ]
    for (nm, dest, mdim), crop in zip(new_specs, crops_new):
        im_c, kb_c = trim_and_save(crop, dest / f"{nm}.webp", mdim, pad=4, quality=90)
        record(nm, im_c, kb_c)

    # FX sheet (4x1): sparkles + purple star + confetti ribbon
    cut_sheet(
        "sheet/Sprite_sheet_of_reward_icons_0df762b8.png",
        [
            ("sparkle_gold", OUT_ROOT / "fx", 88),
            ("sparkle_white", OUT_ROOT / "fx", 88),
            ("star_purple", OUT_ROOT / "fx", 88),
            ("confetti_pink", OUT_ROOT / "fx", 88),
        ],
        row_breaks=[],
        wm_rect=(0.86, 0.78, 1.0, 1.0),
    )

    print(f"\n[STATIC] Packed {len(qa_items)} cutouts + 4 RGB backgrounds, total = {total_kb:.1f} KB")
    return qa_items, total_kb


def pack_animated_cats_from_mp4(
    mp4_path: pathlib.Path,
    out_dir: pathlib.Path,
    cat_specs: List[Tuple[str, Tuple[float, float, float, float], int]],
    sample_count: int = 12,
    fps_out: float = 10.0,
) -> Tuple[List[Tuple[str, List[Image.Image]]], float]:
    """Extract per-cat loopable WebP sprite sheets + JSON metadata from a multi-cat chroma-key MP4."""
    cap = cv2.VideoCapture(str(mp4_path))
    if not cap.isOpened():
        raise RuntimeError(f"Cannot open {mp4_path}")
    total_frames = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    fw_src = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    fh_src = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))

    indices = [int(round(i * (total_frames - 1) / float(sample_count))) for i in range(sample_count)]
    raw_frames: List[np.ndarray] = []
    for fi in indices:
        cap.set(cv2.CAP_PROP_POS_FRAMES, fi)
        ok, bgr = cap.read()
        if ok and bgr is not None:
            raw_frames.append(bgr)
    cap.release()

    qa_rows: List[Tuple[str, List[Image.Image]]] = []
    total_kb = 0.0
    out_dir.mkdir(parents=True, exist_ok=True)

    for cat_name, (x0f, y0f, x1f, y1f), max_dim in cat_specs:
        rx0, ry0 = int(round(fw_src * x0f)), int(round(fh_src * y0f))
        rx1, ry1 = int(round(fw_src * x1f)), int(round(fh_src * y1f))

        keyed_rois: List[np.ndarray] = []
        ux0, uy0, ux1, uy1 = 99999, 99999, 0, 0
        for bgr in raw_frames:
            sub = bgr[ry0:ry1, rx0:rx1].copy()
            # Keep bottom-right corner star watermark out of gacha_cream / home_orange
            wm_local = None
            if cat_name == "gacha_cream":
                wm_local = (0.80, 0.78, 1.0, 1.0)
            rgba = chroma_key_exterior_green(sub, wm_rect_frac=wm_local, g_dom_thr=40.0)
            # Clear pure #00FF00 enclosed gaps between swinging tail & body (e.g. gacha_calico / gacha_cream)
            rgba = punch_interior_green_holes(rgba, g_dom_thr=68.0)
            # Keep largest connected component(s) close to cat (drop isolated tiny watermark specks)
            m = (rgba[:, :, 3] > 20).astype(np.uint8)
            k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (15, 15))
            grp = cv2.morphologyEx(m, cv2.MORPH_CLOSE, k)
            n_cc, lab, st, _ = cv2.connectedComponentsWithStats(grp, connectivity=8)
            if n_cc > 2:
                best = 1 + int(np.argmax(st[1:, cv2.CC_STAT_AREA]))
                keep = (lab == best)
                rgba[~keep, 3] = 0
            keyed_rois.append(rgba)
            ys, xs = np.where(rgba[:, :, 3] > 20)
            if ys.size > 0:
                ux0 = min(ux0, int(xs.min()))
                uy0 = min(uy0, int(ys.min()))
                ux1 = max(ux1, int(xs.max()) + 1)
                uy1 = max(uy1, int(ys.max()) + 1)

        pad = 4
        uw, uh = max(1, ux1 - ux0), max(1, uy1 - uy0)
        sc = min(1.0, (max_dim - pad * 2) / max(uw, uh))
        cw = max(16, int(round(uw * sc)) + pad * 2)
        ch = max(16, int(round(uh * sc)) + pad * 2)
        cols = 4
        rows = int(math.ceil(len(keyed_rois) / float(cols)))
        sheet = Image.new("RGBA", (cw * cols, ch * rows), (0, 0, 0, 0))
        preview_frames: List[Image.Image] = []

        for idx, rgba in enumerate(keyed_rois):
            crop = rgba[uy0:uy1, ux0:ux1]
            im = Image.fromarray(crop, mode="RGBA")
            im = im.resize((max(1, int(round(uw * sc))), max(1, int(round(uh * sc)))), Image.Resampling.LANCZOS)
            cell_im = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
            cell_im.paste(im, (pad, pad))
            c = idx % cols
            r = idx // cols
            sheet.paste(cell_im, (c * cw, r * ch))
            if idx in (0, 3, 6, 9):
                preview_frames.append(cell_im)

        out_webp = out_dir / f"{cat_name}_sheet.webp"
        sheet.save(out_webp, format="WEBP", quality=90, alpha_quality=100, method=6)
        kb = out_webp.stat().st_size / 1024.0
        total_kb += kb

        # Save clean static frame 0 avatar/portrait too for Map/Rank reuse
        if cat_name.startswith("home_"):
            av_dir = OUT_ROOT / "avatars"
            av_dir.mkdir(parents=True, exist_ok=True)
            preview_frames[0].save(av_dir / f"{cat_name.replace('home_', 'av_')}.webp", format="WEBP", quality=90, alpha_quality=100)

        meta = {
            "name": cat_name,
            "frame_w": cw,
            "frame_h": ch,
            "cols": cols,
            "rows": rows,
            "frame_count": len(keyed_rois),
            "fps": fps_out,
            "loop": True,
            "foot_pivot_norm": [0.5, 0.94],
        }
        (out_dir / f"{cat_name}_meta.json").write_text(json.dumps(meta, indent=2), encoding="utf-8")
        print(f"[ANIM] {cat_name:<15} {cw}x{ch} x{len(keyed_rois)} ({cols}x{rows}) -> {kb:.1f} KB")
        qa_rows.append((cat_name, preview_frames))

    return qa_rows, total_kb


def make_checker(w: int, h: int, dark: bool) -> Image.Image:
    c1 = (42, 34, 58) if dark else (238, 232, 224)
    c2 = (54, 45, 74) if dark else (222, 214, 204)
    arr = np.zeros((h, w, 3), dtype=np.uint8)
    yy, xx = np.indices((h, w))
    m = ((xx // 12) + (yy // 12)) % 2 == 0
    arr[m] = c1
    arr[~m] = c2
    return Image.fromarray(arr, mode="RGB")


def save_static_qa(items: List[Tuple[str, Image.Image, float]], out_path: pathlib.Path) -> None:
    cols = 8
    rows = int(math.ceil(len(items) / float(cols)))
    cw, ch = 152, 140
    pad = 10
    hdr = 42
    W = pad + cols * (cw + pad)
    H = hdr + rows * (ch + pad) + pad
    canvas = Image.new("RGB", (W, H), (36, 30, 50))
    draw = ImageDraw.Draw(canvas)
    try:
        ft = ImageFont.truetype("arial.ttf", 19)
        fl = ImageFont.truetype("arial.ttf", 11)
    except Exception:
        ft = ImageFont.load_default()
        fl = ImageFont.load_default()
    draw.text((pad, 11), f"Hub UI Static Cutout QA — {len(items)} WebP assets (zero glow, watermark removed)", fill=(255, 248, 236), font=ft)
    for idx, (nm, im, kb) in enumerate(items):
        r, c = idx // cols, idx % cols
        x = pad + c * (cw + pad)
        y = hdr + r * (ch + pad)
        chk = make_checker(cw, ch - 20, dark=(idx % 2 == 1)).convert("RGBA")
        sc = min((cw - 14) / max(1, im.width), (ch - 32) / max(1, im.height))
        disp = im.resize((max(1, int(im.width * sc)), max(1, int(im.height * sc))), Image.Resampling.LANCZOS)
        chk.alpha_composite(disp, ((cw - disp.width) // 2, (chk.height - disp.height) // 2))
        canvas.paste(chk.convert("RGB"), (x, y))
        draw.text((x + 2, y + chk.height + 3), f"{nm} ({kb:.0f}K)", fill=(238, 232, 246), font=fl)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def save_anim_qa(rows_data: List[Tuple[str, List[Image.Image]]], out_path: pathlib.Path) -> None:
    cw, ch = 180, 180
    pad = 12
    lbl_w = 150
    hdr = 42
    W = pad + lbl_w + 4 * (cw + pad)
    H = hdr + len(rows_data) * (ch + pad) + pad
    canvas = Image.new("RGB", (W, H), (34, 28, 48))
    draw = ImageDraw.Draw(canvas)
    try:
        ft = ImageFont.truetype("arial.ttf", 19)
        fl = ImageFont.truetype("arial.ttf", 15)
    except Exception:
        ft = ImageFont.load_default()
        fl = ImageFont.load_default()
    draw.text((pad, 11), "Home (5 cats) & Gacha (2 cats) MP4 Sprite Sheet QA — frames 0, 3, 6, 9", fill=(255, 248, 236), font=ft)
    for r, (nm, frames) in enumerate(rows_data):
        y = hdr + r * (ch + pad)
        draw.text((pad, y + ch // 2 - 8), nm, fill=(248, 238, 224), font=fl)
        for c, fr in enumerate(frames):
            x = pad + lbl_w + c * (cw + pad)
            chk = make_checker(cw, ch, dark=(c % 2 == 1)).convert("RGBA")
            sc = min((cw - 14) / max(1, fr.width), (ch - 14) / max(1, fr.height))
            disp = fr.resize((max(1, int(fr.width * sc)), max(1, int(fr.height * sc))), Image.Resampling.LANCZOS)
            chk.alpha_composite(disp, ((cw - disp.width) // 2, (ch - disp.height) // 2))
            canvas.paste(chk.convert("RGB"), (x, y))
    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.save(out_path)


def main() -> int:
    qa_items, static_kb = pack_static_ui()
    save_static_qa(qa_items, QA_ROOT / "hub_ui_static_qa.png")

    print("\n--- Packing 2 MP4 Animation Loops ---")
    home_rows, home_kb = pack_animated_cats_from_mp4(
        UI_SRC / "sheet" / "Chibi_cats_idle_animation_loop_11c0fe79.mp4",
        OUT_ROOT / "home" / "cats",
        [
            ("home_cream", (0.04, 0.14, 0.36, 0.52), 200),
            ("home_calico", (0.36, 0.04, 0.65, 0.52), 210),
            ("home_grey", (0.64, 0.04, 0.96, 0.52), 220),
            ("home_black", (0.04, 0.52, 0.38, 0.96), 210),
            ("home_orange", (0.38, 0.50, 0.68, 0.96), 210),
        ],
        sample_count=12,
        fps_out=10.0,
    )
    gacha_rows, gacha_kb = pack_animated_cats_from_mp4(
        UI_SRC / "sheet" / "Chibi_cats_idle_animation_loop_1fec856a.mp4",
        OUT_ROOT / "gacha" / "cats",
        [
            ("gacha_calico", (0.04, 0.10, 0.42, 0.96), 240),
            ("gacha_cream", (0.60, 0.16, 0.96, 0.96), 240),
        ],
        sample_count=12,
        fps_out=10.0,
    )
    save_anim_qa(home_rows + gacha_rows, QA_ROOT / "hub_cats_anim_qa.png")

    print(f"\n=== SUMMARY ===")
    print(f"Static UI:  {static_kb:.1f} KB")
    print(f"Home anim:  {home_kb:.1f} KB (5 cats)")
    print(f"Gacha anim: {gacha_kb:.1f} KB (2 cats)")
    print(f"GRAND TOTAL: {static_kb + home_kb + gacha_kb:.1f} KB")
    print(f"QA sheets saved under {QA_ROOT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
