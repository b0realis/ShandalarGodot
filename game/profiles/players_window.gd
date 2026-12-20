class_name PlayersWindow
extends Control
## [QoL] THE PLAYERS WINDOW (the owner, 2026-12-18: "players can freely
## enter their names, delete players, add other players … And here we will
## also display statistics of each player profile"), opened by the title's
## [ProfileStrip]. A veil over the screen and the shell's stone panel:
##  - the players, each a row — emblem, name, "Player record: W/L/D (P%)"
##    (1997's words) — and the guest's row, "Play as Guest", whose duels are
##    not counted; a row chosen is the player playing now;
##  - Add player…, Rename…, Delete… (asks first: the player's counts and
##    list of games go, never a recording), Player record… (the chosen
##    player's page, [ProfileRecordScreen]) and Done (Escape).
## A player just made is offered, once, the older recordings with a seat of
## their name ([method DuelRecordBook.older_duels]).
##
## THE BUG-FIX CAMPAIGN OF 2026-12-18 (fprof): on an upright canvas
## ([method UprightMode.is_upright_canvas]) the window, its questions and
## its popups are no wider than the canvas and their rows a finger tall,
## the actions wrapping to a second row; sideways it is as it was ([method
## _fit], hprof-2). The arrows, a pad's D-pad and Tab stay on the window
## and on its question ([method _fence], hprof-3). The record file is read
## once for all the rows ([method DuelRecordBook.total_of], hprof-9), and a
## record file that did not read is said ([method DuelRecordBook.notice],
## hprof-12).

## Something was chosen, added, renamed or deleted.
signal changed

const TITLE := "Players"
const ABOUT := "Each player keeps a record of their own duels. A guest's duels are not counted."
const GUEST_ROW := "Play as Guest"
const GUEST_NOTE := "not counted"
const DAMAGED := "The players file could not be read. It is set aside, not lost, when the players are next saved."
const WIDTH := 660.0
const LIST_HEIGHT := 330.0
## Sideways, the rows' and the actions' heights.
const ROW_HEIGHT := 40.0
const ACTION_HEIGHT := 38.0
## Upright: finger rows (the title's popups' buttons are as tall), the
## room kept each side of the canvas, and the list's most height.
const UPRIGHT_ROW := 48.0
const UPRIGHT_MARGIN := 12.0
const UPRIGHT_LIST_HEIGHT := 480.0
## The name question's and the popups' widths, sideways.
const QUESTION_WIDTH := 460.0
const POPUP_WIDTH := 470.0

## The row chosen: a player's id, or "" for the guest.
var chosen := ""
var _rows: VBoxContainer
var _scroll: ScrollContainer
var _group := ButtonGroup.new()
var _rename: Button
var _delete: Button
var _record: Button
## Arcane Ink (campaign 2026-12-20, iui): the chosen player's Inkwells, and
## the Deck Builder on their collection, shown when it is offered.
var _inkwells: Button
var _collection: Button
## The collection's Deck Builder, loaded when asked: named, it would compile
## the Deck Builder with the title (hwhole-1).
const COLLECTION_BUILDER := "res://game/deck_builder/collection_builder.gd"
var _done: Button
var _panel: PanelContainer
var _actions: HFlowContainer
## The words that wrap across the panel, fitted with it ([method _fit]).
var _wrapping: Array[Label] = []
var _upright := false


## The window over [param host], in the tree.
static func open(host: Node) -> PlayersWindow:
	var window := PlayersWindow.new()
	host.add_child(window)
	return window


func _ready() -> void:
	name = "PlayersWindow"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 280
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var heading := UiChrome.body_label(TITLE, 24)
	_plain(heading)
	var title_font := GameSkin.font("font_title")
	if title_font != null: heading.add_theme_font_override("font", title_font)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	var about := _words(ABOUT, 15)
	column.add_child(about)
	_wrapping.append(about)
	if PlayerProfiles.damaged():
		var damaged := _words(DAMAGED, 14, UiChrome.ACCENT)
		column.add_child(damaged)
		_wrapping.append(damaged)
	var record_note := DuelRecordBook.notice()
	if record_note != "":
		var note := _words(record_note, 14, UiChrome.ACCENT)
		note.name = "RecordNote"
		column.add_child(note)
		_wrapping.append(note)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDTH - 40.0, 0)
	column.add_child(scroll)
	_scroll = scroll
	_rows = VBoxContainer.new()
	_rows.name = "Players"
	_rows.add_theme_constant_override("separation", 4)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	# The actions in one row sideways; upright they wrap to a second.
	var actions := HFlowContainer.new()
	actions.name = "Actions"
	actions.alignment = FlowContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("h_separation", 8)
	actions.add_theme_constant_override("v_separation", 8)
	column.add_child(actions)
	_actions = actions
	actions.add_child(_action("Add player…", "AddPlayer", ask_add))
	_rename = _action("Rename…", "RenamePlayer", ask_rename)
	actions.add_child(_rename)
	_delete = _action("Delete…", "DeletePlayer", ask_delete)
	actions.add_child(_delete)
	_record = _action("Player record…", "PlayerRecord", open_record)
	actions.add_child(_record)
	_inkwells = _action("Inkwells…", "Inkwells", open_inkwells)
	actions.add_child(_inkwells)
	_collection = _action("Collection…", "Collection", open_collection)
	actions.add_child(_collection)
	_done = _action("Done", "Done", close)
	actions.add_child(_done)
	var panel := UiChrome.panel_around(column, 18.0)
	panel.custom_minimum_size.x = WIDTH
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	_panel = panel
	chosen = PlayerProfiles.active_id()
	_upright = _is_upright()
	_fill()
	_fit()
	resized.connect(_turned)
	_done.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel", false, true): return
	for child in get_children():
		if child is ProfileRecordScreen or child.name == "PlayerName": return
	get_viewport().set_input_as_handled()
	var popup := UiChrome.open_popup(self)
	if popup != null: UiChrome.dismiss_popup(popup)
	else: close()


func close() -> void:
	changed.emit()
	queue_free()


## The rows again: the guest, then every player.
func _fill() -> void:
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_group = ButtonGroup.new()
	_rows.add_child(_row("", "", GUEST_ROW, GUEST_NOTE))
	for player in PlayerProfiles.all():
		# The total alone, from the file read once ([method _fill]'s rows
		# used to read the whole file each: hprof-9).
		var total := DuelRecordBook.total_of(String(player["id"]))
		_rows.add_child(_row(String(player["id"]), String(player["emblem"]), String(player["name"]),
			DuelRecordBook.headline({"total": total})))
	_size_list()
	_show_chosen.call_deferred()
	_dress()


## The list as tall as its rows, up to [constant LIST_HEIGHT] (upright
## [constant UPRIGHT_LIST_HEIGHT]); then it scrolls, the row chosen kept in
## sight.
func _size_list() -> void:
	var rows := PlayerProfiles.count() + 1
	var tall := UPRIGHT_ROW if _upright else ROW_HEIGHT
	_scroll.custom_minimum_size.y = minf(UPRIGHT_LIST_HEIGHT if _upright else LIST_HEIGHT,
		rows * tall + (rows - 1) * 4.0)


func _is_upright() -> bool:
	return is_inside_tree() and UprightMode.is_upright_canvas(get_window())


## The canvas turned (the window was resized): fitted again.
func _turned() -> void:
	var upright := _is_upright()
	if upright == _upright: return
	_upright = upright
	_fit()


## THE WINDOW ON ITS CANVAS (hprof-2): sideways [constant WIDTH] wide, rows
## [constant ROW_HEIGHT] and actions [constant ACTION_HEIGHT] tall, as it
## was made; upright no wider than the canvas and every row a finger tall.
func _fit() -> void:
	var wide := minf(WIDTH, get_viewport_rect().size.x - 2.0 * UPRIGHT_MARGIN) if _upright else WIDTH
	_panel.custom_minimum_size.x = wide
	for label in _wrapping: label.custom_minimum_size.x = wide - 40.0
	_scroll.custom_minimum_size.x = wide - 40.0
	for row in _rows.get_children(): (row as Control).custom_minimum_size.y = UPRIGHT_ROW if _upright else ROW_HEIGHT
	for button in _actions.get_children():
		(button as Control).custom_minimum_size.y = UPRIGHT_ROW if _upright else ACTION_HEIGHT
	_size_list()
	_panel.reset_size()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


## THE RING STAYS ON THE WINDOW (hprof-3): Up and Down walk the rows and go
## on to the actions; Left and Right walk the actions round; Up from an
## action goes back to the row chosen; Tab goes round rows and actions.
## Nothing leads to the title under the veil.
func _fence() -> void:
	var rows: Array[Control] = []
	for row in _rows.get_children():
		if not row.is_queued_for_deletion(): rows.append(row)
	var acts: Array[Control] = []
	for button in _actions.get_children():
		if not (button as Button).disabled and (button as Button).visible: acts.append(button)
	if rows.is_empty() or acts.is_empty(): return
	var picked: Control = rows[0]
	for row in rows:
		if String(row.get_meta(&"player_id", "")) == chosen: picked = row
	for i in rows.size():
		var row := rows[i]
		_lead(row, row, row, rows[i - 1] if i > 0 else row, rows[i + 1] if i + 1 < rows.size() else acts[0])
	for j in acts.size():
		var act := acts[j]
		_lead(act, acts[(j - 1 + acts.size()) % acts.size()], acts[(j + 1) % acts.size()], picked, act)
	_ring(rows + acts)


## [param control]'s neighbors: left, right, up and down.
static func _lead(control: Control, left: Control, right: Control, up: Control, down: Control) -> void:
	control.focus_neighbor_left = control.get_path_to(left)
	control.focus_neighbor_right = control.get_path_to(right)
	control.focus_neighbor_top = control.get_path_to(up)
	control.focus_neighbor_bottom = control.get_path_to(down)


## Tab and Shift+Tab go round [param ring] and nowhere else.
static func _ring(ring: Array[Control]) -> void:
	for k in ring.size():
		ring[k].focus_next = ring[k].get_path_to(ring[(k + 1) % ring.size()])
		ring[k].focus_previous = ring[k].get_path_to(ring[(k - 1 + ring.size()) % ring.size()])


## The row chosen scrolled into sight (once the rows stand).
func _show_chosen() -> void:
	for row in _rows.get_children():
		if not row.is_queued_for_deletion() and String(row.get_meta(&"player_id", "")) == chosen:
			_scroll.ensure_control_visible(row)


func _row(id: String, emblem: String, words: String, note: String) -> Button:
	var row := UiChrome.menu_button("", Vector2(0, UPRIGHT_ROW if _upright else ROW_HEIGHT), 17)
	row.name = "Guest" if id == "" else "Player_" + id
	row.toggle_mode = true
	row.button_group = _group
	row.button_pressed = id == chosen
	UiChrome.gold_when_chosen(row)
	row.set_meta(&"player_id", id)
	row.toggled.connect(func(on: bool) -> void:
		if on: choose(id))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -14
	row.add_child(line)
	line.add_child(ProfileEmblem.make(emblem, 24.0))
	var name_label := _words(words, 18)
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.custom_minimum_size.x = 0
	line.add_child(name_label)
	var note_label := _words(note, 15)
	note_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	note_label.custom_minimum_size.x = 0
	line.add_child(note_label)
	return row


## Choose the player [param id] ("" the guest): the one playing now.
func choose(id: String) -> void:
	chosen = id
	PlayerProfiles.set_active(id)
	# Arcane Ink's starter, once a player: one just made, or one made
	# before the ink the first time they are chosen.
	if id != "": ArcaneInk.grant_starter(id)
	for row in _rows.get_children():
		(row as Button).set_pressed_no_signal(String(row.get_meta(&"player_id", "")) == id)
	_dress()
	changed.emit()


func _dress() -> void:
	var guest := chosen == ""
	_rename.disabled = guest
	_delete.disabled = guest
	_record.disabled = guest
	_inkwells.disabled = guest
	# Asked of the ink, not of the collection's builder: loading it here
	# compiled the whole Deck Builder as the window opened (hink-2).
	_collection.visible = ArcaneInk.offered(chosen)
	_fence()


# -------------------------------------------------------- the questions --

## Add player…: a name and an emblem; the player made plays now.
func ask_add() -> Control:
	return _name_question("Add player", "", "W", "Add", func(text: String, emblem: String) -> String:
		var made := PlayerProfiles.add(text, emblem)
		if made.has("error"): return String(made["error"])
		var id := String(made["profile"]["id"])
		choose(id)
		_fill()
		_offer_older.call_deferred(id)
		return "")


## Rename…: the chosen player's name and emblem.
func ask_rename() -> Control:
	var player := PlayerProfiles.by_id(chosen)
	if player.is_empty(): return null
	var id := chosen
	return _name_question("Rename %s" % String(player["name"]), String(player["name"]), String(player["emblem"]),
		"Rename", func(text: String, emblem: String) -> String:
			var refusal := PlayerProfiles.rename(id, text)
			if refusal != "": return refusal
			PlayerProfiles.set_emblem(id, emblem)
			_fill()
			changed.emit()
			return "")


## Delete…: asks first.
func ask_delete() -> Control:
	var player := PlayerProfiles.by_id(chosen)
	if player.is_empty(): return null
	var id := chosen
	var name_text := String(player["name"])
	return fit_popup(UiChrome.action_popup(self, "Delete %s?" % name_text, delete_words(name_text), [
		{"label": "Cancel", "name": "Cancel", "cancel": true},
		{"label": "Delete", "name": "Delete", "callable": func() -> void:
			PlayerProfiles.delete(id)
			chosen = PlayerProfiles.active_id()
			_fill()
			changed.emit()}], popup_width(self)), self)


## A popup's width over [param host]: [constant POPUP_WIDTH] sideways, no
## wider than the canvas upright.
static func popup_width(host: Control) -> float:
	if not host.is_inside_tree() or not UprightMode.is_upright_canvas(host.get_window()): return POPUP_WIDTH
	return minf(POPUP_WIDTH, host.get_viewport_rect().size.x - 2.0 * UPRIGHT_MARGIN)


## [param veil], a [UiChrome] popup over [param host], with finger buttons
## upright; sideways as it was made.
static func fit_popup(veil: Control, host: Control) -> Control:
	if veil == null or not host.is_inside_tree() or not UprightMode.is_upright_canvas(host.get_window()): return veil
	for button in veil.find_children("*", "Button", true, false):
		(button as Control).custom_minimum_size.y = maxf((button as Control).custom_minimum_size.y, UPRIGHT_ROW)
	return veil


static func delete_words(name_text: String) -> String:
	return "%s's record, list of games, inks and collection are deleted. The recordings in Past Games and the decks are kept. This cannot be undone." % name_text


## Player record…: the chosen player's page.
func open_record() -> ProfileRecordScreen:
	if chosen == "": return null
	_starter_for_chosen()
	return ProfileRecordScreen.open(self, chosen)


## Inkwells…: the chosen player's Arcane Ink over the window ([InkwellsWindow]).
func open_inkwells() -> InkwellsWindow:
	if chosen == "": return null
	_starter_for_chosen()
	return InkwellsWindow.open(self, chosen)


## Collection…: the Deck Builder on the chosen player's collection
## (the collection builder's `open_collection`; Done there is the title).
func open_collection() -> Node:
	if not ArcaneInk.offered(chosen): return null
	_starter_for_chosen()
	return (load(COLLECTION_BUILDER) as GDScript).call("open_collection", chosen)


## THE STARTER AT EVERY DOOR (hink-3): the player already chosen as the
## window opens (the one playing) was never [method choose]n, and saw no
## starter in their Inkwells, collection or page; given once
## ([method ArcaneInk.grant_starter]), with the players switched on.
func _starter_for_chosen() -> void:
	if ArcaneInk.offered(chosen): ArcaneInk.grant_starter(chosen)


## THE OLDER RECORDINGS, offered once to a player just made: those with a
## seat of the player's name, counted "From recordings".
func _offer_older(id: String) -> Control:
	var player := PlayerProfiles.by_id(id)
	if player.is_empty() or not is_inside_tree(): return null
	var found := DuelRecordBook.older_duels(String(player["name"]))
	if found.is_empty():
		DuelRecordBook.mark_older_asked(id)
		return null
	var name_text := String(player["name"])
	return fit_popup(UiChrome.action_popup(self, "Older duels", older_words(found.size(), name_text), [
		{"label": "Not now", "name": "NotNow", "cancel": true, "callable": func() -> void:
			DuelRecordBook.mark_older_asked(id)},
		{"label": "Count them" if found.size() > 1 else "Count it", "name": "CountThem", "callable": func() -> void:
			DuelRecordBook.take_older(id, found)
			_fill()}], popup_width(self)), self)


## "18 older duels as Alice were found. Count them for Alice?"
static func older_words(count: int, name_text: String) -> String:
	if count == 1:
		return "1 older duel as %s was found. Count it for %s?" % [name_text, name_text]
	return "%d older duels as %s were found. Count them for %s?" % [count, name_text, name_text]


## A name and an emblem asked over the window: [param act] takes them and
## says why not ("" when done, and the question closes).
func _name_question(title: String, text: String, emblem: String, verb: String, act: Callable) -> Control:
	# Upright no wider than the canvas, every button a finger tall (hprof-2).
	var upright := _is_upright()
	var wide := minf(QUESTION_WIDTH, get_viewport_rect().size.x - 2.0 * UPRIGHT_MARGIN) if upright else QUESTION_WIDTH
	var lines := minf(400.0, wide - 60.0)
	var tall := UPRIGHT_ROW if upright else 0.0
	var veil := Control.new()
	veil.name = "PlayerName"
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.add_child(dim)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	var heading := UiChrome.body_label(title, 20)
	_plain(heading)
	var title_font := GameSkin.font("font_title")
	if title_font != null: heading.add_theme_font_override("font", title_font)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(heading)
	column.add_child(_words("Name:", 15, UiChrome.INK, lines))
	var field := LineEdit.new()
	field.name = "NameField"
	field.text = text
	field.max_length = PlayerProfiles.NAME_MAX
	field.placeholder_text = "Your name"
	field.custom_minimum_size = Vector2(minf(360.0, wide - 60.0), tall)
	column.add_child(field)
	column.add_child(_words("Emblem:", 15, UiChrome.INK, lines))
	var emblems := HBoxContainer.new()
	emblems.name = "Emblems"
	emblems.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	var picked := [emblem]
	for letter in PlayerProfiles.EMBLEMS:
		var pick := UiChrome.menu_button("", Vector2(46, maxf(40.0, tall)), 15)
		pick.name = "Emblem_" + letter
		pick.toggle_mode = true
		pick.button_group = group
		pick.button_pressed = letter == emblem
		pick.tooltip_text = String(PlayerProfiles.EMBLEM_WORDS[letter]).capitalize()
		UiChrome.gold_when_chosen(pick)
		var mark := ProfileEmblem.make(letter, 26.0)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pick.add_child(mark)
		pick.toggled.connect(func(on: bool) -> void:
			if on: picked[0] = letter)
		emblems.add_child(pick)
	column.add_child(emblems)
	var why := _words("", 14, UiChrome.ACCENT, lines)
	why.name = "Why"
	column.add_child(why)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var go := func() -> void:
		var refusal: String = act.call(field.text, String(picked[0]))
		if refusal == "": veil.queue_free()
		else: why.text = refusal
	var cancel := UiChrome.menu_button("Cancel", Vector2(140, maxf(38.0, tall)))
	cancel.name = "Cancel"
	cancel.pressed.connect(veil.queue_free)
	row.add_child(cancel)
	var confirm := UiChrome.menu_button(verb, Vector2(140, maxf(38.0, tall)))
	confirm.name = "Confirm"
	confirm.pressed.connect(go)
	row.add_child(confirm)
	field.text_submitted.connect(func(_value: String) -> void: go.call())
	field.text_changed.connect(func(_value: String) -> void: why.text = "")
	var panel := UiChrome.panel_around(column, 18.0)
	panel.custom_minimum_size.x = wide
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	veil.add_child(panel)
	veil.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel", false, true): veil.queue_free())
	field.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel", false, true):
			field.accept_event()
			veil.queue_free())
	add_child(veil)
	# The ring stays on the question (hprof-3): the field, the emblems (Left
	# and Right round them), then Cancel and the verb.
	var picks: Array[Control] = []
	for pick in emblems.get_children(): picks.append(pick)
	var mark: Control = picks[maxi(0, PlayerProfiles.EMBLEMS.find(emblem))]
	_lead(field, field, field, field, mark)
	for i in picks.size():
		_lead(picks[i], picks[(i - 1 + picks.size()) % picks.size()], picks[(i + 1) % picks.size()], field, confirm)
	_lead(cancel, confirm, confirm, mark, cancel)
	_lead(confirm, cancel, cancel, mark, confirm)
	var ring: Array[Control] = [field]
	ring.append_array(picks)
	ring.append(cancel)
	ring.append(confirm)
	_ring(ring)
	field.grab_focus()
	field.caret_column = field.text.length()
	return veil


func _action(words: String, button_name: String, act: Callable) -> Button:
	var button := UiChrome.menu_button(words, Vector2(0, ACTION_HEIGHT), 17)
	button.name = button_name
	button.pressed.connect(func() -> void: act.call())
	return button


## Plain lettering in the panel's ink: no seat behind it (no doubled text).
static func _words(text: String, font_size: int, color := UiChrome.INK, width := WIDTH - 40.0) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	var font := GameSkin.font("font_body")
	if font != null: label.add_theme_font_override("font", font)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = width
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _plain(label: Label) -> void:
	label.add_theme_color_override("font_color", UiChrome.INK)
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 0)
	label.add_theme_constant_override("shadow_outline_size", 0)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
