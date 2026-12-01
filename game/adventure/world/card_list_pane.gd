class_name CardListPane
extends PanelContainer
## A LIST OF CARDS IN A PANE — to look through (a creature's deck, shown by
## a wise man or the Guardian's Ghost: 1997's "Opponent library" list) or
## to pick one from (the wise man's copy: "Pick a spell"). The names in two
## columns with their counts, the card under the pointer large beside them,
## a right click reads it full screen ([method WorldScreen.read_card]).
## In the panes' rounded glass ([PaneStyle]).
## [QoL] THE KEYS AND A CONTROLLER (smoothness campaign of 2026-12-01, sa-2
## and sa-3): the list takes the keys as it opens — the arrows walk and
## choose its rows, Enter picks the row chosen —, the pad's D-pad walks it
## row by row ([method pad_walk]) and X looks there first while nothing is
## chosen ([method pad_first]), never at Never mind. A long list (more than
## [constant NAME_BOX_FROM] names: any card of one's choice, 847 of them, or
## a long bag's own) has the traders' name box above it — "type a name",
## the list following a pause in the typing; a letter typed on the list
## goes there, Enter in it chooses the first name left, Escape in it clears
## it first. A pick that is a reward ([member escape_gives_up] off) is not
## given up by Escape: Escape only puts the card chosen back, and Never
## mind is the one way to let it go.

## A card picked (pick mode).
signal picked(card_name: String)
## Done, or Never mind.
signal done
## A card right-clicked, to be read full screen.
signal card_read(card_name: String)

const LARGE := 0.78

## The cards, by name, with how many of each: `{name: count}`.
var cards := {}
## The title, and a line under it.
var title := ""
var subtitle := ""
## Whether a card is to be picked (Choose / Never mind) or only looked at
## (Done).
var picking := false
var k := 1.0
var chosen := ""
## Whether Escape is Never mind (Done) — off for a reward, which Escape
## must not give up unasked.
var escape_gives_up := true
## A list of more names than this has the name box.
const NAME_BOX_FROM := 60
var _names: Array[String] = []
var _list: ItemList
var _large: CardPreview
var _choose: Button
var _search: LineEdit
## The pause in the typing ([constant CardTradePane.TYPING_PAUSE]).
var _typing: Timer


## The counts of [param names], a card each: `{name: count}`.
static func counted(names: Array) -> Dictionary:
	var out := {}
	for card_name in names:
		out[String(card_name)] = int(out.get(String(card_name), 0)) + 1
	return out


func _ready() -> void:
	name = "CardList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PaneStyle.glass())
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 14)
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(across)
	var holder := Control.new()
	holder.custom_minimum_size = CardPreview.SIZE * LARGE
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_large = CardPreview.new()
	_large.name = "Large"
	_large.docked = true
	_large.scale = Vector2(LARGE, LARGE)
	_large.mouse_filter = Control.MOUSE_FILTER_STOP
	_large.visible = false
	_large.gui_input.connect(func(input: InputEvent) -> void:
		if PaneStyle.right_click(input) and _large._shown != null:
			card_read.emit(_large._shown.data.card_name))
	holder.add_child(_large)
	across.add_child(holder)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size = Vector2(560, 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(column)
	var heading := PaneStyle.title(title, 24)
	heading.name = "ListTitle"
	column.add_child(heading)
	if subtitle != "":
		column.add_child(PaneStyle.wrapped(subtitle, 15, 560, PaneStyle.DIM))
	if cards.size() > NAME_BOX_FROM:
		_search = LineEdit.new()
		_search.name = "ListSearch"
		_search.placeholder_text = "type a name"
		_search.custom_minimum_size = Vector2(220, 0)
		_typing = Timer.new()
		_typing.name = "TypingPause"
		_typing.one_shot = true
		_typing.wait_time = CardTradePane.TYPING_PAUSE
		_typing.timeout.connect(_fill)
		add_child(_typing)
		_search.text_changed.connect(func(_text: String) -> void: _typing.start())
		_search.text_submitted.connect(func(_text: String) -> void: _take_first())
		column.add_child(_search)
	_list = ItemList.new()
	_list.name = "ListCards"
	_list.max_columns = 2
	_list.same_column_width = true
	_list.fixed_column_width = 270
	_list.custom_minimum_size = Vector2(560, 300)
	var face := GameSkin.font("font_title")
	if face != null:
		_list.add_theme_font_override("font", face)
	_list.add_theme_font_size_override("font_size", 15)
	_list.add_theme_color_override("font_color", PaneStyle.INK)
	_list.add_theme_color_override("font_hovered_color", PaneStyle.LIT)
	_list.add_theme_color_override("font_selected_color", PaneStyle.LIT)
	_list.add_theme_stylebox_override("panel", PaneStyle.well())
	_list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	PaneStyle.walkable(_list)
	_list.item_selected.connect(func(index: int) -> void: choose(_names[index]))
	_list.item_activated.connect(func(index: int) -> void:
		choose(_names[index])
		if picking:
			pick())
	_list.gui_input.connect(_list_input)
	column.add_child(_list)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(10 * k))
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if picking:
		_choose = PaneStyle.button("Choose", "ListChoose", k)
		_choose.disabled = true
		_choose.pressed.connect(pick)
		buttons.add_child(_choose)
		var never := PaneStyle.button("Never mind", "ListNever", k)
		never.pressed.connect(func() -> void: done.emit())
		buttons.add_child(never)
	else:
		var close := PaneStyle.button("Done", "ListDone", k)
		close.pressed.connect(func() -> void: done.emit())
		buttons.add_child(close)
	column.add_child(buttons)
	_fill()
	# The keys are the list's as it opens.
	PaneStyle.take_keys(_list)


## The list as the name box stands: every card, or those whose name holds
## what is typed; the card chosen kept chosen while it is listed.
func _fill() -> void:
	if _typing != null:
		_typing.stop()
	var look := _search.text.strip_edges().to_lower() if _search != null else ""
	_names.clear()
	for card_name in cards:
		if look == "" or String(card_name).to_lower().contains(look):
			_names.append(String(card_name))
	_names.sort()
	_list.clear()
	for card_name in _names:
		var count := int(cards[card_name])
		_list.add_item("%d %s" % [count, card_name] if count > 1 or not picking else card_name)
	if chosen != "" and not chosen in _names:
		choose("")
	elif chosen != "":
		_list.select(_names.find(chosen))
		_list.ensure_current_is_visible()
	if not _names.is_empty() and chosen == "":
		show_large(_names[0])


## ENTER IN THE NAME BOX: the list follows it at once, the first name left
## is chosen (the one chosen, while it is listed) and the keys are the
## list's again.
func _take_first() -> void:
	_fill()
	if not _names.is_empty() and not chosen in _names:
		choose(_names[0])
		_list.select(0)
	_list.grab_focus()


## The card [param card_name] chosen: shown large; Choose is open. ""
## chooses none.
func choose(card_name: String) -> void:
	chosen = card_name
	if card_name != "":
		show_large(card_name)
	elif _list != null:
		_list.deselect_all()
	if _choose != null:
		_choose.disabled = chosen == ""


## The card chosen is picked.
func pick() -> void:
	if picking and chosen != "" and not _picked:
		# Once: a double click and Enter in one frame, or two clicks before
		# the pane is gone, picked twice — two free cards at the tribute,
		# two copies from the wise man (the review of 2026-11-21).
		_picked = true
		picked.emit(chosen)


## Whether the pick has been given ([method pick] gives it once).
var _picked := false


## Card [param card_name] large beside the list ([method PaneStyle.show_card]:
## not drawn again as the pointer moves over its row).
func show_large(card_name: String) -> void:
	if PaneStyle.show_card(_large, card_name):
		_large.visible = true


## The names listed, in order.
func names() -> Array[String]:
	return _names


func _list_input(input: InputEvent) -> void:
	var motion := input as InputEventMouseMotion
	var click := input as InputEventMouseButton
	var at := Vector2(-1, -1)
	if motion != null:
		at = motion.position
	elif click != null:
		at = click.position
	var index := _list.get_item_at_position(at, true) if at.x >= 0 else -1
	if index < 0 or index >= _names.size():
		return
	if motion != null:
		show_large(_names[index])
	elif PaneStyle.right_click(input):
		card_read.emit(_names[index])
		_list.accept_event()


func _unhandled_input(input: InputEvent) -> void:
	if input.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if escape_gives_up:
			done.emit()
		else:
			# A reward is not given up by Escape: the card chosen put back.
			choose("")


## Met before the controls hear it: a letter typed on the list goes to the
## name box (its own search would only jump to a name's first letter);
## Escape in the box with a name typed clears it and gives the keys back to
## the list, in an empty box it is the list's Escape ([method
## _unhandled_input]).
func _input(input: InputEvent) -> void:
	if _search == null or not is_visible_in_tree() or not VisitPane.on_top(self):
		return
	if _search.has_focus():
		if input.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			var had := _search.text != ""
			_search.text = ""
			_list.grab_focus()
			if had:
				_fill()
			else:
				_unhandled_input(input)
		return
	var held := get_viewport().gui_get_focus_owner()
	if PaneStyle.types_a_name(input) and (held == null or held == _list):
		# The box takes this very key ([method Viewport.gui_get_focus_owner]
		# is asked again for the event's way on).
		_search.grab_focus()
		_search.caret_column = _search.text.length()


## THE D-PAD ON THE LIST (the pad layer on, [method
## WorldScreen._pad_walk]): a row that way, true when it moved.
func pad_walk(dir: Vector2, layer: Node) -> bool:
	return PaneStyle.pad_walk_list(_list, dir, layer)


## X's choice here ([method WorldScreen._pad_confirm]): Choose once a card
## is chosen; else, to pick, the list — the pointer put on its row first,
## then that row chosen — never Never mind; looking only, Done (null: the
## world's own first choice).
func pad_first(layer: Node) -> Control:
	if _choose != null and not _choose.disabled:
		return _choose
	if not picking or _list.item_count == 0:
		return null
	if layer != null and layer.call("is_on", _list):
		return _list
	return PaneStyle.row_mark(_list, PaneStyle.key_row(_list))
