class_name CardTradePane
extends PanelContainer
## THE CARD TRADER (the owner, 2026-10-23: *"Build all trade features"*) —
## 1.3's card browser (`RunCardBrowser`, 00532aeb, on `tradscrn.pic`) and
## its trade (`BuyAnyCardFromTown`, 00530b90), in the world's rounded glass:
## "Which card do you seek?" over every card the trade may give
## ([CardTrade]), by name in two columns, each with the copies the hero
## owns ("Serra Angel-2"; dimmed when the deck in use may hold no more,
## still to be had), chips for the colours and the types (a town's own
## kind of card fixed, as 1997 fixed it) and a name to look for [ours]; the
## card under the pointer shown large; chosen, "I'll trade you 1 Serra
## Angel for 3 white amulets." — "Do you wish to trade?", "Yes, I'll
## trade." / "No Thanks", or "Hmmm... you can't afford this card yet."
## Trades go on until Done. The purse and the five amulets show below.
## Escape closes the trader; in the name box with a name typed, it first
## clears the name and leaves the box, as Escape in a save's name puts the
## old name back first ([SaveSlotsPane]) [QoL].
## THE QUEST'S REWARD ([constant CardTrade.REWARD], part B): the same
## browser over the town's wares, free — "Will you take this card...",
## "Yes" / "No" — with no Done: a card must be taken (1997 looped its
## browser until one was), Escape only puts the card chosen back; taken,
## the pane is done.
## THE LIST WITHOUT A STALL (0.60.15, the owner's ruling of 2026-11-03,
## "Trader search without stutter"): with Packs 2–9 a keystroke emptied and
## refilled the list with up to 3,039 names, then laid them out, in one frame
## of 77–158 ms. Now the name box waits for a short pause in the typing
## ([constant TYPING_PAUSE]) before the list follows it; the list keeps every
## row whose name stays where it was (a narrowed search, a trade made: few or
## none drawn anew), and with card packs it is filled a slice a frame from
## the top ([constant ROWS_PER_FRAME]) — the base game's trader, every row
## at once as before ([constant ROWS_AT_ONCE]). The rows, their order, the
## dimming, the counts, the scroll and the card chosen are as they were; only
## a card chosen far down a list that grows longer is scrolled to a moment
## later, once its slice is filled.
## [QoL] THE KEYS AND A CONTROLLER (smoothness campaign of 2026-12-01, sa-2):
## the list takes the keys as the trader opens — the arrows walk and choose
## its rows, Enter on the card chosen lights the trade's Yes (Enter again
## trades), a letter typed goes to the name box, Enter there chooses the
## first name left; the pad's D-pad walks the rows ([method pad_walk]) and
## X looks at the list, then at Yes, never at the chips ([method
## pad_first]).
## [QoL] THE ORDER OF THE LIST (GitHub issue #28, "Card selection should be
## sorted", the issues round of 2026-12-08): the cards were listed in the
## card registry's order — a plain text sort, "Fire Sprites" before "Fire
## and Brimstone" — with each card pack's cards after the base game's. Now
## by name, case and accents aside ("Æther" among the A's, [method
## by_name]), and a small sort choice beside the name box, "Sort: Name" —
## Name, Mana value, Color (the chips' order, a card of more colours after
## them), Type (the chips' order), Power and Toughness (the creatures, the
## other cards after them), Set (the card's set as the game knows it, the
## Deck Builder's Set order) — ties by name ([method in_order], made once
## for a list and an order). A click, Enter or Space on it (Tab reaches it
## from the name box), or the pad's A, the next order; a right click the
## one before. The order is kept for the session ([member sort_by]), not
## saved. The card chosen stays chosen, and in sight; with none chosen a new
## order opens at its top. The button is no taller than the name box, so
## nothing else on the pane moves.
## [QoL] THE AMULETS TO BE SEEN, AND "AFFORDABLE" (GitHub issue #32, a phone
## player, 2026-12-28: *"Make amulet for card trading screen larger. Also a
## switch to show only those cards that are affordable with current amulets I
## hold"*): the five amulets stand under the pane's title as the panel draws
## them, larger, each with its count — they were one faint line of words
## under the buttons — the colours this trader does not take dimmed; and
## where amulets are what is paid (a town's trade, the Diamond Mine) the
## chip "Affordable" beside the sort lists only the cards the amulets held
## pay for ([member only_affordable], kept for the session as the sort is).
## No such chip for the quest's free reward, nor at the Nomad's Bazaar,
## whose price is thrown for each card as it is chosen.
## [QoL] AS LARGE AS THE SCREEN ALLOWS (the same player, later that day: *"I
## meant to make the whole trading screen window larger overall, thus making
## everything in that screen larger and therefore easier for readability.
## (The filters, the cards, and the selected card view window all within
## that trading screen)"*): the pane was 876 points wide on any screen. Now
## everything in it grows by one factor ([method fit]) until the room the
## world's panel leaves it ([member room]) is full one way, at most
## [constant MOST] times, and what height is left over is the list's. It
## is worked out as the pane opens and when the window changes, never as
## the words in it do: the pane keeps its size while cards are looked at.
## A phone held sideways is wide and low: there the filters stand on fewer
## lines, or the cards in three columns, wherever that lets everything be
## larger ([constant LAYOUTS]).

## Done: back to the town or the lair.
signal done
## A card right-clicked, to be read full screen ([method
## WorldScreen.read_card]).
signal card_read(card_name: String)

const LARGE := 0.78
## The most everything in the pane grows ([method fit]).
const MOST := 2.0
## A little more than the room between two lines of the question.
const ASK_APART := 6.0
## The list before it grows and its columns, in each way the pane may stand
## ([method fit] takes the one everything grows largest in): as it always
## did; wider, the filters on fewer lines; three columns on fewer rows.
const LIST_SIZE := Vector2(600, 260)
const WORTH_IT := 0.05
const LAYOUTS: Array[Array] = [[LIST_SIZE, 2], [Vector2(740, 260), 2], [Vector2(890, 176), 3]]
## What the list's rim and scroll bar take of its width; the least of its
## height, on a screen too low for the pane at its own size.
const LIST_RIM := 20.0
const LIST_LEAST := 120.0
## The list's letters: with Big buttons a little larger and the rows further
## apart, for a finger.
const LIST_POINTS := 15
const LIST_POINTS_BIG := 17
const LIST_APART_BIG := 5
## The name box's letters with Big buttons, of their usual size: Affordable
## and the sort are held to the box's height ([method _fit_sort]).
const SEARCH_BIG := 1.4
## The amulets' height and their counts' letters ([method _amulets_row]), and
## how faint a colour this trader does not take is.
const AMULET_TALL := 28.0
const AMULET_POINTS := 20.0
const AMULET_FAINT := 0.4
const NONE_AFFORDABLE := "No card listed for the amulets you hold."
## The colour chips (1997 colour bits) and the type chips (1997 type bits).
const COLOR_CHIPS: Array[Array] = [["Colorless", 1], ["Black", 2], ["Blue", 4], ["Green", 8],
	["Red", 16], ["White", 32]]
## ONE INSTANT CHIP FOR BOTH 1997 BITS (GitHub issue #30): the 1997 card
## table still types Dark Ritual, Sacrifice, Deathlace and the other old
## interrupts as interrupts ([constant CardValue.INTERRUPT]), but this game
## has no interrupt tier — every one plays, and reads on its type line, as
## an Instant — so the Instant chip takes both bits and there is no
## Interrupt chip, as the Deck Builder's filter has none (DeckFilter).
## Filtering Black Instant used to miss Dark Ritual, which only the
## Interrupt chip found. The town's "fast effects" wares are both bits too
## ([constant CardTrade.CLASS_TYPES]).
const TYPE_CHIPS: Array[Array] = [["Land", 1], ["Summon", 2], ["Enchantment", 4], ["Sorcery", 8],
	["Instant", CardValue.INSTANT | CardValue.INTERRUPT], ["Artifact", 64]]
## The pause in the typing, in seconds, before the list follows the name box.
const TYPING_PAUSE := 0.15
## A trader of up to this many cards ([method CardTrade.for_trader]: the base
## game's 847–897) fills its list at once, as before; one with more (card
## packs) [constant ROWS_PER_FRAME] rows a frame, the first slice at once,
## and lets go of the rows left over [constant ROWS_DROPPED_PER_FRAME] a frame.
const ROWS_AT_ONCE := 1000
const ROWS_PER_FRAME := 120
const ROWS_DROPPED_PER_FRAME := 800
## The orders of the list ([method in_order]) and their words on the button.
enum Sort { NAME, MANA_VALUE, COLOR, TYPE, POWER, TOUGHNESS, SET, RARITY }
const SORT_WORDS: Array[String] = ["Name", "Mana value", "Color", "Type", "Power", "Toughness", "Set",
	"Rarity"]
const SORT_LINE := "Sort: %s"
## The orders kept ([member _orders]), the oldest let go first.
const ORDERS_KEPT := 8

## The order chosen, for the session: every trader opens in it. Not saved.
static var sort_by: int = Sort.NAME
## Only the cards the amulets held pay for listed ("Affordable"), for the
## session. Not saved.
static var only_affordable := false
## The orders made ([method in_order]): `[rows, order, registry revision,
## rows in order]` — the trade's rows (names and facts, never a CardData).
static var _orders: Array = []
## [QoL] A LIST'S SORTING FACTS READ ONCE FOR IT (smoothness campaign of
## 2026-12-16, sadv-2): every order of a long list was made from nothing —
## each card looked up in the card registry and each name folded again for
## every order (8–20 ms for the Bazaar's 3,630 cards, Mana value the
## dearest). Now a list's names are folded once, and its cards' mana value,
## power, toughness, set and rarity read once, at the first order that sorts by
## them — as [method _rank] reads them —, and each order is made from those:
## the same keys, so the same order. `{rows, revision, sets, folds,
## numbers}` (numbers: an order -> each row's rank as a number) for the
## last [constant SORT_TABLES_KEPT] lists — names and numbers, never a
## CardData.
static var _sort_tables: Array = []
const SORT_TABLES_KEPT := 4

var player: AdventurePlayer
## [constant CardTrade.TOWN], [constant CardTrade.BAZAAR] or
## [constant CardTrade.MINE].
var way := CardTrade.TOWN
## A town's trade: its site slot, what it takes ([member
## ShandalarWorld.sites]' `trade`) and the colour of amulet it wants.
var slot := -1
var trade := 0
var color := ""
## Who trades, under the title.
var who := ""
var k := 1.0
## The room the pane may fill ([method WorldScreen._seat_trade]); ZERO, and
## the pane stands at its own size.
var room := Vector2.ZERO
## How much everything in the pane has grown, and the way it stands (an
## index of [constant LAYOUTS]): [method fit].
var grown := 1.0
var layout := 0
## The card chosen, and what is asked for it ([method CardTrade.offer]).
var chosen := ""
var asked := {}
## The chips on: a colour bit and a type bit, 0 for all.
var color_filter := 0
var type_filter := 0
## The reward taken ([constant CardTrade.REWARD]): the pane is done.
var taken := false
var _list: ItemList
var _large: CardPreview
var _seat: CardView
var _column: VBoxContainer
var _gold: Label
## The five amulets' counts, by colour ([method _amulets_row]).
var _purse := {}
var _afford: Button
var _ask: Label
var _yes: Button
var _no: Button
var _note: Label
var _search: LineEdit
## The sort choice ([method set_sort]), and whether the press under way is
## a click (the keys go back to the list after it).
var _sort: Button
var _sort_clicked := false
var _shown: Array[String] = []
## The facts of each card shown, by name ([method cards]).
var _facts := {}
var _chips := {}
## The row last under the pointer, -1 for none: the pointer moving within
## it asks nothing more of the large card.
var _hovered := -1
## The rows of [member _shown] set in the list so far (the rest follow a
## slice a frame, [method _fill_rows]), and the rows in sight set before
## them ([method _fill_sight]); a row of neither still shows an older list's
## name and answers no pointer ([method _row_ready]).
var _filled := 0
var _sight := Vector2i.ZERO
## What the rows being filled read once per refresh: the copies owned, the
## deck's counted copies and limit, whether to dim, and whether the whole
## list is filled at once ([constant ROWS_AT_ONCE]).
var _fill := {}
## The pause in the typing ([constant TYPING_PAUSE]).
var _typing: Timer
## [QoL] THE BAG READ ONCE, NOT AT EVERY REFRESH (smoothness campaign of
## 2026-12-16, sadv-2): the copies owned, the deck in use's counted copies
## and limit, and the Classic MTG rules' word on what is offered, as the bag
## stood when they were read ([method _bag_now]) — every pause in the
## typing, chip, sort step and trade walked the whole bag for them three or
## four times (1.2–1.5 ms each at 3,000 cards).
var _bag := {}


func _ready() -> void:
	name = "CardTrade"
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _town_wares() and trade & 0xFF != 0:
		color_filter = trade & 0xFF
	elif _town_wares() and trade >> 8 > 0 and trade >> 8 < CardTrade.CLASS_TYPES.size():
		type_filter = CardTrade.CLASS_TYPES[trade >> 8]
	add_theme_stylebox_override("panel", PaneStyle.glass())
	var across := HBoxContainer.new()
	across.add_theme_constant_override("separation", 14)
	across.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(across)
	_large = CardPreview.new()
	_large.name = "Large"
	_large.docked = true
	_large.mouse_filter = Control.MOUSE_FILTER_STOP
	_large.gui_input.connect(func(input: InputEvent) -> void:
		if PaneStyle.right_click(input) and _large._shown != null:
			card_read.emit(_large._shown.data.card_name))
	_large.visible = false
	_seat = CardView.new(self, _large, LARGE)
	across.add_child(_seat)
	var column := VBoxContainer.new()
	_column = column
	column.add_theme_constant_override("separation", 6)
	column.custom_minimum_size = Vector2(LIST_SIZE.x, 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	across.add_child(column)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title := PaneStyle.title("Which card do you seek?", 24)
	title.name = "TradeTitle"
	head.add_child(title)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(gap)
	_gold = PaneStyle.label("", 18, PaneStyle.GOLD)
	_gold.name = "TradeGold"
	head.add_child(_gold)
	column.add_child(head)
	var under := PaneStyle.label(who, 15, PaneStyle.DIM)
	under.name = "TradeWho"
	column.add_child(under)
	column.add_child(_amulets_row())
	column.add_child(_chip_row("Colors", COLOR_CHIPS, true))
	column.add_child(_chip_row("Types", TYPE_CHIPS, false))
	_search = LineEdit.new()
	_search.name = "TradeSearch"
	_search.placeholder_text = "type a name"
	_search.custom_minimum_size = Vector2(220, 0)
	_search.add_theme_font_size_override("font_size",
		int(_search.get_theme_font_size("font_size") * (SEARCH_BIG if k > 1.0 else 1.0)))
	_typing = Timer.new()
	_typing.name = "TypingPause"
	_typing.one_shot = true
	_typing.wait_time = TYPING_PAUSE
	_typing.timeout.connect(refresh)
	add_child(_typing)
	# The list follows the name box after a pause in the typing, not at
	# every key.
	_search.text_changed.connect(func(_text: String) -> void: _typing.start())
	_search.text_submitted.connect(func(_text: String) -> void: _take_first())
	# The name box and the sort choice on one row, the row as tall as the
	# box was alone ([method _fit_sort]).
	var search_row := HBoxContainer.new()
	search_row.name = "SearchRow"
	search_row.add_theme_constant_override("separation", 6)
	search_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_row.add_child(_search)
	_sort = _trade_button(SORT_LINE % SORT_WORDS[sort_by], "TradeSort")
	_sort.focus_mode = Control.FOCUS_ALL
	_sort.tooltip_text = "the order the cards are listed in"
	var ring := StyleBoxFlat.new()
	ring.draw_center = false
	ring.border_color = PaneStyle.GOLD
	ring.set_border_width_all(1)
	ring.set_corner_radius_all(6)
	_sort.add_theme_stylebox_override("focus", ring)
	_sort.gui_input.connect(_sort_input)
	_sort.pressed.connect(func() -> void:
		_step_sort(1)
		if _sort_clicked:
			_sort_clicked = false
			_list.grab_focus())
	if priced_in_amulets():
		_afford = _trade_button("Affordable", "TradeAffordable")
		_afford.toggle_mode = true
		_afford.button_pressed = only_affordable
		_afford.tooltip_text = "only the cards the amulets you hold pay for"
		_afford.toggled.connect(func(pressed: bool) -> void:
			only_affordable = pressed
			if chosen == "":
				_list.get_v_scroll_bar().value = 0
			refresh())
		search_row.add_child(_afford)
	search_row.add_child(_sort)
	column.add_child(search_row)
	_list = ItemList.new()
	_list.name = "TradeCards"
	_list.max_columns = 2
	_list.same_column_width = true
	_list.fixed_column_width = int((LIST_SIZE.x - LIST_RIM) / 2.0)
	_list.custom_minimum_size = LIST_SIZE
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var face_font := GameSkin.font("font_title")
	if face_font != null:
		_list.add_theme_font_override("font", face_font)
	_list.add_theme_font_size_override("font_size", LIST_POINTS if k <= 1.0 else LIST_POINTS_BIG)
	if k > 1.0:
		_list.add_theme_constant_override("v_separation",
			_list.get_theme_constant("v_separation") + LIST_APART_BIG)
	_list.add_theme_color_override("font_color", PaneStyle.INK)
	_list.add_theme_color_override("font_hovered_color", PaneStyle.LIT)
	_list.add_theme_color_override("font_selected_color", PaneStyle.LIT)
	_list.add_theme_stylebox_override("panel", PaneStyle.well())
	var pick := StyleBoxFlat.new()
	pick.bg_color = Color(PaneStyle.GOLD, 0.22)
	pick.set_corner_radius_all(4)
	_list.add_theme_stylebox_override("selected", pick)
	_list.add_theme_stylebox_override("selected_focus", pick)
	_list.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	PaneStyle.walkable(_list)
	_list.item_selected.connect(func(index: int) -> void:
		if _row_ready(index):
			choose(_shown[index])
		else:
			# A row not filled yet shows an older list's name: no choice.
			_list.deselect(index))
	_list.gui_input.connect(_hover_list)
	_list.mouse_exited.connect(func() -> void: _hovered = -1)
	column.add_child(_list)
	_ask = PaneStyle.label("", 17, PaneStyle.INK)
	_ask.name = "TradeAsk"
	_ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ask.custom_minimum_size = Vector2(LIST_SIZE.x, 0)
	column.add_child(_ask)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", int(10 * k))
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_yes = _trade_button("Yes" if must_take() else "Yes, I'll trade.", "TradeYes")
	_yes.pressed.connect(trade_chosen)
	buttons.add_child(_yes)
	_no = _trade_button("No" if must_take() else "No Thanks", "TradeNo")
	_no.pressed.connect(func() -> void:
		choose("")
		_keys_back())
	buttons.add_child(_no)
	var leave := _trade_button("Done", "TradeDone")
	leave.pressed.connect(func() -> void: done.emit())
	# The reward has no Done: a card must be taken.
	leave.visible = not must_take()
	buttons.add_child(leave)
	column.add_child(buttons)
	_note = PaneStyle.label("", 14, PaneStyle.DIM)
	_note.name = "TradeNote"
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(_note)
	fit()
	refresh()
	# The keys are the list's as the trader opens.
	PaneStyle.take_keys(_list)


## EVERYTHING IN THE PANE GROWN TO [member room] by one factor — its letters,
## chips, amulets, list and large card —, the height left over the list's.
## Card view: Dynamic keeps the large card its full growth ([constant
## CardView.MOST]) and the rest grows beside it.
func fit() -> void:
	layout = 0
	_grow(1.0)
	if room == Vector2.ZERO:
		return
	var by := 0.0
	for way_it_stands in LAYOUTS.size():
		var most := _room_for(way_it_stands)
		if most > by + WORTH_IT:
			by = most
			layout = way_it_stands
	by = clampf(by, 1.0, MOST)
	_grow(by)
	# Letters come in whole points and lines in whole pixels: a hair less
	# where they add up to more than the room.
	while by > 1.0 and (_height(layout) > room.y or _width(layout) > room.x):
		by = maxf(by - 0.01, 1.0)
		_grow(by)
	var list_tall := _list.custom_minimum_size.y
	var short := maxf(_height(layout) - room.y, 0.0)
	custom_minimum_size.y = room.y
	# The question may take a second line without moving the pane.
	_list.custom_minimum_size.y = maxf(list_tall - maxf(short, _ask_line() + ASK_APART), LIST_LEAST)


## How much everything could grow in [param way_it_stands] ([constant
## LAYOUTS]), measured at the pane's own size.
func _room_for(way_it_stands: int) -> float:
	var wide := room.x / _width(way_it_stands)
	if CardView.dynamic():
		var column := (LAYOUTS[way_it_stands][0] as Vector2).x
		wide = minf(wide, (room.x - _beside() - CardPreview.SIZE.x * CardView.MOST) / column)
	return minf(wide, room.y / _height(way_it_stands))


func _grow(by: float) -> void:
	grown = by
	custom_minimum_size.y = 0.0
	PaneStyle.grow(_column, by)
	var list: Vector2 = LAYOUTS[layout][0]
	var columns := int(LAYOUTS[layout][1])
	_list.max_columns = columns
	_list.fixed_column_width = int((list.x - LIST_RIM) / columns * by)
	_list.custom_minimum_size = list * by
	_column.custom_minimum_size.x = list.x * by
	_ask.custom_minimum_size.x = list.x * by
	_seat.set_least(LARGE * by)
	_fit_sort()


## The pane's rim and the gap between the large card and the rest.
func _beside() -> float:
	return get_theme_stylebox("panel").get_minimum_size().x \
		+ (get_child(0) as HBoxContainer).get_theme_constant("separation")


## The pane's width and height standing [param way_it_stands], as grown now,
## with the question on one line: worked out before it is laid out, as a row
## of chips knows its own height only after ([HFlowContainer]).
func _width(way_it_stands: int) -> float:
	return _beside() + (LAYOUTS[way_it_stands][0].x + CardPreview.SIZE.x * LARGE) * grown


func _height(way_it_stands: int) -> float:
	var list: Vector2 = LAYOUTS[way_it_stands][0]
	var tall := get_theme_stylebox("panel").get_minimum_size().y
	var shown := 0
	for part: Control in _column.get_children():
		if not part.visible:
			continue
		shown += 1
		if part is HFlowContainer:
			tall += _chips_height(part, list.x * grown)
		elif part == _ask:
			tall += _ask_line()
		elif part == _list:
			tall += list.y * grown
		else:
			tall += part.get_combined_minimum_size().y
	return tall + maxi(shown - 1, 0) * _column.get_theme_constant("separation")


## A line of the question, from its face: the label itself answers with the
## letters it last drew.
func _ask_line() -> float:
	return _ask.get_theme_font("font").get_height(_ask.get_theme_font_size("font_size"))


func _chips_height(row: HFlowContainer, wide: float) -> float:
	var apart := row.get_theme_constant("h_separation")
	var between := row.get_theme_constant("v_separation")
	var tall := 0.0
	var line := 0.0
	var at := 0.0
	for chip: Control in row.get_children():
		var need := chip.get_combined_minimum_size()
		if at > 0.0 and at + need.x > wide:
			tall += line + between
			line = 0.0
			at = 0.0
		at += need.x + apart
		line = maxf(line, need.y)
	return tall + line


## ENTER IN THE NAME BOX: the list follows it at once, the first name left
## is chosen (the one chosen, while it is listed) and the keys are the
## list's again.
func _take_first() -> void:
	refresh()
	if not _shown.is_empty() and not chosen in _shown:
		choose(_shown[0])
	_list.grab_focus()


## The five amulets held, a picture and a count each, the colours this
## trader does not take dimmed ([method _show_amulets] writes the counts).
func _amulets_row() -> Control:
	var row := HBoxContainer.new()
	row.name = "TradePurse"
	row.add_theme_constant_override("separation", int(18 * k))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var art := WorldArt.new()
	for gem in WorldHud.AMULETS:
		var hue := String(gem[0])
		var slot := HBoxContainer.new()
		slot.name = "Held_" + hue
		slot.add_theme_constant_override("separation", int(5 * k))
		slot.mouse_filter = Control.MOUSE_FILTER_PASS
		slot.tooltip_text = "%s amulets" % hue
		slot.add_child(WorldHud.amulet_icon(art, hue, int(gem[1]), AMULET_TALL * k))
		var count := PaneStyle.label("0", int(AMULET_POINTS * k), PaneStyle.INK)
		count.name = "Count"
		slot.add_child(count)
		if way == CardTrade.TOWN and hue != color:
			slot.modulate.a = AMULET_FAINT
		_purse[hue] = count
		row.add_child(slot)
	return row


func _show_amulets() -> void:
	for hue: String in _purse:
		(_purse[hue] as Label).text = str(int(player.amulets.get(hue, 0)))


## The amulets held, as the pane shows them: "black 0 · blue 2 · …".
func purse_text() -> String:
	var held: Array[String] = []
	for hue: String in _purse:
		held.append("%s %s" % [hue, (_purse[hue] as Label).text])
	return " · ".join(held)


## Whether this trader is paid in amulets, a card's price known before it is
## chosen: a town's trade and the Diamond Mine.
func priced_in_amulets() -> bool:
	return way != CardTrade.BAZAAR and way != CardTrade.REWARD


## A row of chips: the colours or the types; a town's fixed kind is fixed.
func _chip_row(row_name: String, chips: Array[Array], colors: bool) -> Control:
	var row := HFlowContainer.new()
	row.name = row_name
	row.add_theme_constant_override("h_separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fixed := _town_wares() and ((colors and trade & 0xFF != 0) or (not colors and trade >> 8 > 0))
	for chip in chips:
		var button := _trade_button(String(chip[0]), "Chip_" + String(chip[0]))
		button.toggle_mode = true
		button.custom_minimum_size = Vector2(0, 0)
		var bit := int(chip[1])
		var on := (color_filter if colors else type_filter) & bit != 0
		button.button_pressed = on
		button.disabled = fixed and not on
		button.toggled.connect(func(pressed: bool) -> void:
			if fixed:
				return
			if colors:
				color_filter = bit if pressed else 0
			else:
				type_filter = bit if pressed else 0
			_sync_chips()
			refresh())
		_chips[button.name] = [button, colors, bit]
		row.add_child(button)
	return row


func _sync_chips() -> void:
	for key in _chips:
		var entry: Array = _chips[key]
		var on := (color_filter if bool(entry[1]) else type_filter) & int(entry[2]) != 0
		(entry[0] as Button).set_pressed_no_signal(on)


## THE CARDS SHOWN: the trade's, by the chips and the name looked for, in
## the order chosen ([member sort_by], [method in_order]).
func cards() -> Array[String]:
	var out: Array[String] = []
	var look := look_key(_search.text) if _search != null else ""
	# Under the Classic MTG rules no card the hero holds every copy of the
	# rules allow is offered ([method CardShop.classic_rule]).
	var rule: Dictionary = _bag_now()["classic"]
	# The dearest card listed: what the amulets held pay for, or no bound.
	var most := CardTrade.amulets_ready(player, way, color) if only_affordable and priced_in_amulets() else -1
	for row in in_order(CardTrade.for_trader(player, way), sort_by):
		var f: Dictionary = row["facts"]
		if not CardShop.classic_allows(rule, String(row["name"])):
			continue
		if _town_wares() and not CardTrade.wanted(trade, f):
			continue
		if color_filter != 0 and int(f.get("color", CardValue.COLORLESS)) & color_filter == 0:
			continue
		if type_filter != 0 and int(f.get("type", 0)) & type_filter == 0:
			continue
		if not name_holds(String(row["name"]), look):
			continue
		# As [method CardTrade.offer] prices it: the row's facts, a Fifth
		# Edition printing's at Fifth Edition's rarity.
		if most >= 0 and CardTrade.amulets_for(AdventurePacks.fifth_facts(String(row["name"]))
				if AdventurePacks.fifth_printing(player, String(row["name"])) else f) > most:
			continue
		out.append(String(row["name"]))
		_facts[String(row["name"])] = f
	return out


## THE NAME BOXES' MATCH (the bug campaign of 2026-12-16, hadv-3): what is
## typed against a card's name, case, accents, spaces and signs aside —
## the duel's long-list search line's own ([method CardRegistry.name_key]):
## "dandan" finds Dandân, "khabal" Khabál Ghoul, "el-hajjaj" El-Hajjâj,
## "maruf" Ring of Ma'rûf, as the Help's search finds them; the plain
## [code]to_lower().contains[/code] found none. Every name box of the
## adventure reads it: the traders, a castle's picks, a list of cards
## ([CardListPane]), the Handicaps' barred cards ([HandicapWindow]).
## [param looked] is [method look_key] of the words typed, made once an
## edit; "" holds every name. A name's key is made once and kept
## ([member _name_keys]): a list of 3,700 names is looked through at each
## pause in the typing.
static func name_holds(card_name: String, looked: String) -> bool:
	if looked == "":
		return true
	var key: Variant = _name_keys.get(card_name)
	if key == null:
		key = CardRegistry.name_key(card_name)
		_name_keys[card_name] = key
	return String(key).contains(looked)


## What the words [param typed] in a name box are looked for as ([method
## name_holds]).
static func look_key(typed: String) -> String:
	return CardRegistry.name_key(typed)


## Each name's key as [method name_holds] made it, by name.
static var _name_keys: Dictionary = {}


# ------------------------------------------------------------ the order --

## The keys' parts apart: below every letter, so "Ali" sorts before "Ali
## Baba".
const _CUT := "\u0001"


## [param rows] (a trade's, [method CardTrade.for_trader]: `{name, facts}`)
## in [param order] ([enum Sort]), ties by name; made once for the same
## list and order and kept ([member _orders]) — the list itself is left as
## it is. The keys are made once a card and sorted as text, in one call
## (no script compared two cards).
static func in_order(rows: Array[Dictionary], order: int) -> Array[Dictionary]:
	for kept: Array in _orders:
		if int(kept[1]) == order and int(kept[2]) == CardRegistry.revision and is_same(kept[0], rows) \
				and (kept[3] as Array).size() == rows.size():
			return kept[3]
	var table := _sort_table(rows)
	var sets: Array[String] = table["sets"]
	var folds: PackedStringArray = table["folds"]
	var numbers := _sort_numbers(table, order)
	var keys := PackedStringArray()
	keys.resize(rows.size())
	for i in rows.size():
		var rank := "" if order == Sort.NAME else ("%04d" % numbers[i] if not numbers.is_empty()
			else _rank(order, rows[i], sets))
		keys[i] = "%s%s%s%s%d" % [rank, _CUT, folds[i], _CUT, i]
	keys.sort()
	var out: Array[Dictionary] = []
	out.resize(keys.size())
	for i in keys.size():
		out[i] = rows[int(keys[i].substr(keys[i].rfind(_CUT) + 1))]
	if _orders.size() >= ORDERS_KEPT:
		_orders.pop_front()
	_orders.append([rows, order, CardRegistry.revision, out])
	return out


## The sorting facts of [param rows] ([member _sort_tables]): read for the
## list the first time it is ordered, its names folded.
static func _sort_table(rows: Array[Dictionary]) -> Dictionary:
	var sets := CardRegistry.active_set_order()
	for kept: Dictionary in _sort_tables:
		if is_same(kept["rows"], rows) and int(kept["revision"]) == CardRegistry.revision \
				and kept["sets"] == sets and (kept["folds"] as PackedStringArray).size() == rows.size():
			return kept
	var folds := PackedStringArray()
	folds.resize(rows.size())
	for i in rows.size():
		folds[i] = DeckFilter.fold(String(rows[i].get("name", "")))
	var table := {"rows": rows, "revision": CardRegistry.revision, "sets": sets, "folds": folds, "numbers": {}}
	if _sort_tables.size() >= SORT_TABLES_KEPT:
		_sort_tables.pop_front()
	_sort_tables.append(table)
	return table


## Each row's rank under [param order] as a number — Mana value, Power,
## Toughness, Set and Rarity; empty for the other orders —, [method _rank]'s own
## reading, read for [param table]'s list once, every such order at once.
static func _sort_numbers(table: Dictionary, order: int) -> PackedInt32Array:
	if not order in [Sort.MANA_VALUE, Sort.POWER, Sort.TOUGHNESS, Sort.SET, Sort.RARITY]:
		return PackedInt32Array()
	var numbers: Dictionary = table["numbers"]
	if numbers.is_empty():
		var rows: Array[Dictionary] = table["rows"]
		var sets: Array[String] = table["sets"]
		var mana := PackedInt32Array()
		var power := PackedInt32Array()
		var toughness := PackedInt32Array()
		var set_at := PackedInt32Array()
		mana.resize(rows.size())
		power.resize(rows.size())
		toughness.resize(rows.size())
		set_at.resize(rows.size())
		var rarity := PackedInt32Array()
		rarity.resize(rows.size())
		for i in rows.size():
			var card_name := String(rows[i].get("name", ""))
			var data := CardRegistry.get_card(card_name) if CardRegistry.has_card(card_name) else null
			if data == null:
				mana[i] = 9999
				power[i] = 9999
				toughness[i] = 9999
				set_at[i] = 9999
				rarity[i] = 9999
				continue
			var creature := data.types & Mtg.CardType.CREATURE != 0
			mana[i] = clampi(data.cost.mana_value() if data.cost != null else 0, 0, 9998)
			power[i] = clampi(data.power, 0, 9998) if creature else 9999
			toughness[i] = clampi(data.toughness, 0, 9998) if creature else 9999
			var at := sets.find(data.set_code)
			set_at[i] = at if at >= 0 else 9998
			rarity[i] = DeckStats.rarity_rank(data)
		numbers[Sort.MANA_VALUE] = mana
		numbers[Sort.POWER] = power
		numbers[Sort.TOUGHNESS] = toughness
		numbers[Sort.SET] = set_at
		numbers[Sort.RARITY] = rarity
	return numbers[order]


## [param names] by name, case and accents aside ([method DeckFilter.fold]:
## "Æther Storm" among the A's, "Juzám Djinn" as "juzam djinn"): a new
## list, [param names] left as it was. Every list of cards to choose from
## reads its names in this order.
static func by_name(names: Array) -> Array[String]:
	var keys := PackedStringArray()
	keys.resize(names.size())
	for i in names.size():
		keys[i] = "%s%s%d" % [DeckFilter.fold(String(names[i])), _CUT, i]
	keys.sort()
	var out: Array[String] = []
	out.resize(keys.size())
	for i in keys.size():
		out[i] = String(names[int(keys[i].substr(keys[i].rfind(_CUT) + 1))])
	return out


## What a card of [param row] sorts by under [param order], before its
## name: a number of fixed width ("" for Name); [param sets] the set order
## ([method CardRegistry.active_set_order]).
static func _rank(order: int, row: Dictionary, sets: Array[String]) -> String:
	var f: Dictionary = row.get("facts", {})
	match order:
		Sort.NAME:
			return ""
		Sort.COLOR:
			return str(color_rank(int(f.get("color", CardValue.COLORLESS))))
		Sort.TYPE:
			return str(type_rank(int(f.get("type", 0))))
	var card_name := String(row.get("name", ""))
	var data := CardRegistry.get_card(card_name) if CardRegistry.has_card(card_name) else null
	if data == null:
		return "9999"
	var creature := data.types & Mtg.CardType.CREATURE != 0
	match order:
		Sort.MANA_VALUE:
			return "%04d" % clampi(data.cost.mana_value() if data.cost != null else 0, 0, 9998)
		Sort.POWER:
			return "%04d" % clampi(data.power, 0, 9998) if creature else "9999"
		Sort.TOUGHNESS:
			return "%04d" % clampi(data.toughness, 0, 9998) if creature else "9999"
		Sort.SET:
			var at := sets.find(data.set_code)
			return "%04d" % (at if at >= 0 else 9998)
		Sort.RARITY:
			return "%04d" % DeckStats.rarity_rank(data)
	return ""


## A card's colour [param bits] (1997's) in the chips' order: 0 colourless
## (or none), 1 black … 5 white, 6 for a card of more than one colour.
static func color_rank(bits: int) -> int:
	var hues := 0
	var first := 0
	for i in range(1, COLOR_CHIPS.size()):
		if bits & int(COLOR_CHIPS[i][1]) != 0:
			hues += 1
			if first == 0:
				first = i
	return COLOR_CHIPS.size() if hues > 1 else first


## A card's type [param bits] (1997's) in the chips' order (Land …
## Artifact): its first chip, past them for none.
static func type_rank(bits: int) -> int:
	for i in TYPE_CHIPS.size():
		if bits & int(TYPE_CHIPS[i][1]) != 0:
			return i
	return TYPE_CHIPS.size()


## The order kept for the session: [param order] ([enum Sort]).
static func remember_sort(order: int) -> void:
	sort_by = clampi(order, 0, SORT_WORDS.size() - 1)


## THE LIST IN [param order] ([enum Sort]), kept for the session: the card
## chosen stays chosen and in sight; with none, the new order from its top.
func set_sort(order: int) -> void:
	remember_sort(order)
	if _sort != null:
		_sort.text = SORT_LINE % SORT_WORDS[sort_by]
	if _list == null:
		return
	if chosen == "":
		_list.get_v_scroll_bar().value = 0
	refresh()


## The order [param step] on from the one chosen (−1 the one before).
func _step_sort(step: int) -> void:
	set_sort(posmod(sort_by + step, SORT_WORDS.size()))


## A right click on the sort: the order before; a click's press marked, so
## the keys go back to the list once it has chosen ([method _ready]).
func _sort_input(input: InputEvent) -> void:
	if input is InputEventKey:
		# A key presses it now: the keys stay on it (a click let go off it
		# left its mark).
		_sort_clicked = false
	var click := input as InputEventMouseButton
	if click == null or not click.pressed:
		return
	if click.button_index == MOUSE_BUTTON_RIGHT:
		_sort.accept_event()
		_step_sort(-1)
		_list.grab_focus()
	elif click.button_index == MOUSE_BUTTON_LEFT:
		_sort_clicked = true


## The sort's button as tall as the name box at most — its letters smaller
## where they must be, never the row taller, so nothing under it moves —
## and as wide as its longest words, so the name box never jumps as the
## order changes.
func _fit_sort() -> void:
	_fit_to_box(_sort)
	if _afford != null:
		_fit_to_box(_afford)
		_afford.custom_minimum_size = Vector2.ZERO
	var widest := 110.0 * k * grown
	for words in SORT_WORDS:
		_sort.text = SORT_LINE % words
		widest = maxf(widest, _sort.get_combined_minimum_size().x)
	_sort.text = SORT_LINE % SORT_WORDS[sort_by]
	_sort.custom_minimum_size = Vector2(ceilf(widest), 0)


## [param button] no taller than the name box beside it.
func _fit_to_box(button: Button) -> void:
	var tall := _search.get_combined_minimum_size().y
	var points := int(15 * k * grown)
	button.add_theme_font_size_override("font_size", points)
	while button.get_combined_minimum_size().y > tall and points > 10:
		points -= 1
		button.add_theme_font_size_override("font_size", points)
	if button.get_combined_minimum_size().y > tall:
		# Still too tall: the rim's margins thinner, top and bottom.
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var box := button.get_theme_stylebox(state) as StyleBoxFlat
			if box != null:
				box.content_margin_top = 1
				box.content_margin_bottom = 1


## The list, the purse, the question, as they now stand: the names at
## once, the rows of a long list a slice a frame ([method _fill_rows]).
func refresh() -> void:
	if _typing != null:
		_typing.stop()
	_shown = cards()
	if chosen != "" and not chosen in _shown:
		chosen = ""
		asked = {}
		_large.visible = false
	_hovered = -1
	# Dimmed: no copy left to the deck in use by 1997's own allowance
	# (`GetRemainingAllowedCardCopies(card) <= 0`, visitLocation.c 3822;
	# [method CardShop.copies_left]: basic lands always lit, the cards
	# outside the base sets halved, the 0x100 ones by the difficulty), its
	# copies counted once for the whole list — none with the copy limit off
	# ([method CardShop.counted_copies]). The name carries "-N" only for a
	# card the hero owns (visitLocation.c 3804–3808).
	# The classic rules list only what they allow: nothing to dim.
	var at_once := CardTrade.for_trader(player, way).size() <= ROWS_AT_ONCE
	var bag := _bag_now()
	_fill = {"owned": bag["owned"], "in_deck": bag["in_deck"], "limit": bag["limit"],
		"dims": player.card_rule != AdventurePlayer.RULE_CLASSIC, "at_once": at_once}
	_filled = 0
	_sight = Vector2i.ZERO
	_list.deselect_all()
	if at_once:
		_fill_rows(_shown.size())
	else:
		_fill_sight()
		_fill_rows(ROWS_PER_FRAME)
	_gold.text = AdventureBuilder.GOLD_TITLE % player.gold
	_show_amulets()
	_show_ask()


## THE BAG'S COUNTS ([member _bag]) as the bag now stands: read again only
## when it has changed since — its cards (the bag's own hash), the deck in
## use, the rules, the ban list or the Tome; a trade made changes the cards.
func _bag_now() -> Dictionary:
	if player == null:
		return {"owned": {}, "in_deck": {}, "limit": 0, "classic": {}}
	var key := [player.cards.hash(), player.current_deck, player.card_rule, player.ban_list,
		player.owns("Tome of Enlightenment")]
	if _bag.get("key") != key:
		_bag = {"key": key, "owned": AdventureBuilder.owned_counts(player),
			"in_deck": CardShop.counted_copies(player), "limit": CardShop.copies_allowed(player),
			"classic": CardShop.classic_rule(player)}
	return _bag


## The next [param count] rows of [member _shown] into the list: a row whose
## name is already there is kept (only its dimming and selection looked at),
## another's name set anew or added; the list done, the rows past it go (a
## long list's [constant ROWS_DROPPED_PER_FRAME] a frame). Work left, the
## next slice comes next frame ([method _process]).
func _fill_rows(count: int) -> void:
	var stop := mini(_filled + count, _shown.size())
	for index in range(_filled, stop):
		_set_row(index)
	_filled = stop
	if _filled >= _shown.size() and _list.item_count > _shown.size():
		_list.item_count = _shown.size() if bool(_fill.get("at_once", true)) or count >= _list.item_count \
			else maxi(_shown.size(), _list.item_count - ROWS_DROPPED_PER_FRAME)
	set_process(_filled < _shown.size() or _list.item_count > _shown.size())


## Row [param index] of the list as [member _shown] has it: its name ("-N"
## for the copies owned) set when it differs or added, its dimming, its
## selection.
func _set_row(index: int) -> void:
	var card_name := _shown[index]
	var copies := int((_fill["owned"] as Dictionary).get(card_name, 0))
	var text := "%s-%d" % [card_name, copies] if copies > 0 else card_name
	if index >= _list.item_count:
		_list.add_item(text)
	elif _list.get_item_text(index) != text:
		_list.set_item_text(index, text)
	var faint := bool(_fill["dims"]) and CardShop.copies_left(player, card_name, _facts.get(card_name, {}),
		_fill["in_deck"], int(_fill["limit"])) <= 0
	# A card the hero's handicaps keep out of the deck dims too: it may
	# still be traded, to keep or to sell ([Handicaps]).
	if not faint and not player.handicaps.is_empty():
		faint = Handicaps.refusal(player.handicaps, card_name) != ""
	# An ItemList row's own colour is Color() until one is set.
	_list.set_item_custom_fg_color(index, PaneStyle.FAINT if faint else Color())
	if card_name == chosen and not _list.is_selected(index):
		_list.select(index)
		_list.ensure_current_is_visible()


## A LONG LIST'S ROWS IN SIGHT FIRST: where the list will show once it is
## set — the card chosen and the rows round it (the list scrolls to it), or
## the rows the scroll shows now, at the list's end when the list grows
## shorter than that (the scroll comes back to it, as it did) — set before
## the slices from the top, so no older list's name is seen there.
func _fill_sight() -> void:
	var count := _shown.size()
	if _list.item_count == 0:
		return
	# Inside the well's margin a position finds no row reliably: 20 points in.
	var top := _list.get_item_at_position(Vector2(20, 2))
	var bottom := _list.get_item_at_position(_list.size - Vector2(20, 2))
	if top < 0 or bottom < top:
		return
	var seen := clampi(bottom - top + 1, 2, ROWS_PER_FRAME)
	var at := _shown.find(chosen) if chosen != "" else -1
	if top + seen > count and _list.item_count > count:
		# Shorter than the scroll shows: the rows left over go now, and the
		# scroll comes back to the list's end at once, as it did.
		_list.item_count = count
	if count <= ROWS_PER_FRAME:
		return
	var from := top
	if at >= 0:
		from = at - seen
	elif top + seen > count:
		from = count - seen
	var to := mini(from + seen * (2 if at >= 0 else 1), count)
	from = clampi(from, 0, count)
	to = mini(to, _list.item_count)
	if to <= ROWS_PER_FRAME or from >= to:
		return
	for index in range(from, to):
		_set_row(index)
	_sight = Vector2i(from, to)


## Whether row [param index] shows its name of [member _shown] yet.
func _row_ready(index: int) -> bool:
	return index >= 0 and (index < _filled or (index >= _sight.x and index < _sight.y))


func _process(_delta: float) -> void:
	if _fill.is_empty():
		set_process(false)
		return
	_fill_rows(ROWS_PER_FRAME)


## Every row of the list set now, and no row left over (a test, or a caller
## that reads the rows).
func fill_now() -> void:
	if not _fill.is_empty():
		_fill_rows(_list.item_count + _shown.size())


func _show_ask() -> void:
	if chosen == "":
		_ask.text = "%d cards. Choose one." % _shown.size()
		if _shown.is_empty() and only_affordable and priced_in_amulets():
			_ask.text = NONE_AFFORDABLE
		_yes.disabled = true
		_no.disabled = true
		return
	asked = CardTrade.offer(player, chosen, way, color, int(asked.get("gold", 0)) if String(asked.get("card", "")) == chosen else 0)
	if must_take():
		_ask.text = String(asked["words"])
	elif bool(asked["afford"]):
		_ask.text = "%s %s" % [asked["words"], CardTrade.ASK]
	else:
		_ask.text = "%s %s" % [asked["words"], CardTrade.AFFORD]
	_yes.disabled = not bool(asked["afford"])
	_no.disabled = false


## CHOOSE [param card_name] ("" none): the trader names the price.
func choose(card_name: String) -> void:
	_note.text = ""
	if card_name != chosen and card_name != "" and way == CardTrade.BAZAAR:
		# The Nomad's dice, once for the card chosen.
		var dice := MsvcRandom.new(player.dice)
		var draw := dice.below(CardTrade.bazaar_reach(player))
		player.dice = dice.state
		asked = {"card": card_name, "gold": CardTrade.bazaar_price(player, CardRegistry.get_card(card_name), draw)}
	elif card_name != chosen:
		asked = {}
	chosen = card_name
	if card_name != "":
		show_large(card_name)
		var at := _shown.find(card_name)
		# A row not filled yet is selected as it is filled ([method _set_row]).
		if _row_ready(at) and not _list.is_selected(at):
			_list.select(at)
			_list.ensure_current_is_visible()
	else:
		_list.deselect_all()
	_show_ask()


## TRADE for the card chosen ([method CardTrade.pay]); the reward's card
## taken, the pane is done.
## What the reward's pick came to, for the pane under it to say
## ([method trade_chosen]); "" until taken.
var said := ""


func trade_chosen() -> void:
	if chosen == "" or taken:
		return
	var result := CardTrade.pay(player, asked, way, color)
	_note.text = String(result["said"])
	if must_take() and bool(result["traded"]):
		taken = true
		# The pane goes at once: what came of it ("… joins your cards", or
		# lost to a full bag) is said by the town's pane after it (the bug
		# pass of part B, q3-4: said here, it was never seen).
		said = String(result["said"])
		done.emit()
		return
	if bool(result["traded"]) and way == CardTrade.BAZAAR and Handicaps.bazaar_once(player):
		# The hero's handicap: one card at a Nomad's Bazaar — the trade made,
		# the pane goes, and the lair offers only Leave ([method
		# LairPane.traded]).
		taken = true
		said = String(result["said"])
		done.emit()
		return
	if bool(result["traded"]):
		var keep := chosen
		chosen = ""
		asked = {}
		refresh()
		show_large(keep)
	else:
		# Rebuild after a refusal: a disabled pack or a reached copy limit
		# can remove the selected card, not just change the purse.
		refresh()
	_keys_back()


## The keys back on the list after Yes or No took them (lit by Enter).
func _keys_back() -> void:
	var held := get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	if held == _yes or held == _no or held == null:
		_list.grab_focus()


## Card [param card_name] large beside the list ([method PaneStyle.show_card]:
## not drawn again when it is already the one shown).
func show_large(card_name: String) -> void:
	if PaneStyle.show_card(_large, card_name):
		_large.visible = true


## The pointer over the list: the row under it shown large — once, not at
## every move within the row; a right click reads it full screen. Enter on
## the card chosen lights Yes ([method VisitPane.light]): Enter again trades.
func _hover_list(input: InputEvent) -> void:
	if input.is_action_pressed("ui_accept"):
		_list.accept_event()
		if chosen != "" and not _yes.disabled:
			VisitPane.light(_yes)
		return
	if PaneStyle.right_click(input):
		var at := _list.get_item_at_position((input as InputEventMouseButton).position, true)
		if _row_ready(at):
			show_large(_shown[at])
			card_read.emit(_shown[at])
			_list.accept_event()
		return
	var motion := input as InputEventMouseMotion
	if motion == null:
		return
	var index := _list.get_item_at_position(motion.position, true)
	if index == _hovered or (index >= 0 and not _row_ready(index)):
		return
	_hovered = index
	if index >= 0:
		show_large(_shown[index])


func ask_text() -> String:
	return _ask.text


func note() -> String:
	return _note.text


func _unhandled_input(input: InputEvent) -> void:
	if input.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if must_take():
			choose("")
		else:
			done.emit()


## Whether a card must be taken before the pane is done (the quest's reward).
func must_take() -> bool:
	return way == CardTrade.REWARD and not taken


## Whether the cards are a town's own kind (its trade, or its reward).
func _town_wares() -> bool:
	return way == CardTrade.TOWN or way == CardTrade.REWARD


## ESCAPE IN THE NAME BOX, met before the box hears it (it would keep the
## Escape for itself, and the trader stay open): a name typed is cleared —
## the whole list again — and the box left, as Escape in a save's name puts
## the old name back ([SaveSlotsPane]); the next Escape, or one in an empty
## box, closes the trader.
## A letter typed on the list (or on the sort) goes to the name box (the
## list's own search would only jump to a first letter).
func _input(input: InputEvent) -> void:
	if _search == null or not is_visible_in_tree():
		return
	if not _search.has_focus():
		var held := get_viewport().gui_get_focus_owner()
		if PaneStyle.types_a_name(input) and (held == null or held == _list or held == _sort) \
				and VisitPane.on_top(self):
			_search.grab_focus()
			_search.caret_column = _search.text.length()
		return
	if not input.is_action_pressed("ui_cancel"):
		return
	get_viewport().set_input_as_handled()
	if _search.text == "":
		if must_take():
			_list.grab_focus()
		else:
			done.emit()
		return
	_search.text = ""
	_list.grab_focus()
	refresh()


## THE D-PAD ON THE LIST (the pad layer on, [method
## PadControls._walk_list]): a row that way, true when it moved.
func pad_walk(dir: Vector2, layer: Node) -> bool:
	return PaneStyle.pad_walk_list(_list, dir, layer)


## X's choice here ([method WorldScreen._pad_confirm]): Yes once a card is
## chosen and can be had; else the list — the pointer put on its row
## first, then that row chosen. Never a chip.
func pad_first(layer: Node) -> Control:
	if chosen != "" and not _yes.disabled:
		return _yes
	if _list.item_count == 0:
		return null
	if layer != null and layer.call("is_on", _list):
		return _list
	return PaneStyle.row_mark(_list, PaneStyle.key_row(_list))


## A button of the trader: the panes' own, a little smaller, at least 110
## wide.
func _trade_button(words: String, button_name: String) -> Button:
	var choice := PaneStyle.button(words, button_name, k, 15)
	choice.custom_minimum_size = Vector2(110, 0) * k
	return choice
