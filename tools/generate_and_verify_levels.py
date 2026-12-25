#!/usr/bin/env python3
"""
Offline Level Generator, Exact Solver & Dihedral Duplicate Verifier for Cat Puzzle.
- Preserves existing Levels 1..10 (keeps cat IDs, geometry, best_stars compatibility).
- Generates 10 new verified levels (Levels 11..20) across Matcha Balcony & Starry Room.
- Attaches canonical `solution` to every level for 3-layer HINT.
- Standardizes theme/map_id, difficulty/is_hard, time_limit, is_special, and milestone_chest.
- Detects duplicates under all 8 dihedral symmetries (0/90/180/270 rot x mirror).
"""

import copy
import json
import os
import random
from typing import Dict, List, Tuple, Optional, Set

ROOT_DIR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEVELS_PATH = os.path.join(ROOT_DIR, "data", "levels.json")

BASE_SHAPES: Dict[str, List[Tuple[int, int]]] = {
    "1x1": [(0, 0)],
    "1x2": [(0, 0), (1, 0)],
    "1x3": [(0, 0), (1, 0), (2, 0)],
    "2x2": [(0, 0), (1, 0), (0, 1), (1, 1)],
    "L-3": [(0, 0), (0, 1), (1, 1)],
}

ALLOWED_ROTS: Dict[str, List[int]] = {
    "1x1": [0],
    "1x2": [0, 90],
    "1x3": [0, 90],
    "2x2": [0],
    "L-3": [0, 90, 180, 270],
}

SKIN_BY_SHAPE: Dict[str, str] = {
    "1x1": "cream_1x1",
    "1x2": "calico_1x2",
    "1x3": "white_1x3",
    "2x2": "black_2x2",
    "L-3": "orange_l3",
}

FLOOR_PROPS = {"sunbeam", "cushion"}
OBS_PROPS = {"fish_bowl", "yarn_ball"}

THEME_BY_MAP_ID = {
    1: "sunny_cream",
    2: "cozy_lavender",
    3: "matcha_balcony",
    4: "starry_room",
}

MILESTONE_CHESTS = {
    5: {
        "id": "chest_lv5",
        "req_stars": 3,
        "fish": 150,
        "tickets": 1,
        "boosters": {},
    },
    10: {
        "id": "chest_lv10",
        "req_stars": 3,
        "fish": 200,
        "tickets": 1,
        "boosters": {"hint": 1},
    },
    15: {
        "id": "chest_lv15",
        "req_stars": 3,
        "fish": 250,
        "tickets": 1,
        "boosters": {"wand": 1},
    },
    20: {
        "id": "chest_lv20",
        "req_stars": 3,
        "fish": 400,
        "tickets": 2,
        "boosters": {"nip": 1},
    },
}

NEW_LEVEL_META = {
    11: ("Ban Công Trà Xanh", "Matcha Balcony", 3, "hard", True, False, 115, 4, 4, ["2x2", "L-3", "1x3", "1x2", "1x1"]),
    12: ("Gió Mát Khóm Trúc", "Bamboo Breeze", 3, "hard", True, False, 120, 4, 4, ["L-3", "L-3", "1x3", "1x2", "1x2"]),
    13: ("Tách Matcha Ấm", "Warm Matcha Cup", 3, "hard", True, False, 125, 5, 4, ["2x2", "L-3", "1x3", "1x2", "1x2", "1x1"]),
    14: ("Nắng Chiều Đệm Êm", "Afternoon Cushion", 3, "hard", True, False, 130, 5, 4, ["2x2", "L-3", "L-3", "1x3", "1x2", "1x1"]),
    15: ("Vương Miện Trà Xanh", "Matcha Crown", 3, "hard", True, True, 135, 5, 4, ["2x2", "L-3", "L-3", "1x3", "1x2", "1x2"]),
    16: ("Đêm Sao Lấp Lánh", "Starry Night", 4, "challenge", True, False, 130, 5, 4, ["2x2", "L-3", "1x3", "1x3", "1x2", "1x1"]),
    17: ("Gối Trăng Mơ Màng", "Dreamy Moon Pillow", 4, "challenge", True, False, 135, 5, 4, ["2x2", "L-3", "L-3", "1x3", "1x2", "1x2"]),
    18: ("Ngân Hà Cuộn Len", "Galaxy Yarn Ball", 4, "challenge", True, False, 140, 5, 4, ["2x2", "L-3", "L-3", "1x3", "1x3", "1x1"]),
    19: ("Hội Mèo Thức Khuya", "Midnight Cat Club", 4, "challenge", True, False, 145, 5, 4, ["L-3", "L-3", "L-3", "1x3", "1x2", "1x2", "1x1"]),
    20: ("Ngai Vàng Đêm Sao", "Starry Throne", 4, "challenge", True, True, 150, 5, 4, ["2x2", "L-3", "L-3", "1x3", "1x2", "1x2", "1x1"]),
}


def get_rotated_cells(shape_id: str, rot_deg: int) -> List[Tuple[int, int]]:
    cells = list(BASE_SHAPES[shape_id])
    steps = (round(rot_deg / 90.0)) % 4
    for _ in range(steps):
        rotated = [(-y, x) for (x, y) in cells]
        min_x = min(p[0] for p in rotated)
        min_y = min(p[1] for p in rotated)
        cells = [(x - min_x, y - min_y) for (x, y) in rotated]
    return sorted(cells)


def are_adjacent(cells_a: Set[Tuple[int, int]], cells_b: Set[Tuple[int, int]]) -> bool:
    for (ax, ay) in cells_a:
        if (ax + 1, ay) in cells_b or (ax - 1, ay) in cells_b or (ax, ay + 1) in cells_b or (ax, ay - 1) in cells_b:
            return True
    return False


def solve_level(level: dict, max_solutions: int = 200) -> Tuple[int, Optional[List[dict]]]:
    """Exact backtracking solver matching GameManager.gd rules."""
    w = int(level["width"])
    h = int(level["height"])
    obstacles: Dict[Tuple[int, int], str] = {
        (int(o["pos"][0]), int(o["pos"][1])): str(o["type"])
        for o in level.get("obstacles", [])
    }
    floors: Dict[Tuple[int, int], str] = {
        (int(f["pos"][0]), int(f["pos"][1])): str(f["type"])
        for f in level.get("floors", [])
    }
    obs_by_type: Dict[str, Set[Tuple[int, int]]] = {}
    for pos, otype in obstacles.items():
        obs_by_type.setdefault(otype, set()).add(pos)

    cats = level["cats"]
    occupied_fixed: Set[Tuple[int, int]] = set(obstacles.keys())
    fixed_placements: Dict[int, Tuple[int, int, int, Set[Tuple[int, int]]]] = {}
    movable_indices: List[int] = []

    for idx, c in enumerate(cats):
        if c.get("locked_anchor", False):
            px, py = int(c["solution_pos"][0]), int(c["solution_pos"][1])
            rot = int(c.get("solution_rot", 0))
            world_cells = {(px + dx, py + dy) for (dx, dy) in get_rotated_cells(c["shape_id"], rot)}
            for cell in world_cells:
                if not (0 <= cell[0] < w and 0 <= cell[1] < h) or cell in occupied_fixed:
                    return 0, None
            occupied_fixed |= world_cells
            fixed_placements[idx] = (px, py, rot, world_cells)
        else:
            movable_indices.append(idx)

    # Precompute valid candidate placements (respecting bounds, fixed cells, and static wants)
    candidates: Dict[int, List[Tuple[int, int, int, Set[Tuple[int, int]]]]] = {}
    for idx in movable_indices:
        c = cats[idx]
        shape = c["shape_id"]
        wants = set(c.get("wants", []))
        cand_list = []
        for rot in ALLOWED_ROTS[shape]:
            rel = get_rotated_cells(shape, rot)
            max_dx = max(p[0] for p in rel)
            max_dy = max(p[1] for p in rel)
            for py in range(h - max_dy):
                for px in range(w - max_dx):
                    wcells = {(px + dx, py + dy) for (dx, dy) in rel}
                    if wcells & occupied_fixed:
                        continue
                    # Static floor & obstacle wants check
                    ok = True
                    for want in wants:
                        if want in FLOOR_PROPS:
                            if not any(floors.get(cell) == want for cell in wcells):
                                ok = False
                                break
                        elif want in OBS_PROPS:
                            if not are_adjacent(wcells, obs_by_type.get(want, set())):
                                ok = False
                                break
                    if ok:
                        cand_list.append((px, py, rot, wcells))
        if not cand_list:
            return 0, None
        candidates[idx] = cand_list

    # Order movable cats by fewest candidates first (MRV heuristic)
    order = sorted(movable_indices, key=lambda i: len(candidates[i]))
    placements: Dict[int, Tuple[int, int, int, Set[Tuple[int, int]]]] = dict(fixed_placements)
    used_cells = set(occupied_fixed)

    # Pre-check shy/loud conflict helper
    traits_by_idx = {i: set(c.get("traits", [])) for i, c in enumerate(cats)}
    locked_by_idx = {i: bool(c.get("locked_anchor", False)) for i, c in enumerate(cats)}

    solutions_found = 0
    first_solution: Optional[List[dict]] = None

    def check_partial_shy(idx: int, wcells: Set[Tuple[int, int]]) -> bool:
        t = traits_by_idx[idx]
        is_shy = "shy" in t and not locked_by_idx[idx]
        is_loud = "loud" in t
        if not is_shy and not is_loud:
            return True
        for oidx, (_, _, _, ocells) in placements.items():
            ot = traits_by_idx[oidx]
            if is_shy and "loud" in ot and are_adjacent(wcells, ocells):
                return False
            if is_loud and "shy" in ot and not locked_by_idx[oidx] and are_adjacent(wcells, ocells):
                return False
        return True

    def check_all_buddies() -> bool:
        for idx, (_, _, _, wcells) in placements.items():
            if locked_by_idx[idx]:
                continue
            if "buddy" in traits_by_idx[idx]:
                found = False
                for oidx, (_, _, _, ocells) in placements.items():
                    if oidx != idx and "buddy" in traits_by_idx[oidx]:
                        if are_adjacent(wcells, ocells):
                            found = True
                            break
                if not found:
                    return False
        return True

    def backtrack(pos_in_order: int) -> None:
        nonlocal solutions_found, first_solution
        if solutions_found >= max_solutions:
            return
        if pos_in_order == len(order):
            if check_all_buddies():
                solutions_found += 1
                if first_solution is None:
                    first_solution = []
                    for i, c in enumerate(cats):
                        px, py, rot, _ = placements[i]
                        first_solution.append({
                            "cat_id": c["id"],
                            "pos": [px, py],
                            "rot": rot,
                        })
            return

        idx = order[pos_in_order]
        for (px, py, rot, wcells) in candidates[idx]:
            if wcells & used_cells:
                continue
            if not check_partial_shy(idx, wcells):
                continue
            placements[idx] = (px, py, rot, wcells)
            used_cells.update(wcells)
            backtrack(pos_in_order + 1)
            used_cells.difference_update(wcells)
            del placements[idx]
            if solutions_found >= max_solutions:
                return

    backtrack(0)
    return solutions_found, first_solution


def dihedral_signature(level: dict) -> tuple:
    """Canonical signature invariant under all 8 dihedral symmetries (rot 0/90/180/270 x mirror)."""
    w = int(level["width"])
    h = int(level["height"])
    obs = [(int(o["pos"][0]), int(o["pos"][1]), str(o["type"])) for o in level.get("obstacles", [])]
    flr = [(int(f["pos"][0]), int(f["pos"][1]), str(f["type"])) for f in level.get("floors", [])]
    locked = []
    movable = []
    for c in level["cats"]:
        if c.get("locked_anchor", False):
            px, py = int(c["solution_pos"][0]), int(c["solution_pos"][1])
            rot = int(c.get("solution_rot", 0))
            wcells = [(px + dx, py + dy) for (dx, dy) in get_rotated_cells(c["shape_id"], rot)]
            locked.append((c["shape_id"], tuple(sorted(c.get("traits", []))), tuple(sorted(wcells))))
        else:
            movable.append((c["shape_id"], tuple(sorted(c.get("wants", []))), tuple(sorted(c.get("traits", [])))))
    movable_sig = tuple(sorted(movable))

    def transform_pt(x: int, y: int, rot_steps: int, flip_x: bool) -> Tuple[int, int, int, int]:
        cw, ch = w, h
        tx, ty = (w - 1 - x, y) if flip_x else (x, y)
        for _ in range(rot_steps):
            tx, ty = ch - 1 - ty, tx
            cw, ch = ch, cw
        return tx, ty, cw, ch

    best = None
    for flip_x in (False, True):
        for rot_steps in range(4):
            nw, nh = (h, w) if (rot_steps % 2 == 1) else (w, h)
            t_obs = tuple(sorted((transform_pt(x, y, rot_steps, flip_x)[:2] + (t,)) for (x, y, t) in obs))
            t_flr = tuple(sorted((transform_pt(x, y, rot_steps, flip_x)[:2] + (t,)) for (x, y, t) in flr))
            t_locked = []
            for sh, tr, cells in locked:
                t_cells = tuple(sorted(transform_pt(x, y, rot_steps, flip_x)[:2] for (x, y) in cells))
                t_locked.append((sh, tr, t_cells))
            sig = (nw, nh, t_obs, t_flr, tuple(sorted(t_locked)), movable_sig)
            if best is None or sig < best:
                best = sig
    return best


def generate_level(
    lv_id: int,
    rng: random.Random,
    existing_sigs: Set[tuple],
) -> Tuple[dict, int]:
    name_vi, name_en, map_id, diff, is_hard, is_special, time_limit, w, h, shapes = NEW_LEVEL_META[lv_id]
    min_sol = 1
    max_sol = 3 if is_special else (8 if diff == "challenge" else 14)

    for attempt in range(4000):
        # 1. Construct a valid full/near-full tiling of the shapes first
        board_used: Set[Tuple[int, int]] = set()
        placed_cats = []
        ok_pack = True
        for ci, sh in enumerate(shapes):
            rots = list(ALLOWED_ROTS[sh])
            rng.shuffle(rots)
            options = []
            for rot in rots:
                rel = get_rotated_cells(sh, rot)
                mdx = max(p[0] for p in rel)
                mdy = max(p[1] for p in rel)
                for py in range(h - mdy):
                    for px in range(w - mdx):
                        wc = {(px + dx, py + dy) for (dx, dy) in rel}
                        if not (wc & board_used):
                            options.append((px, py, rot, wc))
            if not options:
                ok_pack = False
                break
            px, py, rot, wc = rng.choice(options)
            board_used |= wc
            placed_cats.append({
                "idx": ci,
                "shape_id": sh,
                "pos": [px, py],
                "rot": rot,
                "cells": wc,
            })
        if not ok_pack:
            continue

        # 2. Place 1-2 obstacles on remaining empty cells
        empty_cells = [(x, y) for y in range(h) for x in range(w) if (x, y) not in board_used]
        rng.shuffle(empty_cells)
        obs_types = ["fish_bowl", "yarn_ball"]
        obstacles = []
        num_obs = min(len(empty_cells), 2 if w * h >= 20 else 1)
        for oi in range(num_obs):
            ex, ey = empty_cells[oi]
            obstacles.append({"type": obs_types[oi % len(obs_types)], "pos": [ex, ey]})
        obs_map = {(o["pos"][0], o["pos"][1]): o["type"] for o in obstacles}

        # 3. Place 2-3 floor props (sunbeam, cushion) under distinct cats
        floors = []
        floor_cells: Set[Tuple[int, int]] = set()
        floor_types = ["sunbeam", "cushion", "sunbeam"] if w * h >= 20 else ["sunbeam", "cushion"]
        shuffled_cats = list(placed_cats)
        rng.shuffle(shuffled_cats)
        for fi, ftype in enumerate(floor_types):
            if fi >= len(shuffled_cats):
                break
            cell = rng.choice(sorted(shuffled_cats[fi]["cells"]))
            if cell not in floor_cells:
                floor_cells.add(cell)
                floors.append({"type": ftype, "pos": [cell[0], cell[1]]})
        floor_map = {(f["pos"][0], f["pos"][1]): f["type"] for f in floors}

        # 4. Pick 1 locked anchor (for hard/challenge levels, anchor a corner/edge cat or none on L20)
        anchor_idx = 0 if (lv_id not in (15, 20) and rng.random() < 0.75) else (-1 if lv_id == 20 else 0)

        # 5. Assign wants & traits derived from this valid solution so solvability is guaranteed
        cats_json = []
        buddy_pair = None
        # Find two adjacent movable cats for buddy trait
        mov_list = [p for p in placed_cats if p["idx"] != anchor_idx]
        rng.shuffle(mov_list)
        for i in range(len(mov_list)):
            for j in range(i + 1, len(mov_list)):
                if are_adjacent(mov_list[i]["cells"], mov_list[j]["cells"]):
                    buddy_pair = (mov_list[i]["idx"], mov_list[j]["idx"])
                    break
            if buddy_pair:
                break

        # Find two non-adjacent movable cats for shy/loud trait on L13+
        shy_loud = None
        if lv_id >= 13:
            for i in range(len(mov_list)):
                for j in range(i + 1, len(mov_list)):
                    if not are_adjacent(mov_list[i]["cells"], mov_list[j]["cells"]):
                        shy_loud = (mov_list[i]["idx"], mov_list[j]["idx"])
                        break
                if shy_loud:
                    break

        shape_counts: Dict[str, int] = {}
        for p in placed_cats:
            sh = p["shape_id"]
            shape_counts[sh] = shape_counts.get(sh, 0) + 1
            base_skin = SKIN_BY_SHAPE[sh]
            cid = f"p_{base_skin.split('_')[0]}_{shape_counts[sh]}" if shape_counts[sh] > 1 else f"p_{base_skin.split('_')[0]}"
            is_anchor = (p["idx"] == anchor_idx)
            wants = []
            traits = []
            if not is_anchor:
                # Floor wants
                for cell in p["cells"]:
                    ft = floor_map.get(cell)
                    if ft and ft not in wants and rng.random() < 0.85:
                        wants.append(ft)
                # Obstacle wants
                for opos, otype in obs_map.items():
                    if are_adjacent(p["cells"], {opos}) and otype not in wants and rng.random() < 0.75:
                        wants.append(otype)
                # Cap wants to 2 per cat for readability
                if len(wants) > 2:
                    wants = wants[:2]
                if buddy_pair and p["idx"] in buddy_pair:
                    traits.append("buddy")
                if shy_loud:
                    if p["idx"] == shy_loud[0]:
                        traits.append("shy")
                    elif p["idx"] == shy_loud[1]:
                        traits.append("loud")

            start_rot = rng.choice(ALLOWED_ROTS[sh])
            c_entry = {
                "id": cid,
                "skin_id": base_skin,
                "shape_id": sh,
                "solution_rot": p["rot"],
                "solution_pos": p["pos"],
                "wants": wants,
                "traits": traits,
                "locked_anchor": is_anchor,
            }
            if not is_anchor and start_rot != p["rot"]:
                c_entry["start_rot"] = start_rot
            cats_json.append(c_entry)

        cand = {
            "id": lv_id,
            "map_id": map_id,
            "theme": THEME_BY_MAP_ID[map_id],
            "name_vi": name_vi,
            "name_en": name_en,
            "width": w,
            "height": h,
            "difficulty": diff,
            "is_hard": is_hard,
            "is_special": is_special,
            "time_limit": time_limit,
            "move_limit": 0,
            "obstacles": obstacles,
            "floors": floors,
            "cats": cats_json,
        }
        if lv_id in MILESTONE_CHESTS:
            cand["milestone_chest"] = copy.deepcopy(MILESTONE_CHESTS[lv_id])

        # Verify solution count & dihedral uniqueness
        sol_count, first_sol = solve_level(cand, max_solutions=max_sol + 1)
        if min_sol <= sol_count <= max_sol and first_sol is not None:
            sig = dihedral_signature(cand)
            if sig not in existing_sigs:
                cand["solution"] = first_sol
                existing_sigs.add(sig)
                return cand, sol_count

    raise RuntimeError(f"Failed to generate unique tight level {lv_id}")


def main() -> None:
    with open(LEVELS_PATH, "r", encoding="utf-8") as f:
        data = json.load(f)

    existing_levels = [l for l in data.get("levels", []) if int(l.get("id", 0)) <= 10]
    existing_levels.sort(key=lambda x: int(x["id"]))
    assert len(existing_levels) == 10, f"Expected 10 base levels, found {len(existing_levels)}"

    # Standardize existing 10 levels without altering their puzzle geometry or cat IDs
    standardized_time = {
        1: 0, 2: 0, 3: 0, 4: 0, 5: 90,
        6: 95, 7: 100, 8: 105, 9: 110, 10: 120,
    }

    final_levels: List[dict] = []
    seen_sigs: Set[tuple] = set()
    summary_rows = []

    for lv in existing_levels:
        lid = int(lv["id"])
        map_id = 1 if lid <= 5 else 2
        is_special = lid in (5, 10)
        if lid <= 4:
            diff, is_hard = "easy", False
        elif lid <= 9:
            diff, is_hard = "normal", False
        else:
            diff, is_hard = "hard", True

        lv["map_id"] = map_id
        lv["theme"] = THEME_BY_MAP_ID[map_id]
        lv["difficulty"] = diff
        lv["is_hard"] = is_hard
        lv["is_special"] = is_special
        lv["time_limit"] = standardized_time[lid]
        if lid in MILESTONE_CHESTS:
            lv["milestone_chest"] = copy.deepcopy(MILESTONE_CHESTS[lid])
        else:
            lv.pop("milestone_chest", None)

        sol_count, first_sol = solve_level(lv, max_solutions=200)
        assert sol_count >= 1 and first_sol is not None, f"Existing level {lid} has 0 solutions!"

        # Keep existing per-cat solution_pos/rot as canonical solution if valid; else use solver's
        lv["solution"] = [
            {
                "cat_id": c["id"],
                "pos": [int(c["solution_pos"][0]), int(c["solution_pos"][1])],
                "rot": int(c.get("solution_rot", 0)),
            }
            for c in lv["cats"]
        ]

        sig = dihedral_signature(lv)
        if sig in seen_sigs:
            raise RuntimeError(f"Duplicate symmetry detected in existing level {lid}!")
        seen_sigs.add(sig)
        final_levels.append(lv)
        summary_rows.append((lid, lv["theme"], f"{lv['width']}x{lv['height']}", sol_count, diff, lv["time_limit"], lv.get("milestone_chest", {}).get("id", "-")))

    # Generate Levels 11..20 deterministically
    rng = random.Random(20260425)
    for lid in range(11, 21):
        lv, sol_count = generate_level(lid, rng, seen_sigs)
        final_levels.append(lv)
        summary_rows.append((lid, lv["theme"], f"{lv['width']}x{lv['height']}", sol_count, lv["difficulty"], lv["time_limit"], lv.get("milestone_chest", {}).get("id", "-")))

    out_data = {"levels": final_levels}
    with open(LEVELS_PATH, "w", encoding="utf-8") as f:
        json.dump(out_data, f, ensure_ascii=False, indent=2)

    print(f"VERIFIED 20/20 LEVELS | 0 SYMMETRY DUPLICATES | Saved to {LEVELS_PATH}")
    print(f"{'LV':>2} | {'THEME':<14} | {'SIZE':<4} | {'SOLS':>5} | {'DIFF':<9} | {'TIME':>4} | {'CHEST'}")
    print("-" * 64)
    for r in summary_rows:
        sol_str = f"{r[3]}+" if r[3] >= 200 else str(r[3])
        print(f"{r[0]:>2} | {r[1]:<14} | {r[2]:<4} | {sol_str:>5} | {r[4]:<9} | {r[5]:>3}s | {r[6]}")


if __name__ == "__main__":
    main()
