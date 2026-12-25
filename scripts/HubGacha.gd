extends Control

signal currency_updated

const POOL := [
	{"name": "COZY BERET", "rarity": "SR", "art": preload("res://assets/ui/hub/cats/cat_sleep_cream_beret.webp")},
	{"name": "SUNNY CALICO", "rarity": "R", "art": preload("res://assets/ui/hub/avatars/av_calico.webp")},
	{"name": "STARRY BLANKET", "rarity": "SR", "art": preload("res://assets/ui/hub/avatars/av_black.webp")},
	{"name": "ROYAL GREY", "rarity": "SSR", "art": preload("res://assets/ui/hub/avatars/av_grey.webp")},
	{"name": "HONEY ORANGE", "rarity": "R", "art": preload("res://assets/ui/hub/avatars/av_orange.webp")},
]
const FRAMES := {
	"R": preload("res://assets/ui/hub/gacha/card_r.webp"),
	"SR": preload("res://assets/ui/hub/gacha/card_sr.webp"),
	"SSR": preload("res://assets/ui/hub/gacha/card_ssr.webp"),
}
const FIVE_TICKET_COST := 5

@onready var _machine: Node2D = $Stage/Machine
@onready var _dial: Sprite2D = $Stage/Machine/Dial
@onready var _center: Control = $Overlay/Center
@onready var _ball: Node2D = $Overlay/Center/Ball
@onready var _target: Vector2 = _ball.position
@onready var _top: Vector2 = _ball.get_node("Top").position
@onready var _bottom: Vector2 = _ball.get_node("Bottom").position
@onready var _burst: Sprite2D = $Overlay/Center/Burst
@onready var _prize: Control = $Overlay/Center/Prize
@onready var _machine_rest: float = _machine.rotation
@onready var _dial_rest: float = _dial.rotation

var is_spinning := false
var _spin: Tween
var _pop: Tween
var _items: Array[Dictionary] = []
var _index := 0
var _catalog := false
var _time := 0.0
var _sparkles: Array[Tween] = []
var _shown_left := -1
var _balls: Array[Vector2] = []
@onready var _calico_scale: float = $Stage/Calico.scale.y
@onready var _cream_scale: float = $Stage/Cream.scale.y


func _ready() -> void:
	for ball in $Stage/Machine/Capsules.get_children():
		_balls.append(ball.position)
	$Stage/FreeTicket.rewarded.connect(_grant_ticket)
	$DailyCheck.timeout.connect(_check_day)
	visibility_changed.connect(_check_day)
	$Stage/Pull1.pressed.connect(_perform_gacha_pull.bind(1))
	$Stage/Pull5.pressed.connect(_perform_gacha_pull.bind(5))
	$Stage/Info.pressed.connect(_browse)
	$Overlay/Center/Skip.pressed.connect(_skip)
	$Overlay/Center/Prize/OK.pressed.connect(_close)
	$Overlay/Center/Prize/Again.pressed.connect(_advance)
	visibility_changed.connect(_sync_motion)
	SaveManager.settings_changed.connect(_sync_motion)
	_sync_motion()
	_check_day()
	refresh_currencies()


func _text(vi: String, en: String) -> String:
	return SaveManager.tr_text(vi, en)


func refresh_currencies() -> void:
	var tickets := SaveManager.get_tickets()
	$Stage/Pull1.disabled = tickets < 1 or is_spinning
	$Stage/Pull5.disabled = tickets < FIVE_TICKET_COST or is_spinning
	$Stage/Pull1/Caption.text = _text("Quay", "Spin") + " ×1"
	$Stage/Pull5/Caption.text = _text("Quay", "Spin") + " ×5"
	$Stage/Pull1/Price.text = "1"
	$Stage/Pull5/Price.text = str(FIVE_TICKET_COST)
	$Stage/Pity.text = _text("Lượt quay", "Pulls") + "   %d / 40" % SaveManager.get_pity()
	$Yarn/Count.text = str(SaveManager.get_yarn())
	_refresh_ticket()
	$Stage/Info.tooltip_text = _text("Xem bộ thẻ", "View cards")
	$Overlay/Center/Skip.text = _text("Bỏ qua", "Skip")


func _check_day() -> void:
	if not is_visible_in_tree():
		$DailyCheck.stop()
		return
	if $DailyCheck.is_stopped():
		$DailyCheck.start()
	if SaveManager.ticket_ads_left() != _shown_left:
		_refresh_ticket()


func _refresh_ticket() -> void:
	_shown_left = SaveManager.ticket_ads_left()
	var caption := _text("Miễn phí 1 vé (%d/2)", "1 free ticket (%d/2)") % _shown_left
	if _shown_left == 0:
		caption = _text("Đã nhận hôm nay", "Claimed today")
	$Stage/FreeTicket.configure(caption, _shown_left > 0 and not is_spinning)


func _grant_ticket() -> void:
	if SaveManager.claim_ad_ticket():
		SoundManager.play_sfx("sfx_coin_collect")
		currency_updated.emit()
	refresh_currencies()


func _perform_gacha_pull(count: int) -> void:
	if $Stage/FreeTicket.pending():
		return
	if is_spinning or not is_visible_in_tree() or count not in [1, 5]:
		return
	var ticket_cost := 1 if count == 1 else FIVE_TICKET_COST
	if SaveManager.get_tickets() < ticket_cost:
		return
	is_spinning = true
	_catalog = false
	_index = 0
	_items.clear()
	# Cards use their own inventory. Cosmetic names are not gameplay skin IDs.
	var owned: Array = SaveManager.data.get("gacha_cards", []).duplicate()
	var yarn := 0
	for i in count:
		var item: Dictionary = POOL.pick_random().duplicate()
		item.is_new = not owned.has(item.name)
		if item.is_new:
			owned.append(item.name)
		else:
			yarn += 15
		_items.append(item)
	# Save the full batch with its cost before starting the skippable animation.
	SaveManager.data["gacha_cards"] = owned
	SaveManager.data["gacha_pity"] = (SaveManager.get_pity() + count) % 40
	SaveManager.data["yarn"] = SaveManager.get_yarn() + yarn
	SaveManager.add_tickets(-ticket_cost, "gacha_pull" if count == 1 else "gacha_pull_x5")
	currency_updated.emit()
	SoundManager.play_sfx("sfx_gacha_dial_turn")
	$Overlay.show()
	$Overlay.color.a = 0.0
	_prize.hide()
	_burst.hide()
	$Overlay/Center/Skip.show()
	if SaveManager.is_fx_enabled():
		_animate_spin()
	else:
		_finish()


func _animate_spin() -> void:
	_spin = create_tween()
	_spin.tween_property(_dial, "rotation", _dial_rest + TAU, 0.44).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var step := 0
	for angle in [-0.053, 0.064, -0.06, 0.045, -0.032, 0.0]:
		_spin.tween_property(_machine, "rotation", _machine_rest + angle, 0.085).set_trans(Tween.TRANS_SINE)
		_spin.parallel().tween_method(_mix, step / 6.0, (step + 1) / 6.0, 0.085)
		step += 1
	_spin.tween_callback(_drop)
	_spin.tween_property(_ball, "position:y", 80.0, 0.28).as_relative().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	_spin.parallel().tween_property(_ball, "scale", Vector2.ONE * 0.56, 0.2)
	_spin.tween_property(_ball, "position", _target, 0.49).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	_spin.parallel().tween_property(_ball, "scale", Vector2.ONE * 1.65, 0.49)
	_spin.parallel().tween_property($Overlay, "color:a", 0.68, 0.43)
	_spin.tween_callback(_split)
	_spin.tween_property(_ball.get_node("Top"), "position", _top + Vector2(-48, -96), 0.36)
	_spin.parallel().tween_property(_ball.get_node("Bottom"), "position", _bottom + Vector2(48, 96), 0.36)
	_spin.parallel().tween_property(_ball, "modulate:a", 0.0, 0.31).set_delay(0.05)
	_spin.tween_callback(_finish)


func _mix(t: float) -> void:
	for i in _balls.size():
		var motion := Vector2(sin(i * 2.4) * 6.0, -6.0 - float(i % 4) * 3.0)
		$Stage/Machine/Capsules.get_child(i).position = _balls[i] + motion * sin(t * PI) * (0.6 + 0.4 * sin(3.0 * TAU * t + i))


func _drop() -> void:
	_ball.position = _center.get_global_transform().affine_inverse() * $Stage/Machine/Door.global_position
	_ball.modulate.a = 1.0
	_ball.scale = Vector2.ONE * 0.2
	_ball.get_node("Whole").show()
	_ball.get_node("Top").hide()
	_ball.get_node("Bottom").hide()
	_ball.show()


func _split() -> void:
	_ball.get_node("Whole").hide()
	_ball.get_node("Top").position = _top
	_ball.get_node("Bottom").position = _bottom
	_ball.get_node("Top").show()
	_ball.get_node("Bottom").show()
	_burst.show()


func _skip() -> void:
	SoundManager.play_sfx("sfx_ui_click")
	_finish()


func _finish() -> void:
	if not is_spinning:
		return
	if _spin and _spin.is_valid():
		_spin.kill()
	is_spinning = false
	_mix(0.0)
	_machine.rotation = _machine_rest
	_dial.rotation = _dial_rest
	_ball.hide()
	refresh_currencies()
	_show_card()


func _browse() -> void:
	if is_spinning or $Overlay.visible:
		return
	_catalog = true
	_items.assign(POOL)
	_index = 0
	_show_card()


func _show_card() -> void:
	$Overlay.show()
	$Overlay.color.a = 0.68
	$Overlay/Center/Skip.hide()
	_burst.visible = SaveManager.is_fx_enabled() and not _catalog
	var item := _items[_index]
	var has_more := _index + 1 < _items.size()
	_prize.show()
	_prize.get_node("Frame").texture = FRAMES[item.rarity]
	_prize.get_node("Rarity").text = item.rarity
	_prize.get_node("Cat").texture = item.art
	_prize.get_node("Name").text = item.name
	_prize.get_node("Index").text = "%d / %d" % [_index + 1, _items.size()]
	_prize.get_node("OK").text = _text("Đóng", "Close")
	var again := _prize.get_node("Again") as Button
	again.disabled = false
	again.text = _text("Thẻ tiếp", "Next card")
	if _catalog:
		SoundManager.play_sfx("sfx_ui_click")
		_prize.get_node("Title").text = _text("BỘ THẺ", "CARD SET")
		var owned: Array = SaveManager.data.get("gacha_cards", [])
		_prize.get_node("Bonus").text = _text("Đã có", "Owned") if owned.has(item.name) else _text("Chưa có", "Locked")
		_prize.get_node("Tickets").text = _text("Mỗi thẻ 20%   ·   Trùng nhận 15 len", "20% per card   ·   Duplicates give 15 yarn")
	else:
		SoundManager.play_sfx("sfx_coin_collect")
		_prize.get_node("Title").text = _text("QUÀ GACHA", "GACHA REWARD")
		_prize.get_node("Bonus").text = _text("MỚI!", "NEW!") if item.is_new else _text("Trùng   +15 len", "Duplicate   +15 yarn")
		_prize.get_node("Tickets").text = _text("Còn %d vé", "%d tickets left") % SaveManager.get_tickets()
		if not has_more:
			again.text = _text("Quay · 1 vé", "Spin · 1 ticket")
			again.disabled = SaveManager.get_tickets() < 1
	if _pop and _pop.is_valid():
		_pop.kill()
	_prize.scale = Vector2.ONE
	if SaveManager.is_fx_enabled():
		_pop = create_tween()
		_pop.tween_property(_prize, "scale", Vector2.ONE, 0.29).from(Vector2.ONE * 0.78).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _advance() -> void:
	if not _catalog and _index + 1 == _items.size():
		_perform_gacha_pull(1)
		return
	_index = (_index + 1) % _items.size()
	_show_card()


func _close() -> void:
	SoundManager.play_sfx("sfx_ui_click")
	_prize.hide()
	$Overlay.hide()


func _sync_motion() -> void:
	var active := is_visible_in_tree() and SaveManager.is_fx_enabled()
	set_process(active)
	if active and _sparkles.is_empty():
		for i in 7:
			var star := get_node("Stage/Spark%d" % i) as Sprite2D
			var tw := create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			tw.tween_interval(0.12 * i)
			tw.tween_property(star, "modulate:a", 0.24, 0.74)
			tw.tween_property(star, "modulate:a", 1.0, 0.91)
			_sparkles.append(tw)
	elif not active:
		for i in _sparkles.size():
			_sparkles[i].kill()
			get_node("Stage/Spark%d" % i).modulate.a = 1.0
		_sparkles.clear()
	if not SaveManager.is_fx_enabled():
		$Stage/Calico.scale.y = _calico_scale
		$Stage/Cream.scale.y = _cream_scale


func _process(delta: float) -> void:
	_time += delta
	if _prize.is_visible_in_tree():
		_burst.rotation = sin(_time * 0.65) * 0.18
		return
	$Stage/Calico/Cat.frame = int(_time * 10.0) % 12
	$Stage/Cream/Cat.frame = int(_time * 10.0 + 5.0) % 12
	$Stage/Calico.scale.y = _calico_scale * (1.0 + sin(_time * 2.7) * 0.023)
	$Stage/Cream.scale.y = _cream_scale * (1.0 + sin(_time * 2.3 + 1.7) * 0.021)
