extends Node

const SFX_POOL_SIZE := 8
const COOLDOWN_MS := 60
const SFX_DIR := "res://assets/audio/sfx/"
const BGM_DIR := "res://assets/audio/bgm/"

const SHAPE_MEOW_PITCH := {
	"1x1": 1.24,
	"1x2": 1.08,
	"1x3": 0.96,
	"2x2": 0.82,
	"L-3": 1.02,
}

var _audio_unlocked: bool = false
var _sfx_players: Array[AudioStreamPlayer] = []
var _sfx_cursor: int = 0
var _sfx_cache: Dictionary = {}
var _last_play_ms: Dictionary = {}

var _bgm_a: AudioStreamPlayer = null
var _bgm_b: AudioStreamPlayer = null
var _bgm_active_is_a: bool = true
var _current_bgm_id: String = ""
var _is_ducked: bool = false
var _is_urgent: bool = false
var _focus_muted: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = _safe_bus("SFX")
		add_child(p)
		_sfx_players.append(p)

	_bgm_a = AudioStreamPlayer.new()
	_bgm_a.bus = _safe_bus("BGM")
	add_child(_bgm_a)

	_bgm_b = AudioStreamPlayer.new()
	_bgm_b.bus = _safe_bus("BGM")
	add_child(_bgm_b)

	if has_node("/root/SaveManager"):
		SaveManager.settings_changed.connect(_apply_settings)
	_apply_settings()


func _input(event: InputEvent) -> void:
	if _audio_unlocked:
		return
	if event is InputEventMouseButton or event is InputEventScreenTouch or event is InputEventKey:
		_audio_unlocked = true
		_apply_settings()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_focus_muted = true
		_set_master_mute(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		_focus_muted = false
		_set_master_mute(false)


func _safe_bus(bus_name: String) -> String:
	var idx := AudioServer.get_bus_index(bus_name)
	return bus_name if idx >= 0 else "Master"


func _set_master_mute(muted: bool) -> void:
	var idx := AudioServer.get_bus_index("Master")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)


func _apply_settings() -> void:
	if not has_node("/root/SaveManager"):
		return
	var bgm_idx := AudioServer.get_bus_index("BGM")
	if bgm_idx >= 0:
		AudioServer.set_bus_mute(bgm_idx, not SaveManager.is_bgm_enabled())
		AudioServer.set_bus_volume_db(bgm_idx, -10.0 if _is_ducked else -4.0)
	var sfx_idx := AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		AudioServer.set_bus_mute(sfx_idx, not SaveManager.is_sfx_enabled())
	var ui_idx := AudioServer.get_bus_index("UI")
	if ui_idx >= 0:
		AudioServer.set_bus_mute(ui_idx, not SaveManager.is_sfx_enabled())


func _load_stream(base_dir: String, file_stem: String) -> AudioStream:
	var key := base_dir + file_stem
	if _sfx_cache.has(key):
		return _sfx_cache[key]
	for ext: String in [".wav", ".ogg", ".mp3"]:
		var path: String = base_dir + file_stem + ext
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is AudioStream:
				_sfx_cache[key] = res
				return res
	_sfx_cache[key] = null
	return null


func play_sfx(sfx_name: String, pitch_override: float = -1.0, bus_name: String = "SFX") -> void:
	if _focus_muted:
		return
	if has_node("/root/SaveManager") and not SaveManager.is_sfx_enabled():
		return
	var now_ms := Time.get_ticks_msec()
	var prev_ms := int(_last_play_ms.get(sfx_name, -9999))
	if now_ms - prev_ms < COOLDOWN_MS:
		return
	_last_play_ms[sfx_name] = now_ms

	var stream := _load_stream(SFX_DIR, sfx_name)
	if stream == null:
		return

	var player := _sfx_players[_sfx_cursor]
	_sfx_cursor = (_sfx_cursor + 1) % _sfx_players.size()
	player.stream = stream
	player.bus = _safe_bus(bus_name)
	player.pitch_scale = pitch_override if pitch_override > 0.0 else randf_range(0.92, 1.08)
	player.volume_db = 0.0
	player.play()


func play_ui(sfx_name: String, pitch_override: float = -1.0) -> void:
	play_sfx(sfx_name, pitch_override, "UI")


func play_meow(shape_id: String) -> void:
	var base_pitch: float = float(SHAPE_MEOW_PITCH.get(shape_id, 1.0))
	var jitter := randf_range(0.95, 1.05)
	var clip := "cat_meow_01" if randf() < 0.5 else "cat_meow_02"
	play_sfx(clip, base_pitch * jitter, "SFX")


func play_bgm(bgm_id: String) -> void:
	if bgm_id == "" or bgm_id == _current_bgm_id:
		return
	_current_bgm_id = bgm_id
	var stream := _load_stream(BGM_DIR, bgm_id)
	if stream == null:
		return

	var incoming := _bgm_b if _bgm_active_is_a else _bgm_a
	var outgoing := _bgm_a if _bgm_active_is_a else _bgm_b
	_bgm_active_is_a = not _bgm_active_is_a

	incoming.stream = stream
	incoming.volume_db = -36.0
	incoming.pitch_scale = 1.06 if _is_urgent else 1.0
	incoming.play()

	var tw := create_tween().set_parallel(true)
	tw.tween_property(incoming, "volume_db", 0.0, 0.8)
	if outgoing.playing:
		tw.tween_property(outgoing, "volume_db", -36.0, 0.8)
		tw.chain().tween_callback(outgoing.stop)


func set_ducked(ducked: bool) -> void:
	_is_ducked = ducked
	var bgm_idx := AudioServer.get_bus_index("BGM")
	if bgm_idx >= 0:
		AudioServer.set_bus_volume_db(bgm_idx, -10.0 if _is_ducked else -4.0)


func set_hard_urgency(urgent: bool) -> void:
	_is_urgent = urgent
	var target_pitch := 1.06 if _is_urgent else 1.0
	if _bgm_a:
		_bgm_a.pitch_scale = target_pitch
	if _bgm_b:
		_bgm_b.pitch_scale = target_pitch
