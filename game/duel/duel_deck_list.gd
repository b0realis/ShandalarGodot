class_name DuelDeckList
extends DuelMiniHelp
## THE PLAYER'S OWN DECK, READ AT THE TABLE `[QoL]` (GitHub issue #59,
## 2027-01-01: *"maybe we should have a button to see the content of the
## deck in a match"*; the owner: *"you should be able to see your complete
## deck before the battle!"*). Opened by `Your deck` in the opening window
## ([method OpeningWindow.offer_deck]) and by the right click on your own
## library ([constant DuelScreen.YOUR_DECK]).
##
## IT SHOWS THE LIST THE DUEL STARTED WITH ([member DuelConfig.decks]),
## creatures, other spells and lands, each by name — never the library:
## neither its order nor what is left of it, which only the cards played
## and drawn say. The opponent's deck is not shown, as the computer is not
## shown the player's.
##
## The panel is the mini help's ([DuelMiniHelp]): over the table, which
## waits while it is up, closed by Close, Escape, the pad's B, a click
## outside it or the menu key. Here the list holds the keys: the arrows
## and the D-pad walk it, and the card they are on, or under the pointer,
## stands large beside it — above it on the upright table.

## Over the opening window and the hand in it: their depths add up (a LAN
## table's to 496), where the mini help's own ([constant Z]) is the duel's.
const DECK_Z := 600
const LIST_WIDTH := 290.0
const FACE_SCALE := 0.9
const FACE_LEAST := 0.5
const SUBTITLE := "%d cards, as the duel began. What is left of it is not shown."
const KINDS: Array[String] = ["Creatures", "Other spells", "Lands"]

var _cards: Array = []
var _printings: Dictionary = {}
var _box: BoxContainer = null
var _face_room: Control = null
var _face: CardPreview = null
var _list: ItemList = null
## The card shown large, "" for none.
var _shown := ""


func _init() -> void:
	super()
	name = "DeckList"
	z_index = DECK_Z


## The list of [param cards] (names) as [param deck_title], over [param host].
func open_deck(host: Control, deck_title: String, cards: Array, printings: Dictionary = {}) -> void:
	_cards = cards
	_printings = printings
	open_on(host, "deck", {"title": deck_title, "text": SUBTITLE % cards.size(), "page": ""},
		host.size * 0.5)
	_walk_to(0, 1)
	_list.grab_focus()


## What the list says, in its order: `{"heading": words}` or `{"name": card,
## "count": copies}`. A name the game does not know is listed with the spells.
static func rows(cards: Array) -> Array[Dictionary]:
	var counts: Array[Dictionary] = [{}, {}, {}]
	for entry: Variant in cards:
		var card_name := String(entry)
		var data := CardRegistry.get_card(card_name) if CardRegistry.has_card(card_name) else null
		var kind := 1
		if data != null:
			kind = 2 if data.is_land() else (0 if data.is_creature() else 1)
		counts[kind][card_name] = int(counts[kind].get(card_name, 0)) + 1
	var out: Array[Dictionary] = []
	for kind in KINDS.size():
		var names: Array = counts[kind].keys()
		if names.is_empty():
			continue
		names.sort()
		var total := 0
		for card_name: String in names:
			total += int(counts[kind][card_name])
		out.append({"heading": "%s (%d)" % [KINDS[kind], total]})
		for card_name: String in names:
			out.append({"name": card_name, "count": int(counts[kind][card_name])})
	return out


func _build() -> void:
	_scale = maxf(_window_scale(), DuelScreenOptions.ui_scale())
	_panel = PanelContainer.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.add_theme_stylebox_override("panel",
		OriginalDialog.panel_style("panel_dark_stone", PAD * _scale))
	_panel.gui_input.connect(_on_panel_input)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(8 * _scale))
	_panel.add_child(column)
	_title = OriginalDialog.wrapped(String(entry.get("title", "")), roundi(TITLE_SIZE * _scale), true)
	column.add_child(_title)
	_body = OriginalDialog.wrapped(String(entry.get("text", "")), roundi(MORE_SIZE * _scale))
	_body.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	column.add_child(_body)
	_box = BoxContainer.new()
	_box.add_theme_constant_override("separation", roundi(PAD * _scale))
	column.add_child(_box)
	_face_room = Control.new()
	_face_room.name = "FaceRoom"
	_face_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face_room.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_box.add_child(_face_room)
	_face = CardPreview.new()
	_face.docked = true
	_face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_face.visible = false
	_face_room.add_child(_face)
	_list = ItemList.new()
	_list.name = "Cards"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_stylebox_override("panel", OriginalDialog.panel_style("panel_dark_stone", 4.0))
	_list.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_list.add_theme_color_override("font_selected_color", OriginalDialog.CHOICE_LIT)
	_list.add_theme_font_size_override("font_size", roundi(BODY_SIZE * _scale))
	for row in rows(_cards):
		if row.has("heading"):
			var at := _list.add_item(String(row["heading"]), null, false)
			_list.set_item_custom_fg_color(at, OriginalDialog.HIGHLIGHT)
		else:
			var at := _list.add_item("%d  %s" % [int(row["count"]), String(row["name"])])
			_list.set_item_metadata(at, String(row["name"]))
			_list.set_item_tooltip_enabled(at, false)
	_list.gui_input.connect(_on_list_input)
	_list.mouse_exited.connect(_show_picked)
	_list.item_selected.connect(_show_picked.unbind(1))
	_box.add_child(_list)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	column.add_child(foot)
	_close = OriginalDialog.button(CLOSE, BUTTON_SIZE * _scale)
	_close.name = "Close"
	_close.add_theme_font_size_override("font_size", roundi(14 * _scale))
	_close.pressed.connect(dismiss)
	foot.add_child(_close)
	# THE RING IS THE LIST AND CLOSE, and nothing of the table under them.
	for pair: Array in [[_list, _close], [_close, _list]]:
		var here: Control = pair[0]
		var there: Control = pair[1]
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			here.set_focus_neighbor(side, here.get_path_to(there))
		here.focus_next = here.get_path_to(there)
		here.focus_previous = here.get_path_to(there)


## Where a controller's pointer starts ([PadFocus]).
func pad_first(_layer: Node) -> Control:
	return _list


## In the middle of the screen, the card beside the list, or above it where
## the screen is taller than it is wide.
func _fit() -> void:
	if _panel == null or not is_inside_tree():
		return
	var room := size
	var tall := room.y > room.x
	_box.vertical = tall
	var most := Vector2(room.x - 2 * SCREEN_MARGIN, room.y * (0.92 if tall else 0.86))
	var chrome := (TITLE_SIZE + MORE_SIZE) * _scale * 1.5 + BUTTON_SIZE.y * _scale \
		+ 2 * PAD * _scale + 3 * 8 * _scale
	var face_scale := FACE_SCALE
	if tall:
		face_scale = clampf((most.y - chrome) * 0.5 / CardPreview.SIZE.y, FACE_LEAST, FACE_SCALE)
	else:
		face_scale = clampf((most.y - chrome) / CardPreview.SIZE.y, FACE_LEAST, FACE_SCALE)
	_face.scale = Vector2.ONE * face_scale
	var face_size := CardPreview.SIZE * face_scale
	_face_room.custom_minimum_size = face_size
	var width := minf(most.x, (maxf(face_size.x, LIST_WIDTH * _scale) if tall
		else face_size.x + PAD * _scale + LIST_WIDTH * _scale) + 2 * PAD * _scale)
	var inner := maxf(1.0, width - 2 * PAD * _scale)
	for line: Label in [_title, _body]:
		line.size = Vector2(inner, 0)
		line.update_minimum_size()
	_list.custom_minimum_size = Vector2(0, maxf(most.y - chrome - face_size.y - PAD * _scale, 120.0) if tall
		else face_size.y)
	_panel.custom_minimum_size = Vector2(width, 0)
	_panel.reset_size()
	_panel.size = Vector2(width, _panel.get_combined_minimum_size().y)
	_panel.position = ((room - _panel.size) * 0.5).round().max(Vector2.ONE * SCREEN_MARGIN)


func shown_text() -> String:
	if _list == null:
		return ""
	var lines := PackedStringArray([_title.text, _body.text])
	for i in _list.item_count:
		lines.append(_list.get_item_text(i))
	return "\n".join(lines)


## The card shown large, "" for none (tests read this).
func shown_card() -> String:
	return _shown


## The first card at or after row [param from], in steps of [param step].
func _walk_to(from: int, step: int) -> void:
	var at := from
	while at >= 0 and at < _list.item_count:
		if _list.is_item_selectable(at):
			_list.select(at)
			_list.ensure_current_is_visible()
			_show_picked()
			return
		at += step


func _on_list_input(event: InputEvent) -> void:
	# The menu key again closes the list, as anywhere on the panel.
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_list.accept_event()
		dismiss()
		return
	if event is InputEventMouseMotion:
		var row := _list.get_item_at_position((event as InputEventMouseMotion).position, true)
		if row >= 0 and _list.is_item_selectable(row):
			_show(String(_list.get_item_metadata(row)))
		else:
			_show_picked()


## The card of the row chosen, at rest.
func _show_picked() -> void:
	if _list == null or _list.get_selected_items().is_empty():
		return
	_show(String(_list.get_item_metadata(_list.get_selected_items()[0])))


func _show(card_name: String) -> void:
	if card_name == _shown or not CardRegistry.has_card(card_name):
		return
	_shown = card_name
	_face.visible = true
	_face.show_card(CardInstance.new(CardRegistry.get_card(card_name), -1, 0),
		String(_printings.get(card_name, "")))
