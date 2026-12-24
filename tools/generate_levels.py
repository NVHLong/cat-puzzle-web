#!/usr/bin/env python3
"""
Cat Puzzle Web - Level Validator, Backtracking Solver & Difficulty Scorer (v2)
Validates all 10 levels (Sawtooth Difficulty Curve) across 5 biomes:
  - Unique piece IDs & valid skin_id against data/cats.json
  - In-bounds, no overlap with other cats or obstacles
  - 100% coverage of all non-obstacle cells
  - All wants & traits (buddy/shy/loud) satisfied
  - Backtracking solver (capped at max_solutions=30) + difficulty score report
Writes data/levels.json when 10/10 pass.
"""

from __future__ import annotations

import json
import sys
from pathlib import Path
from typing import Dict, List, Optional, Set, Tuple

BASE_SHAPES: Dict[str, List[Tuple[int, int]]] = {
    "1x1": [(0, 0)],
    "1x2": [(0, 0), (1, 0)],
    "1x3": [(0, 0), (1, 0), (2, 0)],
    "2x2": [(0, 0), (1, 0), (0, 1), (1, 1)],
    "L-3": [(0, 0), (0, 1), (1, 1)],
}

FLOOR_PROPS = {"sunbeam", "cushion"}
OBS_PROPS = {"fish_bowl", "yarn_ball"}
MAX_SOLUTIONS = 30


def rotate_cells(shape_id: str, rot_deg: int) -> List[Tuple[int, int]]:
    cells = list(BASE_SHAPES[shape_id])
    steps = (rot_deg // 90) % 4
    for _ in range(steps):
        cells = [(-y, x) for (x, y) in cells]
        min_x = min(c[0] for c in cells)
        min_y = min(c[1] for c in cells)
        cells = [(x - min_x, y - min_y) for (x, y) in cells]
    return cells


def unique_rotations(shape_id: str) -> List[Tuple[int, Tuple[Tuple[int, int], ...]]]:
    seen: Set[Tuple[Tuple[int, int], ...]] = set()
    out: List[Tuple[int, Tuple[Tuple[int, int], ...]]] = []
    for deg in (0, 90, 180, 270):
        norm = tuple(sorted(rotate_cells(shape_id, deg)))
        if norm not in seen:
            seen.add(norm)
            out.append((deg, norm))
    return out


def cat(
    cid: str,
    skin_id: str,
    shape_id: str,
    rot: int,
    pos: Tuple[int, int],
    wants: Optional[List[str]] = None,
    traits: Optional[List[str]] = None,
    locked_anchor: bool = False,
    start_rot: Optional[int] = None,
) -> dict:
    d = {
        "id": cid,
        "skin_id": skin_id,
        "shape_id": shape_id,
        "solution_rot": rot,
        "solution_pos": [pos[0], pos[1]],
        "wants": wants or [],
        "traits": traits or [],
        "locked_anchor": locked_anchor,
    }
    if start_rot is not None:
        d["start_rot"] = start_rot
    return d


LEVELS: List[dict] = [
    # Map 1: Phòng Khách Pop-Art
    {
        "id": 1,
        "map_id": 1,
        "name_vi": "Nắng Sớm Phòng Khách",
        "name_en": "Morning Sunbeam",
        "width": 3,
        "height": 2,
        "difficulty": "normal",
        "is_tutorial": True,
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [],
        "floors": [
            {"type": "sunbeam", "pos": [2, 1]},
        ],
        "cats": [
            cat("p_calico", "calico_1x2", "1x2", 0, (0, 0), locked_anchor=True),
            cat("p_cream", "cream_1x1", "1x1", 0, (2, 0)),
            cat("p_white", "white_1x3", "1x3", 0, (0, 1), wants=["sunbeam"], start_rot=90),
        ],
    },
    {
        "id": 2,
        "map_id": 1,
        "name_vi": "Bể Cá Nhỏ Xinh",
        "name_en": "Little Fish Bowl",
        "width": 3,
        "height": 3,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 0]},
        ],
        "floors": [
            {"type": "cushion", "pos": [2, 2]},
        ],
        "cats": [
            cat("p_cream", "cream_1x1", "1x1", 0, (1, 0), wants=["fish_bowl"]),
            cat("p_mochi", "mochi_1x1", "1x1", 0, (2, 0), locked_anchor=True),
            cat("p_calico", "calico_1x2", "1x2", 90, (0, 1), start_rot=90),
            cat("p_black", "black_2x2", "2x2", 0, (1, 1), wants=["cushion"]),
        ],
    },
    # Map 2: Tiệm Bánh Mèo
    {
        "id": 3,
        "map_id": 2,
        "name_vi": "Hương Bánh Bơ",
        "name_en": "Butter Croissant",
        "width": 4,
        "height": 3,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 2]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [0, 0]},
            {"type": "cushion", "pos": [3, 2]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (2, 0), locked_anchor=True),
            cat("p_white", "white_1x3", "1x3", 0, (1, 2), wants=["cushion"], start_rot=0),
            cat("p_orange", "orange_l3", "L-3", 90, (0, 0), wants=["sunbeam"], start_rot=0),
            cat("p_cream", "cream_1x1", "1x1", 0, (1, 1)),
        ],
    },
    {
        "id": 4,
        "map_id": 2,
        "name_vi": "Tiệm Bánh Mùa Thu",
        "name_en": "Autumn Bakery",
        "width": 4,
        "height": 4,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 0]},
            {"type": "yarn_ball", "pos": [1, 2]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [3, 0]},
            {"type": "cushion", "pos": [2, 3]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (2, 1), locked_anchor=True),
            cat("p_white", "white_1x3", "1x3", 0, (1, 0), wants=["fish_bowl", "sunbeam"], start_rot=0),
            cat("p_orange", "orange_l3", "L-3", 90, (0, 1), wants=["yarn_ball"], start_rot=0),
            cat("p_calico", "calico_1x2", "1x2", 0, (0, 3), wants=["yarn_ball"], start_rot=90),
            cat("p_grey", "grey_1x2", "1x2", 0, (2, 3), wants=["cushion"], start_rot=0),
        ],
    },
    # Map 3: Sân Vườn Nắng
    {
        "id": 5,
        "map_id": 3,
        "name_vi": "Đôi Bạn Sân Vườn",
        "name_en": "Garden Buddies",
        "width": 4,
        "height": 4,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 0]},
            {"type": "yarn_ball", "pos": [3, 3]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [3, 0]},
            {"type": "cushion", "pos": [0, 3]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (1, 1), locked_anchor=True),
            cat("p_white", "white_1x3", "1x3", 0, (1, 0), wants=["sunbeam"], start_rot=0),
            cat("p_cream", "cream_1x1", "1x1", 0, (0, 1), wants=["fish_bowl"]),
            cat("p_calico", "calico_1x2", "1x2", 90, (3, 1), wants=["yarn_ball"], start_rot=90),
            cat("p_tabby", "tabby_1x2", "1x2", 90, (0, 2), wants=["cushion"], traits=["buddy"], start_rot=0),
            cat("p_grey", "grey_1x2", "1x2", 0, (1, 3), traits=["buddy"], start_rot=0),
        ],
    },
    {
        "id": 6,
        "map_id": 3,
        "name_vi": "Góc Vườn Yên Tĩnh",
        "name_en": "Quiet Garden Corner",
        "width": 4,
        "height": 4,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [2, 1]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [0, 0]},
            {"type": "cushion", "pos": [0, 3]},
        ],
        "cats": [
            cat("p_cyber", "cyber_1x2", "1x2", 90, (3, 2), locked_anchor=True, traits=["loud"]),
            cat("p_white", "white_1x3", "1x3", 0, (0, 0), wants=["sunbeam"], start_rot=0),
            cat("p_grey", "grey_1x2", "1x2", 90, (3, 0), wants=["fish_bowl"], start_rot=0),
            cat("p_calico", "calico_1x2", "1x2", 0, (0, 1), wants=["fish_bowl"], traits=["shy"], start_rot=90),
            cat("p_black", "black_2x2", "2x2", 0, (0, 2), wants=["cushion"], traits=["shy"]),
            cat("p_tabby", "tabby_1x2", "1x2", 90, (2, 2), wants=["fish_bowl"], start_rot=90),
        ],
    },
    # Map 4: Đêm Neon Arcade
    {
        "id": 7,
        "map_id": 4,
        "name_vi": "Đèn Neon Sân Chơi",
        "name_en": "Neon Playground",
        "width": 5,
        "height": 4,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [2, 0]},
            {"type": "yarn_ball", "pos": [4, 2]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [3, 2]},
            {"type": "cushion", "pos": [0, 3]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (3, 0), locked_anchor=True, traits=["loud"]),
            cat("p_calico", "calico_1x2", "1x2", 0, (0, 0), wants=["fish_bowl"], traits=["shy"], start_rot=90),
            cat("p_white", "white_1x3", "1x3", 0, (0, 1), start_rot=0),
            cat("p_mint", "mint_1x3", "1x3", 0, (0, 2), traits=["buddy"], start_rot=90),
            cat("p_tabby", "tabby_1x3", "1x3", 0, (0, 3), wants=["cushion"], traits=["buddy"], start_rot=0),
            cat("p_orange", "orange_l3", "L-3", 0, (3, 2), wants=["sunbeam", "yarn_ball"], start_rot=270),
        ],
    },
    {
        "id": 8,
        "map_id": 4,
        "name_vi": "Thử Thách Arcade",
        "name_en": "Arcade Challenge",
        "width": 5,
        "height": 4,
        "difficulty": "hard",
        "time_limit": 150,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [4, 0]},
            {"type": "yarn_ball", "pos": [0, 2]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [1, 0]},
            {"type": "cushion", "pos": [4, 3]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (1, 2), locked_anchor=True),
            cat("p_calico", "calico_1x2", "1x2", 0, (0, 0), wants=["sunbeam"], traits=["buddy"], start_rot=0),
            cat("p_grey", "grey_1x2", "1x2", 0, (2, 0), wants=["fish_bowl"], traits=["buddy"], start_rot=90),
            cat("p_white", "white_1x3", "1x3", 0, (0, 1), wants=["yarn_ball"], start_rot=0),
            cat("p_tabby", "tabby_1x2", "1x2", 0, (3, 1), wants=["fish_bowl"], traits=["loud"], start_rot=90),
            cat("p_orange", "orange_l3", "L-3", 180, (3, 2), wants=["cushion"], start_rot=90),
            cat("p_cream", "cream_1x1", "1x1", 0, (0, 3), wants=["yarn_ball"]),
            cat("p_mochi", "mochi_1x1", "1x1", 0, (3, 3), traits=["shy"]),
        ],
    },
    # Map 5: Trạm Vũ Trụ Mèo
    {
        "id": 9,
        "map_id": 5,
        "name_vi": "Khoang Không Trọng Lực",
        "name_en": "Zero-G Cabin",
        "width": 5,
        "height": 5,
        "difficulty": "normal",
        "time_limit": 0,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 0]},
            {"type": "yarn_ball", "pos": [4, 2]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [3, 0]},
            {"type": "cushion", "pos": [4, 4]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (1, 1), locked_anchor=True),
            cat("p_astro", "astro_2x2", "2x2", 0, (0, 3), locked_anchor=True),
            cat("p_white", "white_1x3", "1x3", 0, (1, 0), wants=["fish_bowl", "sunbeam"], start_rot=0),
            cat("p_cream", "cream_1x1", "1x1", 0, (4, 0)),
            cat("p_calico", "calico_1x2", "1x2", 90, (0, 1), wants=["fish_bowl"], start_rot=90),
            cat("p_grey", "grey_1x2", "1x2", 0, (3, 1), wants=["yarn_ball"], traits=["loud"], start_rot=90),
            cat("p_tabby", "tabby_1x2", "1x2", 90, (3, 2), wants=["yarn_ball"], start_rot=90),
            cat("p_cyber", "cyber_1x2", "1x2", 90, (2, 3), start_rot=90),
            cat("p_orange", "orange_l3", "L-3", 270, (3, 3), wants=["yarn_ball", "cushion"], traits=["shy"], start_rot=180),
        ],
    },
    {
        "id": 10,
        "map_id": 5,
        "name_vi": "Trùm Vũ Trụ Mèo",
        "name_en": "Space Station Boss",
        "width": 5,
        "height": 5,
        "difficulty": "hard",
        "time_limit": 120,
        "move_limit": 0,
        "obstacles": [
            {"type": "fish_bowl", "pos": [0, 0]},
            {"type": "yarn_ball", "pos": [4, 2]},
            {"type": "fish_bowl", "pos": [2, 4]},
        ],
        "floors": [
            {"type": "sunbeam", "pos": [1, 0]},
            {"type": "cushion", "pos": [0, 4]},
            {"type": "sunbeam", "pos": [4, 4]},
        ],
        "cats": [
            cat("p_black", "black_2x2", "2x2", 0, (2, 1)),
            cat("p_white", "white_1x3", "1x3", 0, (1, 0), wants=["sunbeam"], start_rot=90),
            cat("p_grey", "grey_1x2", "1x2", 90, (4, 0), locked_anchor=True, traits=["loud"]),
            cat("p_mint", "mint_2x2", "2x2", 0, (0, 1), traits=["shy"]),
            cat("p_orange", "orange_l3", "L-3", 0, (0, 3), wants=["cushion", "fish_bowl"], traits=["shy"], start_rot=270),
            cat("p_astro", "astro_1x3", "1x3", 0, (1, 3), wants=["fish_bowl"], traits=["buddy", "shy"], start_rot=0),
            cat("p_croissant", "croissant_l3", "L-3", 270, (3, 3), wants=["sunbeam", "yarn_ball"], traits=["buddy", "shy"], start_rot=90),
        ],
    },
]


def is_adjacent(cells_a: Set[Tuple[int, int]], cells_b: Set[Tuple[int, int]]) -> bool:
    for ax, ay in cells_a:
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if (ax + dx, ay + dy) in cells_b:
                return True
    return False


def satisfies_wants(
    cells: Set[Tuple[int, int]],
    wants: List[str],
    floor_by_type: Dict[str, Set[Tuple[int, int]]],
    obs_by_type: Dict[str, Set[Tuple[int, int]]],
) -> bool:
    for want in wants:
        if want in FLOOR_PROPS:
            if not (cells & floor_by_type.get(want, set())):
                return False
        elif want in OBS_PROPS:
            if not is_adjacent(cells, obs_by_type.get(want, set())):
                return False
        else:
            return False
    return True


def validate_level(lv: dict, valid_skins: Set[str]) -> List[str]:
    errors: List[str] = []
    w, h = lv["width"], lv["height"]
    obs_by_pos: Dict[Tuple[int, int], str] = {}
    obs_by_type: Dict[str, Set[Tuple[int, int]]] = {}
    for o in lv["obstacles"]:
        pos = (o["pos"][0], o["pos"][1])
        obs_by_pos[pos] = o["type"]
        obs_by_type.setdefault(o["type"], set()).add(pos)

    floor_by_type: Dict[str, Set[Tuple[int, int]]] = {}
    for f in lv["floors"]:
        pos = (f["pos"][0], f["pos"][1])
        floor_by_type.setdefault(f["type"], set()).add(pos)

    occupied: Dict[Tuple[int, int], str] = {}
    cat_cells: Dict[str, Set[Tuple[int, int]]] = {}
    cat_map: Dict[str, dict] = {}
    seen_ids: Set[str] = set()

    for c in lv["cats"]:
        cid = c["id"]
        if cid in seen_ids:
            errors.append(f"Duplicate piece id '{cid}'")
        seen_ids.add(cid)
        if c["skin_id"] not in valid_skins:
            errors.append(f"Cat {cid} has unknown skin_id '{c['skin_id']}' not in data/cats.json")

        cat_map[cid] = c
        px, py = c["solution_pos"]
        rel = rotate_cells(c["shape_id"], c["solution_rot"])
        cells: Set[Tuple[int, int]] = set()
        for rx, ry in rel:
            gx, gy = px + rx, py + ry
            if not (0 <= gx < w and 0 <= gy < h):
                errors.append(f"Cat {cid} out of bounds at ({gx},{gy})")
            if (gx, gy) in obs_by_pos:
                errors.append(f"Cat {cid} overlaps obstacle {obs_by_pos[(gx, gy)]} at ({gx},{gy})")
            if (gx, gy) in occupied:
                errors.append(f"Cat {cid} overlaps cat {occupied[(gx, gy)]} at ({gx},{gy})")
            occupied[(gx, gy)] = cid
            cells.add((gx, gy))
        cat_cells[cid] = cells

    for y in range(h):
        for x in range(w):
            if (x, y) not in obs_by_pos and (x, y) not in occupied:
                errors.append(f"Uncovered empty cell at ({x},{y})")

    for c in lv["cats"]:
        cid = c["id"]
        cells = cat_cells[cid]
        if not satisfies_wants(cells, c["wants"], floor_by_type, obs_by_type):
            errors.append(f"Cat {cid} does not satisfy wants {c['wants']}")

        traits = set(c["traits"])
        if "buddy" in traits:
            has_buddy = any(
                oid != cid and "buddy" in cat_map[oid]["traits"] and is_adjacent(cells, cat_cells[oid])
                for oid in cat_map
            )
            if not has_buddy:
                errors.append(f"Cat {cid} has trait 'buddy' but no adjacent buddy")
        if "shy" in traits:
            for oid, ocat in cat_map.items():
                if oid != cid and "loud" in ocat["traits"] and is_adjacent(cells, cat_cells[oid]):
                    errors.append(f"Cat {cid} (shy) is adjacent to loud cat {oid}")

    return errors


def analyze_level_difficulty(lv: dict) -> dict:
    w, h = lv["width"], lv["height"]
    obs_cells: Set[Tuple[int, int]] = set()
    obs_by_type: Dict[str, Set[Tuple[int, int]]] = {}
    for o in lv["obstacles"]:
        pos = (o["pos"][0], o["pos"][1])
        obs_cells.add(pos)
        obs_by_type.setdefault(o["type"], set()).add(pos)

    floor_by_type: Dict[str, Set[Tuple[int, int]]] = {}
    for f in lv["floors"]:
        pos = (f["pos"][0], f["pos"][1])
        floor_by_type.setdefault(f["type"], set()).add(pos)

    locked_occupied: Set[Tuple[int, int]] = set()
    locked_placements: Dict[str, Set[Tuple[int, int]]] = {}
    cat_by_id: Dict[str, dict] = {}
    free_cats_list: List[dict] = []

    for c in lv["cats"]:
        cat_by_id[c["id"]] = c
        if c["locked_anchor"]:
            px, py = c["solution_pos"]
            cells = {(px + rx, py + ry) for (rx, ry) in rotate_cells(c["shape_id"], c["solution_rot"])}
            locked_occupied |= cells
            locked_placements[c["id"]] = cells
        else:
            free_cats_list.append(c)

    # Generate valid candidate placements (respecting bounds, obstacles, locked_anchors, wants)
    candidates: Dict[str, List[Set[Tuple[int, int]]]] = {}
    for c in free_cats_list:
        cands: List[Set[Tuple[int, int]]] = []
        for _deg, rel in unique_rotations(c["shape_id"]):
            max_rx = max(p[0] for p in rel)
            max_ry = max(p[1] for p in rel)
            for y in range(h - max_ry):
                for x in range(w - max_rx):
                    cells = {(x + rx, y + ry) for (rx, ry) in rel}
                    if cells & obs_cells or cells & locked_occupied:
                        continue
                    if not satisfies_wants(cells, c["wants"], floor_by_type, obs_by_type):
                        continue
                    cands.append(cells)
        candidates[c["id"]] = cands

    forced_start_moves = sum(1 for c in free_cats_list if len(candidates[c["id"]]) == 1)

    # Order free cats by fewest candidates (MRV) for fast backtracking
    ordered = sorted(free_cats_list, key=lambda c: len(candidates[c["id"]]))
    placements: Dict[str, Set[Tuple[int, int]]] = dict(locked_placements)
    occupied: Set[Tuple[int, int]] = set(locked_occupied)
    solutions_found = 0

    def conflicts_shy_loud(cid: str, cells: Set[Tuple[int, int]]) -> bool:
        traits = cat_by_id[cid]["traits"]
        is_shy = "shy" in traits
        is_loud = "loud" in traits
        if not is_shy and not is_loud:
            return False
        for oid, ocells in placements.items():
            otraits = cat_by_id[oid]["traits"]
            if is_shy and "loud" in otraits and is_adjacent(cells, ocells):
                return True
            if is_loud and "shy" in otraits and is_adjacent(cells, ocells):
                return True
        return False

    def all_buddies_satisfied() -> bool:
        for cid, cells in placements.items():
            if "buddy" in cat_by_id[cid]["traits"]:
                ok = any(
                    oid != cid and "buddy" in cat_by_id[oid]["traits"] and is_adjacent(cells, ocells)
                    for oid, ocells in placements.items()
                )
                if not ok:
                    return False
        return True

    def backtrack(idx: int) -> None:
        nonlocal solutions_found
        if solutions_found >= MAX_SOLUTIONS:
            return
        if idx == len(ordered):
            if all_buddies_satisfied():
                solutions_found += 1
            return
        c = ordered[idx]
        cid = c["id"]
        for cells in candidates[cid]:
            if cells & occupied:
                continue
            if conflicts_shy_loud(cid, cells):
                continue
            occupied.update(cells)
            placements[cid] = cells
            backtrack(idx + 1)
            del placements[cid]
            occupied.difference_update(cells)
            if solutions_found >= MAX_SOLUTIONS:
                return

    backtrack(0)

    free_count = len(free_cats_list)
    asym_rotatable = sum(1 for c in free_cats_list if len(unique_rotations(c["shape_id"])) > 1)
    trait_count = sum(len(c["traits"]) for c in lv["cats"])
    diff_score = round(free_count * 2.0 + asym_rotatable * 1.0 + trait_count * 1.5 - forced_start_moves * 0.8, 1)

    return {
        "free_cats": free_count,
        "forced_start_moves": forced_start_moves,
        "solution_count": solutions_found,
        "difficulty_score": diff_score,
    }


def main() -> int:
    root_dir = Path(__file__).resolve().parent.parent
    cats_path = root_dir / "data" / "cats.json"
    with cats_path.open("r", encoding="utf-8") as f:
        valid_skins = {s["id"] for s in json.load(f).get("skins", [])}

    all_ok = True
    print(f"{'LVL':<5} | {'Size':<5} | {'Free':<4} | {'Forced':<6} | {'Solutions':<9} | {'DiffScore':<9} | Status")
    print("-" * 66)

    for lv in LEVELS:
        errs = validate_level(lv, valid_skins)
        metrics = analyze_level_difficulty(lv)
        sol_str = f"{metrics['solution_count']}+" if metrics["solution_count"] >= MAX_SOLUTIONS else str(metrics["solution_count"])
        status = "PASS" if not errs else "FAIL"
        size_str = f"{lv['width']}x{lv['height']}"
        print(
            f"LVL {lv['id']:02d} | {size_str:<5} | {metrics['free_cats']:<4} | "
            f"{metrics['forced_start_moves']:<6} | {sol_str:<9} | {metrics['difficulty_score']:<9.1f} | {status}"
        )
        for e in errs:
            print(f"   [ERR] {e}")
        if errs:
            all_ok = False

    if not all_ok:
        print("\nValidation FAILED. Fix errors before generating data/levels.json.")
        return 1

    out_path = root_dir / "data" / "levels.json"
    out_path.parent.mkdir(parents=True, exist_ok=True)
    with out_path.open("w", encoding="utf-8") as f:
        json.dump({"levels": LEVELS}, f, ensure_ascii=False, indent=2)
    print(f"\nAll 10/10 v2 levels PASSED! Wrote {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
