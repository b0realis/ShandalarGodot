class_name HallOfFamePane
extends PanelContainer
## THE HALL OF FAME, SHOWN (part C, stage C2) — every adventure won, best
## first ([HallOfFame], its file and its order), in the panes' rounded
## glass ([PaneStyle]). The owner (2026-10-27): *"Hall of Fame — each won
## adventure kept (name, face, colour, difficulty, score, days, wins,
## date), best first, shown after the win"*, and *"Only hall of fame button
## should be inside save/load as not to clutter the main menu!"* — so it
## opens from a button in the saved adventures ([LoadAdventureScreen]: the
## title's Save / Load, and Load over the world), from the save slots over
## the world ([SaveSlotsPane]), and after the win ([AdventureFinale], the
## new line lit and the last choice under it) — never from the main menu.
## 1997 had no ranking (its shell named a "Hall of Fame: View Game Records."
## it never filled, Uistrings.txt @SHELLSCREEN_RECORDS). [ours]
##
## A LINE: its place, the hero's face, name, color, the level (and "One
## life" for an adventure won under that rule), the years Arzakon is
## banished, the days on the road, the duels won and the day it was won,
## on the player's clock. One line is LIT ([member lit], the adventure just
## won) and scrolled into sight. No adventure won yet: a line says how one
## gets here; a Hall's file that cannot be read ([method HallOfFame.damaged])
## says that instead, and that it is kept (part C stage C3, h3-4).
##
## WHERE IT STANDS ([method open]): centred over whatever opened it, a dim
## veil under it taking every click meant for what lies beneath, both gone
## together. Its choices ([member choices], "Done" unless the opener gives
## its own) answer to their first letter as every pane's do ([method
## VisitPane.letter_choice]); Escape is "Done" when there is one, else
## nothing (the win's last choice must be made). The list scrolls only when
## it is longer than the screen allows — fitted again, and centred, when
## the window changes size (part C stage C3, h5-4) —; the big buttons
## ([constant WorldHud.BIG]) grow the choices, not the list.

## A choice made: its id ("done" for Done).
signal chosen(what: String)

const TITLE := "Hall of Fame"
const ABOUT := "Every adventure won, best first: the most years, then the more handicaps, then the harder level, then the fewer days."
const EMPTY := "No adventure has been won yet. Free Shandalar from the five wizards and banish Arzakon, and your name will stand here."
const DAMAGED := "The Hall of Fame could not be read: its file is damaged, or was written by a newer version of the game. It is kept untouched until the Hall is next written, and then set aside beside the new one."
const DONE := "Done"
const ONE_LIFE := "One life"
const IRONMAN := "Ironman"
## A line's handicaps ([method HallOfFame.entry_of]): how many, in a column
## of their own, and which on its tooltip.
const HANDICAPS_TIP := "Won under %d handicap%s: %s"
const FELL_HANDICAPS_TIP := "Fell under %d handicap%s: %s"
## THE FALLEN (the owner, 2026-12-05: "Fallen list"): the Ironman
## adventures lost, newest first ([method HallOfFame.fallen]), shown in the
## same pane by its own button.
const FALLEN_TITLE := "The Fallen"
const FALLEN_ABOUT := "Every Ironman adventure lost, newest first: its one save is gone, and the hero stands here."
const FALLEN_EMPTY := "No Ironman hero has fallen."
const FALLEN_BUTTON := "The Fallen"
const HALL_BUTTON := "Hall of Fame"
## What ended a fallen adventure ([constant HallOfFame.FALLEN_CAUSES]).
const CAUSES := {"no ante": "No card to stake", "dominion": "Dominion", "final battle": "Final battle",
	"left": "Left the final battle", "": "Fell"}
## The columns: header words and widths (the face has no header).
const COLUMNS := [["", 34.0], ["", 34.0], ["Hero", 210.0], ["Color", 64.0], ["Level", 150.0],
	["Banished for", 120.0], ["Days", 64.0], ["Wins", 56.0], ["Won on", 104.0], ["Handicaps", 84.0]]
## A face's size on a line.
const FACE := Vector2(26, 32)
## The room kept free above and below the pane, in all.
const ROOM_MARGIN := 48.0
## The veil's shade under the pane.
const VEIL := Color(0, 0, 0, 0.55)

## The size factor of the choices: 1, or [constant WorldHud.BIG].
var k := 1.0
## The adventure whose line is lit ("" for none).
var lit := ""
## The choices under the list, each `[id, words]`.
var choices: Array = [["done", DONE]]
## The lines shown, best first; read from the Hall's file as the pane opens
## when none were given.
var entries: Array[Dictionary] = []
var _given := false
## Whether the fallen list is shown in place of the Hall's lines.
var showing_fallen := false
var _title: Label
var _about: Label
var _list: VBoxContainer
var _fallen_button: Button
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _choices: HBoxContainer
var _lit_row: Control


## THE HALL OVER [param host], centred, a veil under it: [param size_k] the
## choices' size, [param lit_id] the line to light, [param with] the
## choices (`[[id, words], …]`; empty for Done). The pane, in the tree.
static func open(host: Node, size_k := 1.0, lit_id := "", with: Array = []) -> HallOfFamePane:
	var veil := ColorRect.new()
	veil.name = "HallVeil"
	veil.color = VEIL
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	host.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var pane := HallOfFamePane.new()
	pane.k = size_k
	pane.lit = lit_id
	if not with.is_empty():
		pane.choices = with
	host.add_child(pane)
	PaneStyle.centre(pane)
	pane.tree_exiting.connect(func() -> void:
		if is_instance_valid(veil):
			veil.queue_free())
	return pane


func _ready() -> void:
	name = "HallOfFame"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PaneStyle.glass(16.0))
	if not _given:
		entries = HallOfFame.entries()
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(column)
	_title = PaneStyle.title(TITLE, 28)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_title)
	_about = PaneStyle.label(ABOUT, 14, PaneStyle.DIM)
	_about.name = "About"
	_about.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_about)
	_list = VBoxContainer.new()
	_list.name = "List"
	_list.add_theme_constant_override("separation", 8)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_list)
	_fill()
	_choices = HBoxContainer.new()
	_choices.name = "Choices"
	_choices.alignment = BoxContainer.ALIGNMENT_CENTER
	_choices.add_theme_constant_override("separation", int(12 * k))
	_choices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The fallen list's door, while it has a line (the pane's own choice).
	if not _given and not HallOfFame.fallen().is_empty():
		_fallen_button = PaneStyle.button(FALLEN_BUTTON, "Choice_fallen", k)
		_fallen_button.pressed.connect(func() -> void: show_fallen(not showing_fallen))
		_choices.add_child(_fallen_button)
	for choice in choices:
		var button := PaneStyle.button(String(choice[1]), "Choice_" + String(choice[0]), k)
		button.pressed.connect(func() -> void: chosen.emit(String(choice[0])))
		_choices.add_child(button)
	column.add_child(_choices)
	if _lit_row != null:
		_show_lit.call_deferred()
	# A window made larger or smaller, a device turned: fitted again.
	get_viewport().size_changed.connect(_refit)


## THE PANE FITTED AGAIN to the window's new size: the list's height, the
## pane shrunk to what it holds and centred, the lit line kept in sight.
func _refit() -> void:
	if not is_inside_tree():
		return
	_fit_scroll()
	reset_size()
	PaneStyle.centre(self)
	if _lit_row != null:
		_show_lit.call_deferred()


## The lines shown are [param lines] (best first), not the Hall's file —
## set before the pane is in the tree.
func show_entries(lines: Array[Dictionary]) -> void:
	entries = lines
	_given = true


## The whole width of a line: its columns and their gaps.
func _width() -> float:
	var out := 0.0
	for column in COLUMNS:
		out += float(column[1]) + 8.0
	return out + 16.0


## The list's height: every line while they fit the screen, else as many as
## do, the rest scrolled to.
func _fit_scroll() -> void:
	if _scroll == null:
		return
	var room := (get_viewport_rect().size.y if is_inside_tree() else 800.0) - ROOM_MARGIN
	# The title, the line about the order, the header, the choices and the
	# pane's own margins.
	var rest := 150.0 + 46.0 * k
	var wanted := _rows.get_combined_minimum_size().y + 10.0
	_scroll.custom_minimum_size = Vector2(_width(), clampf(wanted, 48.0, maxf(room - rest, 120.0)))


## The lit line scrolled into sight, once the list is laid out.
func _show_lit() -> void:
	if is_instance_valid(_lit_row) and is_instance_valid(_scroll) and _scroll.is_inside_tree():
		_scroll.ensure_control_visible(_lit_row)


## The header's cells.
func _header() -> Array[Control]:
	var out: Array[Control] = []
	for column in COLUMNS:
		var words := String(column[0])
		if showing_fallen:
			words = {"Banished for": "Cause", "Won on": "Fell on"}.get(words, words)
		out.append(PaneStyle.label(words, 14, PaneStyle.DIM))
	return out


## THE FALLEN SHOWN ([param on]) in place of the Hall's lines, or the
## Hall again.
func show_fallen(on: bool) -> void:
	showing_fallen = on
	_lit_row = null
	_fill()
	if _fallen_button != null:
		_fallen_button.text = HALL_BUTTON if on else FALLEN_BUTTON


## THE LIST as it is chosen: the Hall's lines, or the fallen ([member
## showing_fallen]); the title and the words over it with it.
func _fill() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	_scroll = null
	_rows = null
	_title.text = FALLEN_TITLE if showing_fallen else TITLE
	_about.text = FALLEN_ABOUT if showing_fallen else ABOUT
	var shown: Array[Dictionary] = HallOfFame.fallen() if showing_fallen else entries
	if shown.is_empty():
		var unread := not showing_fallen and not _given and HallOfFame.damaged()
		var none := PaneStyle.wrapped(FALLEN_EMPTY if showing_fallen else DAMAGED if unread else EMPTY, 17,
			_width() * 0.7)
		none.name = "Empty"
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		none.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_list.add_child(none)
		return
	_list.add_child(_line(_header(), false, "Header"))
	_scroll = ScrollContainer.new()
	_scroll.name = "Lines"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.add_theme_stylebox_override("panel", PaneStyle.well(4.0))
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.add_theme_constant_override("separation", 2)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_rows)
	_list.add_child(_scroll)
	for i in shown.size():
		var mine := not showing_fallen and String(shown[i].get("id", "")) == lit and lit != ""
		var row := _line(_cells(i + 1, shown[i]), mine, "Line_%d" % (i + 1))
		_rows.add_child(row)
		if mine:
			_lit_row = row
	_fit_scroll()


## Line [param place]'s cells for [param entry] (a fallen line's cause in
## the score's place, its date the day it fell).
func _cells(place: int, entry: Dictionary) -> Array[Control]:
	var out: Array[Control] = []
	var number := PaneStyle.label(str(place), 16, PaneStyle.GOLD)
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	out.append(number)
	var face := TextureRect.new()
	face.name = "Face"
	face.texture = PortraitLibrary.texture(String(entry.get("portrait", "")))
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.custom_minimum_size = FACE
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.append(face)
	var hero := PaneStyle.label(String(entry.get("name", "")), 16, PaneStyle.INK)
	hero.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hero.clip_text = true
	out.append(hero)
	var color := AdventureSetup.color_row(String(entry.get("color", "")))
	out.append(PaneStyle.label(String(color.get("name", "")), 15, PaneStyle.INK))
	var level := String(AdventureSetup.DIFFICULTIES[clampi(int(entry.get("difficulty", 0)), 0, 3)])
	if showing_fallen or bool(entry.get("ironman", false)):
		level += " · " + IRONMAN
	elif String(entry.get("life_rule", "")) == AdventurePlayer.LIFE_ONE:
		level += " · " + ONE_LIFE
	var level_label := PaneStyle.label(level, 15, PaneStyle.INK)
	# Kept to its column, whole on the tooltip.
	level_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	level_label.clip_text = true
	level_label.tooltip_text = level
	level_label.mouse_filter = Control.MOUSE_FILTER_PASS
	out.append(level_label)
	if showing_fallen:
		out.append(PaneStyle.label(String(CAUSES.get(String(entry.get("cause", "")), CAUSES[""])), 15,
			PaneStyle.GOLD))
	else:
		out.append(PaneStyle.label("%d years" % int(entry.get("score", 0)), 16, PaneStyle.GOLD))
	out.append(PaneStyle.label(str(int(entry.get("days", 0))), 15, PaneStyle.INK))
	out.append(PaneStyle.label(str(int(entry.get("wins", 0))), 15, PaneStyle.INK))
	out.append(PaneStyle.label(AdventurePlayer.local_time(String(entry.get("date", ""))).left(10), 14,
		PaneStyle.DIM))
	out.append(handicaps_cell(entry, showing_fallen))
	return out


## A LINE'S HANDICAPS ([Handicaps]; the owner, 2026-12-06: "A Hall of Fame
## that also acknowledges handicap!"): how many, in gold, the handicaps
## themselves on the tooltip; empty for none.
static func handicaps_cell(entry: Dictionary, fell := false) -> Label:
	var many := int(entry.get("handicap_count", 0))
	var cell := PaneStyle.label(str(many) if many > 0 else "", 16, PaneStyle.GOLD)
	cell.name = "Handicaps"
	cell.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if many > 0:
		cell.tooltip_text = (FELL_HANDICAPS_TIP if fell else HANDICAPS_TIP) % [many, "" if many == 1 else "s",
			String(entry.get("handicaps", ""))]
		cell.mouse_filter = Control.MOUSE_FILTER_PASS
	return cell


## A line of [param cells] in the columns' widths; [param shine] lights it.
func _line(cells: Array[Control], shine: bool, line_name: String) -> Control:
	var holder := PanelContainer.new()
	holder.name = line_name
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var face := StyleBoxFlat.new()
	face.set_corner_radius_all(6)
	face.content_margin_left = 6
	face.content_margin_right = 6
	face.content_margin_top = 2
	face.content_margin_bottom = 2
	face.bg_color = Color(PaneStyle.GOLD, 0.2) if shine else Color(0, 0, 0, 0)
	face.border_color = Color(PaneStyle.GOLD, 0.8)
	face.set_border_width_all(1 if shine else 0)
	holder.add_theme_stylebox_override("panel", face)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in cells.size():
		var cell := cells[i]
		cell.custom_minimum_size.x = float(COLUMNS[i][1])
		cell.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cell)
	holder.add_child(row)
	return holder


## THE KEYS KEPT IN THE PANE (the smoothness campaign of 2026-12-07,
## smoothshell F6): over the Load list the focus stayed on the button that
## opened the Hall, under its veil — the arrows walked the list beneath and
## Enter took up an adventure while the Hall was on screen — and the Hall's
## close left nothing focused. Now the Hall's choices take the keys while it
## is up, lit as a letter lights one ([method VisitPane.light]: the gold
## rim): its Done (else its last choice) has them as it opens, the arrows,
## a pad's D-pad and Tab go round its own choices, Enter or a pad's A takes
## the one lit; and as the pane goes the focus goes back where it was — or
## to [param back_to] when nothing held it — shown as it was shown (a
## click's focus shows no ring). Its opener calls it once the pane is in
## the tree.
##
## THE LONG LIST BY THE KEYS (the robustness campaign of 2026-12-07,
## robshell RS-4): with the keys kept on the choices, Down, Page Down and
## End did nothing, and a Hall or a Fallen list longer than the screen was
## read only with the wheel or a finger. While a choice holds the keys, Up
## and Down scroll the list a line, Page Up and Page Down a page, Home and
## End to its first and last line ([method _scroll_by_keys]).
func fence_keys(back_to: Control = null) -> void:
	for button in fence_choices(self, _choices, "Choice_done", back_to):
		if not button.gui_input.is_connected(_scroll_by_keys):
			button.gui_input.connect(_scroll_by_keys)


## THE KEYS KEPT IN [param pane] (its [method fence_keys], and the Load
## screen's questions over its list, [LoadAdventureScreen]): the buttons of
## [param choices] go round as one ring, the one named [param first_name]
## (else the last) takes the keys, and as [param pane] goes the focus goes
## back where it was, or to [param back_to]. The ring, empty when no button
## can take the keys.
static func fence_choices(pane: Control, choices: Container, first_name: String,
		back_to: Control = null) -> Array[Button]:
	var ring: Array[Button] = []
	for child in choices.get_children():
		if child is Button and not (child as Button).disabled:
			ring.append(child)
	if ring.is_empty():
		return ring
	var count := ring.size()
	for i in count:
		var here := ring[i]
		var left := ring[(i - 1 + count) % count]
		var right := ring[(i + 1) % count]
		here.focus_mode = Control.FOCUS_ALL
		var rim := StyleBoxFlat.new()
		rim.draw_center = false
		rim.border_color = PaneStyle.GOLD
		rim.set_border_width_all(VisitPane.LETTER_RIM)
		rim.set_corner_radius_all(6)
		here.add_theme_stylebox_override("focus", rim)
		here.add_theme_color_override("font_focus_color", PaneStyle.LIT)
		here.focus_neighbor_left = here.get_path_to(left)
		here.focus_neighbor_right = here.get_path_to(right)
		here.focus_neighbor_top = here.get_path_to(here)
		here.focus_neighbor_bottom = here.get_path_to(here)
		here.focus_previous = here.get_path_to(left)
		here.focus_next = here.get_path_to(right)
	var viewport := pane.get_viewport()
	var before: Control = viewport.gui_get_focus_owner() if viewport != null else null
	var hidden := before == null or not before.has_focus(true)
	var holders: Array[WeakRef] = []
	for holder: Control in [before, back_to]:
		if holder != null and not pane.is_ancestor_of(holder):
			holders.append(weakref(holder))
	var first := ring[count - 1]
	for button in ring:
		if button.name == first_name:
			first = button
	first.grab_focus(hidden)
	pane.tree_exited.connect(_give_focus_back.bind(viewport, holders, hidden), CONNECT_ONE_SHOT)
	return ring


## A key on a fenced choice ([method fence_keys]): Up, Down, Page Up, Page
## Down, Home or End scroll the list shown (the Hall's lines or the
## Fallen), the keys staying where they are. Nothing while no list is shown.
func _scroll_by_keys(event: InputEvent) -> void:
	if not is_instance_valid(_scroll) or not _scroll.is_inside_tree() or not event.is_pressed():
		return
	var bar := _scroll.get_v_scroll_bar()
	var line := 40.0
	if _rows != null and _rows.get_child_count() > 0:
		line = maxf((_rows.get_child(0) as Control).size.y + float(_rows.get_theme_constant("separation")), 8.0)
	var page := maxf(bar.page - line, line)
	var to := float(_scroll.scroll_vertical)
	if event.is_action_pressed("ui_up", true):
		to -= line
	elif event.is_action_pressed("ui_down", true):
		to += line
	elif event.is_action_pressed("ui_page_up", true):
		to -= page
	elif event.is_action_pressed("ui_page_down", true):
		to += page
	elif event.is_action_pressed("ui_home"):
		to = 0.0
	elif event.is_action_pressed("ui_end"):
		to = bar.max_value
	else:
		return
	_scroll.scroll_vertical = int(clampf(to, 0.0, maxf(bar.max_value - bar.page, 0.0)))
	get_viewport().set_input_as_handled()


## The pane gone: the focus back to the first of [param holders] still on
## the screen, unless something has taken it since.
static func _give_focus_back(viewport: Viewport, holders: Array[WeakRef], hidden: bool) -> void:
	if not is_instance_valid(viewport) or viewport.gui_get_focus_owner() != null:
		return
	for was in holders:
		var control := was.get_ref() as Control
		if control != null and control.is_inside_tree() and control.is_visible_in_tree() \
				and control.focus_mode != Control.FOCUS_NONE:
			control.grab_focus(hidden)
			return


## The lines shown, for tests: each line's cells' words (the face's "").
func lines() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	if _rows == null:
		return out
	for holder in _rows.get_children():
		var words := PackedStringArray()
		for cell in (holder as Control).get_child(0).get_children():
			words.append((cell as Label).text if cell is Label else "")
		out.append(words)
	return out


## The place (1 the first) of the lit line, 0 for none.
func lit_place() -> int:
	return _lit_row.get_index() + 1 if is_instance_valid(_lit_row) else 0


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		for choice in choices:
			if String(choice[0]) == "done":
				chosen.emit("done")
				return
	elif VisitPane.letter_choice(self, _choices, event):
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	VisitPane.drop_letter(_choices, event)
