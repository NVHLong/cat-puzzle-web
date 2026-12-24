extends Node

const LEVELS_PATH := "res://data/levels.json"
const CATS_PATH := "res://data/cats.json"
const BIOMES_PATH := "res://data/biomes.json"

const BASE_SHAPES := {
	"1x1": [Vector2i(0, 0)],
	"1x2": [Vector2i(0, 0), Vector2i(1, 0)],
	"1x3": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)],
	"2x2": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)],
	"L-3": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)],
}

var levels: Array[Dictionary] = []
var levels_by_id: Dictionary = {}
var skins: Array[Dictionary] = []
var skins_by_id: Dictionary = {}
var biomes: Array[Dictionary] = []
var biomes_by_id: Dictionary = {}


func _ready() -> void:
	_load_all()


func _load_all() -> void:
	levels.clear()
	levels_by_id.clear()
	skins.clear()
	skins_by_id.clear()
	biomes.clear()
	biomes_by_id.clear()

	var lv_root := _read_json(LEVELS_PATH)
	for item in lv_root.get("levels", []):
		if item is Dictionary:
			levels.append(item)
			levels_by_id[int(item.get("id", 0))] = item

	var cat_root := _read_json(CATS_PATH)
	for item in cat_root.get("skins", []):
		if item is Dictionary:
			skins.append(item)
			skins_by_id[str(item.get("id", ""))] = item

	var bio_root := _read_json(BIOMES_PATH)
	for item in bio_root.get("biomes", []):
		if item is Dictionary:
			biomes.append(item)
			biomes_by_id[int(item.get("id", 0))] = item


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("LevelData missing JSON: " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var txt := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(txt)
	return parsed if parsed is Dictionary else {}


func get_level(level_id: int) -> Dictionary:
	return levels_by_id.get(level_id, {})


func get_all_levels() -> Array[Dictionary]:
	return levels


func get_level_ids() -> Array[int]:
	var ids: Array[int] = []
	ids.assign(levels_by_id.keys())
	ids.sort()
	return ids


func get_next_level_id(level_id: int) -> int:
	var ids := get_level_ids()
	var index := ids.find(level_id)
	return ids[index + 1] if index >= 0 and index + 1 < ids.size() else 0


func get_biome(map_id: int) -> Dictionary:
	return biomes_by_id.get(map_id, biomes[0] if not biomes.is_empty() else {})


func get_all_biomes() -> Array[Dictionary]:
	return biomes


func get_skin(skin_id: String) -> Dictionary:
	if skins_by_id.has(skin_id):
		return skins_by_id[skin_id]
	return {
		"id": skin_id,
		"name_vi": skin_id,
		"name_en": skin_id,
		"shape_id": "1x1",
		"rarity": "common",
		"biome_theme": "living_room",
		"body_hex": "#FFE7C2",
		"accent_hex": "#F4B97A",
		"outline_hex": "#5D4B7A",
		"duplicate_fish": 15,
		"unlocked_default": true,
	}


func get_all_skins() -> Array[Dictionary]:
	return skins


func get_skins_by_shape(shape_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in skins:
		if str(s.get("shape_id", "")) == shape_id:
			out.append(s)
	return out


func get_rotated_cells(shape_id: String, rot_deg: int) -> Array[Vector2i]:
	var base: Array = BASE_SHAPES.get(shape_id, [Vector2i(0, 0)])
	var cells: Array[Vector2i] = []
	for c in base:
		cells.append(c)

	var steps := posmod(int(roundf(float(rot_deg) / 90.0)), 4)
	for _i in range(steps):
		var rotated: Array[Vector2i] = []
		var min_x := 999
		var min_y := 999
		for p in cells:
			var np := Vector2i(-p.y, p.x)
			rotated.append(np)
			min_x = mini(min_x, np.x)
			min_y = mini(min_y, np.y)
		cells.clear()
		for p in rotated:
			cells.append(Vector2i(p.x - min_x, p.y - min_y))
	return cells


func get_shape_bounds(shape_id: String, rot_deg: int) -> Vector2i:
	var cells := get_rotated_cells(shape_id, rot_deg)
	var max_x := 0
	var max_y := 0
	for c in cells:
		max_x = maxi(max_x, c.x)
		max_y = maxi(max_y, c.y)
	return Vector2i(max_x + 1, max_y + 1)
