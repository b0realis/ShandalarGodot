class_name MpnEventShow
extends Control
## [QoL] WHAT HAPPENED, SHOWN ON THE REPLAY'S TABLE (the owner, 2026-12-17:
## "indicate visually what happened"). Read from the record alone: the
## record shown and the states on either side of it. Nothing is guessed and
## no rule is run: a card flies only between two places the record names
## (a hand and the object cast from it, a card that died and its owner's
## graveyard), a number floats only where the record dealt or changed it.
##
## As in the duel (campaign 2026-12-17, the owner's pick): a cast flies
## from its hand to the chain, a land to its place, a card that died to its
## graveyard, a drawn card from the library to the hand; the card that
## acts glows; damage floats over what took it and a life total that
## changed flashes. Every cue ends inside the step's own time ([member
## seconds]); a step too short for a flight gets the glow only.

var table: MpnDuelTable
## The time a step stands on the screen at the player's speed.
var seconds := 0.7
## handle -> Rect2 (global): where each card was last drawn, kept across
## steps so a card removed by one record can still fly at the next.
var _last_rects: Dictionary = {}

const GLOW_INK := Color(1.0, 0.86, 0.35)
const HURT_INK := Color(0.72, 0.08, 0.06)
const GAIN_INK := Color(0.10, 0.48, 0.16)
## Below this a step is too short to follow a flight with the eye.
const LEAST_FLIGHT := 0.15
## Records a removed card's `die` or `leave` is looked for after the state
## that removed it.
const LOOK_AHEAD := 6

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 85
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Where every card stands now; called before the table changes.
func remember() -> void:
	if table != null: _last_rects.merge(table.card_rects(), true)

## A jump (not one step on): nothing of the old place is kept.
func forget() -> void:
	_last_rects.clear()
	for child in get_children():
		child.queue_free()

## The cues of [param records] at [param index], drawn once the table has
## been laid out for it. [param before] and [param after] are the states
## on either side of the record.
func show_record(records: Array, index: int, before: Dictionary, after: Dictionary, headers: Dictionary) -> void:
	if table == null or index < 0 or index >= records.size(): return
	# One frame on: the table's rows sort at the end of this one.
	await get_tree().process_frame
	if not is_inside_tree() or table == null: return
	var now := table.card_rects()
	var record: Dictionary = records[index]
	var data: Dictionary = record.data
	var flights := seconds >= LEAST_FLIGHT
	match record.kind:
		"cast", "land":
			var handle: Variant = data.get("object")
			var pid := _seat(data.get("player"))
			if flights and now.has(handle) and pid >= 0:
				_fly(handle, table.hand_rect(pid), now[handle], after)
			elif now.has(handle): _glow(now[handle])
		"activate", "tap", "untap", "mana", "regenerate", "enter", "discard":
			var handle: Variant = data.get("object")
			if now.has(handle): _glow(now[handle])
		"attack":
			for handle in data.get("objects", []) if data.get("objects") is Array else []:
				if now.has(handle): _glow(now[handle])
		"block":
			if now.has(data.get("blocker")): _glow(now[data.blocker])
		"damage":
			var source: Variant = data.get("source")
			if now.has(source): _glow(now[source])
			var target: Variant = data.get("target")
			if MpnCodec._integer(data.get("amount"), 0, 1000000):
				var at := Rect2()
				if target in ["P1", "P2"]: at = table.life_rect(_seat(target))
				elif now.has(target): at = now[target]
				elif _last_rects.has(target): at = _last_rects[target]
				if at.size != Vector2.ZERO and int(data.amount) > 0:
					_float("−%d" % int(data.amount), at, HURT_INK)
		"draw":
			var pid := _seat(data.get("player"))
			if flights and pid >= 0: _fly_back(table.library_rect(pid), table.hand_rect(pid))
		"die":
			var pid := _seat(data.get("player"))
			if pid >= 0: _glow(table.graveyard_rect(pid))
		"state":
			_state_cues(records, index, before, after, data)
	_last_rects.merge(now, true)

## A state's own cues: each life total that changed flashes with its
## difference; each card it removed that the next records say died flies
## to its owner's graveyard, one they say left fades where it stood.
func _state_cues(records: Array, index: int, before: Dictionary, after: Dictionary, data: Dictionary) -> void:
	if before.has("players") and after.has("players"):
		for pid in 2:
			var was := int(before.players[pid].life)
			var now := int(after.players[pid].life)
			if was != now:
				_float(("+%d" if now > was else "−%d") % absi(now - was), table.life_rect(pid), GAIN_INK if now > was else HURT_INK)
				table.flash_life(pid, now > was, seconds)
	if seconds < LEAST_FLIGHT: return
	for handle in data.get("removed", []):
		if not _last_rects.has(handle): continue
		var fate := ""
		var owner := -1
		for i in range(index + 1, mini(records.size(), index + 1 + LOOK_AHEAD)):
			var next: Dictionary = records[i]
			if next.kind == "state": break
			var named: Variant = next.data.get("object")
			if named is String and named == handle and next.kind in ["die", "leave"]:
				fate = next.kind
				owner = _seat(next.data.get("player"))
				if fate == "die": break
		var row: Variant = before.get("objects", {}).get(handle)
		if owner < 0 and row is Dictionary: owner = int(row.get("owner", -1))
		if fate == "die" and owner >= 0 and row is Dictionary:
			_fly_row(row, _last_rects[handle], table.graveyard_rect(owner))
		elif fate != "" and row is Dictionary:
			_fade_row(row, _last_rects[handle])

## A recorded seat ("P1", "P2"); -1 for anything else another writer sent.
static func _seat(value: Variant) -> int:
	if not value is String: return -1
	return 0 if value == "P1" else 1 if value == "P2" else -1

func _local(global_point: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_point

func _local_rect(rect: Rect2) -> Rect2:
	var scale_now := get_global_transform().get_scale()
	return Rect2(_local(rect.position), rect.size / scale_now)

func _glow(rect: Rect2) -> void:
	if rect.size == Vector2.ZERO: return
	var ring := Panel.new()
	var style := StyleBoxFlat.new()
	style.draw_center = false
	style.set_border_width_all(3)
	style.border_color = GLOW_INK
	style.set_corner_radius_all(5)
	style.shadow_color = Color(GLOW_INK, 0.55)
	style.shadow_size = 10
	ring.add_theme_stylebox_override("panel", style)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var local := _local_rect(rect).grow(3)
	ring.position = local.position
	ring.size = local.size
	add_child(ring)
	var tween := ring.create_tween()
	tween.tween_property(ring, "modulate:a", 0.0, maxf(0.1, seconds * 0.9)).set_delay(seconds * 0.3)
	tween.finished.connect(ring.queue_free)

func _float(text: String, rect: Rect2, ink: Color) -> void:
	if rect.size == Vector2.ZERO: return
	var badge := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = ink
	style.border_color = Color(1, 1, 1, 0.85)
	style.set_border_width_all(2)
	style.set_corner_radius_all(14)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	badge.add_theme_stylebox_override("panel", style)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := Label.new()
	words.text = text
	words.add_theme_font_size_override("font_size", 26)
	words.add_theme_color_override("font_color", Color.WHITE)
	var font := GameSkin.font("font_body")
	if font != null: words.add_theme_font_override("font", font)
	badge.add_child(words)
	add_child(badge)
	badge.reset_size()
	var local := _local_rect(rect)
	badge.position = local.get_center() - badge.size * 0.5
	var tween := badge.create_tween()
	tween.set_parallel(true)
	tween.tween_property(badge, "position:y", badge.position.y - 28.0, maxf(0.12, seconds * 0.9))
	tween.tween_property(badge, "modulate:a", 0.0, maxf(0.1, seconds * 0.5)).set_delay(seconds * 0.5)
	tween.chain().tween_callback(badge.queue_free)

## The object [param handle] flies from [param from] to where it stands
## now; the real card is hidden under its ghost until it lands.
func _fly(handle: String, from: Rect2, to: Rect2, state: Dictionary) -> void:
	var row: Variant = state.get("objects", {}).get(handle)
	if from.size == Vector2.ZERO or not row is Dictionary:
		_glow(to)
		return
	var card := table.widget_for(handle)
	if card != null: card.modulate.a = 0.0
	var ghost := _ghost(row, from)
	_travel(ghost, to, func() -> void:
		if is_instance_valid(card): card.modulate.a = 1.0
		_glow(to))

func _fly_row(row: Dictionary, from: Rect2, to: Rect2) -> void:
	if from.size == Vector2.ZERO or to.size == Vector2.ZERO: return
	_travel(_ghost(row, from), to, Callable())

func _fade_row(row: Dictionary, at: Rect2) -> void:
	var ghost := _ghost(row, at)
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "modulate:a", 0.0, maxf(0.1, seconds * 0.8))
	tween.finished.connect(ghost.queue_free)

## A card back from [param from] to [param to]: a drawn card, unseen.
func _fly_back(from: Rect2, to: Rect2) -> void:
	if from.size == Vector2.ZERO or to.size == Vector2.ZERO: return
	var back := CardInstance.new(CardData.new("Hidden card", "", 0), -1, 0)
	back.face_down = true
	var ghost := MiniCard.new(back)
	ghost.face_down = true
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ghost)
	ghost.position = _local(from.position)
	_travel(ghost, Rect2(to.position, from.size), Callable())

## Display copies of recorded rows, made by one adapter ([MpnProjection]).
var _maker: MpnProjection = null

func _ghost(row: Dictionary, at: Rect2) -> MiniCard:
	if _maker == null or _maker._ids.size() > 4096: _maker = MpnProjection.new()
	var inst := _maker._card(row)
	inst.tapped = false # in the air, a card is drawn upright
	var ghost := MiniCard.new(inst)
	ghost.face_down = inst.face_down
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ghost)
	ghost.position = _local(at.position)
	return ghost

func _travel(ghost: Control, to: Rect2, landed: Callable) -> void:
	var tween := ghost.create_tween()
	tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(ghost, "position", _local(to.position), clampf(seconds * 0.6, 0.12, 0.45))
	tween.finished.connect(func() -> void:
		ghost.queue_free()
		if landed.is_valid(): landed.call())
