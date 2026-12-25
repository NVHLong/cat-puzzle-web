#!/usr/bin/env python3
"""Extend data/skin_presets.json with rich skin metadata & themed templates (backward-compatible)
and validate both data/frame_anchors.json and data/skin_presets.json.

Supports:
- Type 1 (tint_accessories): Fur palette/tint + frame-anchored accessories (hat/scarf/glasses).
- Type 2 (full_body): Themed full-body replacement via `override_sheets` or `costume_overlay`
  with `rarity` (common/rare/epic/legendary) and `theme_tag` (e.g., christmas, superhero),
  plus safe tint/accessory fallback until dedicated sheets are authored.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PRESETS_PATH = ROOT / "data" / "skin_presets.json"
ANCHORS_PATH = ROOT / "data" / "frame_anchors.json"

VALID_RARITIES = {"common", "rare", "epic", "legendary"}
VALID_SKIN_TYPES = {"base", "tint_accessories", "full_body"}
ALL_CATS = ["cream_1x1", "calico_1x2", "white_1x3", "black_2x2", "orange_l3"]

EXISTING_PRESET_META = {
    "default": {"skin_type": "base", "rarity": "common", "theme_tag": "classic"},
    "pastel_cafe": {"skin_type": "tint_accessories", "rarity": "rare", "theme_tag": "cafe"},
    "cozy_pajama": {"skin_type": "tint_accessories", "rarity": "rare", "theme_tag": "pajama"},
    "starry_pajama": {"skin_type": "tint_accessories", "rarity": "epic", "theme_tag": "starry"},
}


def build_themed_presets() -> dict:
    return {
        "christmas_cozy": {
            "cream_1x1": {
                "label": "Kem Ông Già Noel",
                "skin_type": "tint_accessories",
                "rarity": "epic",
                "theme_tag": "christmas",
                "palette": {"fur_primary": "#FFF4E4", "accent": "#D94B4B", "trim": "#FFFDF8"},
                "recolor_enabled": True,
                "recolor_mode": 1.0,
                "tint_color": "#FFE8D6",
                "tint_strength": 0.32,
                "sat_mult": 1.04,
                "val_mult": 1.02,
                "outline_val_cutoff": 0.45,
                "keep_white_min_val": 0.96,
                "keep_white_max_sat": 0.08,
                "use_target_hue_mask": False,
                "protect_enabled": False,
                "anchor_accessories": [
                    {"id": "santa_hat", "anchor": "head", "offset": [0, -10], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 3},
                    {"id": "holiday_scarf", "anchor": "neck", "offset": [0, -2], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 2},
                ],
                "accessories": [
                    {
                        "id": "cream_knit_cap",
                        "texture": "res://assets/accessories/cozy_pajama/cream_knit_cap.webp",
                        "pos_norm": [0.43, 0.32],
                        "scale_rel": 0.85,
                        "rot_deg": 0.0,
                        "z_offset": 3.0,
                        "flip_follow": True,
                    }
                ],
            },
            "calico_1x2": {
                "label": "Tam Thể Tuần Lộc",
                "skin_type": "full_body",
                "rarity": "legendary",
                "theme_tag": "christmas",
                "override_sheets": {
                    "idle": "res://assets/cats/1x2/calico_1x2/skins/christmas_cozy/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/1x2/calico_1x2/skins/christmas_cozy/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/1x2/calico_1x2/skins/christmas_cozy/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "body",
                    "texture": "",
                    "z_index": 2,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
            "white_1x3": {
                "label": "Midnight Tuyết Rơi",
                "skin_type": "tint_accessories",
                "rarity": "epic",
                "theme_tag": "christmas",
                "palette": {"fur_primary": "#384B78", "accent": "#7AD8F5", "trim": "#FFFFFF"},
                "recolor_enabled": True,
                "recolor_mode": 1.0,
                "tint_color": "#5C78B8",
                "tint_strength": 0.45,
                "sat_mult": 1.05,
                "val_mult": 1.06,
                "outline_val_cutoff": 0.28,
                "keep_white_min_val": 0.88,
                "keep_white_max_sat": 0.12,
                "use_target_hue_mask": False,
                "protect_enabled": True,
                "protect_hue": 0.52,
                "protect_hue_range": 0.08,
                "protect_sat_min": 0.25,
                "anchor_accessories": [
                    {"id": "winter_blanket", "anchor": "back", "offset": [0, 0], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 2}
                ],
                "accessories": [],
            },
            "black_2x2": {
                "label": "Silver Áo Len Đỏ",
                "skin_type": "full_body",
                "rarity": "epic",
                "theme_tag": "christmas",
                "override_sheets": {
                    "idle": "res://assets/cats/2x2/black_2x2/skins/christmas_cozy/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/2x2/black_2x2/skins/christmas_cozy/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/2x2/black_2x2/skins/christmas_cozy/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "body",
                    "texture": "",
                    "z_index": 2,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
            "orange_l3": {
                "label": "Cam Khăn Giáng Sinh",
                "skin_type": "tint_accessories",
                "rarity": "rare",
                "theme_tag": "christmas",
                "palette": {"fur_primary": "#F67B5A", "accent": "#4DA86E", "trim": "#FBE59B"},
                "recolor_enabled": False,
                "anchor_accessories": [
                    {"id": "elf_hat", "anchor": "head", "offset": [0, -8], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 3},
                    {"id": "pine_scarf", "anchor": "neck", "offset": [0, 2], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 2},
                ],
                "accessories": [],
            },
        },
        "superhero_squad": {
            "cream_1x1": {
                "label": "Siêu Mèo Kem",
                "skin_type": "full_body",
                "rarity": "legendary",
                "theme_tag": "superhero",
                "override_sheets": {
                    "idle": "res://assets/cats/1x1/cream_1x1/skins/superhero_squad/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/1x1/cream_1x1/skins/superhero_squad/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/1x1/cream_1x1/skins/superhero_squad/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "back",
                    "texture": "",
                    "z_index": -1,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
            "calico_1x2": {
                "label": "Đội Trưởng Tam Thể",
                "skin_type": "full_body",
                "rarity": "legendary",
                "theme_tag": "superhero",
                "override_sheets": {
                    "idle": "res://assets/cats/1x2/calico_1x2/skins/superhero_squad/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/1x2/calico_1x2/skins/superhero_squad/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/1x2/calico_1x2/skins/superhero_squad/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "body",
                    "texture": "",
                    "z_index": 2,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
            "white_1x3": {
                "label": "Hiệp Sĩ Bóng Đêm",
                "skin_type": "full_body",
                "rarity": "legendary",
                "theme_tag": "superhero",
                "override_sheets": {
                    "idle": "res://assets/cats/1x3/white_1x3/skins/superhero_squad/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/1x3/white_1x3/skins/superhero_squad/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/1x3/white_1x3/skins/superhero_squad/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "back",
                    "texture": "",
                    "z_index": 2,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
            "black_2x2": {
                "label": "Silver Khiên Bạc",
                "skin_type": "tint_accessories",
                "rarity": "epic",
                "theme_tag": "superhero",
                "palette": {"fur_primary": "#9BB6D8", "accent": "#F5C84C", "trim": "#E8F4FF"},
                "recolor_enabled": True,
                "recolor_mode": 1.0,
                "tint_color": "#8EB4E6",
                "tint_strength": 0.42,
                "sat_mult": 1.08,
                "val_mult": 1.04,
                "outline_val_cutoff": 0.34,
                "keep_white_min_val": 0.86,
                "keep_white_max_sat": 0.1,
                "use_target_hue_mask": False,
                "protect_enabled": True,
                "protect_hue": 0.985,
                "protect_hue_range": 0.06,
                "protect_sat_min": 0.15,
                "anchor_accessories": [
                    {"id": "hero_mask", "anchor": "head", "offset": [0, 26], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": 4},
                    {"id": "hero_cape", "anchor": "neck", "offset": [0, 8], "rotation": 0.0, "scale": [1.0, 1.0], "z_index": -2},
                ],
                "accessories": [],
            },
            "orange_l3": {
                "label": "Tia Chớp Cam",
                "skin_type": "full_body",
                "rarity": "epic",
                "theme_tag": "superhero",
                "override_sheets": {
                    "idle": "res://assets/cats/L-3/orange_l3/skins/superhero_squad/idle_sheet.webp",
                    "to_sleep": "res://assets/cats/L-3/orange_l3/skins/superhero_squad/to_sleep_sheet.webp",
                    "to_react": "res://assets/cats/L-3/orange_l3/skins/superhero_squad/to_react_sheet.webp",
                },
                "costume_overlay": {
                    "anchor": "body",
                    "texture": "",
                    "z_index": 2,
                    "follow_frame_anchors": True,
                },
                "recolor_enabled": False,
                "accessories": [],
            },
        },
    }


def validate_all(presets_data: dict, anchors_data: dict) -> None:
    # Validate frame_anchors.json
    chars = anchors_data.get("characters", {})
    for cid in ALL_CATS:
        assert cid in chars, f"Missing character '{cid}' in frame_anchors.json"
        gp = chars[cid]["views"]["gameplay"]
        clips = gp["clips"]
        for clip_name, expected_n in [("idle", 12), ("to_sleep", 11), ("to_react", 10)]:
            assert clip_name in clips, f"Missing clip '{clip_name}' for {cid}"
            cobj = clips[clip_name]
            fw, fh = cobj["frame_size"]
            frames = cobj["frames"]
            assert len(frames) == expected_n, f"{cid}/{clip_name}: expected {expected_n} frames, got {len(frames)}"
            for i, fr in enumerate(frames):
                assert fr["index"] == i, f"{cid}/{clip_name}: non-contiguous index {fr['index']} != {i}"
                for anc in ("head", "neck", "body"):
                    x, y = fr[anc]["xy"]
                    assert 0 <= x <= fw and 0 <= y <= fh, f"{cid}/{clip_name} F{i} {anc} out of bounds: ({x},{y})"

    # Validate skin_presets.json
    presets = presets_data.get("presets", {})
    for must in ("default", "pastel_cafe", "cozy_pajama", "starry_pajama", "christmas_cozy", "superhero_squad"):
        assert must in presets, f"Missing preset '{must}' in skin_presets.json"
        for cid, entry in presets[must].items():
            st = entry.get("skin_type")
            rar = entry.get("rarity")
            assert st in VALID_SKIN_TYPES, f"{must}/{cid}: invalid skin_type={st}"
            assert rar in VALID_RARITIES, f"{must}/{cid}: invalid rarity={rar}"
            assert isinstance(entry.get("theme_tag"), str) and entry["theme_tag"], f"{must}/{cid}: missing theme_tag"
            if st == "full_body":
                assert "override_sheets" in entry or "costume_overlay" in entry, f"{must}/{cid}: full_body needs override_sheets or costume_overlay"


def main() -> int:
    presets_data = json.loads(PRESETS_PATH.read_text(encoding="utf-8"))
    presets_data["schema_version"] = 2
    presets = presets_data.setdefault("presets", {})

    # Backfill rarity / skin_type / theme_tag on existing presets without altering any legacy fields
    for pname, meta in EXISTING_PRESET_META.items():
        if pname not in presets:
            continue
        for cid, entry in presets[pname].items():
            entry.setdefault("skin_type", meta["skin_type"])
            entry.setdefault("rarity", meta["rarity"])
            entry.setdefault("theme_tag", meta["theme_tag"])

    # Add themed rich-skin presets (christmas_cozy, superhero_squad)
    for pname, pbody in build_themed_presets().items():
        presets[pname] = pbody

    anchors_data = json.loads(ANCHORS_PATH.read_text(encoding="utf-8"))
    validate_all(presets_data, anchors_data)

    PRESETS_PATH.write_text(json.dumps(presets_data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"[OK] Validated frame_anchors.json (5 cats x 33 frames = 165 frames)")
    print(f"[OK] Updated & validated skin_presets.json ({len(presets)} presets: {', '.join(presets.keys())})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
