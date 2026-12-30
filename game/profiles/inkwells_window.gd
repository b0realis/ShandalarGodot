class_name InkwellsWindow
extends Control
## [QoL] THE INKWELLS (Arcane Ink, campaign 2026-12-20, iui; the owner's pick
## of the PHASE 1 pictures: "A, the shelf"), opened from the Players window
## ([PlayersWindow]) and from a player's record page ([ProfileRecordScreen]).
## A veil over the screen and the shell's stone panel:
##  - "<Name>'s Inkwells" and what ink is for, in one sentence;
##  - the gifts of the time away, claimed as it opens ([method
##    ArcaneInk.welcome_back]: "While you were away (3 days): …");
##  - five inkwells in the wheel's order, each filled as high as its ink,
##    the number, "red ink" and "Reveal a card" ([constant
##    ArcaneInk.SINGLE_COST] of that ink; greyed, and the well dimmed, under
##    it) — the reveal plays over the window ([InkReveal]);
##  - "A booster: choose the ink": five steppers, the even default ([method
##    even_mix]: the 60 spread evenly, each ink giving no more than it
##    has), "60 of 60", Even, Open a booster ([constant
##    ArcaneInk.BOOSTER_COST] in all) — the booster plays over the window
##    ([InkBooster]);
##  - the collection's size and how much of the installed sets it is, said
##    as what it is: a reward record, like a wall of medals, never a limit on
##    the decks anyone plays;
##  - "Collection by set…" ([CollectionSets]) and Done (Escape).
## The wells stand on an alchemist's laboratory counter (flab2, 2026-12-21,
## the owner's "B, the living counter", busy): [InkDrawing.Lab] on the
## stone under the column, [InkDrawing.LabLife] moving over it, both drawn
## before the column so the wells, their numbers, words and buttons and the
## booster row lie over them; room above the wells for the back shelf and
## the still ([method _fit_room]); the motion only where it may move
## ([method lab_moving]).
## With the players switched off ([method PlayerProfiles.enabled]), or for a
## guest, there is no window. Upright ([method UprightMode.is_upright_canvas])
## it is no wider than the canvas, every button a finger tall, the steppers
## wrapping; the arrows, a pad's D-pad and Tab stay on it ([method
## InkDrawing.fence]).

signal changed

const TITLE := "%s's Inkwells"
const ABOUT := "Duels earn ink in the colors of your deck. %d ink of one color reveals a card; %d ink of any colors opens a booster of 15 cards."
const INK_WORDS := "%s ink"
const REVEAL := "Reveal a card"
const REVEAL_UPRIGHT := "Reveal"
const MIX_HEADING := "A booster: choose the ink"
const TOTAL := "%d of %d"
const EVEN := "Even"
const OPEN := "Open a booster"
const DONE := "Done"
const BY_SET := "Collection by set…"
const AWAY := "While you were away (%s): %s."
const COLLECTION := "Your collection: %s, %d of %d different: a reward record, like a wall of medals — it never limits which decks you can play."
## The reveal and the booster, played by their paths ([InkReveal],
## [InkBooster]): named, they would compile the duel's large card — and the
## duel screen behind it — with the title, through the Players window
## (hink-1, the hwhole-1 ruling: the title compiles no screen).
const REVEAL_SCRIPT := "res://game/profiles/ink_reveal.gd"
const BOOSTER_SCRIPT := "res://game/profiles/ink_booster.gd"
const WIDTH := 980.0
const UPRIGHT_MARGIN := 12.0
const FINGER := 48.0
const BUTTON := 36.0
## A STEPPER HELD DOWN GOES ON (the owner, 2026-12-22): after this long the
## first time, then this often, and faster once it has gone on a while.
const HOLD_DELAY := 0.35
const HOLD_STEP := 0.09
const HOLD_FAST := 0.04
const HOLD_SLOW_STEPS := 6
## The column's rows apart.
const SEPARATION := 10

var player_id := ""
## The booster's ink mix, `{color: ink}`; [member mix_own] once the player
## has changed it. Until then it is the even mix of what the wells hold,
## and follows them ([method refresh]).
var mix := {}
var mix_own := false
## The stepper held down ([method hold_mix]): its button, its color, what it
## adds, the time to its next step and the steps it has made.
var _held: Button = null
var _held_color := ""
var _held_by := 0
var _held_in := 0.0
var _held_steps := 0
var _upright := false
var _panel: PanelContainer
var _wide := WIDTH
var _counts := {}
var _wells := {}
var _reveals := {}
var _less := {}
var _more := {}
var _mix_counts := {}
var _total: Label
var _even: Button
var _open: Button
var _done: Button
var _by_set: Button
var _why: Label
var _gift: Label
var _note: Label
var _collection: Label
var _cells: Array[Control] = []
## The laboratory: the room above the wells, the still picture, the motion.
var _room: Control
var _lab: InkDrawing.Lab
var _life: InkDrawing.LabLife
var _wrapping: Array[Label] = []
var _buttons: Array[Button] = []
## Frames until the ring is laid again ([method _fence]) and the panel
## centered again ([method _center]: the wrapped lines shaped): after a layout.
var _refence_in := 0
var _recenter_in := 0
## The heading ("<Name>'s Inkwells"), no wider than the window ([method _fit]).
var _heading: Label
## The button that opened the reveal or the booster playing, and whether the
## mouse had given it the ring (it comes back hidden then): [method _back].
var _opener: WeakRef = null
var _opener_hidden := false
## The row of the five wells: its gaps follow the canvas ([method _fit]).
var _wells_row: HBoxContainer


## The Inkwells of [param profile_id] over [param host]; null with the
## players switched off, for a guest or for no such player.
static func open(host: Node, profile_id: String) -> InkwellsWindow:
	if not PlayerProfiles.enabled() or PlayerProfiles.by_id(profile_id).is_empty(): return null
	var window := InkwellsWindow.new()
	window.player_id = profile_id
	host.add_child(window)
	return window


## THE EVEN MIX: [constant ArcaneInk.BOOSTER_COST] spread one ink at a time
## round the wheel, each color giving no more than [param ink] holds — less
## than that in all gives everything (and no booster).
static func even_mix(ink: Dictionary) -> Dictionary:
	var out := {}
	for color in ArcaneInk.COLORS: out[color] = 0
	var left := ArcaneInk.BOOSTER_COST
	while left > 0:
		var gave := false
		for color in ArcaneInk.COLORS:
			if left == 0: break
			if int(out[color]) < int(ink.get(color, 0)):
				out[color] = int(out[color]) + 1
				left -= 1
				gave = true
		if not gave: break
	return out


## "While you were away (3 days): +3 green ink, +3 blue ink, and a card:
## Llanowar Elves." — "" when the time away gave nothing.
static func gift_words(gift: Dictionary) -> String:
	var days := int(gift.get("days", 0))
	var parts := PackedStringArray()
	var ink: Dictionary = gift.get("ink", {})
	for color in ArcaneInk.COLORS:
		if int(ink.get(color, 0)) > 0:
			parts.append("+%d %s ink" % [int(ink[color]), String(InkDrawing.WORDS[color])])
	var cards: Array = gift.get("cards", [])
	if days <= 0 or (parts.is_empty() and cards.is_empty()): return ""
	var said := ", ".join(parts)
	if not cards.is_empty():
		var names := PackedStringArray()
		for card_name in cards: names.append(String(card_name))
		var which := ("a card: " if names.size() == 1 else "cards: ") + ", ".join(names)
		said = which if said == "" else said + ", and " + which
	return AWAY % ["1 day" if days == 1 else "%d days" % days, said]


## The collection's line for [param data] ([method ArcaneInk.of]) and
## [param progress] ([method ArcaneInk.progress]).
static func collection_words(data: Dictionary, progress: Dictionary) -> String:
	var cards := int(data.get("cards", 0))
	return COLLECTION % ["1 card" if cards == 1 else "%d cards" % cards, int(progress.get("found", 0)), int(progress.get("whole", 0))]


func _ready() -> void:
	name = "InkwellsWindow"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 5
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_upright = _is_upright()
	_wide = _width()
	_build()
	var gift := gift_words(ArcaneInk.welcome_back(player_id))
	_gift.text = gift
	_gift.visible = gift != ""
	refresh()
	_fit()
	# A rare's flood is ready before it is wanted, where it is drawn at all
	# (not on a light device).
	if not InkDrawing.light() and not InkDrawing.FloodWarm.done: add_child(InkDrawing.FloodWarm.new())
	resized.connect(_turned)
	_done.grab_focus()
	PadFocus.opened(self)


func _is_upright() -> bool:
	return is_inside_tree() and UprightMode.is_upright_canvas(get_window())


## The panel's width: [constant WIDTH] sideways, upright no wider than the canvas.
func _width() -> float:
	return minf(WIDTH, get_viewport_rect().size.x - 2.0 * UPRIGHT_MARGIN) if _upright else WIDTH


func _build() -> void:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", SEPARATION)
	var player := PlayerProfiles.by_id(player_id)
	var heading := InkDrawing.words(TITLE % String(player.get("name", "")), 26, ProfileLook.ink(), true)
	heading.name = "Heading"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ProfileLook.heading(heading)
	column.add_child(heading)
	_heading = heading
	column.add_child(_para("About", ABOUT % [ArcaneInk.SINGLE_COST, ArcaneInk.BOOSTER_COST], 15, ProfileLook.ink()))
	_note = _para("InkNote", "", 14, ProfileLook.accent())
	column.add_child(_note)
	var gift_box := PanelContainer.new()
	gift_box.name = "GiftBox"
	gift_box.add_theme_stylebox_override("panel", ProfileLook.gift_style())
	_gift = _para("Gift", "", 15, ProfileLook.gift_ink())
	_gift.visibility_changed.connect(func() -> void: gift_box.visible = _gift.visible)
	gift_box.add_child(_gift)
	column.add_child(gift_box)
	_room = Control.new()
	_room.name = "LabRoom"
	_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_room)
	var wells := HBoxContainer.new()
	wells.name = "Wells"
	wells.alignment = BoxContainer.ALIGNMENT_CENTER
	wells.add_theme_constant_override("separation", 6 if _upright else 22)
	_wells_row = wells
	for color in ArcaneInk.COLORS:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var well := InkDrawing.Well.new(color, 0.0)
		well.name = "Well_" + color
		cell.add_child(well)
		_wells[color] = well
		var count := InkDrawing.words("0", 30, ProfileLook.ink(), true)
		count.name = "Count_" + color
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(count)
		_counts[color] = count
		var word := InkDrawing.words(INK_WORDS % String(InkDrawing.WORDS[color]), 14, ProfileLook.ink())
		word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(word)
		var reveal := _button("Reveal_" + color, REVEAL_UPRIGHT if _upright else REVEAL, 160.0, 16)
		reveal.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		reveal.pressed.connect(func() -> void: reveal_card(color))
		cell.add_child(reveal)
		_reveals[color] = reveal
		wells.add_child(cell)
		_cells.append(cell)
	column.add_child(wells)
	column.add_child(ProfileLook.rule())
	var mix_heading := InkDrawing.words(MIX_HEADING, 20, ProfileLook.ink(), true)
	mix_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(mix_heading)
	var steppers := HFlowContainer.new()
	steppers.name = "Mix"
	steppers.alignment = FlowContainer.ALIGNMENT_CENTER
	steppers.add_theme_constant_override("h_separation", 16)
	steppers.add_theme_constant_override("v_separation", 6)
	for color in ArcaneInk.COLORS: steppers.add_child(_stepper(color))
	column.add_child(steppers)
	var go := HFlowContainer.new()
	go.alignment = FlowContainer.ALIGNMENT_CENTER
	go.add_theme_constant_override("h_separation", 12)
	go.add_theme_constant_override("v_separation", 6)
	_total = InkDrawing.words("", 17, ProfileLook.ink())
	_total.name = "Total"
	_total.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	go.add_child(_total)
	_even = _button("Even", EVEN, 100.0, 17)
	_even.pressed.connect(func() -> void: set_even())
	go.add_child(_even)
	_open = _button("OpenBooster", OPEN, 190.0, 17)
	_open.pressed.connect(func() -> void: open_booster())
	go.add_child(_open)
	column.add_child(go)
	_why = _para("Why", "", 14, ProfileLook.accent())
	column.add_child(_why)
	_collection = _para("CollectionLine", "", 14, ProfileLook.ink())
	column.add_child(_collection)
	var foot := HFlowContainer.new()
	foot.name = "Foot"
	foot.alignment = FlowContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("h_separation", 12)
	foot.add_theme_constant_override("v_separation", 6)
	_by_set = _button("BySet", BY_SET, 190.0, 17)
	_by_set.tooltip_text = "How many cards of each set you have found."
	_by_set.pressed.connect(func() -> void: open_sets())
	foot.add_child(_by_set)
	_done = _button("Done", DONE, 160.0, 18)
	_done.pressed.connect(close)
	foot.add_child(_done)
	column.add_child(foot)
	_panel = ProfileLook.panel_around(column, 18.0)
	_panel.name = "Panel"
	_lab = InkDrawing.Lab.new()
	_lab.wall_frame = ProfileLook.wall_frame()
	_lab.wells = wells
	_lab.room = _room
	_lab.upright = _upright
	_life = InkDrawing.LabLife.new(_lab)
	_panel.add_child(_lab)
	_panel.move_child(_lab, 0)
	_panel.add_child(_life)
	_panel.move_child(_life, 1)
	wells.item_rect_changed.connect(_lab_again)
	_lab.item_rect_changed.connect(_lab_again)
	add_child(_panel)


func _para(label_name: String, text: String, size_px: int, color: Color) -> Label:
	var label := InkDrawing.words(text, size_px, color)
	label.name = label_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Its width from the start: a wrapped line measured at no width stands a
	# word a line, and the panel would keep that height.
	label.custom_minimum_size.x = _wide - 36.0
	_wrapping.append(label)
	return label


func _button(button_name: String, text: String, width: float, size_px: int) -> Button:
	var button := ProfileLook.button(text, Vector2(width, BUTTON), size_px, button_name == "Done")
	button.name = button_name
	_buttons.append(button)
	return button


## One ink's stepper: its symbol, −, the ink it gives, +.
func _stepper(color: String) -> Control:
	var row := HBoxContainer.new()
	row.name = "Mix_" + color
	row.add_theme_constant_override("separation", 3)
	# The 1997 pieces: the deck builder's gold plaque of the color.
	var plaque := ProfileLook.mana_plaque(color)
	var sheet := plaque if plaque != null else ManaIcons.symbol(color)
	if sheet != null:
		var sym := TextureRect.new()
		sym.name = "MixMark_" + color
		sym.texture = sheet
		sym.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sym.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sym.custom_minimum_size = Vector2(36, 31) if plaque != null else Vector2(22, 22)
		sym.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(sym)
	else:
		var letter := InkDrawing.words(color, 16, ProfileLook.ink(), true)
		letter.name = "MixMark_" + color
		letter.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(letter)
	var less := _button("Less_" + color, "-", 30.0, 16)
	less.tooltip_text = "Less %s ink" % String(InkDrawing.WORDS[color])
	less.pressed.connect(func() -> void: _step_mix(color, -1))
	_holds(less, color, -1)
	row.add_child(less)
	_less[color] = less
	var amount := InkDrawing.words("0", 17, ProfileLook.ink())
	amount.name = "MixCount_" + color
	amount.custom_minimum_size.x = 30
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(amount)
	_mix_counts[color] = amount
	var more := _button("More_" + color, "+", 30.0, 16)
	more.tooltip_text = "More %s ink" % String(InkDrawing.WORDS[color])
	more.pressed.connect(func() -> void: _step_mix(color, 1))
	_holds(more, color, 1)
	row.add_child(more)
	_more[color] = more
	return row


## [param button] steps [param color] by [param by] and, held, goes on: the
## mouse, Enter, a pad's A, and a finger resting on it ([constant
## TouchControls.HOLD_META]).
func _holds(button: Button, color: String, by: int) -> void:
	button.set_meta(TouchControls.HOLD_META, true)
	button.button_down.connect(hold_mix.bind(button, color, by))
	button.button_up.connect(func() -> void: _held = null)


## [param button] went down: its first step is the press itself's, when it is
## let go ([method _step_mix]); held past [constant HOLD_DELAY] it goes on.
func hold_mix(button: Button, color: String, by: int) -> void:
	_held = button
	_held_color = color
	_held_by = by
	_held_in = HOLD_DELAY
	_held_steps = 0


## A stepper let go: one step — none when it has gone on while it was held.
func _step_mix(color: String, by: int) -> void:
	var went_on := _held_steps > 0 and _held_color == color and _held_by == by
	_held_steps = 0
	if not went_on: change_mix(color, by)


## The held stepper's next step; it ends when the button does (nothing left
## to give or to take).
func _go_on(delta: float) -> void:
	if _held == null: return
	if not is_instance_valid(_held) or _held.disabled or not _held.is_visible_in_tree():
		_held = null
		return
	_held_in -= delta
	if _held_in > 0.0: return
	_held_steps += 1
	_held_in = HOLD_STEP if _held_steps < HOLD_SLOW_STEPS else HOLD_FAST
	change_mix(_held_color, _held_by)


# ------------------------------------------------------------ the reads --

## The wells, the mix and the collection again, from the file. A mix the
## player has not touched is the even mix again (bug campaign 2026-12-22:
## after a card was revealed the wells still held 60 and more, but the mix
## kept under them gave 58, and Open a booster was grey until Even was
## pressed); the player's own only gives no more than the wells hold.
func refresh() -> void:
	var data := ArcaneInk.of(player_id)
	var ink: Dictionary = data["ink"]
	if not mix_own: mix = even_mix(ink)
	var deepest := 75
	for color in ArcaneInk.COLORS: deepest = maxi(deepest, int(ink[color]))
	for color in ArcaneInk.COLORS:
		var have := int(ink[color])
		(_counts[color] as Label).text = str(have)
		var well := _wells[color] as InkDrawing.Well
		well.level = clampf(float(have) / float(deepest), 0.04 if have > 0 else 0.0, 1.0)
		well.dim = have < ArcaneInk.SINGLE_COST
		well.queue_redraw()
		(_reveals[color] as Button).disabled = have < ArcaneInk.SINGLE_COST
		mix[color] = clampi(int(mix.get(color, 0)), 0, have)
	_note.text = String(data.get("notice", ""))
	_note.visible = _note.text != ""
	_collection.text = collection_words(data, ArcaneInk.progress(player_id))
	_show_mix(ink)


func _show_mix(ink: Dictionary) -> void:
	var whole := mix_total()
	for color in ArcaneInk.COLORS:
		(_mix_counts[color] as Label).text = str(int(mix[color]))
		(_less[color] as Button).disabled = int(mix[color]) <= 0
		(_more[color] as Button).disabled = int(mix[color]) >= int(ink[color]) or whole >= ArcaneInk.BOOSTER_COST
	_total.text = TOTAL % [whole, ArcaneInk.BOOSTER_COST]
	_open.disabled = not can_open()
	_even.disabled = even_mix(ink) == mix
	_refence_in = 2


func mix_total() -> int:
	var whole := 0
	for color in ArcaneInk.COLORS: whole += int(mix.get(color, 0))
	return whole


func can_open() -> bool:
	return mix_total() == ArcaneInk.BOOSTER_COST


func change_mix(color: String, by: int) -> void:
	var ink := ArcaneInk.ink_of(player_id)
	var room := ArcaneInk.BOOSTER_COST - mix_total()
	mix[color] = clampi(int(mix[color]) + clampi(by, -int(mix[color]), room), 0, int(ink[color]))
	mix_own = true
	_why.text = ""
	_show_mix(ink)


func set_even() -> void:
	var ink: Dictionary = ArcaneInk.of(player_id)["ink"]
	mix = even_mix(ink)
	mix_own = false
	_why.text = ""
	_show_mix(ink)


# ------------------------------------------------------------ the deeds --

## "Reveal a card" of [param color]: spent, and the reveal ([InkReveal])
## over the window; the reason said when it cannot be.
func reveal_card(color: String) -> Control:
	if _stage_playing(): return null   # one at a time: nothing is spent under a stage (bui-1)
	var revealed := ArcaneInk.reveal_card(player_id, color)
	if not bool(revealed.get("ok", false)):
		_why.text = String(revealed.get("why", ""))
		return null
	_why.text = ""
	refresh()
	changed.emit()
	_remember_opener(_reveals[color])
	var stage := (load(REVEAL_SCRIPT) as GDScript).call("play", self, player_id, color, revealed) as Control
	stage.connect("closed", _back)
	return stage


## "Open a booster": the mix spent, and the booster ([InkBooster]) over the
## window.
func open_booster() -> Control:
	if _stage_playing() or not can_open(): return null   # one at a time (bui-1)
	var spent := mix.duplicate()
	var opened := ArcaneInk.open_booster(player_id, spent)
	if not bool(opened.get("ok", false)):
		_why.text = String(opened.get("why", ""))
		return null
	_why.text = ""
	mix_own = false
	refresh()
	changed.emit()
	_remember_opener(_open)
	var stage := (load(BOOSTER_SCRIPT) as GDScript).call("play", self, opened["cards"], spent) as Control
	stage.connect("closed", _back)
	return stage


## "Collection by set…": the wall of medals over the window ([CollectionSets]).
func open_sets() -> CollectionSets:
	if _stage_playing(): return null
	_remember_opener(_by_set)
	var window := CollectionSets.open(self, player_id)
	window.closed.connect(_back)
	return window


## The counter drawn again: its place or the wells' moved.
func _lab_again() -> void:
	if _lab == null: return
	_lab.queue_redraw()
	_life.queue_redraw()


## Whether the counter moves now: on a desk, with the Power saver off,
## while nothing plays over the window — else it holds its still pose.
func lab_moving() -> bool:
	return is_visible_in_tree() and not _playing() and not InkDrawing.light() and not Settings.power_saver()


## The button a stage is opened from, written down as it opens: the ring
## comes back to it ([method _back]) — hidden when the mouse had given it.
func _remember_opener(button: Button) -> void:
	_opener = weakref(button)
	var ring := get_viewport().gui_get_focus_owner()
	_opener_hidden = ring != null and not ring.has_focus(true)


## A reveal or a booster closed: the wells again, the ring home — on the
## button that opened it (bui-10: it went to the first well that could
## reveal), else on a well that can reveal, else on Done.
func _back() -> void:
	if not is_inside_tree(): return
	refresh()
	var home := (_opener.get_ref() as Button) if _opener != null else null
	if home == null or not home.is_visible_in_tree() or home.disabled: home = _focus_target()
	if home == null: home = _done
	home.grab_focus(_opener_hidden)


func _focus_target() -> Control:
	for color in ArcaneInk.COLORS:
		if not (_reveals[color] as Button).disabled: return _reveals[color]
	return null


func close() -> void:
	if is_queued_for_deletion(): return
	changed.emit()
	queue_free()


func _playing() -> bool:
	for child in get_children():
		if _is_over(child): return true
	return false


## Whether [param child] is what may stand over the window: a reveal, a
## booster, the collection by set.
static func _is_over(child: Node) -> bool:
	return child is CollectionSets or DuelRecordBook.is_a(child, REVEAL_SCRIPT) or DuelRecordBook.is_a(child, BOOSTER_SCRIPT)


## Whether a reveal or a booster stands over the window still (one that has
## closed this frame does not).
func _stage_playing() -> bool:
	for child in get_children():
		if not child.is_queued_for_deletion() and _is_over(child): return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree(): return
	if is_key_chord(event) and key_chord_ink():
		get_viewport().set_input_as_handled()
		refresh()
		return
	if _playing() or not event.is_action_pressed("ui_cancel", false, true): return
	get_viewport().set_input_as_handled()
	close()


# ------------------------------------------------------------ a test aid --

## A test aid's ink: ten of each color.
const TEN_EACH := {"W": 10, "U": 10, "B": 10, "R": 10, "G": 10}


## A test aid: whether [param event] completes Shift with A and D held
## together — the second of the two letters going down with Shift held.
## Here and on the title ([MainScreen]).
static func is_key_chord(event: InputEvent) -> bool:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo or not key.shift_pressed: return false
	var code := key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
	var other := KEY_D if code == KEY_A else (KEY_A if code == KEY_D else KEY_NONE)
	return other != KEY_NONE and (Input.is_physical_key_pressed(other) or Input.is_key_pressed(other))


## A test aid: [constant TEN_EACH] into the wells of the player playing now
## ([method PlayerProfiles.active_id]); nothing for the guest or with the
## players switched off. Whether it was given.
static func key_chord_ink() -> bool:
	var id := PlayerProfiles.active_id() if PlayerProfiles.enabled() else ""
	return id != "" and bool(ArcaneInk.grant(id, TEN_EACH).get("ok", false))


# ------------------------------------------------------------ the fit --

## The canvas changed: fitted again — on EVERY resize (bug campaign
## 2026-12-22, bui-5), not only as it turns: an upright canvas that gets
## narrower (576 to 480 wide) left the window wider than the screen, and a
## sideways one that gets shorter left the room for the shelf as it was.
func _turned() -> void:
	var upright := _is_upright()
	if upright != _upright:
		_upright = upright
		for color in ArcaneInk.COLORS:
			(_reveals[color] as Button).text = REVEAL_UPRIGHT if _upright else REVEAL
	_fit()


## Sideways [constant WIDTH] wide; upright no wider than the canvas, every
## button a finger tall.
func _fit() -> void:
	_wide = _width()
	var inner := _wide - 36.0
	# The heading no wider than the window (bui-4: a long name made the whole
	# window as wide as itself), and the wells' gaps the canvas's own (bui-5:
	# a window opened sideways kept its 22 px gaps upright, 64 px too wide).
	ProfileLook.cap_heading(_heading, inner)
	_wells_row.add_theme_constant_override("separation", 6 if _upright else 22)
	var cell := floorf((inner - 4.0 * 6.0) / 5.0) if _upright else 160.0
	for c in _cells:
		c.custom_minimum_size.x = cell
		var well := c.get_child(0) as Control
		well.custom_minimum_size = Vector2(cell, _well_height())
	for label in _wrapping: label.custom_minimum_size.x = inner
	_gift.custom_minimum_size.x = inner - 20.0   # inside its paper's margins
	for button in _buttons:
		var tall := FINGER if _upright else BUTTON
		button.custom_minimum_size.y = tall
		if button.name.begins_with("Less_") or button.name.begins_with("More_"):
			button.custom_minimum_size.x = 44.0 if _upright else 30.0
		elif button.name.begins_with("Reveal_"):
			button.custom_minimum_size.x = cell - 6.0 if _upright else 150.0
	_panel.custom_minimum_size.x = _wide
	_lab.upright = _upright
	_center()
	_refence_in = 2
	_recenter_in = 1


func _well_height() -> float:
	return 100.0 if _upright else 124.0


## THE ROOM ABOVE THE WELLS for the counter's back shelf and the still:
## [constant InkDrawing.Lab.ROOM] at a sideways well's height, scaled with
## the wells — less, and down to none, where the window would not fit the
## canvas with it (a gift line, a notice, a short canvas). The words above
## it and everything below keep their place and their size.
func _fit_room() -> void:
	var wanted := roundf(InkDrawing.Lab.ROOM * _well_height() / 124.0)
	var spent := _room.custom_minimum_size.y + SEPARATION if _room.visible else 0.0
	var others := _panel.get_combined_minimum_size().y - spent
	# The look's ground is drawn past the panel ([method ProfileLook.binding]): counted.
	var free := floorf(get_viewport_rect().size.y - 2.0 * maxf(UPRIGHT_MARGIN, ProfileLook.binding() + 4.0) - others - SEPARATION)
	var room := minf(wanted, free)
	_room.visible = room >= InkDrawing.Lab.ROOM_LEAST
	_room.custom_minimum_size.y = room if _room.visible else 0.0


## The panel at its least size, in the middle of the canvas.
func _center() -> void:
	_fit_room()
	_panel.reset_size()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


## The controls the arrows and Tab walk, in order: the reveals, the
## steppers, Even, Open a booster, Done — those that can be pressed now.
func focus_ring() -> Array[Control]:
	var ring: Array[Control] = []
	for button in _buttons:
		if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled: ring.append(button)
	return ring


func _fence() -> void:
	if not is_inside_tree(): return
	InkDrawing.fence(focus_ring())


## The ring laid again two frames after a change, when the containers
## have placed every button.
func _process(delta: float) -> void:
	if _life != null and lab_moving(): _life.advance(delta)
	_go_on(delta)
	if _recenter_in > 0:
		_recenter_in -= 1
		if _recenter_in == 0: _center()
	if _refence_in <= 0: return
	_refence_in -= 1
	if _refence_in == 0: _fence()
