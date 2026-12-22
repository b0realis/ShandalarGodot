class_name InkReveal
extends Control
## [QoL] "REVEAL A CARD" PLAYED (Arcane Ink, campaign 2026-12-20, iui; the
## owner's pick of the PHASE 1 pictures: "A, with B's flood for rares").
## Over the Inkwells window ([InkwellsWindow]) on a dark stage: the chosen
## inkwell glows at the foot, the card rises face down out of it on a swirl
## of that ink, grows and turns over large (the duel's own [CardPreview]).
## A common or uncommon ends in a soft glow of the ink; a RARE adds the gold
## sunburst and the watercolor flood of its colors ([InkDrawing.Flood]) —
## its face first an ink sketch, then its colors flooding in from the
## middle; on the Quest, the browser and the handhelds the flood is a wash
## that clears ([method light_flood]), no offscreen picture. A card new to
## the collection wears a red wax "New" seal. Then the card's name, its
## rarity and "new to your collection" (or how many the player has now),
## "Reveal another" (while the ink lasts) and Done, and the ink left.
##
## SKIPPABLE AT ANY MOMENT: a click, a tap, Space, Return or the pad's A
## plays on to the card at once, and so does Escape or B; once it is shown,
## Escape or B is Done. Sound through the game's switch ([method
## InkDrawing.sound]): the ink's own world-magic call as it rises, the draw
## as it turns, the reward for a rare; nothing with the sound off.

signal closed

const HEADING := "Reveal a card"
const AGAIN := "Reveal another"
const DONE := "Done"
const NEW_WORDS := "%s · new to your collection"
const OWNED_WORDS := "%s · you now have %d"
const LEFT_WORDS := "%d %s ink left"
## The beats, in seconds: the rise, the growth, the turn, and the end of a
## plain card and of a rare (its flood).
const RISEN := 0.75
const GROWN := 1.15
const TURNED := 1.5
const PLAIN_END := 1.75
const RARE_END := 2.45
const FINGER := 48.0

## Test seam: -1 the platform decides, 0 the full flood, 1 the light one.
static var light_flood_forced := -1

var player_id := ""
var color := "R"
var result := {}
var card_name := ""
var rarity := "common"
## The sounds asked of the speakers (the sound switch on).
var sounds: Array = []
var time := 0.0
var _end := PLAIN_END
var _done_once := false
var _well: InkDrawing.Well
var _glow: TextureRect
var _swirl: InkDrawing.Swirl
var _sparks: InkDrawing.Sparks
var _rays: InkDrawing.Rays
var _card: InkDrawing.CardTurn
var _flood: InkDrawing.Flood
var _seal: InkDrawing.NewSeal
var _texts: VBoxContainer
var _again: Button
var _done: Button
var _left: Label
var _turn_heard := false
## THE CALM PLATES (hink-4: no word written over the sunburst, the sparks or
## the swirl): under the heading (drawn last) and under the card's words.
var _heading: Label
var _heading_plate: InkDrawing.Plate
var _texts_plate: InkDrawing.Plate


## The reveal of [param result] ([method ArcaneInk.reveal_card]'s answer,
## [param color]'s ink) over [param host], playing.
static func play(host: Node, profile_id: String, ink_color: String, revealed: Dictionary) -> InkReveal:
	var stage := InkReveal.new()
	stage.player_id = profile_id
	stage.color = ink_color
	stage.result = revealed
	host.add_child(stage)
	return stage


## Whether the rare's flood is the light one here: the Quest and the other
## phones and tablets, the browser, the handhelds.
static func light_flood() -> bool:
	if light_flood_forced >= 0: return light_flood_forced == 1
	return OS.has_feature("web") or OS.has_feature("android") or OS.has_feature("mobile") \
		or Settings.handheld() != ""


func _ready() -> void:
	name = "InkReveal"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 10
	var veil := ColorRect.new()
	veil.color = Color(0.02, 0.02, 0.03, 0.86)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	# The players' look (flook): its dark, its frame, its plates.
	ProfileLook.dress_stage(self)
	_heading_plate = InkDrawing.Plate.new("HeadingPlate")
	ProfileLook.dress_plate(_heading_plate, true)
	add_child(_heading_plate)
	_heading = InkDrawing.words(HEADING, 30, ProfileLook.heading_ink(), true)
	_heading.name = "Heading"
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_heading.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_heading.offset_top = 14
	ProfileLook.stage_heading(_heading)
	add_child(_heading)
	_begin()
	resized.connect(func() -> void: pose(time))


## A card to play: the pieces for [member result], from the start.
func _begin() -> void:
	for piece in [_glow, _swirl, _well, _sparks, _rays, _card, _seal, _texts_plate, _texts]:
		if piece != null and is_instance_valid(piece):
			remove_child(piece)
			piece.queue_free()
	_flood = null
	_seal = null
	_rays = null
	card_name = String(result.get("card", ""))
	rarity = String(result.get("rarity", "common"))
	if not InkDrawing.RARITY_WORDS.has(rarity): rarity = "common"
	var rare := InkDrawing.is_rare(rarity)
	_end = RARE_END if rare else PLAIN_END
	time = 0.0
	_done_once = false
	_turn_heard = false
	var light: Color = InkDrawing.GLOW[color]
	_glow = InkDrawing.glow(Color(light, 0.5), Vector2.ZERO, 260.0)
	add_child(_glow)
	if rare:
		_rays = InkDrawing.Rays.new()
		add_child(_rays)
	_swirl = InkDrawing.Swirl.new()
	_swirl.color = (InkDrawing.INK[color] as Color).lightened(0.15)
	_swirl.light = light
	add_child(_swirl)
	_card = InkDrawing.CardTurn.new(card_name)
	_card.name = "Card"
	if rare:
		_flood = InkDrawing.Flood.new(card_name, InkDrawing.INK[InkDrawing.card_ink(card_name, color)], light_flood())
		_card.use_face(_flood)
	add_child(_card)
	_well = InkDrawing.Well.new(color, 0.8)
	_well.name = "Well"
	_well.lit = true
	add_child(_well)
	_sparks = InkDrawing.Sparks.new()
	_sparks.color = light.lightened(0.3)
	add_child(_sparks)
	if bool(result.get("new", false)):
		_seal = InkDrawing.NewSeal.new(30.0)
		add_child(_seal)
	_texts_plate = InkDrawing.Plate.new("TextsPlate")
	ProfileLook.dress_plate(_texts_plate)
	add_child(_texts_plate)
	_texts = _words()
	add_child(_texts)
	_texts.visible = false
	# The heading and its plate last: over the sunburst and the sparks.
	move_child(_heading_plate, -1)
	move_child(_heading, -1)
	InkDrawing.sound(self, "sfx_world_magic_" + String(InkDrawing.WORDS[color]), sounds)
	pose(0.0)
	# The ring is the stage's while the card rises (bui-1): not the window's
	# button under it, and not nobody's after "Reveal another".
	InkDrawing.hold_ring(self)


## The name, the rarity line, the buttons and the ink left.
func _words() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = "Texts"
	column.add_theme_constant_override("separation", 8)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := InkDrawing.words(card_name, 30, ProfileLook.stage_ink(), true)
	title.name = "CardName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var data := ArcaneInk.of(player_id)
	var word := String(InkDrawing.RARITY_WORDS[rarity])
	var line := NEW_WORDS % word if bool(result.get("new", false)) \
		else OWNED_WORDS % [word, int((data["collection"] as Dictionary).get(card_name, 1))]
	var rarity_line := InkDrawing.words(line, 19, ProfileLook.rarity_ink(rarity))
	rarity_line.name = "RarityLine"
	rarity_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(rarity_line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	var left := int((data["ink"] as Dictionary).get(color, 0))
	_again = ProfileLook.button(AGAIN, Vector2(200, FINGER), 19)
	_again.name = "Again"
	_again.disabled = left < ArcaneInk.SINGLE_COST
	_again.pressed.connect(reveal_again)
	row.add_child(_again)
	_done = ProfileLook.button(DONE, Vector2(200, FINGER), 19, true)
	_done.name = "Done"
	_done.pressed.connect(close)
	row.add_child(_done)
	column.add_child(row)
	_left = InkDrawing.words(LEFT_WORDS % [left, String(InkDrawing.WORDS[color])], 16, ProfileLook.stage_quiet())
	_left.name = "InkLeft"
	_left.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_left)
	return column


## THE POSE AT [param t] SECONDS: every piece placed for that moment.
func pose(t: float) -> void:
	time = clampf(t, 0.0, _end)
	var v := size if size.x > 0.0 else get_viewport_rect().size
	var k := minf(1.0, minf((v.x - 40.0) / CardPreview.SIZE.x, v.y * 0.54 / CardPreview.SIZE.y))
	var final_at := Vector2(v.x * 0.5, 74.0 + CardPreview.SIZE.y * k * 0.5)
	var well_k := minf(1.0, v.x / 640.0)
	var well_size := Vector2(170, 186) * well_k
	var mouth := Vector2(v.x * 0.5, v.y - 30.0 - well_size.y * 0.92)
	_well.size = well_size
	_well.position = Vector2(v.x * 0.5 - well_size.x * 0.5, v.y - 30.0 - well_size.y)
	var rise := _ease(inverse_lerp(0.15, RISEN, time))
	var grow := _ease(inverse_lerp(RISEN, GROWN, time))
	var turn := _ease(inverse_lerp(GROWN, TURNED, time))
	var risen_at := mouth + Vector2(0, -CardPreview.SIZE.y * 0.42 * 0.5 - 30.0)
	var at := mouth.lerp(risen_at, rise).lerp(final_at, grow)
	var scale_now := lerpf(lerpf(0.12, 0.42, rise), k, grow)
	_card.place(at, scale_now)
	_card.modulate.a = clampf(time / 0.15, 0.0, 1.0)
	_card.set_turn(turn)
	# The well and its glow fade as the card leaves it; the swirl turns.
	var leave := _ease(inverse_lerp(GROWN, TURNED, time))
	_well.modulate.a = lerpf(clampf(time / 0.2, 0.0, 1.0), 0.0, leave)
	InkDrawing.place_glow(_glow, mouth.lerp(final_at, grow), lerpf(220.0, 300.0, grow))
	_glow.modulate.a = lerpf(1.0, 0.45, turn)
	_swirl.center = mouth.lerp(final_at, grow * 0.8)
	_swirl.radius = lerpf(140.0, 260.0, grow) * well_k
	_swirl.phase = time * 0.45
	_swirl.strength = (1.0 - _ease(inverse_lerp(GROWN, TURNED + 0.1, time))) * clampf(time / 0.2, 0.0, 1.0)
	_swirl.queue_redraw()
	_sparks.center = final_at
	_sparks.radius = 260.0 * k
	_sparks.reach = inverse_lerp(TURNED - 0.15, TURNED + 0.45, time)
	_sparks.queue_redraw()
	if _rays != null:
		_rays.center = final_at
		_rays.radius = 480.0 * k
		_rays.strength = _ease(inverse_lerp(TURNED - 0.1, TURNED + 0.4, time))
		_rays.turn = time * 0.08
		_rays.queue_redraw()
	if _flood != null:
		_flood.set_wash(_ease(inverse_lerp(TURNED, RARE_END - 0.05, time)))
	if _seal != null:
		_seal.visible = time >= TURNED
		_seal.scale = Vector2.ONE * k * lerpf(1.6, 1.0, _ease(inverse_lerp(TURNED, TURNED + 0.25, time)))
		_seal.position = final_at + Vector2(CardPreview.SIZE.x * k * 0.5 - 40.0 * k, -CardPreview.SIZE.y * k * 0.5 - 6.0 * k) \
			- _seal.size * 0.5 + Vector2(_seal.radius, _seal.radius) * 0.2
	_texts.size = Vector2(v.x, 0)
	_texts.reset_size()
	_texts.size.x = v.x
	_texts.position = Vector2(0, final_at.y + CardPreview.SIZE.y * k * 0.5 + 14.0)
	_heading_plate.cover([_heading])
	_texts_plate.cover([_texts])
	if time >= TURNED and not _turn_heard:
		_turn_heard = true
		InkDrawing.sound(self, "sfx_reward" if _rays != null else "sfx_draw", sounds)


static func _ease(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _process(delta: float) -> void:
	if finished(): return
	pose(time + delta)
	if time >= _end: _finish()


func finished() -> bool:
	return _done_once


## Straight to the card: every beat at its end.
func skip() -> void:
	if finished(): return
	pose(_end)
	_finish()


func _finish() -> void:
	if _done_once: return
	_done_once = true
	_texts.visible = true
	pose(_end)
	# The card is shown: the ring is the buttons' now, and a click on the
	# dark stage does not take it from them.
	focus_mode = Control.FOCUS_NONE
	(_done if _again.disabled else _again).grab_focus()
	var ring: Array[Control] = [_again, _done]
	InkDrawing.fence(ring)


## "Reveal another": the same ink again, the next card rising; the reason
## said when it cannot be.
func reveal_again() -> void:
	var again := ArcaneInk.reveal_card(player_id, color)
	if not bool(again.get("ok", false)):
		_left.text = String(again.get("why", ""))
		_again.disabled = true
		return
	result = again
	_begin()


func close() -> void:
	if is_queued_for_deletion(): return
	closed.emit()
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if finished(): return
	# A finger is a click here ([method InkBooster._gui_input]); the wheel is not.
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		skip()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	var cancel := event.is_action_pressed("ui_cancel", false, true)
	var accept := event.is_action_pressed("ui_accept", false, true) \
		or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_SPACE)
	if not cancel and not accept: return
	get_viewport().set_input_as_handled()
	if not finished(): skip()
	elif cancel: close()
