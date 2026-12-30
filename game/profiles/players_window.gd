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
## THE GLYPH IN THE QUESTION (campaign 2026-12-21, femb; the owner: "the
## glyph becomes colored in that mana ... only one should be shown with
## left right arrows"): one glyph at a time this large, between ‹ and ›,
## its name under it and its place ("7 of 100"); before the first, the
## plain mana symbol ([constant NO_GLYPH]). The box round it and the
## arrows' width, sideways and upright (a finger).
const GLYPH_SIDE := 64.0
const GLYPH_BOX := 76.0
const UPRIGHT_GLYPH_BOX := 88.0
const ARROW_WIDTH := 44.0
const UPRIGHT_ARROW_WIDTH := 56.0
## The arrows' letters, with the skin and without (a skinless button keeps
## the theme's own size otherwise).
const ARROW_LETTERS := 40
const NO_GLYPH := "Mana symbol"
const GLYPH_PLACE := "%d of %d"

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
## The dim under the panel; what held the ring as something opened over the
## window, and whether the mouse had given it ([method _ring_home]).
var _veil: ColorRect
var _ring_was: WeakRef = null
var _ring_hidden := false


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
	heading.name = "Heading"
	# The players' look (flook): the heading on the quest scroll.
	ProfileLook.heading(heading)
	column.add_child(heading)
	var about := _words(ABOUT, 15)
	column.add_child(about)
	_wrapping.append(about)
	if PlayerProfiles.damaged():
		var damaged := _words(DAMAGED, 14, ProfileLook.accent())
		column.add_child(damaged)
		_wrapping.append(damaged)
	var record_note := DuelRecordBook.notice()
	if record_note != "":
		var note := _words(record_note, 14, ProfileLook.accent())
		note.name = "RecordNote"
		column.add_child(note)
		_wrapping.append(note)
	column.add_child(ProfileLook.rule())
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# The row the ring is on in sight (bug campaign 2026-12-22): past eight
	# players the arrows walked it out under the list's edge.
	scroll.follow_focus = true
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
	var panel := ProfileLook.panel_around(column, 18.0)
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
	PadFocus.opened(self)
	# The ring comes home when what stands over the window closes (bui-2).
	_veil = dim
	child_entered_tree.connect(_note_ring)
	child_exiting_tree.connect(_ring_home_later)
	set_process(false)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event.is_action_pressed("ui_cancel", false, true): return
	for child in get_children():
		if child is ProfileRecordScreen: return
	get_viewport().set_input_as_handled()
	# Escape and a pad's B close the name question wherever its ring is (bug
	# campaign 2026-12-22): only the name field took them, and on a color, the
	# glyph, Cancel or the verb they did nothing.
	var question := get_node_or_null("PlayerName")
	if question != null:
		question.queue_free()
		return
	var popup := UiChrome.open_popup(self)
	if popup != null: UiChrome.dismiss_popup(popup)
	else: close()


# ------------------------------------------------- before the cards are in --

## THE CARDS STILL LOADING (smoothness campaign 2026-12-22, hink-8): in the
## first seconds after the game starts the card pool is built on its own
## thread, and the starter, the Inkwells, the collection and the record page
## (its gift can be a card) stopped the whole game until it was in. What was
## pressed waits for it as the title's own buttons do ([constant
## MainScreen.WAITING_TEXT]), the last press winning; the starter of a
## player chosen meanwhile is dealt when the cards are in.
const WAITING_TEXT := "Loading cards…"
## The actions that read the cards.
const CARD_ACTIONS := ["PlayerRecord", "Inkwells", "Collection"]
var _waiting: Button = null
var _waiting_words := ""
var _waiting_act := Callable()
## A player was chosen before the cards were in: their starter is owed.
var _starter_owed := false


## [param act] now, or once the cards are in — [param button] saying so.
func _with_cards(button: Button, act: Callable) -> void:
	_let_go()
	if not CardRegistry.is_loading():
		act.call()
		return
	_waiting = button
	_waiting_words = button.text
	_waiting_act = act
	button.text = WAITING_TEXT
	set_process(true)


func _let_go() -> void:
	if is_instance_valid(_waiting): _waiting.text = _waiting_words
	_waiting = null
	_waiting_act = Callable()


func _process(_delta: float) -> void:
	if CardRegistry.is_loading(): return
	set_process(false)
	if _starter_owed: _starter_for_chosen()
	_starter_owed = false
	var act := _waiting_act
	_let_go()
	if act.is_valid(): act.call()


func close() -> void:
	changed.emit()
	queue_free()


## THE RING COMES HOME (bug campaign 2026-12-22, bui-2). The name question,
## a player's page, the Inkwells and the questions each closed with the
## keyboard ring inside them, and nothing took it back: no ring anywhere,
## the arrows, Tab and Enter dead until the mouse was used. As one of them
## opens over the window, what holds the ring on the window is written down
## ([method _note_ring]); when the last of them has gone and the ring is
## nobody's — or is left on a button that greyed meanwhile (Delete…, its
## player deleted) — it goes back there, to Done when that has gone or
## greyed, hidden when the mouse had given it.
func _note_ring(_child: Node) -> void:
	var ring := get_viewport().gui_get_focus_owner()
	if ring == null or _panel == null or not _panel.is_ancestor_of(ring): return
	_ring_was = weakref(ring)
	_ring_hidden = not ring.has_focus(true)


## A page over the window has gone ([method open_record] hid the panel):
## shown again before the ring is given back.
func _ring_home_later(child: Node) -> void:
	if is_queued_for_deletion(): return
	if child is ProfileRecordScreen: _panel.show()
	_ring_home.call_deferred()


func _ring_home() -> void:
	if not is_inside_tree() or is_queued_for_deletion(): return
	for child in get_children():
		if child != _veil and child != _panel and not child.is_queued_for_deletion(): return   # something stands over it still
	var ring := get_viewport().gui_get_focus_owner()
	if ring != null and not (ring is BaseButton and (ring as BaseButton).disabled and _panel.is_ancestor_of(ring)): return
	var home := (_ring_was.get_ref() as Control) if _ring_was != null else null
	if home == null or not home.is_inside_tree() or not home.is_visible_in_tree() \
			or (home is BaseButton and (home as BaseButton).disabled):
		home = _done
	home.grab_focus(_ring_hidden)


## The ring back on what held it before a window opened over a screen
## ([param was]), hidden when the mouse had given it — unless something has
## taken it since or its holder has gone; as the shell's popups give it back
## ([method UiChrome.action_popup]). For the title's Player button.
static func ring_back(viewport: Viewport, was: WeakRef, hidden: bool) -> void:
	if was == null or not is_instance_valid(viewport) or viewport.gui_get_focus_owner() != null: return
	var control := was.get_ref() as Control
	if control == null or not control.is_inside_tree() or not control.is_visible_in_tree() \
			or control.focus_mode == Control.FOCUS_NONE:
		return
	control.grab_focus(hidden)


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
			DuelRecordBook.headline({"total": total}), String(player.get("mark", ""))))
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


## The canvas turned, or an upright one changed its width (the window was
## resized): fitted again. Sideways the window is one width whatever the
## canvas. (Bug campaign 2026-12-22, bui-5: an upright canvas that got
## narrower without turning, 576 to 480 wide, left the window 552 wide.)
func _turned() -> void:
	var upright := _is_upright()
	if upright == _upright and not upright: return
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


func _row(id: String, emblem: String, words: String, note: String, mark := "") -> Button:
	var row := UiChrome.menu_button("", Vector2(0, UPRIGHT_ROW if _upright else ROW_HEIGHT), 17)
	row.name = "Guest" if id == "" else "Player_" + id
	row.toggle_mode = true
	row.button_group = _group
	row.button_pressed = id == chosen
	UiChrome.gold_when_chosen(row)
	row.set_meta(&"player_id", id)
	ProfileLook.dress_row(row)
	row.toggled.connect(func(on: bool) -> void:
		if on: choose(id))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line.offset_left = 12
	line.offset_right = -14
	row.add_child(line)
	var badge := ProfileEmblem.make(emblem, 24.0, mark)
	badge.figure = ProfileLook.figure_ink()
	line.add_child(badge)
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
	# Another player chosen: what the last one's buttons waited for is off.
	_let_go()
	# Arcane Ink's starter, once a player: one just made, or one made
	# before the ink the first time they are chosen — when the cards are in.
	_starter_owed = CardRegistry.is_loading()
	if _starter_owed: set_process(true)
	elif id != "": ArcaneInk.grant_starter(id)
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

## Add player…: a name and an emblem (white, no glyph, to begin with); the
## player made plays now.
func ask_add() -> Control:
	return _name_question("Add player", "", "W", "Add", func(text: String, emblem: String, mark: String) -> String:
		var made := PlayerProfiles.add(text, emblem, mark)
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
	var had := String(player.get("mark", ""))
	var act := func(text: String, emblem: String, mark: String) -> String:
		var refusal := PlayerProfiles.rename(id, text)
		if refusal != "": return refusal
		# A glyph unknown here (a later build's) shows as the mana symbol;
		# left there, it is kept as it is.
		var keep := mark == "" and had != "" and not EmblemArt.has(had)
		PlayerProfiles.set_emblem(id, emblem, PlayerProfiles.KEEP_MARK if keep else mark)
		_fill()
		changed.emit()
		return ""
	return _name_question("Rename %s" % String(player["name"]), String(player["name"]), String(player["emblem"]),
		"Rename", act, had)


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


## [param veil], a [UiChrome] popup over [param host], in the players' look
## ([method ProfileLook.dress_popup]), with finger buttons upright;
## sideways as it was made.
static func fit_popup(veil: Control, host: Control) -> Control:
	ProfileLook.dress_popup(veil)
	if veil == null or not host.is_inside_tree() or not UprightMode.is_upright_canvas(host.get_window()): return veil
	for button in veil.find_children("*", "Button", true, false):
		(button as Control).custom_minimum_size.y = maxf((button as Control).custom_minimum_size.y, UPRIGHT_ROW)
	return veil


static func delete_words(name_text: String) -> String:
	return "%s's record, list of games, inks and collection are deleted. The recordings in Past Games and the decks are kept. This cannot be undone." % name_text


## Player record…: the chosen player's page. The window under it is put
## away meanwhile, as Options puts its rows away under Past Games (bug
## campaign 2026-12-22): the page covers it whole, and the arrows and Tab
## walked off the page onto its players, where Enter chose one unseen.
func open_record() -> ProfileRecordScreen:
	if chosen == "": return null
	_starter_for_chosen()
	var page := ProfileRecordScreen.open(self, chosen)
	_panel.hide()
	return page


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


## A name and an emblem asked over the window: [param act] takes the name,
## the color and the glyph's mark ("" for none) and says why not ("" when
## done, and the question closes). The emblem begins as [param emblem]
## wearing [param mark].
##
## THE EMBLEM (campaign 2026-12-21, femb): the five mana symbols choose the
## color, as before (Left and Right go round them); under them ONE glyph at
## a time ([constant GLYPH_SIDE] large) in that color, between ‹ and ›
## (touch and the pointer), with its name and its place ("7 of 100"). The
## glyph's box takes the ring: Left and Right, a key's or a pad's, turn the
## glyphs and the ring stays. They go round: before the first glyph is the
## plain mana symbol, and after the last comes the mana symbol again.
func _name_question(title: String, text: String, emblem: String, verb: String, act: Callable, mark := "") -> Control:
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
	heading.name = "Heading"
	ProfileLook.heading(heading, minf(280.0, wide - 60.0))
	# No wider than the question (bui-4): "Rename <a long name>" is cut.
	ProfileLook.cap_heading(heading, wide - 36.0)
	column.add_child(heading)
	column.add_child(_words("Name:", 15, ProfileLook.ink(), lines))
	var field := LineEdit.new()
	field.name = "NameField"
	field.text = text
	field.max_length = PlayerProfiles.NAME_MAX
	field.placeholder_text = "Your name"
	field.custom_minimum_size = Vector2(minf(360.0, wide - 60.0), tall)
	ProfileLook.dress_field(field)
	column.add_child(field)
	column.add_child(_words("Emblem:", 15, ProfileLook.ink(), lines))
	var color := emblem if emblem in PlayerProfiles.EMBLEMS else "W"
	var at := [EmblemArt.position_of(mark), color]
	# The glyph, its name and its place, shown again on every turn and color.
	var glyph := ProfileEmblem.make(color, GLYPH_SIDE, EmblemArt.mark_at(int(at[0])))
	glyph.name = "GlyphEmblem"
	var glyph_name := _words("", 15, ProfileLook.ink(), lines)
	glyph_name.name = "GlyphName"
	glyph_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var glyph_place := _words("", 13, ProfileLook.quiet(), lines)
	glyph_place.name = "GlyphCount"
	glyph_place.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph_place.custom_minimum_size.y = 18.0
	var refresh_glyph := func() -> void:
		var shown := EmblemArt.mark_at(int(at[0]))
		glyph.letter = String(at[1])
		glyph.mark = shown
		glyph_name.text = EmblemArt.words_of(shown) if shown != "" else NO_GLYPH
		glyph_place.text = GLYPH_PLACE % [int(at[0]), EmblemArt.COUNT] if shown != "" else ""
	var turn_glyph := func(step: int) -> void:
		at[0] = wrapi(int(at[0]) + step, 0, EmblemArt.COUNT + 1)
		refresh_glyph.call()
	var emblems := HBoxContainer.new()
	emblems.name = "Emblems"
	emblems.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for letter in PlayerProfiles.EMBLEMS:
		var pick := UiChrome.menu_button("", Vector2(46, maxf(40.0, tall)), 15)
		pick.name = "Emblem_" + letter
		pick.toggle_mode = true
		pick.button_group = group
		pick.button_pressed = letter == color
		pick.tooltip_text = String(PlayerProfiles.EMBLEM_WORDS[letter]).capitalize()
		UiChrome.gold_when_chosen(pick)
		ProfileLook.dress_row(pick)
		var symbol := ProfileEmblem.make(letter, 26.0)
		symbol.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pick.add_child(symbol)
		pick.toggled.connect(func(on: bool) -> void:
			if on:
				at[1] = letter
				refresh_glyph.call())
		emblems.add_child(pick)
	column.add_child(emblems)
	var box := UPRIGHT_GLYPH_BOX if upright else GLYPH_BOX
	var arrow := UPRIGHT_ARROW_WIDTH if upright else ARROW_WIDTH
	var browse := HBoxContainer.new()
	browse.name = "Glyphs"
	browse.alignment = BoxContainer.ALIGNMENT_CENTER
	browse.add_theme_constant_override("separation", 10)
	var less := UiChrome.menu_button("‹", Vector2(arrow, box), ARROW_LETTERS)
	less.add_theme_font_size_override("font_size", ARROW_LETTERS)
	less.name = "GlyphLess"
	ProfileLook.dress_button(less)
	less.tooltip_text = "Previous glyph"
	less.focus_mode = Control.FOCUS_NONE
	less.pressed.connect(func() -> void: turn_glyph.call(-1))
	browse.add_child(less)
	var view := UiChrome.menu_button("", Vector2(box, box), 15)
	view.name = "GlyphView"
	ProfileLook.dress_row(view)
	view.tooltip_text = "Left and Right choose the glyph."
	view.set_meta(&"pad_wheel", true)    # the pad's right stick is its wheel ([PadScroll])
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.add_child(glyph)
	view.gui_input.connect(func(event: InputEvent) -> void:
		var step := 0
		if event.is_action_pressed("ui_left", true, true): step = -1
		elif event.is_action_pressed("ui_right", true, true): step = 1
		elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
			var wheel := (event as InputEventMouseButton).button_index
			if wheel == MOUSE_BUTTON_WHEEL_UP: step = -1
			elif wheel == MOUSE_BUTTON_WHEEL_DOWN: step = 1
		if step != 0:
			turn_glyph.call(step)
			view.accept_event())
	browse.add_child(view)
	var more := UiChrome.menu_button("›", Vector2(arrow, box), ARROW_LETTERS)
	more.add_theme_font_size_override("font_size", ARROW_LETTERS)
	more.name = "GlyphMore"
	ProfileLook.dress_button(more)
	more.tooltip_text = "Next glyph"
	more.focus_mode = Control.FOCUS_NONE
	more.pressed.connect(func() -> void: turn_glyph.call(1))
	browse.add_child(more)
	column.add_child(browse)
	column.add_child(glyph_name)
	column.add_child(glyph_place)
	refresh_glyph.call()
	var why := _words("", 14, ProfileLook.accent(), lines)
	why.name = "Why"
	column.add_child(why)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	column.add_child(row)
	var go := func() -> void:
		var refusal: String = act.call(field.text, String(at[1]), EmblemArt.mark_at(int(at[0])))
		if refusal == "": veil.queue_free()
		else: why.text = refusal
	var cancel := ProfileLook.button("Cancel", Vector2(140, maxf(38.0, tall)), 22)
	cancel.name = "Cancel"
	cancel.pressed.connect(veil.queue_free)
	row.add_child(cancel)
	var confirm := ProfileLook.button(verb, Vector2(140, maxf(38.0, tall)), 22)
	confirm.name = "Confirm"
	confirm.pressed.connect(go)
	row.add_child(confirm)
	field.text_submitted.connect(func(_value: String) -> void: go.call())
	field.text_changed.connect(func(_value: String) -> void: why.text = "")
	var panel := ProfileLook.panel_around(column, 18.0)
	panel.custom_minimum_size.x = wide
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	veil.add_child(panel)
	field.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel", false, true):
			field.accept_event()
			veil.queue_free())
	add_child(veil)
	# The ring stays on the question (hprof-3): the field, the colors (Left
	# and Right round them), the glyph (Left and Right turn it), then
	# Cancel and the verb.
	var picks: Array[Control] = []
	for pick in emblems.get_children(): picks.append(pick)
	var picked: Control = picks[maxi(0, PlayerProfiles.EMBLEMS.find(color))]
	_lead(field, field, field, field, picked)
	for i in picks.size():
		_lead(picks[i], picks[(i - 1 + picks.size()) % picks.size()], picks[(i + 1) % picks.size()], field, view)
	_lead(view, view, view, picked, confirm)
	_lead(cancel, confirm, confirm, view, cancel)
	_lead(confirm, cancel, cancel, view, confirm)
	var ring: Array[Control] = [field]
	ring.append_array(picks)
	ring.append(view)
	ring.append(cancel)
	ring.append(confirm)
	_ring(ring)
	field.grab_focus()
	field.caret_column = field.text.length()
	return veil


func _action(words: String, button_name: String, act: Callable) -> Button:
	var button := ProfileLook.button(words, Vector2(0, ACTION_HEIGHT), 17, button_name == "Done")
	button.name = button_name
	if button_name in CARD_ACTIONS: button.pressed.connect(func() -> void: _with_cards(button, act))
	else: button.pressed.connect(func() -> void: act.call())
	return button


## Plain lettering in the panel's ink: no seat behind it (no doubled text);
## [param color] clear: the players' look's ink ([method ProfileLook.ink]).
static func _words(text: String, font_size: int, color := Color(0, 0, 0, 0), width := WIDTH - 40.0) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color if color.a > 0.0 else ProfileLook.ink())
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
