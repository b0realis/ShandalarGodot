class_name HandicapWindow
extends Control
## THE HANDICAP WINDOW of the Embark (the owner, 2026-12-06: "another button
## below campaign setting called "Handicap" - player side only! (This player
## side should be explained)"): the 1997 dark stone of the game's dialogs
## ([OriginalDialog]) over a veil, as the Campaign Settings' window is — the
## words of what "player side only" means at its head ([constant
## Handicaps.PLAYER_SIDE]), then a row a handicap ([constant ROWS]) in two
## columns — the cards kept out of the deck on the left, the deck and the
## duels on the right — each with a plain line of what its choice does,
## always shown; under them the challenge code ([ChallengeCode]): the
## code of the choices made, to copy, or a friend's pasted and used. Its
## buttons: None (every handicap off) and Done; Escape is Done. A choice
## takes effect as it is made, on [member setup] ([member
## AdventureSetup.handicaps]); [signal changed] tells the Embark to say it
## under its button, [signal challenge_taken] to show a code's seed, color,
## difficulty and Ironman too.
##
## Your list's `Bar cards...` opens the second page in the same veil
## ([method open_cards]): every card of the base cards and the installed
## packs but the lands ([method Handicaps.pickable]), a tick each — ticked,
## barred — a name box to find one, Barred only to see the list, Allow all,
## and Done back to the handicaps. [ours]
##
## ITS ROWS ARE MADE ONCE (the smoothness campaign of 2026-12-07, F3: the
## list of 3,537 cards was made again as the page opened, at the first letter
## in the name box and as it was cleared — 70-110 ms each, the most of it
## laying out every row's words): a few each frame while the handicaps are up
## ([method _process], [method _make_rows]), the rest as the page opens, and
## kept ([member _items]). The name box and Barred only take the rows they
## leave out of the list and put the others back in order ([method
## _fill_cards]); a row out of the list is freed with the window. The same
## frames read every card's rarity ahead of a first Pauper or Peasant
## ([method Handicaps.rarest], 84 ms the first time).

signal changed
## A challenge code was used — the seed, the hero's color, the difficulty
## and Ironman changed with the handicaps — or an empty seed was filled to
## copy one: the Embark shows them again.
signal challenge_taken
## A challenge code was used (only that; [signal challenge_taken] follows):
## its Ironman is the player's choice.
signal code_taken
## The window closed (Done, Escape): the Embark puts the keys back on its
## button.
signal closed

## The rows, by the names of their choices' nodes: the left column (the
## cards kept out), then the right (the deck and the duels).
const LEFT_ROWS: Array[String] = ["NoPowerNine", "NoHypnoticSpecter", "NoDarkRitual", "NoAnteCards",
	"Excluded"]
const RIGHT_ROWS: Array[String] = ["DeckColors", "Most60", "OneCopy", "Rarity", "NoMulligans",
	"BazaarOne"]
const ROWS: Array[String] = ["NoPowerNine", "NoHypnoticSpecter", "NoDarkRitual", "NoAnteCards",
	"Excluded", "DeckColors", "Most60", "OneCopy", "Rarity", "NoMulligans", "BazaarOne"]
const LEFT_HEAD := "Cards kept out of your deck"
const RIGHT_HEAD := "Your deck and your duels"
const TITLE := "Handicaps"
const CARDS_TITLE := "Bar cards"
const SIZE := Vector2(1180, 300)
const CARDS_SIZE := Vector2(700, 560)
const COLUMN_WIDTH := 545
const NAME_WIDTH := 140
const GAP := 7
## Each flag's row: its node's name, the row's name, the box's words, the
## line on and off.
const FLAG_ROWS := [
	["BazaarOne", "Nomad's Bazaar", Handicaps.BAZAAR_ONE,
		"At a Nomad's Bazaar you trade once: one card, or four basic lands.",
		"The nomads trade you as many cards as your gold buys."],
	["NoAnteCards", "Ante cards", Handicaps.NO_ANTE_CARDS,
		"Contract from Below, Darkpact, Jeweled Bird and every card that plays for ante stay out of your deck.",
		"The cards that play for ante may go in your deck."],
	["NoMulligans", "Mulligans", Handicaps.NO_MULLIGANS,
		"You keep the hand you are dealt in every duel.",
		"The Campaign Settings' mulligan in every duel."],
	["NoPowerNine", "Power Nine", Handicaps.NO_POWER_NINE,
		"Black Lotus, the Moxen, Ancestral Recall, Time Walk and Timetwister stay out of your deck.",
		"The Power Nine may go in your deck."],
	["NoHypnoticSpecter", "Hypnotic Specter", Handicaps.NO_HYPNOTIC_SPECTER,
		"Hypnotic Specter stays out of your deck.", "Hypnotic Specter may go in your deck."],
	["NoDarkRitual", "Dark Ritual", Handicaps.NO_DARK_RITUAL,
		"Dark Ritual stays out of your deck.", "Dark Ritual may go in your deck."],
	["Most60", "Deck size", Handicaps.MOST_60,
		"Your deck holds at most 60 cards.", "Your deck may hold as many cards as you like."],
	["OneCopy", "Copies", Handicaps.ONE_COPY,
		"One copy of each card in your deck, basic lands aside.", "The card rule decides how many copies a deck holds."],
]
## The rarity: the list's order, words and lines.
const RARITY_CHOICES: Array[String] = ["", Handicaps.PEASANT, Handicaps.PAUPER]
const RARITY_NAMES := {"": "Every rarity", Handicaps.PEASANT: "Peasant: commons and uncommons",
	Handicaps.PAUPER: "Pauper: commons only"}
const RARITY_LINES := {"": "Cards of every rarity.",
	Handicaps.PEASANT: "Only cards printed as a common or an uncommon in some set; basic lands always.",
	Handicaps.PAUPER: "Only cards printed as a common in some set; basic lands always."}
## The challenge code's row.
const CODE_LINE := "Your world seed, color, difficulty, Ironman and handicaps in one code: copy it to share, or paste a friend's and press Use. Your hero, Campaign Settings and packs stay your own."
const CODE_COPIED := "Copied. A friend pastes it here and presses Use."
const CODE_TAKEN := "Challenge taken: %s"
## Paste with no text on the clipboard ([method paste_code]).
const NOTHING_TO_PASTE := "Nothing to paste: the clipboard holds no text."
## The most letters the code's box holds: a little over the longest code a
## real list makes (the thousand longest names of the base cards and Packs
## 2–10, 11,753 letters). Text that switches script often (emoji, kana,
## Arabic between letters) is laid out a run at a time, a font looked up for
## each — about 12 ms an emoji — so the box holds no stranger's text and no
## more than this (the robustness campaign of 2026-12-07, RS-1).
const CODE_BOX_MOST := 16384
## The cards the handicaps leave ([method Handicaps.allowed_count]), and the
## word when they leave few.
const ALLOWED_LINE := "Your handicaps leave %d of the %d cards that are not lands for your deck."
const ALLOWED_ALL := "Every one of the %d cards that are not lands may go in your deck."
const ALLOWED_FEW := " Few: your first deck will be thin, its lands many."
const ALLOWED_NONE := "Your handicaps leave no card but lands for your deck: with no card to stake, your first duel ends the adventure."
const FEW := 120
## The deck's colors: the list's order and words.
const COLOR_CHOICES: Array[String] = ["", "white", "blue", "black", "red", "green", Handicaps.COLORLESS]
const COLOR_NAMES := {"": "Any colors", "white": "One color: white", "blue": "One color: blue",
	"black": "One color: black", "red": "One color: red", "green": "One color: green",
	Handicaps.COLORLESS: "Colorless only"}
const ANY_COLOR_LINE := "Your deck may hold cards of any colors."
const ONE_COLOR_LINE := "%s cards, gold cards with %s, artifacts and colorless cards; lands that make %s or no colored mana."
const COLORLESS_LINE := "Colorless cards and artifacts only; any land."
const NONE_BARRED := "No card barred by you."
const BAR_CARDS := "Bar cards..."
const CARDS_SAID := "Tick a card to bar it from your deck; untick it to allow it again. Lands are not listed."
const CARDS_FIND := "Find a card"
const BARRED_ONLY := "Barred only"
## A guard on the rows the list holds (every card of the base cards and
## Packs 2–10 is under 4,000).
const LIST_MOST := 8000
## The pause after a key in the name box before the list is filled again.
const TYPING_PAUSE := 0.15
## How long a frame may spend making the cards' rows and reading rarities
## ahead ([method _process]), and how many rows are made between two looks
## at the clock (their words laid out together).
const STEP_BUDGET_USEC := 3000
const ROWS_A_BATCH := 40
const NOT_INSTALLED := "(not installed)"
const LIST_FULL := "Your list holds %d cards, the most it may."
const WIPE_ASK := "Allow the %s on your list again?"
const NONE_ASK := "Turn every handicap off, and allow the %s on your list again?"
## Use, when the code would take the player's list away ([method use_code]).
const USE_ASK := "Use this code, and allow the %s on your list again?"
const USE_SWAP_ASK := "Use this code, and put its list in place of the %s on your list?"

var setup: AdventureSetup
## The pack ids whose cards may be barred: the Embark's installed packs.
var packs: Array[String] = []

var _dialog: OriginalDialog
var _cards_dialog: OriginalDialog
var _boxes := {}
var _lines := {}
var _colors: OptionButton
var _rarity: OptionButton
var _allowed: Label
var _code: LineEdit
var _copy: Button
var _paste: Button
var _use: Button
## Tests: what Paste reads in place of the system's clipboard (a Callable
## answering a String); unset, the clipboard.
var clipboard_reader := Callable()
## Tests: what a middle-click in the code's box reads in place of the
## system's primary selection (Linux); unset, the selection.
var primary_reader := Callable()
## A friend's code pasted in the box ([method paste_code]), whole, as the
## game writes it: kept in the box — and what Use reads — until it is used
## or the box is edited (the robustness campaign of 2026-12-07, RS-7: a tick
## before Use put the player's own code in its place); "" otherwise.
var _pasted := ""
## The challenge row's line says something of its own (copied, taken, not a
## code) until the choices next change.
var _code_said := ""
var _bar_button: Button
var _none: Button
var _done: Button
var _find: LineEdit
var _barred_only: CheckBox
var _tree: Tree
var _count: Label
var _rows_cache: Array[Dictionary] = []
## The cards' rows made, by name: in the list or out of it, never made
## again ([method _make_rows]).
var _items := {}
## How far through [member _rows_cache] the rows are made, and the rarities
## read ahead ([method _process]).
var _made_up_to := 0
var _rarities_up_to := 0
var _typing: Timer
var _asking: OriginalDialog
## The button whose question [member _asking] is (the keys go back to it).
var _asker: Control
## The veil not seen under [member _asking]: the mouse held to the question.
var _ask_veil: Control


static func create(chosen: AdventureSetup, pack_ids: Array) -> HandicapWindow:
	var window := HandicapWindow.new()
	window.setup = chosen
	window.packs.assign(pack_ids)
	return window


func _ready() -> void:
	name = "HandicapVeil"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_build_handicaps()
	_build_cards()
	show_choices()
	# The rows are made ahead only while the handicaps are up ([method open]).
	set_process(false)


# ------------------------------------------------------- the handicaps --

func _build_handicaps() -> void:
	_dialog = OriginalDialog.create(TITLE, SIZE, "panel_dark_stone")
	_dialog.name = "HandicapWindow"
	var body := _dialog.body()
	body.add_theme_constant_override("separation", GAP)
	var said := OriginalDialog.label(Handicaps.PLAYER_SIDE, 14)
	said.name = "PlayerSide"
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = SIZE.x - 60
	said.add_theme_color_override("font_color", OriginalDialog.CHOICE_LIT)
	body.add_child(said)
	body.add_child(HSeparator.new())
	var columns := HBoxContainer.new()
	columns.name = "Columns"
	columns.add_theme_constant_override("separation", 30)
	var left := _column("CardsOut", LEFT_HEAD)
	var right := _column("DeckAndDuels", RIGHT_HEAD)
	columns.add_child(left)
	columns.add_child(right)
	body.add_child(columns)
	_allowed = OriginalDialog.label("", 14)
	_allowed.name = "AllowedCount"
	_allowed.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_allowed.custom_minimum_size.x = SIZE.x - 60
	body.add_child(_allowed)
	_bar_button = OriginalDialog.button(BAR_CARDS, Vector2(160, 28))
	_bar_button.pressed.connect(open_cards)
	_colors = _list(COLOR_CHOICES, COLOR_NAMES, choose_color)
	_rarity = _list(RARITY_CHOICES, RARITY_NAMES, choose_rarity)
	var flags := {}
	for row in FLAG_ROWS:
		flags[String(row[0])] = row
	for base in ROWS:
		var into := left if base in LEFT_ROWS else right
		match base:
			"Excluded":
				into.add_child(_row("Excluded", "Your list", _bar_button))
				_bar_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			"DeckColors":
				into.add_child(_row("DeckColors", "Deck colors", _colors))
			"Rarity":
				into.add_child(_row("Rarity", "Rarity", _rarity))
			_:
				into.add_child(_flag_row(flags[base]))
	body.add_child(HSeparator.new())
	body.add_child(_build_code_row())
	_none = _dialog.add_button("None")
	_none.name = "NoHandicaps"
	_none.custom_minimum_size.x = 120
	_none.tooltip_text = "Every handicap off."
	_none.pressed.connect(func() -> void:
		_ask_first(NONE_ASK, clear))
	_done = _dialog.add_button("Done")
	_done.name = "Done"
	_done.custom_minimum_size.x = 120
	_done.pressed.connect(close)
	add_child(_dialog)
	var ring: Array = []
	for base in ROWS:
		ring.append(_choice(base))
	ring.append_array([_code, _none, _done])
	_fence(ring)
	# The code's row: Left and Right walk the box and its three buttons.
	var across: Array[Control] = [_code, _copy, _paste, _use]
	for i in across.size():
		var here := across[i]
		here.focus_neighbor_left = here.get_path_to(across[(i - 1 + across.size()) % across.size()])
		here.focus_neighbor_right = here.get_path_to(across[(i + 1) % across.size()])
	for button in [_copy, _paste, _use]:
		(button as Control).focus_neighbor_top = (button as Control).get_path_to(_choice(ROWS[-1]))
		(button as Control).focus_neighbor_bottom = (button as Control).get_path_to(_none)
	# Tab walks the box, Copy, Paste, Use, then None (and back).
	var tabs: Array[Control] = [_code, _copy, _paste, _use, _none]
	for i in tabs.size() - 1:
		tabs[i].focus_next = tabs[i].get_path_to(tabs[i + 1])
		tabs[i + 1].focus_previous = tabs[i + 1].get_path_to(tabs[i])


## A column of rows under its heading [param heading].
func _column(base: String, heading: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.name = base
	column.custom_minimum_size.x = COLUMN_WIDTH
	column.add_theme_constant_override("separation", GAP)
	var head := OriginalDialog.label(heading, 15)
	head.add_theme_color_override("font_color", OriginalDialog.CHOICE_LIT)
	column.add_child(head)
	return column


## A list of [param keys] by [param names], choosing [param then] with the
## key.
func _list(keys: Array[String], names: Dictionary, then: Callable) -> OptionButton:
	var list := OptionButton.new()
	for key in keys:
		list.add_item(String(names[key]))
		list.set_item_metadata(list.item_count - 1, key)
	list.fit_to_longest_item = false
	list.add_theme_font_size_override("font_size", 15)
	list.item_selected.connect(func(index: int) -> void:
		then.call(String(list.get_item_metadata(index))))
	return list


## The choice of row [param base] (its box, list or button).
func _choice(base: String) -> Control:
	match base:
		"Excluded":
			return _bar_button
		"DeckColors":
			return _colors
		"Rarity":
			return _rarity
	for row in FLAG_ROWS:
		if String(row[0]) == base:
			return _boxes[String(row[2])]
	return null


## THE CHALLENGE CODE'S ROW: the code in a box (the choices' own, or a
## friend's pasted), Copy, Paste and Use, and its line.
func _build_code_row() -> Control:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	_code = OriginalDialog.text_field("SHC-…")
	_code.name = "CodeBox"
	_code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code.max_length = CODE_BOX_MOST
	_code.select_all_on_focus = true
	_code.text_submitted.connect(func(_text: String) -> void: use_code(_held_code()))
	_code.text_changed.connect(func(_text: String) -> void:
		_pasted = ""
		_code_said = ""
		_say("ChallengeCode", CODE_LINE))
	# Every way a clipboard reaches the box — Ctrl+V, a middle-click, the
	# box's own menu — goes through Paste's check ([method _paste_from]);
	# the paste guard ([TextGuard]) leaves the box to it.
	_code.set_meta(TextGuard.OWN_PASTE, true)
	_code.gui_input.connect(_code_input)
	var menu := _code.get_menu()
	for link in menu.get_signal_connection_list("id_pressed"):
		if (link["callable"] as Callable).get_object() == _code:
			menu.id_pressed.disconnect(link["callable"])
	menu.id_pressed.connect(_code_menu)
	line.add_child(_code)
	_copy = OriginalDialog.button("Copy", Vector2(100, 28))
	_copy.name = "CopyCode"
	_copy.pressed.connect(copy_code)
	line.add_child(_copy)
	# Paste, for a handheld's on-screen keyboard, which has no Paste key
	# (the smoothness campaign of 2026-12-07, F8).
	_paste = OriginalDialog.button("Paste", Vector2(100, 28))
	_paste.name = "PasteCode"
	_paste.pressed.connect(paste_code)
	line.add_child(_paste)
	_use = OriginalDialog.button("Use", Vector2(100, 28))
	_use.name = "UseCode"
	_use.pressed.connect(func() -> void: use_code(_held_code()))
	line.add_child(_use)
	return _row("ChallengeCode", "Challenge code", line)


## What Use reads: the friend's code pasted, whole ([member _pasted]), else
## the box's words.
func _held_code() -> String:
	return _pasted if _pasted != "" else _code.text


## CTRL+V (OR SHIFT+INSERT) AND A MIDDLE-CLICK IN THE CODE'S BOX, met before
## the box pastes for itself: through Paste's check ([method _paste_from]).
## A middle-click with nothing selected does nothing, as the box's own.
func _code_input(event: InputEvent) -> void:
	if not _code.editable:
		return
	if event.is_action_pressed("ui_paste", true, true):
		_code.accept_event()
		_paste_from(_clipboard(), false)
		return
	var click := event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_MIDDLE \
			and _code.middle_mouse_paste_enabled \
			and (primary_reader.is_valid() or DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD_PRIMARY)):
		_code.accept_event()
		_code.grab_focus()
		var selected := String(primary_reader.call()) if primary_reader.is_valid() \
			else DisplayServer.clipboard_get_primary()
		if selected.strip_edges() != "":
			_paste_from(selected, false)


## The code box's own menu: its Paste through Paste's check ([method
## _paste_from]), every other item the box's own.
func _code_menu(id: int) -> void:
	if id == LineEdit.MENU_PASTE:
		if _code.editable:
			_paste_from(_clipboard(), false)
		return
	_code.menu_option(id)


## The system's clipboard ([member clipboard_reader] in a test).
func _clipboard() -> String:
	return String(clipboard_reader.call()) if clipboard_reader.is_valid() else DisplayServer.clipboard_get()


## A flag's row ([constant FLAG_ROWS]): a box with its words.
func _flag_row(row: Array) -> Control:
	var box := CheckBox.new()
	box.text = String(Handicaps.NAMES[row[2]])
	box.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	for state in ["font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		box.add_theme_color_override(state, OriginalDialog.CHOICE_LIT)
	box.add_theme_font_size_override("font_size", 15)
	box.add_theme_icon_override("checked", UiChrome.check_icon(true))
	box.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	var key := String(row[2])
	box.toggled.connect(func(on: bool) -> void: choose(key, on))
	_boxes[key] = box
	return _row(String(row[0]), String(row[1]), box)


## A ROW: its name, dim, in a column of its own, beside it [param choice]
## (named [param base]; the row `<base>Row`), and under the choice its plain
## line (`<base>Line`).
func _row(base: String, words_text: String, choice: Control) -> VBoxContainer:
	var row := VBoxContainer.new()
	row.name = base + "Row"
	row.add_theme_constant_override("separation", 1)
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	var words := OriginalDialog.label(words_text, 15, true)
	words.custom_minimum_size.x = NAME_WIDTH
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_child(words)
	choice.name = base
	choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(choice)
	row.add_child(line)
	var under := HBoxContainer.new()
	under.add_theme_constant_override("separation", 10)
	var indent := Control.new()
	indent.custom_minimum_size.x = NAME_WIDTH
	under.add_child(indent)
	var said := OriginalDialog.label("", 13)
	said.name = base + "Line"
	said.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	said.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Wrapped at the width it is shown at, so the window fits its rows.
	said.custom_minimum_size.x = (SIZE.x - 60 if base == "ChallengeCode" else COLUMN_WIDTH) - NAME_WIDTH - 10
	said.mouse_filter = Control.MOUSE_FILTER_PASS
	under.add_child(said)
	row.add_child(under)
	_lines[base] = said
	return row


## Flag [param key] chosen [param on].
func choose(key: String, on: bool) -> void:
	var now := setup.handicaps.duplicate(true)
	if on:
		now[key] = true
	else:
		now.erase(key)
	_apply(now)


## The rarity chosen: "" every, [constant Handicaps.PEASANT], [constant
## Handicaps.PAUPER].
func choose_rarity(rule: String) -> void:
	var now := setup.handicaps.duplicate(true)
	now.erase(Handicaps.PAUPER)
	now.erase(Handicaps.PEASANT)
	if rule != "":
		now[rule] = true
	_apply(now)


## The deck's colors chosen: "" any, a color, [constant Handicaps.COLORLESS].
func choose_color(hue: String) -> void:
	var now := setup.handicaps.duplicate(true)
	if hue == "":
		now.erase(Handicaps.COLORS)
	else:
		now[Handicaps.COLORS] = hue
	_apply(now)


## [param card_name] barred ([param on]) or allowed again, on the player's
## list; false when the list is full ([constant Handicaps.EXCLUDED_MOST]).
func bar(card_name: String, on := true) -> bool:
	var now := setup.handicaps.duplicate(true)
	var list: Array = (now.get(Handicaps.EXCLUDED, []) as Array).duplicate()
	if on and not list.has(card_name) and list.size() >= Handicaps.EXCLUDED_MOST:
		if _count != null:
			_count.text = LIST_FULL % Handicaps.EXCLUDED_MOST
		return false
	if on and not list.has(card_name):
		list.append(card_name)
	elif not on:
		list.erase(card_name)
	now[Handicaps.EXCLUDED] = list
	_apply(now)
	return true


## Every handicap off (None).
func clear() -> void:
	_apply({})
	# The cards' page up under it: no card ticked (the robustness campaign
	# of 2026-12-07, RS-5).
	if picking():
		_fill_cards()


## Every card on the player's list allowed again (Allow all).
func allow_all() -> void:
	var now := setup.handicaps.duplicate(true)
	now.erase(Handicaps.EXCLUDED)
	_apply(now)
	_fill_cards()


func _apply(now: Dictionary) -> void:
	setup.handicaps = Handicaps.cleaned(now)
	_code_said = ""
	show_choices()
	changed.emit()


## THE CODE COPIED to the clipboard (and left in its box, selected, for a
## platform with none).
##
## An empty seed field is filled from the clock first (as the Embark fills
## it), so that the friend's world is the same one ([signal
## challenge_taken] shows it on the Embark).
func copy_code() -> void:
	if AdventureSetup.clean_seed(setup.seed_text) == "":
		setup.seed_text = AdventureSetup.time_seed_text()
		challenge_taken.emit()
	var code := ChallengeCode.of(setup)
	_pasted = ""
	_code.text = code
	DisplayServer.clipboard_set(code)
	_code_said = CODE_COPIED
	_say("ChallengeCode", _code_said)


## A FRIEND'S CODE PASTED from the clipboard into the code's box — for a
## handheld's on-screen keyboard, which has no Paste key (the smoothness
## campaign of 2026-12-07, F8) — and the keys on Use ([method _paste_from]).
func paste_code() -> void:
	_paste_from(_clipboard(), true)


## [param clip] PASTED IN THE CODE'S BOX — by Paste ([param from_button]),
## Ctrl+V, a middle-click or the box's menu. The clipboard is anyone's (a
## chat, a page): its text, cut to what a code may be ([constant
## ChallengeCode.LONGEST]), no control characters and no blanks around it,
## is read first ([method ChallengeCode.read]). A code goes in the box as the
## game writes it ([method ChallengeCode.tidy]) and stays there until it is
## used or the box is edited ([member _pasted]); Paste then puts the keys on
## Use. Anything else never reaches the box — laying out a stranger's text
## of many scripts froze the window for seconds to minutes, and a chat's
## emoji between letters could stop the game outright in the engine's text
## box (the robustness campaign of 2026-12-07, RS-1): the box keeps what it
## holds, and the line
## says why ([constant NOTHING_TO_PASTE], [constant ChallengeCode.NOT_A_CODE],
## [constant ChallengeCode.NEWER]).
func _paste_from(clip: String, from_button: bool) -> void:
	var text := clip.left(ChallengeCode.LONGEST * 2).strip_escapes().strip_edges().left(ChallengeCode.LONGEST)
	if text == "":
		_code_said = NOTHING_TO_PASTE
		_say("ChallengeCode", _code_said)
		return
	var taken := ChallengeCode.read(text)
	if taken.has("why"):
		_code_said = String(taken["why"])
		_say("ChallengeCode", _code_said)
		return
	var shown := _paste.has_focus(true)
	_pasted = ChallengeCode.tidy(text)
	_code.text = _pasted
	_code_said = ""
	_say("ChallengeCode", CODE_LINE)
	if not from_button:
		_code.caret_column = _code.text.length()
		return
	# The next step's button, its ring shown as the press's was.
	_use.grab_focus(not shown)


## THE CODE [param code] USED: read ([method ChallengeCode.read]) — a code
## that checks out puts its seed, color, difficulty, Ironman and handicaps
## on [member setup] and says so; any other words say why, and change
## nothing. A code that would take the cards on the player's list away
## (its own list another) asks first, as None and Allow all ask (the bug
## campaign of 2026-12-07): Yes takes it. True when taken.
func use_code(code: String) -> bool:
	var taken := ChallengeCode.read(code)
	if taken.has("why"):
		_code_said = String(taken["why"])
		_say("ChallengeCode", _code_said)
		return false
	var theirs := Handicaps.excluded(ChallengeCode.handicaps_of(taken))
	var own := Handicaps.excluded(setup.handicaps)
	if not own.is_empty() and own != theirs:
		_ask_first(USE_ASK if theirs.is_empty() else USE_SWAP_ASK, _take_code.bind(taken))
		return false
	_take_code(taken)
	return true


## [param taken] (a code that checked out) put on [member setup], and said.
func _take_code(taken: Dictionary) -> void:
	ChallengeCode.take(setup, taken)
	_pasted = ""
	show_choices()
	# The cards' page up under it: its ticks follow the code's list.
	if picking():
		_fill_cards()
	_code_said = CODE_TAKEN % ChallengeCode.said(taken)
	_say("ChallengeCode", _code_said)
	changed.emit()
	code_taken.emit()
	challenge_taken.emit()


## THE ROWS AS [member setup] HOLDS THEM: each box, the colors' list, every
## row's line.
func show_choices() -> void:
	if _dialog == null:
		return
	var chosen := setup.handicaps
	for row in FLAG_ROWS:
		var key := String(row[2])
		var on := Handicaps.on(chosen, key)
		(_boxes[key] as CheckBox).set_pressed_no_signal(on)
		_say(String(row[0]), String(row[3]) if on else String(row[4]))
	var hue := Handicaps.deck_color(chosen)
	_colors.select(maxi(COLOR_CHOICES.find(hue), 0))
	_say("DeckColors", color_line(hue))
	var rule := Handicaps.rarity(chosen)
	_rarity.select(maxi(RARITY_CHOICES.find(rule), 0))
	_say("Rarity", String(RARITY_LINES[rule]))
	var own := Handicaps.excluded(chosen)
	_say("Excluded", own_line(own))
	_bar_button.text = BAR_CARDS if own.is_empty() else "Bar cards... (%d)" % own.size()
	# The cards' page up: the count and the code wait for the way back
	# ([method close_cards] shows the choices again) — a tick there is not
	# worth a judgement of every card (the bug campaign of 2026-12-06).
	if picking():
		return
	_show_allowed()
	# The code of the choices — unless a friend's is being pasted in, or
	# was pasted and is not yet used ([member _pasted]).
	if not _code.has_focus() and _pasted == "":
		_code.text = ChallengeCode.of(setup)
	_say("ChallengeCode", _code_said if _code_said != "" else CODE_LINE)
	# A line grown to two: the window grows to hold its buttons.
	if _dialog.visible:
		_dialog.fit_height()
		_dialog.keep_on_screen()


## How many cards the handicaps leave, in a line ([constant ALLOWED_LINE]);
## gold when they leave few ([constant FEW]).
func _show_allowed() -> void:
	if _allowed == null or not visible:
		return
	var counted := Handicaps.allowed_count(setup.handicaps, packs)
	if counted.x == counted.y:
		_allowed.text = ALLOWED_ALL % counted.y
	elif counted.x == 0:
		_allowed.text = ALLOWED_NONE
	else:
		_allowed.text = ALLOWED_LINE % [counted.x, counted.y] + (ALLOWED_FEW if counted.x < FEW else "")
	_allowed.add_theme_color_override("font_color",
		OriginalDialog.CHOICE_LIT if counted.x < FEW else OriginalDialog.CHOICE)


func _say(base: String, text: String) -> void:
	var said: Label = _lines.get(base)
	if said != null:
		said.text = text
		said.tooltip_text = text


## What deck color [param hue] allows, in a line.
static func color_line(hue: String) -> String:
	if hue == "":
		return ANY_COLOR_LINE
	if hue == Handicaps.COLORLESS:
		return COLORLESS_LINE
	return ONE_COLOR_LINE % [hue.capitalize(), hue, hue]


## The player's own list in a line: none, or the first names and how many
## more.
static func own_line(own: Array[String]) -> String:
	if own.is_empty():
		return NONE_BARRED
	var shown := own.slice(0, 4)
	return "Barred by you: %s%s." % [", ".join(shown), "" if own.size() <= 4 else " and %d more" % (own.size() - 4)]


## THE WINDOW OPENS over the Embark, grown to its rows, the keyboard on its
## first row.
func open() -> void:
	_code_said = ""
	_pasted = ""
	visible = true
	_cards_dialog.visible = false
	_dialog.visible = true
	show_choices()
	_dialog.fit_height()
	_dialog.keep_on_screen()
	_choice(ROWS[0]).grab_focus()
	PadFocus.opened(_dialog)
	# The cards' rows made, and the rarities read, a few each frame from the
	# next ([method _process]).
	_rows_cache = _card_rows()
	_made_up_to = 0
	_rarities_up_to = 0
	set_process(true)


## Done (or Escape): the cards' page goes back to the handicaps, the
## handicaps' window closes.
func close() -> void:
	if _asking_up():
		_dismiss_ask()
		return
	if picking():
		close_cards()
		return
	visible = false
	closed.emit()


## Whether the window is up.
func shown() -> bool:
	return visible


# --------------------------------------------------------- the keys --

## THE RING STAYS IN THE WINDOW: Up and Down (and Tab) walk [param ring]
## round, Left and Right stay on a row (a list's own keys aside), as the
## Campaign Settings' window keeps its own ([method EmbarkScreen._fence_settings]).
func _fence(ring: Array) -> void:
	var count := ring.size()
	for i in count:
		var here := ring[i] as Control
		var up := ring[(i - 1 + count) % count] as Control
		var down := ring[(i + 1) % count] as Control
		here.focus_neighbor_top = here.get_path_to(up)
		here.focus_neighbor_bottom = here.get_path_to(down)
		here.focus_previous = here.get_path_to(up)
		here.focus_next = here.get_path_to(down)
		if here is Button and i >= count - 2 and count >= 2:
			var other := ring[count - 1 if i == count - 2 else count - 2] as Control
			here.focus_neighbor_left = here.get_path_to(other)
			here.focus_neighbor_right = here.get_path_to(other)
		else:
			# A box being typed in keeps its own caret keys; one only passed
			# over stays in the window (the second bug campaign of 2026-12-06:
			# Left from the name box went to the Embark under the veil).
			here.focus_neighbor_left = here.get_path_to(here)
			here.focus_neighbor_right = here.get_path_to(here)


## ESCAPE IN THE NAME BOX, met before the box keeps it for itself (as the
## trader's: [CardTradePane]): words in it cleared first, then the page
## closed.
func _input(event: InputEvent) -> void:
	if _asking_up() or not event.is_action_pressed("ui_cancel"):
		return
	# Escape in the code box, typed in or not: Done, as everywhere in the
	# window (a box being edited would keep the first Escape for itself).
	if not picking() and visible and _code != null and _code.has_focus():
		get_viewport().set_input_as_handled()
		close()
		return
	if not picking() or _find == null or not _find.has_focus():
		return
	get_viewport().set_input_as_handled()
	if _find.text != "":
		_find.text = ""
		_fill_cards()
	else:
		close_cards()


## Enter in the name box: the keys on the list's first card.
func _to_list() -> void:
	if not _typing.is_stopped():
		_typing.stop()
		_fill_cards()
	var first := _tree.get_root().get_first_child() if _tree.get_root() != null else null
	if first != null:
		first.select(0)
		_tree.grab_focus()
		_tree.scroll_to_item(first)


## [param words] (with the list's count) asked first when the player's list
## holds cards — Yes does [param then]; nothing to lose, [param then] at once.
func _ask_first(words: String, then: Callable) -> void:
	var held := Handicaps.excluded(setup.handicaps).size()
	if held == 0:
		then.call()
		return
	# One question at a time (the second bug campaign of 2026-12-06).
	if _asking_up():
		return
	_asker = get_viewport().gui_get_focus_owner() if is_inside_tree() else null
	# The mouse held to the question too, by a veil not seen (the robustness
	# campaign of 2026-12-07, RS-5: Bar cards... opened under it, a second
	# Use was dropped while Yes took the first).
	_ask_veil = Control.new()
	_ask_veil.name = "WipeVeil"
	_ask_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ask_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_ask_veil)
	_asking = OriginalDialog.create("Your list", Vector2(460, 160), "panel_dark_stone")
	_asking.name = "WipeAsk"
	var said := OriginalDialog.label(words % ("%d card%s" % [held, "" if held == 1 else "s"]), 14)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = 400
	_asking.body().add_child(said)
	var yes := _asking.add_button("Yes")
	yes.name = "WipeYes"
	yes.pressed.connect(func() -> void:
		_dismiss_ask()
		then.call())
	var no := _asking.add_button("No")
	no.name = "WipeNo"
	no.pressed.connect(_dismiss_ask)
	add_child(_asking)
	# The keys stay on the question: Yes and No, each the other's neighbour.
	for pair in [[yes, no], [no, yes]]:
		var here := pair[0] as Control
		var other := here.get_path_to(pair[1] as Control)
		for side in ["focus_neighbor_left", "focus_neighbor_right", "focus_neighbor_top",
				"focus_neighbor_bottom", "focus_next", "focus_previous"]:
			here.set(side, other)
	_asking.fit_height()
	_asking.keep_on_screen()
	no.grab_focus()


## The list's question gone, the keys back on the button that asked it.
func _dismiss_ask() -> void:
	if _asking != null and is_instance_valid(_asking):
		_asking.dismiss()
	_asking = null
	if is_instance_valid(_ask_veil):
		_ask_veil.queue_free()
	_ask_veil = null
	if is_instance_valid(_asker) and _asker.is_visible_in_tree():
		_asker.grab_focus()
	_asker = null


## Whether the list's question is up.
func _asking_up() -> bool:
	return _asking != null and is_instance_valid(_asking) and _asking.visible


# -------------------------------------------------------- the cards page --

func _build_cards() -> void:
	_cards_dialog = OriginalDialog.create(CARDS_TITLE, CARDS_SIZE, "panel_dark_stone")
	_cards_dialog.name = "BarCardsWindow"
	_cards_dialog.visible = false
	var body := _cards_dialog.body()
	body.add_theme_constant_override("separation", GAP)
	var said := OriginalDialog.label(CARDS_SAID, 14)
	said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	said.custom_minimum_size.x = CARDS_SIZE.x - 60
	body.add_child(said)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	_find = OriginalDialog.text_field(CARDS_FIND)
	_find.name = "FindCard"
	_find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# No more than the longest name a card may have: a paste of many scripts
	# is laid out a run at a time ([constant CODE_BOX_MOST]).
	_find.max_length = Handicaps.NAME_MOST
	_typing = Timer.new()
	_typing.one_shot = true
	_typing.wait_time = TYPING_PAUSE
	_typing.timeout.connect(_fill_cards)
	add_child(_typing)
	_find.text_changed.connect(func(_text: String) -> void: _typing.start())
	_find.text_submitted.connect(func(_text: String) -> void: _to_list())
	bar.add_child(_find)
	_barred_only = CheckBox.new()
	_barred_only.name = "BarredOnly"
	_barred_only.text = BARRED_ONLY
	_barred_only.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_barred_only.add_theme_color_override("font_hover_color", OriginalDialog.CHOICE_LIT)
	_barred_only.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_barred_only.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_barred_only.toggled.connect(func(_on: bool) -> void: _fill_cards())
	bar.add_child(_barred_only)
	body.add_child(bar)
	_tree = Tree.new()
	_tree.name = "CardList"
	_tree.hide_root = true
	_tree.columns = 2
	_tree.set_column_expand(1, false)
	_tree.set_column_custom_minimum_width(1, 260)
	_tree.custom_minimum_size = Vector2(CARDS_SIZE.x - 60, 340)
	_tree.add_theme_icon_override("checked", UiChrome.check_icon(true))
	_tree.add_theme_icon_override("unchecked", UiChrome.check_icon(false))
	_tree.add_theme_color_override("font_color", OriginalDialog.CHOICE)
	_tree.add_theme_color_override("font_selected_color", OriginalDialog.CHOICE_LIT)
	_tree.item_edited.connect(_on_ticked)
	body.add_child(_tree)
	_count = OriginalDialog.label("", 13)
	_count.name = "BarredCount"
	body.add_child(_count)
	var allow := _cards_dialog.add_button("Allow all")
	allow.name = "AllowAll"
	allow.custom_minimum_size.x = 120
	allow.pressed.connect(func() -> void:
		_ask_first(WIPE_ASK, allow_all))
	var back := _cards_dialog.add_button("Done")
	back.name = "CardsDone"
	back.custom_minimum_size.x = 120
	back.pressed.connect(close_cards)
	add_child(_cards_dialog)
	_fence([_find, _barred_only, _tree, allow, back])
	# One root for good: the rows are taken out of it and put back.
	_tree.create_item()


## THE CARDS' PAGE OPENS in place of the handicaps: the list filled, the
## keyboard in the name box.
func open_cards() -> void:
	_rows_cache = _card_rows()
	_made_up_to = 0
	_dialog.visible = false
	_cards_dialog.visible = true
	_fill_cards()
	_cards_dialog.fit_height()
	_cards_dialog.keep_on_screen()
	_find.grab_focus()


## Back from the cards' page to the handicaps.
func close_cards() -> void:
	_cards_dialog.visible = false
	_dialog.visible = true
	show_choices()
	_bar_button.grab_focus()


## Whether the cards' page is up.
func picking() -> bool:
	return visible and _cards_dialog != null and _cards_dialog.visible


## The names the list shows now: the name box's words in them (accents
## folded, [method CardTradePane.name_holds]), the barred ones alone under
## Barred only.
func listed() -> Array[String]:
	var out: Array[String] = []
	var look := CardTradePane.look_key(_find.text) if _find != null else ""
	var barred := Handicaps.excluded(setup.handicaps)
	var only := _barred_only != null and _barred_only.button_pressed
	for row in _rows_cache:
		var card_name := String(row["name"])
		if only and not barred.has(card_name):
			continue
		if not CardTradePane.name_holds(card_name, look):
			continue
		out.append(card_name)
		if out.size() >= LIST_MOST:
			break
	return out


## THE ROWS THE LIST SHOWS NOW ([method listed]), in its order, each ticked
## when barred: every row taken out of the list, then those it lists put
## back — the rows made once ([method _make_rows]), none made again.
func _fill_cards() -> void:
	if _tree == null:
		return
	_make_rows()
	var root := _tree.get_root()
	var barred := Handicaps.excluded(setup.handicaps)
	var ticked := {}
	for card_name in barred:
		ticked[card_name] = true
	# None chosen after, as a list made afresh had none.
	var chosen := _tree.get_selected()
	if chosen != null:
		chosen.deselect(0)
	var child := root.get_first_child()
	while child != null:
		var next := child.get_next()
		root.remove_child(child)
		child = next
	for card_name in listed():
		var item: TreeItem = _items.get(card_name)
		if item == null:
			continue
		item.set_checked(0, ticked.has(card_name))
		root.add_child(item)
	_count.text = "%d card%s barred by you" % [barred.size(), "" if barred.size() == 1 else "s"]


## The cards the page lists: every card a player may bar ([method
## Handicaps.pickable]) — and a card on the list whose pack is not installed
## now, listed still, so it can be allowed again.
func _card_rows() -> Array[Dictionary]:
	var rows := Handicaps.pickable(packs)
	var known := {}
	for row in rows:
		known[String(row["name"])] = true
	for card_name in Handicaps.excluded(setup.handicaps):
		if not known.has(card_name):
			rows.append({"name": card_name, "where": NOT_INSTALLED})
	return rows


## THE ROWS OF [member _rows_cache] MADE that are not yet ([member _items]),
## from [member _made_up_to] on — every one, or with [param until] (a
## [method Time.get_ticks_usec]) a batch at a time until then, each batch's
## words laid out at once so the page's opening does not ([method
## Tree.get_item_area_rect] measures them). A row made is put at the end of
## the list ([method _fill_cards] orders them). True when every row is made.
func _make_rows(until := -1) -> bool:
	var root := _tree.get_root()
	var made: TreeItem = null
	var batch := 0
	while _made_up_to < _rows_cache.size():
		var row := _rows_cache[_made_up_to]
		_made_up_to += 1
		var card_name := String(row["name"])
		var where := String(row["where"])
		var item: TreeItem = _items.get(card_name)
		if item != null:
			# The same card from another place now (the packs changed).
			if item.get_text(1) != where:
				item.set_text(1, where)
			continue
		item = _tree.create_item(root)
		item.set_cell_mode(0, TreeItem.CELL_MODE_CHECK)
		item.set_text(0, card_name)
		item.set_editable(0, true)
		item.set_metadata(0, card_name)
		item.set_text(1, where)
		item.set_custom_color(1, OriginalDialog.CHOICE * Color(1, 1, 1, 0.7))
		_items[card_name] = item
		made = item
		batch += 1
		if until >= 0 and batch >= ROWS_A_BATCH:
			_tree.get_item_area_rect(made, 0)
			batch = 0
			if Time.get_ticks_usec() >= until:
				return _made_up_to >= _rows_cache.size()
	if until >= 0 and made != null and batch > 0:
		_tree.get_item_area_rect(made, 0)
	return true


## Whether every row of the cards' page is made (a test).
func cards_made() -> bool:
	return _made_up_to >= _rows_cache.size() and not _rows_cache.is_empty()


## THE FRAMES WHILE THE HANDICAPS ARE UP: the cards' rows made ([method
## _make_rows]), then every card's rarity read ([method Handicaps.rarest]) —
## a few milliseconds a frame ([constant STEP_BUDGET_USEC]) — so neither the
## page's opening nor a first Pauper or Peasant waits for them. Off once
## done, and while the window is shut.
func _process(_delta: float) -> void:
	if not visible:
		set_process(false)
		return
	var until := Time.get_ticks_usec() + STEP_BUDGET_USEC
	if not _make_rows(until):
		return
	while _rarities_up_to < _rows_cache.size():
		var card_name := String(_rows_cache[_rarities_up_to]["name"])
		_rarities_up_to += 1
		if CardRegistry.has_card(card_name):
			Handicaps.rarest(card_name)
		if _rarities_up_to % ROWS_A_BATCH == 0 and Time.get_ticks_usec() >= until:
			return
	set_process(false)


## The rows out of the list are not the tree's to free: freed with the
## window.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for item: Variant in _items.values():
			if is_instance_valid(item) and (item as TreeItem).get_parent() == null:
				(item as TreeItem).free()
		_items.clear()


func _on_ticked() -> void:
	var item := _tree.get_edited()
	if item == null:
		return
	if not bar(String(item.get_metadata(0)), item.is_checked(0)):
		item.set_checked(0, false)
		return
	var barred := Handicaps.excluded(setup.handicaps)
	_count.text = "%d card%s barred by you" % [barred.size(), "" if barred.size() == 1 else "s"]
