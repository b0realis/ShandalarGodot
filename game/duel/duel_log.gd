class_name DuelLog
extends Control
## THE DUEL LOG — `L` during a duel. `[QoL]`.
##
## The engine writes one line per mutation into [member MtgGame.log_lines]
## (*"the engine's audit trail: every mutation helper writes one, which is
## what makes a bug report reproducible from a seed plus a log"*), and
## until now the table threw every one of them away:
## [method DuelScreen._on_log_line] was `pass`, with the note that *"the
## original had none — a QoL log viewer returns later"*. This is that
## viewer, returned.
##
## WHY IT IS WORTH A WINDOW. The 1997 duel tells you what happened in the
## Situation Bar, one sentence at a time, and the sentence is gone the
## moment the next one lands. A blocker that killed something bigger than
## itself, a Circle of Protection that did or did not fire, a Strip Mine
## that took the wrong land — every playtest question of 2026-09-06 was of
## the form *"what just happened?"*, and the log has the answer in the
## engine's own words. It is also the half of a bug report the owner
## cannot write from memory: `Copy` puts the whole duel on the clipboard
## and `Save` writes it beside the F12 screenshots, so *"check my photo"*
## can come with the lines behind the photo.
##
## WHAT IT IS NOT. Not a modal and not a rung of the cancel ladder: the
## duel runs on under it, every key and click on the table still lands,
## and [method DuelScreen._modal_open] and `_dialogs_open` do not count it
## — the same standing as the [CombatWindow], which it borrows its bar,
## drag and clamp from. `Duel.hlp`, topic **Hands**: *"To move a hand
## window, click and drag on the bar at the top of the window"* — one
## gesture for every window on this table.
##
## Not 1997. The original has no log on any key, and `@MENU_TERRITORY` is
## the 1997 table verbatim — the menu greys what it cannot offer, it does
## not grow — so this lives on a bare key, the way `H` (s30's hand fold)
## and `M` (mute) do, and on nothing in the menus. Recorded in
## `docs/ROADMAP.md`.
##
## WHAT IT PRINTS (2026-09-07). The shape is [DuelLogText]'s — a step
## marker the first time a line lands in a step, the seat's label
## ("Player 2 (HAL 9000)") in place of the name on every act, indents,
## a gap before each turn — and this window adds the colour: turn
## headers lit, step markers dim, the seat labels in two seat colours,
## and the card a line is about lettered in the CARD'S OWN COLOUR, bold
## when the line is a cast (*"casting of cards should be colored and
## emphasized by card colour"*). `Copy` and `Save` write what is on the
## screen, markers and labels included, and the running file
## ([DuelLogFile]) prints the same shape uncoloured.

## The ruled frame's own width (`OriginalDialog._rule`), as the combat
## window has it.
const EDGE := 4.0
## The title bar — the Situation Bar's stone, the combat window's height.
const TITLE_H := 28.0
## The window's size at rest. Wide enough for the engine's longest common
## sentence (*"SeatZero's damage to Serra Angel is prevented (circle of
## protection)"*) at 13px without wrapping most lines, and tall enough for
## a turn's worth of them.
const SIZE := Vector2(460.0, 320.0)
## Where the player last put it, remembered like the hand's and the
## combat window's are. Absence means "where the screen puts it".
const POS_SETTING := "duel_log_pos"
## The key the window keeps its place under: [constant POS_SETTING], or the
## upright table's own (campaign 2026-12-18), set before [method place].
var pos_key := POS_SETTING
## A press moves a pixel or two under the finger; without a threshold
## every click on the bar would read as a drag. [StackHand]'s number.
const DRAG_SLOP := 4.0
## Text size. One step below the bar's 14: a log is read in bulk.
const FONT_SIZE := 13
## Where `Save` writes, beside `user://screenshot_<ms>.png` (F12).
const SAVE_PREFIX := "user://duel_log_"

## THE INKS. The prose in the list's own unpicked colour, a cast's prose
## lit; a turn header lit; a step marker in the frame's slate, readable
## and plainly not a sentence. Two seat colours — amber for Player 1,
## sky for Player 2 — that are neither of the five card colours' inks
## below, so a seat is never read as a card. The card inks are the five
## colours as they read on the dark stone (a black card's ink is the
## violet-grey the frames use, not black on black), gold for a
## multicoloured card and steel for a colourless one.
const STEP_INK := Color8(150, 172, 196)
const SEAT_INKS: Array[Color] = [Color8(252, 206, 108), Color8(150, 202, 244)]
const CARD_INKS := {
	Mtg.ManaColor.W: Color8(248, 242, 216),
	Mtg.ManaColor.U: Color8(126, 178, 240),
	Mtg.ManaColor.B: Color8(186, 156, 208),
	Mtg.ManaColor.R: Color8(242, 122, 98),
	Mtg.ManaColor.G: Color8(132, 210, 122),
}
const GOLD_INK := Color8(236, 198, 96)
const STEEL_INK := Color8(200, 202, 210)

## The window was closed by its own gadget — the screen forgets its
## handle on this, nothing more.
signal closed
## A line for the Situation Bar: where a save went, or that the log is on
## the clipboard. The screen owns the bar; this window only has the words.
signal notice(text: String)
## A save that did not happen, and why — for the bar's refusal ink
## (campaign 2026-10-12, r3-9).
signal failed(text: String)

## The reserve-strip control ([member DuelScreen._qol_reserve]'s third
## tenant, after Arrange and Expand): the same stone face, a glyph of a
## page of lines, and TOGGLE state that mirrors whether the window is up
## — so the button reads as the window's own switch, and closing the
## window by its gadget or its key un-presses it.
const FACE := Vector2(38, 30)
const GLYPH := Vector2i(24, 18)
const PAGE := Rect2i(4, 1, 16, 16)
const GLYPH_INK := Color8(28, 24, 26)
const GLYPH_LIT := Color8(250, 244, 214)

static var _glyph: ImageTexture = null


## The strip button. [param on_toggled] takes one bool: true opens the
## window, false closes it.
static func button(on_toggled: Callable) -> Button:
	var btn := Button.new()
	btn.toggle_mode = true
	btn.custom_minimum_size = FACE
	btn.focus_mode = Control.FOCUS_NONE
	OriginalDialog.dress_bar_button(btn)
	btn.icon = glyph()
	btn.tooltip_text = "Duel log" + _key_words("duel_log")
	btn.toggled.connect(on_toggled)
	return btn


## " (L)": the key the player has bound to [param action], in brackets for
## a tooltip, or "" when nothing is bound. Read from the binding, never
## written as a literal, so a key moved on the Options screen is the key
## the tooltip names (campaign 2026-10-12, b6-5).
static func _key_words(action: String) -> String:
	var key := Controls.key_text(action)
	return "" if key == Controls.UNBOUND else " (%s)" % key


## A page of ruled lines, drawn here for the same reason Arrange's cards
## are: `Program/DuelArt/` has no icon for a command 1997 did not have.
static func glyph() -> ImageTexture:
	if _glyph != null:
		return _glyph
	var image := Image.create_empty(GLYPH.x, GLYPH.y, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))
	for y in range(PAGE.position.y, PAGE.end.y):
		for x in range(PAGE.position.x, PAGE.end.x):
			var edge := y == PAGE.position.y or y == PAGE.end.y - 1 \
				or x == PAGE.position.x or x == PAGE.end.x - 1
			image.set_pixel(x, y, GLYPH_INK if edge else GLYPH_LIT)
	# Four lines of "text", the last one short — a paragraph, not a grid.
	var lines: Array[int] = [4, 7, 10, 13]
	for i in lines.size():
		var y: int = lines[i]
		var right := PAGE.end.x - 3 if i < lines.size() - 1 else PAGE.end.x - 7
		for x in range(PAGE.position.x + 3, right):
			image.set_pixel(x, y, GLYPH_INK)
	_glyph = ImageTexture.create_from_image(image)
	return _glyph


var _text: RichTextLabel = null
var _title: Label = null
var _count := 0
## The shape every line is printed in — the step cursor lives here.
var _shape := DuelLogText.new()

var _dragging := false
var _drag_moved := false
var _drag_from := Vector2.ZERO
var _drag_offset := Vector2.ZERO


func _init() -> void:
	# ABOVE the combat window (30), the arrows (35), the damage markers
	# (40) and the death mark (45) — a log the player opened is the thing
	# they are reading — but UNDER the hand (60), the chain box (80) and
	# every dialog (200): it must never sit on top of a question. (The
	# ladder is documented beside `DuelScreen.ROW_Z_STEP`.)
	z_index = 50
	size = SIZE
	custom_minimum_size = Vector2(240.0, 120.0)

	# THE GROUND: the celtic-knot list ground (`Winbk_Changetext`), the
	# one the library picker's list wears, ruled by its own bevel.
	var ground := OriginalDialog.frame("panel_knot")
	if ground != null:
		ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(ground)
	else:
		var fallback := Panel.new()
		fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		fallback.add_theme_stylebox_override("panel",
			OriginalDialog.panel_style("panel_knot", 0.0))
		fallback.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(fallback)

	# THE TITLE BAR — the Situation Bar's own stone, the drag handle, with
	# the close gadget at the upper right corner where the combat window
	# keeps its Minimize. The pointer says it drags (CURSOR_MOVE) for the
	# same reason the combat window's does (2026-09-05).
	var bar := PanelContainer.new()
	bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = EDGE
	bar.offset_right = -EDGE
	bar.offset_top = EDGE
	bar.offset_bottom = EDGE + TITLE_H
	bar.add_theme_stylebox_override("panel", OriginalDialog.bar_style(2.0))
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	bar.mouse_default_cursor_shape = Control.CURSOR_MOVE
	bar.gui_input.connect(_on_bar_input)
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	bar.add_child(row)
	_title = OriginalDialog.label("Duel log", 14, true)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(_title)
	# THE GADGETS wear the 1997 button art — dark ink on a light face —
	# and not the Situation Bar's lightened patch, whose pale-on-tan the
	# owner read as "unreadable buttons" (2026-09-07; see
	# `OriginalDialog.gadget`).
	var copy := OriginalDialog.gadget("Copy", 50.0)
	copy.tooltip_text = "Copy the whole log to the clipboard"
	copy.pressed.connect(copy_to_clipboard)
	row.add_child(copy)
	var save := OriginalDialog.gadget("Save", 50.0)
	var shot_key := Controls.key_text("duel_screenshot")
	save.tooltip_text = "Save the log as a text file (beside the %sscreenshots)" \
		% ("" if shot_key == Controls.UNBOUND else shot_key + " ")
	save.pressed.connect(save_to_file)
	row.add_child(save)
	var close := OriginalDialog.gadget("×", 26.0)
	close.tooltip_text = "Close" + _key_words("duel_log")
	close.pressed.connect(dismiss)
	row.add_child(close)

	# THE LINES. A RichTextLabel for two things a Label cannot do: follow
	# its own tail — `scroll_following` sticks to the newest line ONLY
	# while the reader is already at the bottom, so scrolling up to read
	# an earlier turn is never yanked back — and colour the turn headers.
	# NO FOCUS: the table's keys (`Space`, `Return`, `L` itself) must keep
	# reaching [method DuelScreen._unhandled_key_input] with this open,
	# and a focused text control would swallow them.
	_text = RichTextLabel.new()
	_text.set_anchors_preset(Control.PRESET_FULL_RECT)
	_text.offset_left = EDGE + 6.0
	_text.offset_right = -(EDGE + 6.0)
	_text.offset_top = EDGE + TITLE_H + 6.0
	_text.offset_bottom = -(EDGE + 6.0)
	# ON THE DARK STONE, not on the knot: the knot is the window's frame
	# and the list ground the library picker uses INSIDE it is the grey
	# `Winbk_Questmana` stone — pale text on the knot's own blue-grey is
	# legible in a screenshot and tiring over a turn (checked by
	# looking, 2026-09-06). The same inset the picker's list wears.
	_text.add_theme_stylebox_override("normal",
		OriginalDialog.panel_style("panel_dark_stone", 6.0))
	_text.bbcode_enabled = false
	_text.scroll_active = true
	_text.scroll_following = true
	_text.selection_enabled = true
	_text.focus_mode = Control.FOCUS_NONE
	_text.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	# The bold face too, or a cast's card name jumps to the theme's 16.
	_text.add_theme_font_size_override("bold_font_size", FONT_SIZE)
	_text.add_theme_color_override("default_color", OriginalDialog.CHOICE)
	_text.add_theme_color_override("font_shadow_color", OriginalDialog.INK)
	_text.add_theme_constant_override("shadow_offset_x", 1)
	_text.add_theme_constant_override("shadow_offset_y", 1)
	var body := GameSkin.font("font_body")
	if body != null:
		_text.add_theme_font_override("normal_font", body)
		# The body face is our Spectral, and we ship its Regular cut only
		# (see `UiChrome.menu_button`), so a cast's card name is the same
		# face emboldened — `GameSkin.emboldened` keeps the trimmed lines.
		_text.add_theme_font_override("bold_font", GameSkin.emboldened(body, 0.6))
	add_child(_text)


## The players' names by seat — what the seat labels are built from.
## Set before [method fill].
func set_names(names: PackedStringArray) -> void:
	_shape.names = names


## Fill from the whole log so far, then follow it line by line through
## [method append_line]. Called once, when the window opens mid-duel.
## [param metas] is [member MtgGame.log_meta], index for index with
## [param lines]; a missing entry prints the line plain.
func fill(lines: PackedStringArray, metas: Array[Dictionary] = []) -> void:
	_text.clear()
	_count = 0
	_shape.reset()
	for i in lines.size():
		append_line(lines[i], metas[i] if i < metas.size() else {})


## One more line — the screen forwards [signal MtgGame.log_appended] here.
## Counts the engine's lines, not the rows: a step marker is the shape's,
## and the title says how much of the DUEL is here.
func append_line(line: String, meta: Dictionary = {}) -> void:
	_count += 1
	for row in _shape.rows(line, meta):
		_print_row(row)
	_title.text = "Duel log  (%d lines)" % _count


## One row onto the label, coloured by its role. `add_text`, never
## `append_text`: a card name or an effect's own words may carry a `[`
## (and so does every step marker), and this is a log, not markup.
func _print_row(row: Dictionary) -> void:
	var role := String(row["role"])
	var text := String(row["text"])
	var meta: Dictionary = row["meta"]
	match role:
		"gap":
			pass
		"turn":
			_text.push_color(OriginalDialog.CHOICE_LIT)
			_text.add_text(text)
			_text.pop()
		"step":
			_text.push_color(STEP_INK)
			_text.add_text(text)
			_text.pop()
		_:
			_print_line(text, meta)
	_text.newline()


## A sentence: the seat's label in its seat colour where the line opens
## with one, the card it is about in the card's own ink (bold for a
## cast), the rest of the prose lit for a cast and plain otherwise.
func _print_line(text: String, meta: Dictionary) -> void:
	var kind := String(meta.get("kind", ""))
	var prose := OriginalDialog.CHOICE_LIT if kind == "cast" else OriginalDialog.CHOICE
	var rest := text
	# THE SEAT LABEL — only when the shape put one there, which is only
	# when the sentence is an act of that seat's.
	var pid := int(meta.get("pid", -1))
	if pid >= 0 and pid < SEAT_INKS.size():
		var label := _shape.seat(pid)
		var lead := DuelLogText.INDENT if rest.begins_with(DuelLogText.INDENT) else ""
		if rest.begins_with(lead + label + " "):
			_text.push_color(prose)
			_text.add_text(lead)
			_text.pop()
			_text.push_color(SEAT_INKS[pid])
			_text.add_text(label)
			_text.pop()
			rest = rest.substr(lead.length() + label.length())
	# THE CARD — the first mention, in its colour.
	var card := String(meta.get("card", ""))
	var at := rest.find(card) if not card.is_empty() else -1
	if at < 0:
		_text.push_color(prose)
		_text.add_text(rest)
		_text.pop()
		return
	_text.push_color(prose)
	_text.add_text(rest.left(at))
	_text.pop()
	_text.push_color(card_ink(int(meta.get("colors", 0))))
	if kind == "cast":
		_text.push_bold()
	_text.add_text(card)
	if kind == "cast":
		_text.pop()
	_text.pop()
	_text.push_color(prose)
	_text.add_text(rest.substr(at + card.length()))
	_text.pop()


## The ink for a colour mask: one colour's own, gold for more than one,
## steel for none.
static func card_ink(mask: int) -> Color:
	var colours := 0
	var ink := STEEL_INK
	for bit in CARD_INKS:
		if mask & int(bit):
			colours += 1
			ink = CARD_INKS[bit]
	if colours > 1:
		return GOLD_INK
	return ink


## How many lines the window holds. Tests read this; so does the title.
func line_count() -> int:
	return _count


## The title bar's text, count and all.
func title_text() -> String:
	return _title.text


## The log as one string, a line each — what `Copy` and `Save` write.
func text() -> String:
	return _text.get_parsed_text()


## `Copy`: the whole log onto the clipboard, and a word on the bar.
func copy_to_clipboard() -> void:
	DisplayServer.clipboard_set(text())
	notice.emit("Duel log copied (%d lines)" % _count)


## `Save`: `user://duel_log_<ms>.txt`, the screenshot's own naming, and
## the absolute path on the bar so the player can find it. Returns the
## path, or "" when the write failed — and then the bar says so, in the
## refusal's red ([signal failed]), rather than naming a file that is not
## there or holds half the log (campaign 2026-10-12, r3-9: the write's
## own result was never read). [param prefix] is the folder and the name's
## start; a test points it somewhere unwritable.
func save_to_file(prefix := SAVE_PREFIX) -> String:
	var path := "%s%d.txt" % [prefix, Time.get_ticks_msec()]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		failed.emit("Duel log could not be saved (%s)." % error_string(FileAccess.get_open_error()))
		return ""
	var wrote := file.store_string(text())
	var err := file.get_error()
	file.close()
	if not wrote or (err != OK and err != ERR_FILE_EOF):
		failed.emit("Duel log could not be saved (%s)." % error_string(err if err != OK else ERR_FILE_CANT_WRITE))
		return ""
	notice.emit("Duel log saved: %s" % ProjectSettings.globalize_path(path))
	return path


## Close and free, once.
func dismiss() -> void:
	if is_queued_for_deletion():
		return
	closed.emit()
	queue_free()


# --------------------------------------------------------------- the bar --

## The pointer is read FROM THE EVENT, not `get_global_mouse_position()`:
## the same number under a mouse, and the only one a finger on the touch
## layer has (game/input/touch_controls.gd — it moves no OS pointer).
func _on_bar_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_moved = false
			_drag_from = event.global_position
			_drag_offset = _drag_from - global_position
		else:
			if _dragging and _drag_moved:
				Settings.set_value(pos_key, position)
			_dragging = false
	elif event is InputEventMouseMotion and _dragging:
		if event.global_position.distance_to(_drag_from) > DRAG_SLOP:
			_drag_moved = true
		if _drag_moved:
			position = event.global_position - _drag_offset
			_clamp_on_screen()


## ...AND NOT AFTER A RESIZE EITHER (campaign 2026-10-12, r2-8): a window
## shrunk from 2560 wide to 640 left the title bar near x = 5000. The
## clamp now runs the moment the view changes size.
func _ready() -> void:
	get_viewport().size_changed.connect(_clamp_on_screen)


## NEVER OFF THE EDGE. A window dragged past the viewport cannot be
## dragged back, so the bar always stays reachable — the combat window's
## guard, for the same reason.
func _clamp_on_screen() -> void:
	var room := get_viewport_rect().size
	if room.x <= 0.0 or room.y <= 0.0:
		return
	# As drawn: the duel screen's UI scale grows the window from its
	# corner ([method set_ui_scale]).
	var drawn := size * scale
	position.x = clampf(position.x, -drawn.x + (EDGE + 60.0) * scale.x,
		room.x - (EDGE + 60.0) * scale.x)
	position.y = clampf(position.y, 0.0, room.y - (EDGE + TITLE_H) * scale.y)


## THE UI SCALE (the polish pass, 2026-10-28; [constant
## DuelScreenOptions.UI_SCALE_KEY]): the whole window larger, letters,
## bar and gadgets, grown from its top-left corner and kept on the screen.
func set_ui_scale(value: float) -> void:
	scale = Vector2(value, value)
	if is_inside_tree():
		_clamp_on_screen()
	_fit_height()


## THE SITUATION BAR'S ROW STAYS CLEAR (gap review 2026-11-10, r3-5). The
## bar is drawn over this window (z 90 over its 50), and at a UI scale of
## 130% and more a log opened at the upper right of a 1280x800 table grew
## down under it — the bar then covered the NEWEST lines, the ones the log
## follows. [param limit_y] is the screen's y that the window's drawn
## bottom may reach (the bar's top edge, less a gap): a window whose top is
## above it is shortened to stop there, down to its least height, and one
## the player put below it keeps its full height. Set by the screen when
## the window opens, when the UI scale changes and when the screen is
## resized; a drag moves the window and leaves its height as it is.
func keep_above(limit_y: float) -> void:
	_limit_y = limit_y
	_fit_height()


## The bottom [method keep_above] set; below zero, none.
var _limit_y := -1.0


func _fit_height() -> void:
	var full := SIZE.y
	if _limit_y < 0.0 or position.y >= _limit_y:
		size.y = full
		return
	var room := (_limit_y - position.y) / maxf(scale.y, 0.01)
	size.y = clampf(floorf(room), custom_minimum_size.y, full)


## Where the window opens: where the player last left it, or else the
## screen's own place for it — the upper right of the table, clear of
## the hand along the bottom and of the Phase Bar's column, over the
## opponent's territory where the cards that matter least to the reader
## are (their lands). Called once the window is in the tree, because the
## clamp needs a viewport.
func place(default_at: Vector2) -> void:
	position = default_at
	if Settings.has_value(pos_key):
		var saved: Variant = Settings.get_value(pos_key, Vector2.ZERO)
		if saved is Vector2:
			position = saved
	_clamp_on_screen()
	_fit_height()
