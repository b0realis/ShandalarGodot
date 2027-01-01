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
## THE LIST WITHOUT A STALL (bug campaign of 2026-12-02, A1): a list of more
## names than the base game has ([constant CardTradePane.ROWS_AT_ONCE]: any
## card of one's choice with card packs, about 3,700; a big bag's copies)
## refilled every row in one frame at each pause in the typing and at
## Escape — up to 60 ms on the desk. Now it fills as the traders' list does
## ([CardTradePane], 0.60.15): the names at once (sorted once, as the list
## opens); a row whose name stays where it was kept; the card chosen and
## the rows in sight set at once, the rest [constant
## CardTradePane.ROWS_PER_FRAME] a frame from the top ([method _process]),
## the rows in sight again each frame (a wheel turned meanwhile); the rows
## of a longer list left over let go [constant
## CardTradePane.ROWS_DROPPED_PER_FRAME] a frame — at once when the scroll
## would show them or a key comes to the list first ([method
## _drop_left_over]). Every row of the list is there from the first frame,
## and a row the pointer, a key or the pad reaches is set that moment, so
## a key pressed before the fill is done reaches a row of this list, with
## its own name. A list of the base game's size fills at once, as before.
##
## THE TRADERS' FILTERS AND ORDERS (GitHub issue #61, 2027-01-01: a player
## with a full bag had the Mindstealer's duplicate to choose out of hundreds
## of names, by name alone): a pick from more cards than the list shows at
## once ([constant TOOLS_FROM]) has the traders' color and type chips
## ([constant CardTradePane.COLOR_CHIPS], [constant CardTradePane.TYPE_CHIPS])
## and their sort, in the order kept for the session ([member
## CardTradePane.sort_by]: one order for the traders and this list). Where
## the cards are the hero's own ([member decks]) a row more: In a deck, and
## one chip for each deck when cards of more than one are listed. One chip
## of a row at a time, pressed again none.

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
## A pick of more names than this — about what the list shows without
## scrolling — has the chips and the sort.
const TOOLS_FROM := 24
const SORT_TIP := "the order the cards are listed in; a right-click goes one back"
const IN_A_DECK := "In a deck"
const IN_A_DECK_TIP := "only cards at least one of your decks holds"
const ONE_DECK := "Deck%d"
const ONE_DECK_TIP := "only the cards of %s"
## Every deck's bit ([member deck_filter]).
const ANY_DECK := 7
## The hero's decks each card listed is in, `name -> [0, 2]` ([method
## decks_of]); empty where the cards are not the hero's own. And the decks'
## names, for the chips' tooltips.
var decks := {}
var deck_names: Array = []
## The chips pressed: the 1997 color and type bits, the decks' bits; 0 all.
var color_filter := 0
var type_filter := 0
var deck_filter := 0
## `{name, facts}` of every card listed ([method CardTradePane.in_order]),
## made once for the [member cards] they were made of; empty without the tools.
var _facts_rows: Array[Dictionary] = []
var _sort: Button
## Whether the mouse pressed the sort: the keys then go back to the list.
var _sort_clicked := false
var _chips: Array[Array] = []
var _names: Array[String] = []
var _list: ItemList
var _large: CardPreview
var _choose: Button
var _search: LineEdit
## The pause in the typing ([constant CardTradePane.TYPING_PAUSE]).
var _typing: Timer
## Every name of [member cards] sorted, made once for the [member cards]
## they were made of ([method _fill]); the name box looks for each as the
## traders' does ([method CardTradePane.name_holds]: accents folded, each
## name's key made once).
var _sorted: Array[String] = []
var _sorted_of: Dictionary = {}
## The rows of [member _names] set from the top so far (a long list's rest
## follow a slice a frame, [method _fill_rows]); and whether the list is
## filled at once ([constant CardTradePane.ROWS_AT_ONCE]).
var _filled := 0
var _at_once := true


## The counts of [param names], a card each: `{name: count}`.
static func counted(names: Array) -> Dictionary:
	var out := {}
	for card_name in names:
		out[String(card_name)] = int(out.get(String(card_name), 0)) + 1
	return out


## The decks each of [param player]'s cards is in, `name -> [0, 2]`.
static func decks_of(player: AdventurePlayer) -> Dictionary:
	var out := {}
	for entry: Dictionary in player.cards:
		var card_name := String(entry.get("card", ""))
		for deck: Variant in entry.get("decks", []):
			var held: Array = out.get_or_add(card_name, [])
			if not int(deck) in held:
				held.append(int(deck))
	return out


## The cards listed are [param player]'s own: the decks' chips with them.
func own_cards(player: AdventurePlayer) -> void:
	decks = decks_of(player)
	deck_names = player.deck_names


func _ready() -> void:
	name = "CardList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", PaneStyle.glass())
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 14)
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(across)
	_large = CardPreview.new()
	_large.name = "Large"
	_large.docked = true
	_large.mouse_filter = Control.MOUSE_FILTER_STOP
	_large.visible = false
	_large.gui_input.connect(func(input: InputEvent) -> void:
		if PaneStyle.right_click(input) and _large._shown != null:
			card_read.emit(_large._shown.data.card_name))
	across.add_child(CardView.new(self, _large, LARGE))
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
	var tools := picking and cards.size() > TOOLS_FROM
	if tools:
		column.add_child(_chip_row("Colors", CardTradePane.COLOR_CHIPS, &"color_filter"))
		column.add_child(_chip_row("Types", CardTradePane.TYPE_CHIPS, &"type_filter"))
		var in_decks := _deck_chips()
		if not in_decks.is_empty():
			column.add_child(_chip_row("Decks", in_decks, &"deck_filter"))
	var search_row := HBoxContainer.new()
	search_row.name = "SearchRow"
	search_row.add_theme_constant_override("separation", 6)
	search_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
		_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		search_row.add_child(_search)
	if tools:
		_build_sort()
		search_row.add_child(_sort)
	if search_row.get_child_count() > 0:
		column.add_child(search_row)
	else:
		search_row.free()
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
	_list.item_selected.connect(func(index: int) -> void:
		if index >= _names.size():
			# A row left over from a longer list (never met: a key or a
			# click lets them go first): no choice, the card chosen kept.
			_drop_left_over()
			_reselect()
			return
		_set_row(index)
		choose(_names[index]))
	_list.item_activated.connect(func(index: int) -> void:
		if index >= _names.size():
			return
		_set_row(index)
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


# ------------------------------------------------- the chips and the sort --

## The decks' chips: In a deck, and each deck with a card listed when more
## than one has; none when no card listed is in a deck.
func _deck_chips() -> Array[Array]:
	var bits := 0
	for card_name: Variant in cards:
		bits |= _deck_bits(String(card_name))
	var out: Array[Array] = []
	if bits == 0:
		return out
	out.append([IN_A_DECK, ANY_DECK, IN_A_DECK_TIP])
	var each: Array[Array] = []
	for i in 3:
		if bits & (1 << i) != 0:
			var called := String(deck_names[i]) if i < deck_names.size() else ""
			each.append([ONE_DECK % (i + 1), 1 << i, ONE_DECK_TIP % (called if called != "" else ONE_DECK % (i + 1))])
	if each.size() > 1:
		out.append_array(each)
	return out


func _deck_bits(card_name: String) -> int:
	var bits := 0
	for deck: Variant in decks.get(card_name, []):
		bits |= 1 << clampi(int(deck), 0, 2)
	return bits


## A row of chips, `[words, bits, tooltip]` each, that set the filter
## [param filter] of this pane: one at a time, pressed again none.
func _chip_row(row_name: String, chips: Array[Array], filter: StringName) -> Control:
	var row := HFlowContainer.new()
	row.name = row_name
	row.add_theme_constant_override("h_separation", 6)
	row.add_theme_constant_override("v_separation", 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for chip in chips:
		var button := PaneStyle.button(String(chip[0]), "Chip_" + String(chip[0]).replace(" ", ""), k, 15)
		button.toggle_mode = true
		button.tooltip_text = String(chip[2]) if chip.size() > 2 else ""
		button.toggled.connect(func(pressed: bool) -> void:
			set(filter, int(chip[1]) if pressed else 0)
			_sync_chips()
			_from_the_top())
		_chips.append([button, filter, int(chip[1])])
		row.add_child(button)
	return row


func _sync_chips() -> void:
	for entry in _chips:
		(entry[0] as Button).set_pressed_no_signal(int(get(entry[1])) == int(entry[2]))


## The traders' sort: a click the next order, a right click the one before.
func _build_sort() -> void:
	_sort = PaneStyle.button("", "ListSort", k, 15)
	_sort.focus_mode = Control.FOCUS_ALL
	_sort.tooltip_text = SORT_TIP
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = PaneStyle.GOLD
	ring.set_border_width_all(1)
	ring.set_corner_radius_all(6)
	_sort.add_theme_stylebox_override("focus", ring)
	# As wide as its longest words: nothing beside it moves.
	var widest := 0.0
	for words in CardTradePane.SORT_WORDS:
		_sort.text = CardTradePane.SORT_LINE % words
		widest = maxf(widest, _sort.get_combined_minimum_size().x)
	_sort.custom_minimum_size.x = ceilf(widest)
	_sort.text = CardTradePane.SORT_LINE % CardTradePane.SORT_WORDS[CardTradePane.sort_by]
	_sort.pressed.connect(func() -> void:
		step_sort(1)
		if _sort_clicked:
			_sort_clicked = false
			_list.grab_focus())
	_sort.gui_input.connect(func(input: InputEvent) -> void:
		var click := input as InputEventMouseButton
		if input is InputEventKey:
			_sort_clicked = false
		elif click != null and click.pressed and click.button_index == MOUSE_BUTTON_RIGHT:
			_sort.accept_event()
			step_sort(-1)
			_list.grab_focus()
		elif click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
			_sort_clicked = true)


## The order [param step] on from the one chosen, kept for the session.
func step_sort(step: int) -> void:
	CardTradePane.remember_sort(posmod(CardTradePane.sort_by + step, CardTradePane.SORT_WORDS.size()))
	_sort.text = CardTradePane.SORT_LINE % CardTradePane.SORT_WORDS[CardTradePane.sort_by]
	_from_the_top()


## The list filled again; with no card chosen, seen from its top.
func _from_the_top() -> void:
	if chosen == "":
		_list.get_v_scroll_bar().value = 0
	_fill()


## Every card listed in the order chosen, by the chips: names, before the
## name box.
func _by_the_tools() -> Array[String]:
	if not is_same(_sorted_of, cards) or _facts_rows.size() != cards.size():
		var kept := CardValue.kept_facts()
		# A new array: the orders are kept by it ([method CardTradePane.in_order]).
		_facts_rows = []
		_sorted_of = cards
		for card_name: Variant in cards:
			var facts: Dictionary = kept.get(card_name, {})
			if facts.is_empty() and CardRegistry.has_card(String(card_name)):
				facts = CardValue.facts(CardRegistry.get_card(String(card_name)))
			_facts_rows.append({"name": String(card_name), "facts": facts})
	var out: Array[String] = []
	for row in CardTradePane.in_order(_facts_rows, CardTradePane.sort_by):
		var facts: Dictionary = row["facts"]
		if color_filter != 0 and int(facts.get("color", CardValue.COLORLESS)) & color_filter == 0:
			continue
		if type_filter != 0 and int(facts.get("type", 0)) & type_filter == 0:
			continue
		if deck_filter != 0 and _deck_bits(String(row["name"])) & deck_filter == 0:
			continue
		out.append(String(row["name"]))
	return out


## The list as the name box (and the chips and the sort) stand: every card,
## or those whose name holds what is typed; the card chosen kept chosen while it is listed. The names
## at once, the rows of a long list a slice a frame ([method _fill_rows]).
func _fill() -> void:
	if _typing != null:
		_typing.stop()
	var look := CardTradePane.look_key(_search.text) if _search != null else ""
	if _sort != null:
		_sorted.assign(_by_the_tools())
	elif not is_same(_sorted_of, cards) or _sorted.size() != cards.size():
		_sorted.clear()
		for card_name in cards:
			_sorted.append(String(card_name))
		_sorted.assign(CardTradePane.by_name(_sorted))
		_sorted_of = cards
	_names.clear()
	for card_name in _sorted:
		if CardTradePane.name_holds(card_name, look):
			_names.append(card_name)
	var at := _names.find(chosen) if chosen != "" else -1
	if chosen != "" and at < 0:
		choose("")
	else:
		# The card chosen is selected again as its row is set ([method _set_row]).
		_list.deselect_all()
	_filled = 0
	_at_once = cards.size() <= CardTradePane.ROWS_AT_ONCE
	if _at_once:
		_fill_rows(_names.size())
	else:
		_fill_sight(at)
		_fill_rows(CardTradePane.ROWS_PER_FRAME)
	if not _names.is_empty() and chosen == "":
		show_large(_names[0])


## The next [param count] rows of [member _names] into the list from the
## top ([method _set_row]); the list done, the rows past it go (a long
## list's [constant CardTradePane.ROWS_DROPPED_PER_FRAME] a frame). Work
## left, the next slice comes next frame ([method _process]).
func _fill_rows(count: int) -> void:
	var stop := mini(_filled + count, _names.size())
	for index in range(_filled, stop):
		_set_row(index)
	_filled = stop
	if _filled >= _names.size() and _list.item_count > _names.size():
		_list.item_count = _names.size() if _at_once or count >= _list.item_count \
			else maxi(_names.size(), _list.item_count - CardTradePane.ROWS_DROPPED_PER_FRAME)
	set_process(_filled < _names.size() or _list.item_count > _names.size())


## Row [param index] of the list as [member _names] has it: its name (with
## its count) set when it differs, or added; the card chosen selected (not
## for the pointer only passing over it, [param selects] off).
func _set_row(index: int, selects := true) -> void:
	var card_name := _names[index]
	var count := int(cards.get(card_name, 1))
	var text := "%d %s" % [count, card_name] if count > 1 or not picking else card_name
	if index >= _list.item_count:
		_list.add_item(text)
	elif _list.get_item_text(index) != text:
		_list.set_item_text(index, text)
	if selects and card_name == chosen and not _list.is_selected(index):
		_list.select(index)
		_list.ensure_current_is_visible()


## A LONG LIST'S ROWS IN SIGHT FIRST ([method CardTradePane._fill_sight]):
## where the list will show — the card chosen [param at] and the rows round
## it (the list scrolls to it), or the rows the scroll shows now, at the
## list's end when the list grows shorter than that (the rows left over go
## at once, and the scroll comes back to the end, as it did). A list grown
## longer has all its rows at once, empty until set: the scroll is the
## whole list's, and a key reaches only rows of this list. Each frame of
## the fill again ([method _process]), for a scroll turned meanwhile.
func _fill_sight(at := -1) -> void:
	var count := _names.size()
	var top := -1
	var bottom := -1
	if _list.item_count > 0:
		# Inside the well's margin a position finds no row reliably: 20 points in.
		top = _list.get_item_at_position(Vector2(20, 2))
		bottom = _list.get_item_at_position(_list.size - Vector2(20, 2))
	var seen := clampi(bottom - top + 1, 2, CardTradePane.ROWS_PER_FRAME) if top >= 0 and bottom >= top else 0
	if seen > 0 and top + seen > count and _list.item_count > count:
		_list.item_count = count
	if _list.item_count < count:
		_list.item_count = count
	if at >= 0:
		_set_row(at)
	if seen == 0:
		return
	var from := top
	if at >= 0:
		from = at - seen
	elif top + seen > count:
		from = count - seen
	var to := mini(from + seen * (2 if at >= 0 else 1), count)
	for index in range(maxi(from, 0), to):
		_set_row(index)


func _process(_delta: float) -> void:
	if _list == null or _at_once:
		set_process(false)
		return
	_fill_sight()
	_fill_rows(CardTradePane.ROWS_PER_FRAME)


## Every row of the list set now, and no row left over (a test, or a caller
## that reads the rows).
func fill_now() -> void:
	if _list != null:
		_fill_rows(_list.item_count + _names.size())


## THE ROWS LEFT OVER from a longer list let go now: a key (or a pad's
## button, or the pad's walk) came to the list before their slices did, and
## moves only among this list's rows.
func _drop_left_over() -> void:
	if _list != null and _list.item_count > _names.size():
		_list.item_count = _names.size()
		set_process(_filled < _names.size())


## The card chosen selected again (none: nothing selected).
func _reselect() -> void:
	var at := _names.find(chosen) if chosen != "" else -1
	if at >= 0:
		_set_row(at)
		_list.select(at)
	else:
		_list.deselect_all()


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
	if input.is_pressed() and _list.item_count > _names.size() and (input is InputEventKey \
			or input is InputEventJoypadButton or input is InputEventJoypadMotion or input is InputEventAction):
		# A key before the rows left over are gone (met before the list
		# moves): they go now ([method _drop_left_over]).
		_drop_left_over()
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
	# A row not set yet is set as the pointer comes to it.
	_set_row(index, false)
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
	if PaneStyle.types_a_name(input) and (held == null or held == _list or held == _sort):
		# The box takes this very key ([method Viewport.gui_get_focus_owner]
		# is asked again for the event's way on).
		_search.grab_focus()
		_search.caret_column = _search.text.length()


## THE D-PAD ON THE LIST (the pad layer on, [method
## PadControls._walk_list]): a row that way, true when it moved.
func pad_walk(dir: Vector2, layer: Node) -> bool:
	_drop_left_over()
	return PaneStyle.pad_walk_list(_list, dir, layer)


## X's choice here ([method WorldScreen._pad_confirm]): Choose once a card
## is chosen; else, to pick, the list — the pointer put on its row first,
## then that row chosen — never Never mind; looking only, Done (null: the
## world's own first choice).
func pad_first(layer: Node) -> Control:
	if _choose != null and not _choose.disabled:
		return _choose
	_drop_left_over()
	if not picking or _list.item_count == 0:
		return null
	if layer != null and layer.call("is_on", _list):
		return _list
	return PaneStyle.row_mark(_list, PaneStyle.key_row(_list))
