class_name InkBooster
extends Control
## [QoL] "OPEN A BOOSTER" PLAYED (Arcane Ink, campaign 2026-12-20, iui; the
## owner's pick of the PHASE 1 pictures: "A, tear and fan"). Over the
## Inkwells window on a dark stage: the sealed pack in the bands of the
## inks it was bought with ([InkDrawing.PackWrap]) — a click, a tap, Space
## or A tears it open, the strip flies and the fifteen cards fan out face
## down; each click (on a card or anywhere), Space or A turns the next, in
## the booster's own order ([method ArcaneInk.open_booster]: the commons
## first, the land, the uncommons, the rare last); the last card is lifted
## out large — a rare with the gold sunburst and the watercolor flood of its
## colors, as a revealed rare ([InkReveal]) — and the next click lays the
## whole fan face up with what it held and Done. A card new to the
## collection wears the red wax "New" seal. Sideways the fan is one row;
## upright two (eight and seven).
##
## SKIPPABLE AT ANY MOMENT: "Show all" (and Escape, the pad's B) lays every
## card face up at once; "Turn all" the same from the fan; once all are
## shown, Escape or B is Done. While it plays, Space and A always turn the
## next card (the buttons there take the mouse and the finger only). Sound
## through the game's switch: the shuffle as it tears, the draw as each
## card turns, the reward for the last; nothing with the sound off.

signal closed

enum Stage {SEALED, TEARING, FAN, DONE}

const HEADING := "Open a booster"
const OPEN_HINT := "Click, tap or press Space to open it"
const TURN_HINT := "Click a card, or press Space, to turn the next one"
const NEXT_HINT := "Click, tap or press Space to see them all"
const MIX_WORDS := "%d ink: %s"
const COUNTER := "%d of %d"
const SUMMARY := "%d cards · %d common, %d uncommon, %d rare"
const SUMMARY_NEW := " · %d new to your collection"
const SHOW_ALL := "Show all"
const TURN_ALL := "Turn all"
const DONE := "Done"
const TEAR_TIME := 0.6
const FLY_TIME := 0.5
const TURN_TIME := 0.3
const LIFT_TIME := 0.9
const FINGER := 48.0

var cards: Array = []
var mix := {}
var stage := Stage.SEALED
var turned := 0
## The sounds asked of the speakers (the sound switch on).
var sounds: Array = []
var _pack: InkDrawing.PackWrap
var _tear := 0.0
var _fly := 0.0
var _cards: Array[InkDrawing.CardTurn] = []
## Each card's turn as shown, 0..1 (it follows [member turned]).
var _shown: Array[float] = []
var _hint: Label
var _mix_line: Label
var _counter: Label
var _summary: Label
var _show_all: Button
var _turn_all: Button
var _done: Button
var _lifted: Control
var _lift_time := 0.0
var _lift_card: InkDrawing.CardTurn
var _lift_flood: InkDrawing.Flood
var _lift_rays: InkDrawing.Rays
var _sparks: Array[InkDrawing.Sparks] = []
## THE CALM PLATES (hink-4: no caption written over the fan, the sunburst or
## the sparks): under the heading (drawn last, over everything), under the
## lines below the pack or the fan, and in the lifted card's group under its
## name, its rarity, the count and the hint.
var _heading: Label
var _heading_plate: InkDrawing.Plate
var _lines_plate: InkDrawing.Plate
var _caption_plate: InkDrawing.Plate


## The booster [param opened] (`open_booster`'s cards: `{card, rarity,
## new}`), bought with [param ink_mix], over [param host], sealed.
static func play(host: Node, opened: Array, ink_mix: Dictionary) -> InkBooster:
	var shown := InkBooster.new()
	shown.cards = opened.duplicate(true)
	shown.mix = ink_mix.duplicate()
	host.add_child(shown)
	return shown


func _ready() -> void:
	name = "InkBooster"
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
	for i in cards.size(): _shown.append(0.0)
	_pack = InkDrawing.PackWrap.new(mix)
	add_child(_pack)
	for color in InkDrawing.COLORS:
		var sparks := InkDrawing.Sparks.new()
		sparks.color = InkDrawing.GLOW[color]
		sparks.count = 7
		sparks.reach = 0.0
		add_child(sparks)
		_sparks.append(sparks)
	_lines_plate = InkDrawing.Plate.new("LinesPlate")
	ProfileLook.dress_plate(_lines_plate)
	add_child(_lines_plate)
	_mix_line = _line("MixLine", mix_words(mix), 18, ProfileLook.stage_quiet())
	_hint = _line("Hint", OPEN_HINT, 20, ProfileLook.stage_ink())
	_counter = _line("Counter", "", 20, ProfileLook.stage_ink())
	_summary = _line("Summary", "", 19, ProfileLook.stage_ink())
	_show_all = _button("ShowAll", SHOW_ALL, show_all)
	_turn_all = _button("TurnAll", TURN_ALL, turn_all)
	_done = _button("Done", DONE, close)
	_done.focus_mode = Control.FOCUS_ALL
	_heading_on_top()
	_dress()
	resized.connect(_lay_out)
	# The ring is the stage's while it plays (bui-1): Space and A turn cards,
	# they never press the window's button under the stage again.
	InkDrawing.hold_ring(self)


## THE CARDS ARE MADE BEHIND THE SEALED PACK (smoothness campaign
## 2026-12-22): one a frame, where all fifteen, each reading its picture,
## held the click on Open a booster for a tenth of a second. The pack stands
## still over them; whatever wants them sooner has the rest made at once
## ([method _all_cards]).
func _make_card() -> void:
	var i := _cards.size()
	if i >= cards.size(): return
	var card := InkDrawing.CardTurn.new(card_name(i))
	card.name = "Card_%d" % i
	card.visible = false
	add_child(card)
	move_child(card, _pack.get_index())   # over the last one, under the pack
	_cards.append(card)


func _all_cards() -> void:
	while _cards.size() < cards.size(): _make_card()


## The heading and its plate drawn last: over the sparks and the sunburst.
func _heading_on_top() -> void:
	move_child(_heading_plate, -1)
	move_child(_heading, -1)


func _line(line_name: String, text: String, size_px: int, color: Color) -> Label:
	var label := InkDrawing.words(text, size_px, color)
	label.name = line_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(label)
	return label


func _button(button_name: String, text: String, act: Callable) -> Button:
	var button := ProfileLook.button(text, Vector2(180, FINGER), 19, button_name == "Done")
	button.name = button_name
	# The mouse and the finger only while it plays: Space and A turn cards.
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(func() -> void: act.call())
	add_child(button)
	return button


## "60 ink: 13 white, 13 blue, 8 black, 13 red, 13 green".
static func mix_words(ink_mix: Dictionary) -> String:
	var parts := PackedStringArray()
	var whole := 0
	for color in InkDrawing.COLORS:
		if int(ink_mix.get(color, 0)) > 0:
			parts.append("%d %s" % [int(ink_mix[color]), String(InkDrawing.WORDS[color])])
			whole += int(ink_mix[color])
	return MIX_WORDS % [whole, ", ".join(parts)]


func card_name(i: int) -> String:
	return String((cards[i] as Dictionary).get("card", "")) if i >= 0 and i < cards.size() else ""


func rarity_of(i: int) -> String:
	var word := String((cards[i] as Dictionary).get("rarity", "common"))
	return word if InkDrawing.RARITY_WORDS.has(word) else "common"


func is_new(i: int) -> bool:
	return bool((cards[i] as Dictionary).get("new", false))


## "15 cards · 11 common, 3 uncommon, 1 rare · 10 new to your collection".
func summary_words() -> String:
	var counts := {"common": 0, "uncommon": 0, "rare": 0}
	var fresh := 0
	for i in cards.size():
		var word := "rare" if InkDrawing.is_rare(rarity_of(i)) else rarity_of(i)
		counts[word] = int(counts[word]) + 1
		if is_new(i): fresh += 1
	var said := SUMMARY % [cards.size(), int(counts["common"]), int(counts["uncommon"]), int(counts["rare"])]
	return said + (SUMMARY_NEW % fresh if fresh > 0 else "")


# ------------------------------------------------------------ the beats --

## A click, a tap, Space or A: open the pack, finish its tearing, turn the
## next card, then lay them all out.
func advance() -> void:
	match stage:
		Stage.SEALED:
			stage = Stage.TEARING
			_tear = 0.0
			_fly = 0.0
			InkDrawing.sound(self, "sfx_shuffle", sounds)
			_dress()
		Stage.TEARING:
			finish_tear()
		Stage.FAN:
			if _lifted != null: show_all()
			elif turned < cards.size(): turn_next()
		_:
			pass


## WHERE A FAN CARD'S "NEW" SEAL STANDS (the owner, 2026-12-22): its
## middle, as a part of the card's width from the left and in card units
## over the top edge. It sat on the top right corner, behind the next card
## of the fan — only the last card's could be read; the lead showed three
## places at real size and the owner picked "A: top edge, left". No later
## card of the fan reaches there, in one row or two. The card lifted out
## large keeps its seal on the corner ([method _lift]): nothing covers it.
const SEAL_IN := 0.27
const SEAL_OVER := 18.0


## Card [param i] of the fan wears the seal of a card new to the collection.
func _wear_seal(i: int) -> void:
	var seal := InkDrawing.NewSeal.new(30.0)
	seal.name = "NewSeal_%d" % i
	seal.position = Vector2(CardPreview.SIZE.x * SEAL_IN, -SEAL_OVER) - seal.size * 0.5
	_cards[i].add_child(seal)


## The tearing at its end: the fan laid out face down.
func finish_tear() -> void:
	if stage != Stage.TEARING and stage != Stage.SEALED: return
	_all_cards()
	stage = Stage.FAN
	_tear = 1.0
	_fly = 1.0
	_dress()


func turn_next() -> void:
	if stage != Stage.FAN or turned >= cards.size(): return
	var i := turned
	turned += 1
	if is_new(i): _wear_seal(i)
	if turned == cards.size():
		_lift(i)
	else:
		InkDrawing.sound(self, "sfx_draw", sounds)
	_dress()


func turn_all() -> void:
	show_all()


## EVERY CARD FACE UP AT ONCE, what the booster held said, and Done.
func show_all() -> void:
	if stage == Stage.DONE: return
	while stage != Stage.FAN: finish_tear()
	while turned < cards.size():
		var i := turned
		turned += 1
		if is_new(i): _wear_seal(i)
	for i in _shown.size(): _shown[i] = 1.0
	if _lifted != null:
		remove_child(_lifted)
		_lifted.queue_free()
		_lifted = null
		_caption_plate = null
	stage = Stage.DONE
	_dress()
	# Done alone holds the ring: the arrows lead nowhere under the stage, and
	# a click on the dark stage does not take it.
	focus_mode = Control.FOCUS_NONE
	var ring: Array[Control] = [_done]
	InkDrawing.fence(ring)
	_done.grab_focus()


## The last card lifted out large over the fan.
func _lift(i: int) -> void:
	var rare := InkDrawing.is_rare(rarity_of(i))
	_lifted = Control.new()
	_lifted.name = "Lifted"
	_lifted.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lifted.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lifted.add_child(dim)
	_lift_rays = null
	_lift_flood = null
	if rare:
		_lift_rays = InkDrawing.Rays.new()
		_lifted.add_child(_lift_rays)
	_lift_card = InkDrawing.CardTurn.new(card_name(i))
	_lift_card.name = "LiftedCard"
	if rare:
		_lift_flood = InkDrawing.Flood.new(card_name(i), InkDrawing.INK[InkDrawing.card_ink(card_name(i), _first_ink())],
			InkReveal.light_flood())
		_lift_card.use_face(_lift_flood)
	_lifted.add_child(_lift_card)
	if is_new(i):
		var seal := InkDrawing.NewSeal.new(30.0)
		seal.position = Vector2(CardPreview.SIZE.x - 62.0, -8.0)
		_lift_card.add_child(seal)
	_caption_plate = InkDrawing.Plate.new("CaptionPlate")
	ProfileLook.dress_plate(_caption_plate)
	_lifted.add_child(_caption_plate)
	var title := InkDrawing.words(card_name(i), 30, ProfileLook.stage_ink(), true)
	title.name = "LiftedName"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lifted.add_child(title)
	var word := String(InkDrawing.RARITY_WORDS[rarity_of(i)])
	var line := InkDrawing.words(InkReveal.NEW_WORDS % word if is_new(i) else word, 19, ProfileLook.rarity_ink(rarity_of(i)))
	line.name = "LiftedRarity"
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lifted.add_child(line)
	add_child(_lifted)
	move_child(_lifted, _hint.get_index())
	_heading_on_top()
	_lift_time = 0.0
	InkDrawing.sound(self, "sfx_reward" if rare else "sfx_draw", sounds)


func _first_ink() -> String:
	for color in InkDrawing.COLORS:
		if int(mix.get(color, 0)) > 0: return color
	return "W"


func close() -> void:
	if is_queued_for_deletion(): return
	closed.emit()
	queue_free()


# --------------------------------------------------------- the layout --

func _upright() -> bool:
	var v := _view()
	return v.y > v.x


func _view() -> Vector2:
	return size if size.x > 0.0 else get_viewport_rect().size


## Where card [param i] lies in the fan: `{at, angle, scale}`.
func slot(i: int) -> Dictionary:
	var v := _view()
	var n := cards.size()
	if _upright():
		var per_row := 8
		var row := 0 if i < per_row else 1
		var in_row := i if row == 0 else i - per_row
		var count := mini(per_row, n) if row == 0 else n - per_row
		var cw := minf((v.x - 24.0) / 4.85, 130.0)
		var k := cw / CardPreview.SIZE.x
		var step := cw * 0.55
		var width := cw + step * (count - 1)
		var x := (v.x - width) * 0.5 + cw * 0.5 + in_row * step
		var ch := CardPreview.SIZE.y * k
		var top := v.y * 0.30
		var u := (float(in_row) / maxf(1.0, count - 1)) * 2.0 - 1.0
		var y := top + ch * 0.5 + row * (ch + 44.0) + u * u * 10.0
		return {"at": Vector2(x, y), "angle": 0.0, "scale": k}
	var wide := v.x / 1280.0
	var k2 := 0.5 * minf(wide, v.y / 800.0)
	var spread := deg_to_rad(24.0)
	var radius := 1150.0 * wide
	var hub := Vector2(v.x * 0.5, v.y * 0.56 + radius)
	var a := lerpf(-spread, spread, float(i) / maxf(1.0, n - 1))
	return {"at": hub + Vector2(sin(a), -cos(a)) * radius, "angle": a, "scale": k2}


func _pack_place() -> Vector2:
	var v := _view()
	return Vector2(v.x * 0.5, v.y * 0.44)


## Everything placed for the moment.
func _lay_out() -> void:
	var v := _view()
	var pack_at := _pack_place()
	var pack_k := minf(1.0, minf(v.y / 800.0, v.x / 520.0))
	_pack.scale = Vector2.ONE * pack_k
	_pack.position = pack_at - _pack.size * 0.5
	_pack.tear = _tear
	_pack.peek = _tear
	_pack.visible = stage == Stage.SEALED or (stage == Stage.TEARING and _fly < 1.0)
	_pack.modulate.a = 1.0 - _ease(_fly)
	_pack.queue_redraw()
	for s in _sparks:
		s.center = pack_at + Vector2(0, -_pack.size.y * 0.5 * pack_k + 40.0)
		s.radius = 170.0
		s.reach = _tear if stage == Stage.TEARING and _tear < 1.0 else 0.0
		s.queue_redraw()
	var flying := _ease(_fly)
	for i in _cards.size():
		var card := _cards[i]
		card.visible = stage != Stage.SEALED and (stage != Stage.TEARING or _tear >= 1.0)
		var spot := slot(i)
		var at: Vector2 = spot["at"]
		var k := float(spot["scale"])
		var turning := _shown[i] > 0.0 and _shown[i] < 1.0
		if turning: at += Vector2(0, -28.0 * k / 0.5)
		card.place(pack_at.lerp(at, flying), lerpf(k * 0.6, k, flying))
		card.rotation = float(spot["angle"]) * flying
		card.set_turn(_shown[i])
	var bottom := v.y - 16.0
	_done.visible = stage == Stage.DONE
	_show_all.visible = stage == Stage.SEALED or stage == Stage.TEARING
	_turn_all.visible = stage == Stage.FAN and _lifted == null and turned < cards.size()
	for button in [_done, _show_all, _turn_all]:
		var b := button as Button
		b.size = b.custom_minimum_size
		b.position = Vector2(v.x * 0.5 - b.size.x * 0.5, bottom - b.size.y)
	if _show_all.visible and not _upright():
		_show_all.position = Vector2(v.x - _show_all.size.x - 24.0, bottom - _show_all.size.y)
	var under := _fan_bottom() + 18.0
	_mix_line.visible = stage == Stage.SEALED
	_place(_mix_line, pack_at.y + _pack.size.y * 0.5 * pack_k + 24.0)
	_hint.visible = stage == Stage.SEALED or (stage == Stage.FAN and turned < cards.size()) or _lifted != null
	_hint.text = OPEN_HINT if stage == Stage.SEALED else (NEXT_HINT if _lifted != null else TURN_HINT)
	_place(_hint, pack_at.y + _pack.size.y * 0.5 * pack_k + 60.0 if stage == Stage.SEALED else under + 34.0)
	_counter.visible = stage == Stage.FAN
	_counter.text = COUNTER % [turned, cards.size()]
	_place(_counter, under)
	_summary.visible = stage == Stage.DONE
	_summary.text = summary_words()
	_place(_summary, under)
	_heading_plate.cover([_heading])
	_lines_plate.cover([_mix_line, _hint, _counter, _summary] if _lifted == null else [])
	if _lifted != null: _lay_out_lifted()


## [param label] [param wide] wide and as tall as its words are at that
## width. (Bug campaign 2026-12-22: brought to its least size first, a line
## that wraps was measured at no width, a word a line, and the plate under
## the sealed pack ran off the foot of the screen.)
static func _fit_words(label: Label, wide: float) -> void:
	label.size.x = wide
	label.size.y = label.get_minimum_size().y


func _place(label: Label, y: float) -> void:
	var v := _view()
	label.position = Vector2(12.0, y)
	_fit_words(label, v.x - 24.0)


## The lowest point of the fan.
func _fan_bottom() -> float:
	var lowest := 0.0
	for i in cards.size():
		var spot := slot(i)
		lowest = maxf(lowest, (spot["at"] as Vector2).y + CardPreview.SIZE.y * float(spot["scale"]) * 0.5)
	return lowest


func _lay_out_lifted() -> void:
	var v := _view()
	var k := minf(0.98, minf((v.x - 40.0) / CardPreview.SIZE.x, v.y * 0.5 / CardPreview.SIZE.y))
	var at := Vector2(v.x * 0.5, 74.0 + CardPreview.SIZE.y * k * 0.5)
	var rise := _ease(_lift_time / 0.35)
	var turn := _ease((_lift_time - 0.1) / 0.3)
	_lift_card.place(at, lerpf(k * 0.5, k, rise))
	_lift_card.set_turn(turn)
	if _lift_rays != null:
		_lift_rays.center = at
		_lift_rays.radius = 480.0 * k
		_lift_rays.strength = _ease((_lift_time - 0.2) / 0.4)
		_lift_rays.turn = _lift_time * 0.08
		_lift_rays.queue_redraw()
	if _lift_flood != null:
		_lift_flood.set_wash(_ease((_lift_time - 0.4) / (LIFT_TIME - 0.4)))
	var title := _lifted.get_node("LiftedName") as Label
	var line := _lifted.get_node("LiftedRarity") as Label
	var y := at.y + CardPreview.SIZE.y * k * 0.5 + 12.0
	for label in [title, line]:
		var l := label as Label
		l.position = Vector2(0, y)
		_fit_words(l, v.x)
		y += l.size.y + 4.0
	_counter.position.y = y + 6.0
	_hint.position.y = y + 40.0
	_caption_plate.cover([title, line, _counter, _hint])


func _dress() -> void:
	_lay_out()


static func _ease(x: float) -> float:
	var t := clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _process(delta: float) -> void:
	var moved := false
	if _cards.size() < cards.size(): _make_card()
	if stage == Stage.TEARING:
		if _tear < 1.0:
			_tear = minf(1.0, _tear + delta / TEAR_TIME)
			if _tear >= 1.0: _all_cards()
		elif _fly < 1.0: _fly = minf(1.0, _fly + delta / FLY_TIME)
		if _tear >= 1.0 and _fly >= 1.0: stage = Stage.FAN
		moved = true
	for i in _shown.size():
		var want := 1.0 if i < turned else 0.0
		if _shown[i] < want:
			_shown[i] = minf(want, _shown[i] + delta / TURN_TIME)
			moved = true
	if _lifted != null and _lift_time < LIFT_TIME:
		_lift_time = minf(LIFT_TIME, _lift_time + delta)
		moved = true
	if moved: _lay_out()


## A FINGER IS A CLICK AND NOTHING MORE (bug campaign 2026-12-22): the engine
## gives every tap twice, as the touch and as the mouse's left button
## ([TouchControls] makes one click of the two while it is on), and both
## were taken — a tap opened the pack and finished its tearing at once, and
## turned the cards two by two.
func _gui_input(event: InputEvent) -> void:
	if stage == Stage.DONE: return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		accept_event()
		advance()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	var cancel := event.is_action_pressed("ui_cancel", false, true)
	var accept := event.is_action_pressed("ui_accept", false, true) \
		or (event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_SPACE)
	if not cancel and not accept: return
	get_viewport().set_input_as_handled()
	if stage == Stage.DONE:
		close()
	elif cancel:
		show_all()
	else:
		advance()
