class_name AdventureBuilder
extends DeckBuilderScreen
## THE ADVENTURE'S DECK BUILDER (the owner, 2026-10-23: *"deckbuilder for
## the player — the deck builder should be adapted to adventure mode where
## cards on the bottom are player stack accumulated during play! (Extras
## button absent, and any other conflicting buttons). We should add
## information to the top left deck name pane in the adventure deck builder
## with GOLD and amount of player gold"*). The ordinary builder over the
## hero's own cards, as the 1997 game opened its deck builder in the
## adventure (`DeckBuilderMain`, `DBFLAGS_SHANDALAR`):
##  - the Inventory is the hero's collection ([member AdventurePlayer.cards]),
##    less the copies the deck on the surface holds — the sealed pool's
##    machinery ([SealedPool]), so no deck holds more copies than the hero
##    owns;
##  - the three slots are the hero's three decks (1997 marks each owned
##    copy with the decks it is in, so a copy may be in more than one); the
##    deck in use is the one on the surface when the builder closes;
##  - no door to a card the hero does not own: no sealed dice, AutoDeck
##    pool, proxies, import, new decks, drafts or sideboard; a deck loads
##    only as a TEMPLATE, built from the hero's own cards ([constant
##    LOAD_TEMPLATE]);
##  - EXTRAS AS A FILTER OF THE HERO'S OWN CARDS (a player's report and the
##    owner, 2026-11-19: *"show like ONLY homelands or only Fallen
##    Empires"* — the set strip holds the eight 1997 sets alone): it only
##    narrows the Inventory, never adds a card; it offers only the sets
##    the hero's cards were first printed in ([method _offers_source]); its switches start
##    with every source on at each visit and are never written
##    ([method _remember_extras]), so the free builder's stay its own;
##  - the title slab says the deck's name — a click renames it (the owner:
##    *"the deck 1 name can also be renamed"*), and the hero keeps the name
##    with the deck — and the hero's gold in words, "GOLD: %d", as the 1997
##    builder's title field said it (`@GOLDTITLE`);
##  - the duplicate limit counts Tome of Enlightenment.
## Done, or Escape's Return to the world, writes the decks back to the
## hero ([method write_back]) and closes it ([signal closed]).
##
## OUTDOORS IT ONLY LOOKS (the owner, 2026-10-23: *"Implement the same
## 1997 here … it could only be edited in towns, or outdoors with
## Conjurer's Will"*). 1997 opened the builder three ways
## (`DeckBuilderMain(…, 1, flags)`, flag 1 letting cards move, flag 2
## selling): the spellbook, F1, with neither (`adventure_input.c` 368) —
## the decks to look at, nothing to change; Conjurer's Will with cards
## moving (444); a town's Edit deck/Sell cards with both (visitLocation.c
## 1030). [member looking] is the first: every change — a card in or out,
## a drag, Clear, Restore, Copy deck to, the name and the notes — says where
## the deck is changed instead, and Done writes nothing back. [Ours: 1997's
## F1 cast Conjurer's Will itself when the hero owned it, risking an amulet
## unasked; here the spellbook only looks, and the cast is the World
## Magic's own (its key, 1, or its icon).]
##
## OPENED IN A TOWN ("Edit deck/Sell cards", [member sell_site]) it also
## sells, as the 1997 builder did there (`DeckBuilderMain` with selling,
## `SellPrice` 004f1bcc): Sell takes one copy of the card on show — one in
## no deck first, never the deck's own — for the town's price
## ([method CardShop.sell_price_at]), the gold on the title slab at once.
## A right-click on an Inventory card offers it too, in 1997's words
## (`@SELLCARD`, "Sell Card for %d" — the horizontal list's own mini-menu,
## `wndproc_HorzListClass`, deckdll 0x1002887e in the matching
## decompilation), and asks 1997's "How many to Sell?" (`@NUMBERTOSELL`)
## when more than one copy may go ([method _ask_sell]).
## [QoL] SELL SELLS THE CARD CHOSEN, BY NAME (smoothness campaign of
## 2026-12-01, sa-1): the showcase follows every card the pointer crosses,
## and Sell sold the card on show — on its way to the button the pointer
## crossed others, and Sell sold the last of them, unasked and for good.
## The card to sell is now the one the pointer rested on ([constant
## SELL_REST], the world's pointer rest) or the keys stood on, and the
## button names it — "Sell Aladdin for 120" ([constant SELL_NAMED]); the
## showcase and the worth strip follow the pointer as before.
##
## WHAT THE ADVENTURE KEEPS, ALL ON THIS SCREEN (the owner, 2026-10-28:
## *"check that money (gold) and other Adventure relevant functionality is
## in the Adventure deck builder!"*): the gold on the title slab; selling
## and the prices (the worth strip, the Sell button, the card's own menu);
## the copy rule the deck is judged by and, under the Classic MTG rules,
## the Embark's ban list, named at the foot of the worth strip ([method
## rule_line]); the card hold — the bag's count against its 500 under the
## 1997 hold ([method hold_line]); the three decks and the deck in use
## (the starred slot, said on each slot's tooltip); 1997's two colour moves
## of `@DECKSURFACE_ADVENTURE`.

## The builder is done: the decks are written back to the hero.
signal closed
## The game is to end (Exit game, the window's close): the decks written
## back, the world saves and quits.
signal exit_requested

const ALLOWED: Array[String] = ["Consolidate duplicate cards", "Clear deck", "Restore deck",
	"Sort deck", "Stats", "Music", "Sound Effects", "Extra Cards", "Move by color into deck",
	"Move by color out of deck", "Filters", "Undo", "Redo", "Big cards", DRAG_COMMAND, "Copy deck to", "Deck notes",
	"Save deck", SAVE_TEMPLATE, LOAD_TEMPLATE, "Export deck", "Exit deck builder"]
## What the builder offers when it only looks: the views, nothing that
## changes a deck.
const LOOK_ALLOWED: Array[String] = ["Consolidate duplicate cards", "Sort deck", "Stats", "Music",
	"Sound Effects", "Filters", "Big cards", SAVE_TEMPLATE, "Export deck", "Exit deck builder"]
## Said when a change is asked of a builder that only looks, and kept in
## the well while it does ([method _resting_line]). One line at the shipping
## 1280 × 800: 283 of the well's 292 px, measured in the running game — the
## whole sentence ran off the well's edge.
const LOOK_ONLY := "Look only: edit in a town or with Conjurer's Will."
## The whole reason, on the well's tooltip (and in the Help's "Your deck").
const LOOK_WHY := "Out here you may only look at your decks: change them in a town's Edit deck/Sell cards, or with Conjurer's Will."
const BACK_TO_WORLD := "Return to the world"
const NOT_HERE := "The adventure's decks are built from your own cards."
## Said when an artwork is chosen: the hero's decks keep no printing.
const NO_ARTWORK := "The adventure's decks keep no choice of artwork."
## The Extras button's tip here: a filter of the hero's cards (the class doc).
const EXTRAS_TIP := "Show your cards by set: the 1997 cards, a pack, or one set alone"
## The 1997 adventure builder's title field (`@GOLDTITLE`).
const GOLD_TITLE := "GOLD: %d"
## The 1997 adventure builder's line on a card's mini-menu in a town
## (`@SELLCARD`), and its question when more than one copy may go
## (`@NUMBERTOSELL`).
const SELL_CARD := "Sell Card for %d"
## The Sell button with the card it sells ([method _price_sell]), and how
## long the pointer rests on a card before Sell is for it, in seconds.
const SELL_NAMED := "Sell %s for %d"
const SELL_REST := 0.15
const NUMBER_TO_SELL := "How many to Sell?"
## The card hold on the worth strip ([method hold_line]): the bag
## against its 500 under the 1997 hold, the count alone without one.
const HOLD_LINE := "Your cards: %d of %d"
const HOLD_LINE_UNLIMITED := "Your cards: %d"
## The copy rule on the worth strip ([method rule_line]): the 1997
## deck builder's (`check_card_count`), with Tome of Enlightenment's, and
## the Classic MTG rules under the Embark's ban list.
const RULE_1997 := "Copies: 3 of a card, 4 from 59 cards"
const RULE_1997_TOME := "Copies: 4 of a card, any from 59 cards"
const RULE_CLASSIC := "Copies: Classic MTG rules, %s list"
## Each slot's tooltip: the deck in use, as 1997's starred slot meant it.
const SLOT_TIP := "Your deck %d of three: the deck on show when you leave is the one you duel with."
const SLOT_TIP_LOOKING := "Your deck %d of three: you duel with Deck%d."
## The worth strip before a card is pointed at.
const WORTH_HEADING := "What a card is worth"
const WORTH_PROMPT := "Point at a card to see what the places pay for it."
## The strip's lettering in from its field's edges.
const WORTH_INSET := 10.0

var player: AdventurePlayer
## The town the builder was opened in, which buys cards; -1 for none.
var sell_site := -1
## Opened outdoors with the spellbook (F1): the decks to look at only.
var looking := false
## The opener's word on leaving with a deck slot on show: see [method
## _refused_leave]. Unset, nothing is asked.
var can_leave := Callable()
var _gold: Label
var _written := false
var _sell_button: Button
## The card Sell sells ("" none yet) — the one rested on, not every card the
## pointer crosses ([constant SELL_REST]) —, the card on show waiting for
## its rest, and the rest's clock.
var _sell_card := ""
var _sell_waiting := ""
var _sell_rest: Timer
## Whether a key is being heard ([method _input]), and whether the card
## waiting for its rest was put on show by one (the Inventory's arrows: no
## pointer rests there).
var _keying := false
var _waiting_by_key := false
## The worth strip ([method _build_sideboard_area]): its card's name and
## its lines, and the card it tells of ("" for none yet).
var _worth: VBoxContainer
var _worth_title: Label
var _worth_lines: Array[Label] = []
var _worth_card := ""
## The strip's foot line: the card hold and the copy rule ([method keeps_text]).
var _keeps: Label
## The handicaps' warning, whole, on the strip while it holds ([method
## _show_stakes]), and the warning last said there ("" for none).
var _stakes_line: Label
var _stakes_said := ""
## While `Move by color into deck` runs, the handicaps that kept a copy out,
## by name, in the order met (null otherwise; [method _move_in_note]).
var _move_kept_out: Variant = null


func _ready() -> void:
	# Made in code, not from the builder's full-rect .tscn: offsets too, or
	# the surface stays 0 × 0.
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	super._ready()
	if looking:
		_say(LOOK_ONLY)
		_status_label.tooltip_text = LOOK_WHY
		_status_label.mouse_filter = Control.MOUSE_FILTER_PASS
	else:
		_say("Your cards: %d · in this deck %d" % [player.cards.size(), deck.total()])
		var beyond := false
		for slot in SLOTS:
			if beyond_total(slot) > 0:
				_say(BEYOND % [slot + 1, beyond_total(slot)], true)
				beyond = true
				break
		# The handicaps' last stakes (the owner, 2026-12-07: "Make the ante
		# warning B !"; [method DeckRescue.stake_warning]), whole on the worth
		# strip while they hold ([method _show_stakes]).
		var warn := DeckRescue.stake_warning(player)
		_show_stakes(warn)
		if warn != "" and not beyond:
			_say(warn, true)


## THE HERO'S DECKS AND CARDS GO IN BEFORE THE FIRST FILL (the fix pass of
## 2026-10-23, h5-10: each F1 froze the world for 0.2-0.5 s). Put in place
## after `super._ready()`, as they were, they came after the builder had
## filtered, sorted and drawn the WHOLE LIBRARY — every card the game has,
## 120 ms with every card pack on — and the hero's cards were then walked
## twice more. Here the deck area and the Inventory are each filled once,
## by the screen's own first [method refresh], from the hero's decks and
## the hero's cards.
func _before_first_fill() -> void:
	var pool := SealedPool.new()
	pool.counts = owned_counts(player)
	_beyond.clear()
	for i in SLOTS:
		var model := DeckModel.new()
		model.deck_name = deck_title(player, i)
		model.notes = player.deck_notes[i] if i < player.deck_notes.size() else ""
		var held := in_deck(player, i)
		var beyond := {}
		for card_name in held:
			for copy in int(held[card_name]):
				# A deck past what the builder holds ([constant
				# DeckModel.MAX_TOTAL], [constant DeckModel.MAX_UNIQUE]):
				# the copies it cannot show stay in the deck ([member _beyond]).
				if model.add(card_name) != "" and CardRegistry.has_card(card_name):
					beyond[card_name] = int(beyond.get(card_name, 0)) + 1
		_beyond.append(beyond)
		_slots[i] = model
		_slot_dirty[i] = false
	_slot = clampi(player.current_deck, 0, SLOTS - 1)
	deck = _slots[_slot]
	_dirty = false
	# In force, not drawn: the first fill draws it.
	_put_pool_in_force(pool)
	# The Rarity filter's Restricted and Banned under the Classic MTG rules
	# are the Embark's ban list, the one the Extra Cards box judges by (the
	# 0.50.65 bug campaign, k6-4); under 1997's copy rule, the tournament
	# lists as everywhere else.
	filter.ban_list = ClassicBans.key_of(player.ban_list) \
		if player.card_rule == AdventurePlayer.RULE_CLASSIC else ""
	var load_button := _command_row.get_node_or_null(^"LoadButton") as Control
	if load_button != null:
		load_button.hide()
	var extras := _command_row.get_node_or_null(^"ExtrasButton") as Control
	if extras != null:
		extras.tooltip_text = EXTRAS_TIP
	_dice_button.hide()
	_pool_button.hide()
	_variant_button.hide()
	_build_gold()
	for i in _slot_buttons.size():
		_slot_buttons[i].tooltip_text = SLOT_TIP_LOOKING % [i + 1, _slot + 1] if looking \
			else SLOT_TIP % (i + 1)
	_build_handicap_button()
	if sell_site >= 0:
		_sell_button = OriginalDialog.button("Sell", Vector2(150, COMMAND_BAR_H))
		_sell_button.name = "SellButton"
		# Its width as it was: a long name ends in "…", whole on the tip.
		_sell_button.clip_text = true
		_sell_button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_sell_button.disabled = true
		_sell_button.pressed.connect(func() -> void:
			if _sell_card != "":
				sell(_sell_card))
		_sell_rest = Timer.new()
		_sell_rest.name = "SellRest"
		_sell_rest.one_shot = true
		_sell_rest.wait_time = SELL_REST
		_sell_rest.timeout.connect(_sale_rested)
		add_child(_sell_rest)
		_command_row.add_child(_sell_button)
		_command_row.move_child(_sell_button, _command_row.get_node("DoneButton").get_index())
	# Laid out again with the dice and the pool hidden: the row takes their
	# room ([method DeckBuilderScreen._layout]), and Done stays in the window
	# beside the town's Sell.
	_layout()


# --------------------------------------------- the handicaps' button --

## THE HANDICAP BUTTON (the owner, 2026-12-28: "if handicaps is on lets have a
## handicap small button appear - if it is on all barred cards should be black
## and white"). In the command bar beside Cost, for a hero with handicaps and
## nobody else; pressed, every card the handicaps bar from the deck
## ([method Handicaps.refusal]) is drawn in black and white, in the deck and in
## the Inventory. It only shows: what the deck may hold is decided as before.
## Off until pressed, and remembered.
const HANDICAP_SETTING := "adventure_handicap_grey"
const HANDICAP_BUTTON := "Handicap"
const HANDICAP_BUTTON_TIP := "Show the cards your handicaps keep out of the deck in black and white.\n\nYour handicaps:\n%s"
const HANDICAP_ON := "Black and white: the cards your handicaps bar"
const HANDICAP_OFF := "Every card in color"
const HANDICAP_DONE_WIDTH := 90.0
var _handicap_button: Button = null


func _build_handicap_button() -> void:
	if player.handicaps.is_empty():
		return
	_handicap_button = OriginalDialog.button(HANDICAP_BUTTON, Vector2(78, COMMAND_BAR_H))
	_handicap_button.name = "HandicapButton"
	_handicap_button.toggle_mode = true
	_handicap_button.tooltip_text = HANDICAP_BUTTON_TIP % Handicaps.words(player.handicaps)
	_handicap_button.set_pressed_no_signal(bool(Settings.get_value(HANDICAP_SETTING, false)))
	_handicap_button.toggled.connect(_on_handicap_toggled)
	_command_row.add_child(_handicap_button)
	_command_row.move_child(_handicap_button, _cost_button.get_index() + 1)
	# Its room on the full bar of a town's builder comes from Done, the widest.
	(_command_row.get_node("DoneButton") as Control).custom_minimum_size.x = HANDICAP_DONE_WIDTH
	for area: CardArea in [_deck_area, _inventory]:
		area.grey_for = _is_greyed


func _on_handicap_toggled(on: bool) -> void:
	Settings.set_value(HANDICAP_SETTING, on)
	for area: CardArea in [_deck_area, _inventory]:
		area.refresh_grey()
	_say(HANDICAP_ON if on else HANDICAP_OFF)


## Is [param card_name] drawn in black and white now?
func _is_greyed(card_name: String) -> bool:
	return _handicap_button != null and _handicap_button.button_pressed \
		and Handicaps.refusal(player.handicaps, card_name) != ""


# --------------------------------------------------- the hero's cards --

## `{name: copies}` the hero owns.
static func owned_counts(hero: AdventurePlayer) -> Dictionary:
	var counts := {}
	for card in hero.cards:
		var card_name := String((card as Dictionary).get("card", ""))
		if card_name != "":
			counts[card_name] = int(counts.get(card_name, 0)) + 1
	return counts


## `{name: copies}` in the hero's deck [param slot] (0–2).
static func in_deck(hero: AdventurePlayer, slot: int) -> Dictionary:
	var counts := {}
	for card in hero.cards:
		var entry := card as Dictionary
		if (entry.get("decks", []) as Array).has(slot):
			var card_name := String(entry.get("card", ""))
			counts[card_name] = int(counts.get(card_name, 0)) + 1
	return counts


## The name deck [param slot] goes by.
static func deck_title(hero: AdventurePlayer, slot: int) -> String:
	var titled := String(hero.deck_names[slot]) if slot < hero.deck_names.size() else ""
	return titled if titled != "" else "Deck %d" % (slot + 1)


## THE COPIES THE BUILDER COULD NOT SHOW, a deck each: card → how many. A
## deck may hold more than the builder does (cards won go into the deck in
## use); those copies were dropped unsaid on opening and so taken out of the
## deck on leaving. They stay in their deck ([method write_back]) and the
## status line says so ([constant BEYOND]).
var _beyond: Array[Dictionary] = []
const BEYOND := "Deck %d holds %d more cards than the deck builder can show: they stay in the deck."


func beyond_of(slot: int, card_name: String) -> int:
	return int(_beyond[slot].get(card_name, 0)) if slot < _beyond.size() else 0


func beyond_total(slot: int) -> int:
	var sum := 0
	if slot < _beyond.size():
		for card_name in _beyond[slot]:
			sum += int(_beyond[slot][card_name])
	return sum


## THE DECKS BACK TO THE HERO: each owned copy marked with the decks that
## hold it (the first copies of a card go to the decks first), the deck on
## the surface the deck in use, the names kept.
func write_back() -> void:
	if looking:
		return
	_slots[_slot] = deck
	var copies := {}
	for i in player.cards.size():
		var card_name := String((player.cards[i] as Dictionary).get("card", ""))
		if not copies.has(card_name):
			copies[card_name] = []
		(copies[card_name] as Array).append(i)
	for card_name in copies:
		# A card the game does not know now (its pack switched off) was
		# never on the surface: its copies keep the decks they were in.
		if not CardRegistry.has_card(card_name):
			continue
		var held: Array = copies[card_name]
		for k in held.size():
			var decks: Array[int] = []
			for slot in SLOTS:
				if k < (_slots[slot] as DeckModel).count_of(card_name) + beyond_of(slot, card_name):
					decks.append(slot)
			player.cards[held[k]]["decks"] = decks
	player.current_deck = _slot
	for slot in SLOTS:
		var title := (_slots[slot] as DeckModel).deck_name
		player.deck_names[slot] = "" if title == "Deck %d" % (slot + 1) else title
		player.deck_notes[slot] = (_slots[slot] as DeckModel).notes
	player.settle_lost()
	_written = true


# ------------------------------- the cards lost from this deck --

## WHAT THIS DECK LOST (GitHub issue #60, 2027-01-01: a player could not find
## which card the ante had taken, to put another in): "Lost from this deck:
## Shapeshifter" in the worth strip's free room, where the handicaps' warning
## stands — that one first, when both have something to say —, its tooltip
## who took each and when ([member AdventurePlayer.lost_cards]). A name goes
## as the deck holds as many copies again; Forget, beside it, lets them all
## go. Looking only, the line is there to read and Forget is not.
const LOST_LINE := "Lost from this deck: %s"
const LOST_TIP := "%s, day %d: lost to %s"
const LOST_TIP_PLAIN := "%s, day %d"
const FORGET := "Forget"
const FORGET_TIP := "Take this line away: you will not put these cards back"
var _lost_row: HBoxContainer
var _lost_line: Label
var _forget: LinkButton


func _build_lost(room: Control) -> void:
	_lost_row = HBoxContainer.new()
	_lost_row.name = "LostRow"
	_lost_row.add_theme_constant_override("separation", 14)
	_lost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lost_row.anchor_right = 1.0
	_lost_row.anchor_top = 0.5
	_lost_row.anchor_bottom = 0.5
	_lost_row.grow_vertical = Control.GROW_DIRECTION_BOTH
	_lost_row.hide()
	_lost_line = _well_label(15, false)
	_lost_line.name = "LostLine"
	_lost_line.add_theme_color_override("font_color", WELL_WARNING)
	_lost_line.remove_theme_color_override("font_shadow_color")
	_lost_line.add_theme_constant_override("shadow_offset_x", 0)
	_lost_line.add_theme_constant_override("shadow_offset_y", 0)
	_lost_line.clip_text = true
	_lost_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lost_line.mouse_filter = Control.MOUSE_FILTER_PASS
	_lost_row.add_child(_lost_line)
	# A link, as high as the words: a button's frame would cover the lines
	# above and under it.
	_forget = LinkButton.new()
	_forget.text = FORGET
	_forget.focus_mode = Control.FOCUS_ALL
	_forget.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_forget.add_theme_font_override("font", _lost_line.get_theme_font("font"))
	_forget.add_theme_font_size_override("font_size", _lost_line.get_theme_font_size("font_size"))
	_forget.name = "ForgetLost"
	_forget.tooltip_text = FORGET_TIP
	_forget.pressed.connect(func() -> void:
		player.forget_lost(_slot)
		for step in _undo_steps + _redo_steps:
			step.erase(LOST_STEP)
		_show_lost())
	_lost_row.add_child(_forget)
	room.add_child(_lost_row)


## The cards deck [param slot] lost and, as it stands on the surface, has not
## back: a record's own `had` against the copies the deck holds now.
func lost_here(slot: int) -> Array:
	if player == null or slot >= _slots.size() or not _slots[slot] is DeckModel:
		return []
	var model: DeckModel = deck if slot == _slot and deck != null else _slots[slot]
	return player.lost_cards.filter(func(row: Dictionary) -> bool: return int(row["deck"]) == slot \
		and model.count_of(String(row["card"])) + beyond_of(slot, String(row["card"])) < int(row["had"]))


## The line's words for the deck on the surface, "" when it lost none.
func lost_line() -> String:
	var names := PackedStringArray()
	for row: Dictionary in lost_here(_slot):
		names.append(String(row["card"]))
	return LOST_LINE % ", ".join(names) if not names.is_empty() else ""


func _show_lost() -> void:
	if _lost_row == null:
		return
	var line := lost_line()
	_lost_row.visible = line != "" and _stakes_said == ""
	if not _lost_row.visible:
		return
	_lost_line.text = line
	var who := PackedStringArray()
	for row: Dictionary in lost_here(_slot):
		who.append(LOST_TIP % [row["card"], row["day"], row["foe"]] if String(row["foe"]) != ""
			else LOST_TIP_PLAIN % [row["card"], row["day"]])
	_lost_line.tooltip_text = "\n".join(who)
	_forget.visible = not looking
	# The words as wide as they are, Forget right after them, both in the strip.
	var wide := _lost_line.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1,
		_lost_line.get_theme_font_size("font_size")).x + 4.0
	var most := _worth.size.x - (_forget.get_combined_minimum_size().x + 14.0 if _forget.visible else 0.0)
	_lost_line.custom_minimum_size.x = maxf(0.0, minf(ceilf(wide), most))


# ------------------------------------------------------- the gold --

## The hero's gold on the title slab, under the deck's name, in words
## only (the owner: *"remove the gold icon from deck builder — only
## writing"*).
func _build_gold() -> void:
	_header_label.anchor_bottom = 0.62
	_header_label.offset_bottom = 0
	_header_label.add_theme_font_size_override("font_size", 16)
	_gold = OriginalDialog.label("", 15, true)
	_gold.name = "Gold"
	_gold.anchor_top = 0.56
	_gold.anchor_right = 1.0
	_gold.anchor_bottom = 1.0
	_gold.offset_bottom = -3
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gold.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_gold.add_theme_color_override("font_color", WorldHud.GOLD)
	_gold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_slab.add_child(_gold)


func refresh() -> void:
	super.refresh()
	# Stats has just said the deck's count: a hundred cards widen it.
	_fit_the_row()
	if _gold != null and player != null:
		_gold.text = GOLD_TITLE % player.gold
		_header_slab.tooltip_text = "%s\nGold: %d\n\nDeck Info — name this deck" % [deck.deck_name, player.gold]
	# The foot of the worth strip: the bag and the rule the deck answers
	# to, always in view.
	if _keeps != null and player != null:
		_keeps.text = keeps_text()
		# The hero's handicaps, in full on the line's tooltip.
		_keeps.tooltip_text = HANDICAPS_TIP % Handicaps.words(player.handicaps) \
			if not player.handicaps.is_empty() else ""
		_keeps.mouse_filter = Control.MOUSE_FILTER_PASS if _keeps.tooltip_text != "" else Control.MOUSE_FILTER_IGNORE
		# Warm from the 450 the spoils warn at ([constant
		# AdventurePlayer.BAG_WARN]): the bag is nearly full.
		_keeps.add_theme_color_override("font_color", WELL_WARNING if bag_nearly_full() else WELL_INK)
	_show_lost()
	# After every change to the decks the worth strip's counts, and the Sell
	# button beside them, are read again (a card taken out may be sold now).
	if _worth_card != "":
		_show_worth(_worth_card)
	_price_sell()


func gold_text() -> String:
	return _gold.text if _gold != null else ""


## THE CARD HOLD on this screen (the Embark's "1997 card hold limit" /
## "Unlimited card hold", [member AdventurePlayer.card_hold]): every card the
## hero owns against the bag's [constant AdventurePlayer.BAG_MOST], or the
## count alone when the bag has no limit.
func hold_line() -> String:
	if player.bag_limited():
		return HOLD_LINE % [player.cards.size(), AdventurePlayer.BAG_MOST]
	return HOLD_LINE_UNLIMITED % player.cards.size()


## Whether the bag holds the 450 cards from which the spoils warn of a full
## bag (the 1997 card hold only).
func bag_nearly_full() -> bool:
	return player.bag_limited() and player.cards.size() >= AdventurePlayer.BAG_WARN


## The worth strip's foot line: [method hold_line] and [method rule_line] —
## and "Handicaps" when the hero has any ([Handicaps]; their words on the
## line's tooltip).
func keeps_text() -> String:
	var line := "%s · %s" % [hold_line(), rule_line()]
	return line + " · Handicaps" if not player.handicaps.is_empty() else line


const HANDICAPS_TIP := "Your handicaps (chosen at the Embark) decide what this deck may hold:\n%s"
## After `Move by color into deck`'s count ([method _move_in_note]): "s" or
## "", and the handicaps that kept copies out.
const MOVE_KEPT_OUT := " — your handicap%s kept the rest out (%s)"


## THE COPY RULE the decks are judged by ([method _copy_rule]): the 1997
## deck builder's under the first two card rules, with Tome of
## Enlightenment's allowance when the hero owns it; under the Classic MTG
## rules, the Embark's ban list by its Embark name.
func rule_line() -> String:
	if player.card_rule == AdventurePlayer.RULE_CLASSIC:
		return RULE_CLASSIC % String(EmbarkScreen.BAN_NAMES.get(
			ClassicBans.key_of(player.ban_list), player.ban_list))
	return RULE_1997_TOME if _with_tome() else RULE_1997


# ------------------------------------------------------------ selling --

## The card on show — the one under the mouse — and what it is worth, on
## the worth strip; once the pointer rests on it, on the Sell button in a
## town ([method _sale_rested]).
func _show_in_showcase(data: CardData) -> void:
	super._show_in_showcase(data)
	# The hero's decks keep no printing ([method _choose_printing]): the
	# artwork picker the Showcase offers elsewhere stays away.
	_variant_button.visible = false
	_show_worth(data.card_name)
	if _sell_rest != null:
		_sell_waiting = data.card_name
		_waiting_by_key = _keying
		_sell_rest.start()


## THE POINTER HAS RESTED on the card on show — still over the cards, not
## gone on to the buttons (the showcase keeps the last card it crossed) —,
## or the keys stood on it: Sell is for it, by name.
func _sale_rested() -> void:
	if _sell_waiting == "":
		return
	var over := get_viewport().gui_get_hovered_control() if is_inside_tree() else null
	var on_cards := false
	for area: Control in [_inventory, _deck_area, _sideboard_area]:
		if area != null and over != null and (area == over or area.is_ancestor_of(over)):
			on_cards = true
	var waiting := _sell_waiting
	_sell_waiting = ""
	if on_cards or _waiting_by_key:
		sell_target(waiting)


## THE CARD SELL SELLS: [param card_name], named on the button ([method
## _price_sell]); "" none.
func sell_target(card_name: String) -> void:
	_sell_card = card_name
	_price_sell()


## A key heard by the screen ([method DeckBuilderScreen._input]): a card the
## Inventory's arrows put on show is the one to sell once it rests there.
func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	_keying = key != null and key.pressed
	super._input(event)
	_keying = false


## The Sell button as [member _sell_card] stands: "Sell Aladdin for 120",
## "Sell Aladdin" closed while no copy may go, "Sell" closed before any card
## is rested on. ([param _card_name] is the card the caller had in hand;
## the button tells of the card it sells.)
func _price_sell(_card_name := "") -> void:
	if _sell_button == null:
		return
	if _sell_card == "":
		_sell_button.text = "Sell"
		_sell_button.tooltip_text = ""
		_sell_button.disabled = true
		return
	var spare := _spare_copy(_sell_card) >= 0
	_sell_button.text = SELL_NAMED % [_sell_card, CardShop.sell_price_at(player, sell_site, _sell_card)] \
		if spare else "Sell %s" % _sell_card
	_sell_button.tooltip_text = _sell_button.text
	_sell_button.disabled = not spare


## SELL [param count] copies of [param card_name] to the town, one at a
## time: one in no deck first, else one in another deck (it leaves that
## deck), never one the deck on the surface holds — so fewer go when fewer
## may. The gold they bring, 0 when nothing was sold; a sale is heard
## ([constant DeckAudio.CUE_SELL]).
func sell(card_name: String, count := 1) -> int:
	if sell_site < 0:
		return 0
	var gold := 0
	var sold := 0
	for _i in maxi(count, 1):
		var at := _spare_copy(card_name)
		if at < 0:
			break
		var price := CardShop.sell_price_at(player, sell_site, card_name)
		player.cards.remove_at(at)
		player.gold += price
		gold += price
		sold += 1
	if sold == 0:
		_say("Every %s you own is in this deck: take one out to sell it." % card_name, true)
		return 0
	var left := 0
	for card in player.cards:
		if String((card as Dictionary).get("card", "")) == card_name:
			left += 1
	if left > 0:
		sealed.counts[card_name] = left
	else:
		sealed.counts.erase(card_name)
	# Every deck that holds more than the copies left gives one up — the
	# decks in the slots, and every deck Undo, Redo or Restore deck would
	# put back (else a sold card came back on the surface until Done).
	var models: Array[DeckModel] = []
	for slot in SLOTS:
		models.append(deck if slot == _slot else _slots[slot])
	models.append_array(_history_models())
	if _cleared != null:
		models.append(_cleared)
	for model in models:
		while model.count_of(card_name) > left:
			model.remove(card_name)
	# A step the trim left changing nothing goes (the 0.50.65 bug campaign,
	# k2-3): Redo after "Add Mahamoti Djinn", undone and the Djinn sold,
	# said "Redone" and changed nothing.
	_drop_idle_steps()
	_drawn_revision = -1
	refresh()
	_refresh_inventory()
	_price_sell(card_name)
	_show_worth(card_name)
	_audio.play(DeckAudio.CUE_SELL)
	var said := "Sold %s for %d gold." % [card_name, gold] if sold == 1 \
		else "Sold %d %s for %d gold." % [sold, card_name, gold]
	# The handicaps' last stakes (the owner, 2026-12-07; [method
	# DeckRescue.stake_warning]): a sale can take one of them. The sale's
	# words first, the warning after them — and the warning whole on the
	# worth strip (the smoothness campaign of 2026-12-07, smoothshell F1),
	# so the well's one line at 1280 × 800 tells of the sale.
	var warn := DeckRescue.stake_warning(player)
	_show_stakes(warn)
	_say(said if warn == "" else "%s %s" % [said, warn], warn != "")
	return gold


## How many copies of [param card_name] may be sold here: those the deck on
## show does not hold ([method sell]); 0 outside a town.
func sellable(card_name: String) -> int:
	if sell_site < 0:
		return 0
	return maxi(int(owned_counts(player).get(card_name, 0)) - deck.count_of(card_name), 0)


## SELL FROM THE CARD'S OWN MENU: one copy at once, or — when more than one
## may go — 1997's "How many to Sell?" first (`show_dialog_sellxcards`,
## `@NUMBERTOSELL`), the number from one to every copy outside the deck on
## show, the price of one beside it.
func _ask_sell(card_name: String) -> void:
	var most := sellable(card_name)
	if most <= 1:
		sell(card_name)
		return
	if _dialog_busy():
		return
	var price := CardShop.sell_price_at(player, sell_site, card_name)
	var dialog := OriginalDialog.create(NUMBER_TO_SELL, Vector2(400, 220))
	dialog.set_meta("sell_count", card_name)
	dialog.body().add_child(OriginalDialog.label(
		"%s: %d gold each, %d to sell" % [card_name, price, most], 14))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(OriginalDialog.label("Number", 14))
	var spin := OriginalDialog.field(80.0)
	spin.min_value = 1
	spin.max_value = most
	spin.value = 1
	row.add_child(spin)
	dialog.body().add_child(row)
	var sell_button := dialog.add_button("Sell")
	sell_button.pressed.connect(func() -> void:
		dialog.dismiss()
		sell(card_name, int(spin.value)))
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	# ENTER IN THE NUMBER SELLS (the 0.50.65 bug campaign, k2-4), as 1997's
	# dialog took it for OK (`show_dialog_sellxcards` → `dlgproc_AskX`, a
	# Windows dialog whose OK is its default button): it only set the number
	# and the Sell button still had to be clicked. The number typed is taken
	# first ([method SpinBox.apply]), so "2" and Enter sells two.
	spin.get_line_edit().text_submitted.connect(func(_text: String) -> void:
		spin.apply()
		sell_button.pressed.emit())
	_show_dialog(dialog)
	spin.get_line_edit().grab_focus()


## The index in the hero's cards of a copy of [param card_name] that may be
## sold: in no deck first, else in a deck other than the one on show, so
## the surface keeps every copy it holds; -1 for none.
func _spare_copy(card_name: String) -> int:
	var held := deck.count_of(card_name)
	var owned: Array[int] = []
	for i in player.cards.size():
		if String((player.cards[i] as Dictionary).get("card", "")) == card_name:
			owned.append(i)
	if owned.size() <= held:
		return -1
	for i in owned:
		if ((player.cards[i] as Dictionary).get("decks", []) as Array).is_empty():
			return i
	for i in owned:
		if not ((player.cards[i] as Dictionary).get("decks", []) as Array).has(_slot):
			return i
	return owned[owned.size() - 1]


# -------------------------------------------- what the adventure keeps --

## `Clear deck` empties the deck and keeps its name ([method
## DeckModel.clear] would call it `New Deck`).
func _clear_deck() -> void:
	if _refuse_change():
		return
	var title := deck.deck_name
	super._clear_deck()
	if deck.deck_name != title:
		deck.deck_name = title
		refresh()


func _restore_extras() -> void:
	_saved_extras = _extras_state()


func _remember_extras() -> void:
	pass


## [QoL] The hero's builder keeps filters of its own (issue #32): what the
## free builder last looked for is not asked of the hero's cards.
const HERO_FILTER_SETTING := "adventure_deck_filter"


func _filter_memory() -> String:
	return HERO_FILTER_SETTING


## The Extras rows of the sets the hero's cards were first printed in (the
## class doc) — not every set that reprints one of them, or the hero's
## Forests would offer nearly every pack.
func _offers_source(id: String) -> bool:
	if player == null:
		return true
	var source := String(FilterBar.SOURCE_KEYS.get(id, ""))
	for card_name in owned_counts(player):
		if DeckFilter.first_printed_in(String(card_name), source):
			return true
	return false


func _with_tome() -> bool:
	return player != null and player.owns("Tome of Enlightenment")


## THE 1997 ADVENTURE DECK BUILDER'S COPY RULE (deckdll `check_card_count`,
## [method DeckModel.copies_allowed_1997]): three copies under 59 cards, four
## from 59, Tome of Enlightenment one more (no limit from 59), basic lands
## aside — not the manual's table, which the deck builder never applied. A
## first deck dealt with three copies of a spell is a fair deck (the owner,
## 2026-10-24: the 1997 code is the rule). An adventure begun under the
## Classic MTG rules is judged by them instead ([constant DeckModel.CLASSIC]:
## four of a card, one restricted — four with the Tome —, no banned card),
## under the ban list chosen at its Embark ([member
## AdventurePlayer.ban_list], [method DeckModel.classic_with]), asked about
## as it is left just the same.
func _copy_rule() -> String:
	if player != null and player.card_rule == AdventurePlayer.RULE_CLASSIC:
		return DeckModel.classic_with(player.ban_list)
	return DeckModel.DECK_BUILDER_1997


## The adventure's decks answer to Shandalar's duplicate limit only: no
## tournament lists, no word on Gauntlets (1997's adventure builder asked
## no minimum either).
func _format_offences() -> Array[String]:
	var none: Array[String] = []
	return none


func _size_advice(_count: int) -> String:
	return ""


func _pool_caption() -> String:
	return "of your cards to add"


func _command_labels() -> Array[String]:
	return LOOK_ALLOWED.duplicate() if looking else ALLOWED.duplicate()


func _run_command(label: String) -> void:
	if label == "Load deck":
		label = LOAD_TEMPLATE   # Ctrl+O
	if looking and not LOOK_ALLOWED.has(label) and ALLOWED.has(label):
		_say(LOOK_ONLY, true)
		return
	if not ALLOWED.has(label):
		_say(NOT_HERE, true)
		return
	match label:
		SAVE_TEMPLATE:
			_audio.play(DeckAudio.CUE_BUTTON)
			_open_save_template()
		LOAD_TEMPLATE:
			_audio.play(DeckAudio.CUE_BUTTON)
			_show_load_dialog()
		_:
			super._run_command(label)


# ------------------------------------------------------- the templates --

## A DECK KEPT AND BUILT AGAIN (GitHub issue #63, 2027-01-01: a player with
## more ideas than the three decks could write a deck out and had no way to
## bring it back). [constant SAVE_TEMPLATE] keeps the deck on the surface's
## list among the player's saved decks (`user://decks`), under a name of its
## own: for any adventure, and for Free play too. [constant LOAD_TEMPLATE]
## opens the Deck Builder's own list — the saved decks first, then every
## deck the game ships —, From disk… and Paste… beside it, and builds the
## deck chosen on the surface FROM THE HERO'S OWN CARDS: a template is a
## list of names and never brings a card. What the bag lacks, and what the
## handicaps keep out, is named ([method short_lines]); nothing of the list
## in the bag leaves the deck as it was. Undo puts the old deck back, so
## nothing is asked first.
const SAVE_TEMPLATE := "Save as template"
const LOAD_TEMPLATE := "Load template"
const TEMPLATE_KEPT := "%s is kept as a template: %d cards."
const TEMPLATE_WHY := "The list of this deck is kept with your saved decks. Load template builds it again from the cards you own, in any adventure."
const TEMPLATE_BUILT := "%s is built: %d cards."
const TEMPLATE_PART := "%s: %d of its %d cards are in the deck."
const TEMPLATE_NONE := "You own no card of %s."
const TEMPLATE_LACKS := "Not in your bag: %s"
const TEMPLATE_BARRED := "Kept out by your handicaps: %s"
const TEMPLATE_NO_SIDE := "Its sideboard is left out: the adventure's decks have none."


func _load_title() -> String:
	return LOAD_TEMPLATE


func _add_load_doors(dialog: OriginalDialog) -> void:
	dialog.add_button("Paste…").pressed.connect(func() -> void:
		dialog.dismiss()
		_open_paste_dialog())


## No @SAVE question first: Undo puts the deck back.
func _open_load_dialog() -> void:
	_show_load_dialog()


func _load_deck(path: String) -> void:
	_load_from_disk(path)


## Every door of Load template ends here ([method _load_from_disk], the
## paste box).
func _take_import(model: DeckModel, _report: Array) -> void:
	build_template(model)


## [param wanted] built on the surface from the hero's cards, its name the
## deck's. Returns what is short, `{lacks: {card: count}, barred: {card:
## count}}`.
func build_template(wanted: DeckModel) -> Dictionary:
	var short := {"lacks": {}, "barred": {}}
	if _refuse_change():
		return short
	var before := deck.duplicate_model()
	var built := DeckModel.new()
	built.deck_name = wanted.deck_name if wanted.deck_name.strip_edges() != "" \
		and wanted.deck_name != DeckModel.DEFAULT_NAME else before.deck_name
	built.notes = wanted.notes
	_set_deck(built)
	# The spells first: under At most 60 cards the lands fill what is left,
	# as Move by color does ([method _group_move_candidates]).
	var names := wanted.counts.keys()
	var spells := names.filter(func(card_name: String) -> bool: return not DeckFormat.is_basic(card_name))
	for card_name: String in spells + names.filter(func(card_name: String) -> bool: return DeckFormat.is_basic(card_name)):
		var want := wanted.count_of(card_name)
		var own := mini(want, sealed.copies_of(card_name))
		var got := 0
		while got < own and _sealed_refusal(card_name) == "" and deck.add(card_name) == "":
			got += 1
		if own < want:
			short["lacks"][card_name] = want - own
		if got < own:
			short["barred"][card_name] = own - got
	if deck.total() == 0:
		_set_deck(before)
		refresh()
		_tell_template(TEMPLATE_NONE % built.deck_name, [])
		return short
	_remember(before, "Load %s" % built.deck_name)
	_undo_steps[-1][LOST_STEP] = player.lost_cards.duplicate(true)
	_forget_unwanted(wanted)
	_cleared = null
	_clear_button.text = "Clear deck"
	_dirty = true
	_audio.play(DeckAudio.CUE_ADD)
	refresh()
	var lines := short_lines(short)
	if wanted.side_total() > 0:
		lines.append(TEMPLATE_NO_SIDE)
	if lines.is_empty():
		_say(TEMPLATE_BUILT % [deck.deck_name, deck.total()])
	else:
		_tell_template(TEMPLATE_PART % [deck.deck_name, deck.total(), wanted.total()], lines)
	return short


## The lines of [param short] ([method build_template]): the cards the bag
## lacks, and those the handicaps keep out, by name.
static func short_lines(short: Dictionary) -> Array[String]:
	var out: Array[String] = []
	for part: Array in [["lacks", TEMPLATE_LACKS], ["barred", TEMPLATE_BARRED]]:
		var cards: Dictionary = short[part[0]]
		var named := PackedStringArray()
		for card_name in CardTradePane.by_name(cards.keys()):
			named.append("%d %s" % [cards[card_name], card_name])
		if not named.is_empty():
			out.append(String(part[1]) % ", ".join(named))
	return out


## The surface holds another deck now: the cards the one before it lost
## ([member AdventurePlayer.lost_cards]) are its own no longer, but for
## those the template asks for, as many as it does.
func _forget_unwanted(wanted: DeckModel) -> void:
	for row: Dictionary in player.lost_cards:
		if int(row["deck"]) == _slot:
			row["had"] = mini(int(row["had"]), wanted.count_of(String(row["card"])))
	player.lost_cards = player.lost_cards.filter(func(row: Dictionary) -> bool: return int(row["had"]) > 0)


## A template's step of the history carries the lost cards as they stood on
## its other side, so the old deck comes back with its names.
const LOST_STEP := "lost"


func _undo_last() -> void:
	var now := player.lost_cards
	var kept := _take_lost(_undo_steps)
	super._undo_last()
	if kept:
		_redo_steps[-1][LOST_STEP] = now


func _redo_last() -> void:
	var now := player.lost_cards
	var kept := _take_lost(_redo_steps)
	super._redo_last()
	if kept:
		_undo_steps[-1][LOST_STEP] = now


func _take_lost(steps: Array[Dictionary]) -> bool:
	if steps.is_empty() or not steps[-1].has(LOST_STEP):
		return false
	player.lost_cards = steps[-1][LOST_STEP]
	return true


## The template's word in a window, and its first line in the well.
func _tell_template(head: String, lines: Array[String]) -> void:
	_say(head, not lines.is_empty())
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create(LOAD_TEMPLATE, Vector2(560, 170.0 if lines.is_empty() else 320.0))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_ALL
	dialog.body().add_child(scroll)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 10)
	scroll.add_child(column)
	for text in [head] + lines:
		var line := OriginalDialog.label(text, 15)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_child(line)
	dialog.add_button("OK").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)


## The name the template is kept under, asked: the deck's own to begin with.
func _open_save_template(suggested := "", why := TEMPLATE_WHY) -> void:
	if deck.total() == 0:
		_say("There is nothing to save.", true)
		return
	if _dialog_busy():
		return
	var dialog := OriginalDialog.create(SAVE_TEMPLATE, Vector2(460, 250))
	var line := OriginalDialog.label(why, 13)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = 400
	dialog.body().add_child(line)
	dialog.body().add_child(OriginalDialog.label("Title", 14))
	var edit := OriginalDialog.text_field()
	edit.name = "TemplateTitle"
	edit.max_length = DeckModel.TITLE_MAX
	edit.text = TextGuard.clean(suggested if suggested != "" else deck.deck_name)
	dialog.body().add_child(edit)
	var keep := func() -> void:
		dialog.dismiss()
		keep_template(edit.text.strip_edges())
	dialog.add_button("OK").pressed.connect(keep)
	edit.text_submitted.connect(func(_text: String) -> void: keep.call())
	dialog.add_button("Cancel").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	edit.grab_focus()
	edit.select_all()


## The deck on the surface's list kept as [param title] among the saved
## decks. A shipped deck's name asks for another ([method
## DeckStore.is_shipped_name]); a saved deck's asks before it is written
## over, but for [param sure].
func keep_template(title: String, sure := false) -> void:
	if title == "":
		_say(DeckModel.NAME_YOUR_DECK, true)
		return
	if DeckStore.is_shipped_name(title):
		_open_save_template(DeckStore.suggest_name(title), DeckStore.shipped_name_refusal(title))
		return
	var path := DeckStore.path_for(title)
	if not sure and FileAccess.file_exists(path):
		var question := _deck_save_question(DeckStore.DECK_EXISTS % path.get_file(), 170.0)
		question.add_button("OK").pressed.connect(func() -> void:
			question.dismiss()
			keep_template(title, true))
		question.add_button("Cancel").pressed.connect(question.dismiss)
		_show_dialog(question)
		return
	var kept := deck.duplicate_model()
	kept.deck_name = title
	var refusal := DeckStore.save(kept, path)
	_say(refusal if refusal != "" else TEMPLATE_KEPT % [title, kept.total()], refusal != "")


# ------------------------------------------------------- the worth strip --

## THE WORTH STRIP (the owner, 2026-10-23: *"leave the sideboard empty -
## maybe we can use it to display card under the mouse value for selling?
## (In adventure)"*). The adventure's decks have no sideboard, so the
## sideboard's strip, on its own teal field, tells what the card under the
## mouse is worth [ours]:
##  - in a town (Edit deck/Sell cards) what this place pays for one
##    ([method CardShop.sell_price_at]); out in the wilds (the spellbook,
##    Conjurer's Will) the least and the most the places pay
##    ([method CardShop.sell_range], which reads no world);
##  - the best price among the places the hero has been to, when it is
##    better than here ([method CardShop.best_known_sale]);
##  - how many the hero owns, how many are in this deck, and in a town how
##    many may be sold (all but the deck's own, as [method sell] sells).
## Its foot line says what the adventure keeps, whatever the pointer is on
## ([method keeps_text]): the card hold and the copy rule — under the deck's
## numbers they pushed the well's own lines out of the left column at
## 1280 × 800 (seen in the running game, 2026-10-28), and the strip has
## the room. Above the foot line, while the handicaps leave few stakes, their
## warning whole ([method _show_stakes]).
## The sideboard's own area stays built, hidden, so the screen's common
## code finds it.
func _build_sideboard_area() -> void:
	super._build_sideboard_area()
	_sideboard_area.hide()
	_worth = VBoxContainer.new()
	_worth.name = "WorthStrip"
	_worth.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_worth.add_theme_constant_override("separation", 2)
	_worth_title = _well_label(17, true)
	_worth_title.clip_text = true
	_worth.add_child(_worth_title)
	for i in 3:
		var line := _well_label(15, false)
		line.clip_text = true
		_worth.add_child(line)
		_worth_lines.append(line)
	var room := Control.new()
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_worth.add_child(room)
	# The handicaps' warning ([method _show_stakes]): in the strip's free
	# room, centred on it, so the lines above and the foot line stay where
	# they were; the well's warm red, no seat behind the letters.
	_stakes_line = _well_label(15, false)
	_stakes_line.name = "StakesLine"
	_stakes_line.remove_theme_color_override("font_shadow_color")
	_stakes_line.add_theme_constant_override("shadow_offset_x", 0)
	_stakes_line.add_theme_constant_override("shadow_offset_y", 0)
	_stakes_line.add_theme_color_override("font_color", WELL_WARNING)
	_stakes_line.clip_text = true
	_stakes_line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stakes_line.mouse_filter = Control.MOUSE_FILTER_PASS
	_stakes_line.anchor_right = 1.0
	_stakes_line.anchor_top = 0.5
	_stakes_line.anchor_bottom = 0.5
	_stakes_line.grow_vertical = Control.GROW_DIRECTION_BOTH
	_stakes_line.hide()
	room.add_child(_stakes_line)
	_build_lost(room)
	_keeps = _well_label(15, false)
	_keeps.name = "KeepsLine"
	_keeps.clip_text = true
	_worth.add_child(_keeps)
	add_child(_worth)
	_show_worth("")


func _layout() -> void:
	super._layout()
	_fit_the_row()
	if _worth != null:
		var strip := _sideboard_rect()
		_worth.position = strip.position + Vector2(WORTH_INSET, WORTH_INSET / 2.0)
		_worth.size = Vector2(maxf(0.0, strip.size.x - 2.0 * WORTH_INSET),
			maxf(0.0, strip.size.y - WORTH_INSET))


## THE ROW ENDS WITH ITS STRIP (the smoothness campaign of 2026-12-07: in a
## town at 1280 × 800 Done ran past the window's edge and read "Don"). The
## row has the hidden dice's and pool's room ([method
## DeckBuilderScreen._layout]); what it still lacks of the strip's width the
## button before Done gives up — a town's Sell, whose words end in "…" and
## stand whole on its tip, or a bag-full swap's Leave — never under its own
## words nor [constant ROW_GIVE_LEAST]. The skinless fallback font is the
## wider ("* Deck1 *" 86 px of its 76) and a deck of a hundred cards widens
## Stats; whenever all fit the button has its full width.
const ROW_GIVE_LEAST := 96.0


func _fit_the_row() -> void:
	if _command_row == null:
		return
	var done := _command_row.get_node_or_null(^"DoneButton") as Control
	if done == null or done.get_index() == 0:
		return
	var giver := _command_row.get_child(done.get_index() - 1) as Control
	if giver == null or not giver.visible or _slot_buttons.has(giver):
		return
	var wide: float = giver.get_meta(&"row_wide", giver.custom_minimum_size.x)
	giver.set_meta(&"row_wide", wide)
	var room := _sideboard_rect().end.x - _command_row.position.x
	var others := _command_row.get_combined_minimum_size().x - giver.get_combined_minimum_size().x
	giver.custom_minimum_size.x = clampf(room - others, minf(ROW_GIVE_LEAST, wide), wide)
	_command_row.size.x = room


## The strip told of [param card_name]; "" (or a card the registry lacks)
## puts the prompt back.
func _show_worth(card_name: String) -> void:
	if _worth == null:
		return
	var lines := worth_lines(card_name)
	_worth_card = card_name if not lines.is_empty() else ""
	_worth_title.text = card_name if not lines.is_empty() else WORTH_HEADING
	if lines.is_empty():
		lines = [WORTH_PROMPT]
	for i in _worth_lines.size():
		_worth_lines[i].text = lines[i] if i < lines.size() else ""


## What the strip says of [param card_name], a line each; empty for a card
## the registry lacks.
func worth_lines(card_name: String) -> Array[String]:
	var lines: Array[String] = []
	if card_name == "" or not CardRegistry.has_card(card_name):
		return lines
	var here := -1
	if sell_site >= 0 and player.world != null:
		here = CardShop.sell_price_at(player, sell_site, card_name)
		lines.append("%s pays %d gold for one." % [WorldNames.site_name(player.world, sell_site), here])
	else:
		var paid := CardShop.sell_range(card_name)
		lines.append("The places pay %d gold for one." % paid.x if paid.x == paid.y
			else "The places pay %d to %d gold for one." % [paid.x, paid.y])
	var best := CardShop.best_known_sale(player, card_name)
	if not best.is_empty() and int(best["price"]) > here and int(best["slot"]) != sell_site:
		lines.append("The best you know of: %d gold at %s." % [int(best["price"]), String(best["name"])])
	var owned := int(owned_counts(player).get(card_name, 0))
	var held := deck.count_of(card_name)
	var words := "You own %d · in this deck %d" % [owned, held]
	if sell_site >= 0:
		words += " · to sell %d" % maxi(owned - held, 0)
	lines.append(words)
	return lines


## THE HANDICAPS' WARNING, WHOLE AND KEPT (the smoothness campaign of
## 2026-12-07, smoothshell F1). Said in the status well as the builder opens
## and after a sale (the owner's pick B), it was cut to the well's one line
## at 1280 × 800 — "Your handicaps leave you no card to stake: the…" — and
## gone four seconds later; the well cannot hold its three lines there (120
## px for the Stats, the complaint and the well under the Showcase). The
## worth strip, a line as wide as the deck, holds [param warn] whole in its
## free room until the next look finds it no longer holds; "" takes it away.
## The well still says it at those moments, its whole line on the well's
## tooltip ([method _tip_the_well]).
func _show_stakes(warn: String) -> void:
	_stakes_said = warn
	if _stakes_line == null:
		return
	_stakes_line.text = warn
	_stakes_line.tooltip_text = warn
	_stakes_line.visible = warn != ""
	_show_lost()


## The well's line, and its tooltip: the whole line while it carries the
## handicaps' warning (the well shows one or two of its lines).
func _say(text: String, warning := false) -> void:
	super._say(text, warning)
	_tip_the_well()


func _process(delta: float) -> void:
	super._process(delta)
	if _status_label != null and _status_timer <= 0.0 and _status_label.tooltip_text != "" and not looking:
		_tip_the_well()


## The well's tooltip as its line stands ([method _say], and the line at
## rest after its few seconds): the whole line when it holds the warning,
## none otherwise; out here [constant LOOK_WHY], as it was.
func _tip_the_well() -> void:
	if looking or _status_label == null:
		return
	var whole := _stakes_said != "" and _status_label.text.contains(_stakes_said)
	_status_label.tooltip_text = _status_label.text if whole else ""
	_status_label.mouse_filter = Control.MOUSE_FILTER_PASS if whole else Control.MOUSE_FILTER_IGNORE


# ------------------------------------------------- looking only (F1) --

## A builder that only looks keeps saying so after any other message.
func _resting_line() -> String:
	var line: String = AdventureExpansions.active(player, "deck_line", [deck.to_card_list() if deck != null else []], "")
	return (LOOK_ONLY + (" · " if line != "" else "") if looking else "") + line


## True — and the reason said — when the builder only looks.
func _refuse_change() -> bool:
	if looking:
		_say(LOOK_ONLY, true)
	return looking


## Remove Extra Cards (the complaint line's Extra Cards list): a change.
func _trim_duplicates() -> void:
	if _refuse_change():
		return
	super._trim_duplicates()


## No artwork is chosen here: the hero's decks have nowhere to keep it, so
## a choice would be confirmed and then forgotten.
func _choose_printing(_card_name: String, _id: String) -> void:
	if _refuse_change():
		return
	_say(NO_ARTWORK, true)


func _add_one(card_name: String) -> bool:
	if _refuse_change():
		return false
	return super._add_one(card_name)


func _add_playset(card_name: String) -> void:
	if not _refuse_change():
		super._add_playset(card_name)


func _remove_one(card_name: String) -> void:
	if not _refuse_change():
		super._remove_one(card_name)


func _remove_all(card_name: String) -> void:
	if not _refuse_change():
		super._remove_all(card_name)


func _move_out_by_color(colors: Array) -> void:
	if not _refuse_change():
		super._move_out_by_color(colors)


func _move_in_by_color(colors: Array) -> void:
	if not _refuse_change():
		_move_kept_out = []
		super._move_in_by_color(colors)
		_move_kept_out = null


## The handicaps that kept copies out of `Move by color into deck`, after
## its count: " — your handicap kept the rest out (At most 60 cards)" (the
## bug campaign of 2026-12-07: the 60 filled and nothing said).
func _move_in_note() -> String:
	if not _move_kept_out is Array or (_move_kept_out as Array).is_empty():
		return ""
	var named := PackedStringArray(_move_kept_out as Array)
	return MOVE_KEPT_OUT % ["" if named.size() == 1 else "s", ", ".join(named)]


## The hero's basic lands are cards the hero owns: a colour brings its own
## in, as 1997's adventure builder did.
func _group_move_brings_lands() -> bool:
	return true


## `Move by color into deck`'s cards, the spells first and the basic lands
## after them, each in the Inventory's order: under At most 60 cards the
## room goes to the spells and the lands fill what is left (the bug
## campaign of 2026-12-07: 56 Forests and 4 spells).
func _group_move_candidates(colors: Array) -> Array:
	var spells: Array = []
	var lands: Array = []
	for entry in super._group_move_candidates(colors):
		(lands if DeckFormat.is_basic(String(entry[0])) else spells).append(entry)
	spells.append_array(lands)
	return spells


## The card's own menu here: looking only, `View large` alone; in a town,
## 1997's "Sell Card for %d" before it while a copy may go.
func _card_menu_entries(card_name: String) -> Array:
	if looking:
		return [[CARD_VIEW, _view_large.bind(card_name)]]
	var entries := super._card_menu_entries(card_name)
	if sellable(card_name) > 0:
		entries.insert(entries.size() - 1, [SELL_CARD % CardShop.sell_price_at(player,
			sell_site, card_name), _ask_sell.bind(card_name)])
	return entries


func _copy_deck_to(index: int) -> void:
	if not _refuse_change():
		super._copy_deck_to(index)
		# The copy is the whole deck, the copies not shown with it.
		if index < _beyond.size() and _slot < _beyond.size():
			_beyond[index] = _beyond[_slot].duplicate()


func _open_deck_info(then := Callable(), reason := "", suggested := "") -> void:
	if not _refuse_change():
		super._open_deck_info(then, reason, suggested)


func _open_notes_dialog() -> void:
	if not _refuse_change():
		super._open_notes_dialog()


func _menu_entries() -> Array[String]:
	if looking:
		return [MENU_BACK, SAVE_TEMPLATE, BACK_TO_WORLD, "Exit game"]
	return [MENU_BACK, SAVE_TEMPLATE, LOAD_TEMPLATE, BACK_TO_WORLD, "Exit game"]


func _run_menu_entry(label: String) -> void:
	if label in [SAVE_TEMPLATE, LOAD_TEMPLATE]:
		_close_deck_menu()
		_run_command(label)
		return
	if label == BACK_TO_WORLD:
		_close_deck_menu()
		_exit()
		return
	super._run_menu_entry(label)


func _sealed_refusal(card_name: String) -> String:
	if sealed == null:
		return ""
	var held := sealed.copies_of(card_name)
	if held == 0:
		return "You own no %s" % card_name
	if deck.copies_of(card_name) >= held:
		return "You own only one %s" % card_name if held == 1 \
			else "You own only %d %s" % [held, card_name]
	# The hero's handicaps ([Handicaps]): a card they keep out, a second
	# copy under One copy of each card, a 61st card.
	if player != null and not looking:
		var said := Handicaps.add_refusal(player.handicaps, card_name, deck.counts)
		# Met by a move: the handicap's name, each refusal's words before
		# its colon ("At most 60 cards: your deck holds 60.").
		if said != "" and _move_kept_out is Array and not (_move_kept_out as Array).has(said.get_slice(":", 0)):
			(_move_kept_out as Array).append(said.get_slice(":", 0))
		return said
	return ""


## The adventure's decks have no sideboard.
func _add_one_side(_card_name: String) -> void:
	_say("The adventure's decks have no sideboard.", true)


func _move_to_sideboard(_card_name: String) -> void:
	_say("The adventure's decks have no sideboard.", true)


func _on_dice_pressed() -> void:
	_dice_button.set_pressed_no_signal(false)


func _leave_sealed() -> void:
	pass


## Nothing to ask on the way out: the decks go back to the hero.
func _unsaved_slots() -> Array[int]:
	var none: Array[int] = []
	return none


func _save_deck(then := Callable()) -> void:
	write_back()
	_say("Your decks are kept with your adventure.")
	if then.is_valid():
		then.call()


## DONE, or Return to the world: as 1997's builder was left (`WM_CLOSE`,
## deckdll.c 5695–5728), a deck with too many copies of a card is asked
## about first — the Extra Cards box: Remove Extra Cards takes the extras
## out and goes on, Edit Deck stays ([method _ask_extra_cards]).
func _exit() -> void:
	if _refused_leave():
		return
	if _ask_handicaps(_exit):
		return
	if _ask_extra_cards(_exit_now):
		return
	_exit_now()


func _exit_now() -> void:
	write_back()
	closed.emit()


func _quit_game() -> void:
	if _refused_leave():
		return
	if _ask_handicaps(_quit_game):
		return
	if _ask_extra_cards(_quit_now):
		return
	_quit_now()


func _quit_now() -> void:
	write_back()
	exit_requested.emit()


## THE OPENER MAY REFUSE THE DECK ON SHOW (campaign 2026-11-26, bugs3 #1:
## an empty slot left on show became the deck in use, and the next creature
## ended the adventure). [member can_leave], when the opener set one, is
## asked `can_leave.call(slot) -> String` on every way out that writes the
## decks back — Done, Exit game, the window's close — with the slot on show
## (0 to 2; [method slot_model] gives any slot's deck as it stands now). ""
## lets the builder go; any other text is shown in a house window and the
## builder stays (with a window already up, on the status line). A builder
## that only looks changes nothing and is never asked.
func _refused_leave() -> bool:
	if looking or not can_leave.is_valid():
		return false
	var refusal := String(can_leave.call(_slot))
	if refusal == "":
		return false
	if _dialog_busy():
		_say(refusal, true)
		return true
	var dialog := OriginalDialog.create("Your deck", Vector2(520, 200))
	var text := OriginalDialog.label(refusal, 14)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 460
	dialog.body().add_child(text)
	dialog.add_button("Edit Deck").pressed.connect(dialog.dismiss)
	_show_dialog(dialog)
	return true


## The deck in [param slot] (0 to 2) as the builder holds it now, the one
## on show included — for [member can_leave]'s judge.
func slot_model(slot: int) -> DeckModel:
	if slot == _slot:
		return deck
	return _slots[slot] as DeckModel if slot >= 0 and slot < _slots.size() else null


## THE HERO'S HANDICAPS ON THE WAY OUT ([Handicaps]; the owner,
## 2026-12-06): a deck on show they find wrong — a card they bar (one put
## back by Undo or Restore), a second copy, a 61st card — is asked about
## first, as the Extra Cards box asks: Remove Barred Cards takes those
## copies out and [param then] goes on, Edit Deck stays. True when the box
## was put up (with a window already up, the status line says it). A
## builder that only looks is never asked.
func _ask_handicaps(then: Callable) -> bool:
	if looking or player == null or player.handicaps.is_empty():
		return false
	var problems := Handicaps.deck_problems(player.handicaps, deck.counts)
	if problems.is_empty():
		return false
	if _dialog_busy():
		_say("Your handicaps bar cards in this deck: close the open window first, then close again.", true)
		return true
	var dialog := OriginalDialog.create(HANDICAPS_TITLE, Vector2(560, 200.0 + 22.0 * mini(problems.size(), 8)))
	dialog.name = "HandicapsBox"
	dialog.body().add_child(OriginalDialog.label(HANDICAPS_SAID, 14))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(500, mini(problems.size(), 8) * 22)
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for line in problems:
		var said := OriginalDialog.label(line, 13)
		said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		said.custom_minimum_size.x = 480
		column.add_child(said)
	scroll.add_child(column)
	dialog.body().add_child(scroll)
	# The copies Remove takes out, named (under At most 60 cards they are
	# the deck's last in its order, barred or not).
	var going := {}
	for card_name in Handicaps.trimmed(player.handicaps, _deck_copies())["out"]:
		going[card_name] = int(going.get(card_name, 0)) + 1
	var named: Array[String] = []
	for card_name in going:
		named.append(card_name if int(going[card_name]) == 1 else "%d × %s" % [going[card_name], card_name])
	var out_line := OriginalDialog.label(HANDICAPS_GOING % ", ".join(named), 13)
	out_line.name = "HandicapsGoing"
	out_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out_line.custom_minimum_size.x = 500
	dialog.body().add_child(out_line)
	var remove := dialog.add_button(HANDICAPS_REMOVE)
	remove.name = "RemoveBarred"
	remove.pressed.connect(func() -> void:
		dialog.dismiss()
		remove_barred()
		if then.is_valid():
			then.call())
	var edit := dialog.add_button("Edit Deck")
	edit.name = "EditDeck"
	edit.pressed.connect(dialog.dismiss)
	var held := get_viewport().gui_get_focus_owner()
	var hidden := held == null or not held.has_focus(true)
	_show_dialog(dialog)
	# THE BOX'S TWO BUTTONS HOLD THE KEYS (the robustness campaign of
	# 2026-12-07, robshell RS-11): with the keys released, as every window
	# here releases them, Tab walked the whole builder under the box — 41
	# controls, Done among them — before Remove These Cards. The two are
	# each other's neighbours on every side, and Edit Deck, the safe answer
	# (as Escape is), has the keys — shown as the focus before was shown.
	for pair in [[remove, edit], [edit, remove]]:
		var here := pair[0] as Button
		var other := here.get_path_to(pair[1] as Button)
		here.focus_neighbor_left = other
		here.focus_neighbor_right = other
		here.focus_neighbor_top = other
		here.focus_neighbor_bottom = other
		here.focus_next = other
		here.focus_previous = other
	edit.grab_focus(hidden)
	return true


const HANDICAPS_TITLE := "Your handicaps"
const HANDICAPS_SAID := "Your handicaps do not allow this deck as it is:"
const HANDICAPS_REMOVE := "Remove These Cards"
const HANDICAPS_GOING := "Remove These Cards takes out: %s."


## THE COPIES THE HANDICAPS KEEP OUT taken out of the deck on show ([method
## Handicaps.trimmed]: a barred card, a copy past the first under One copy,
## the cards past the 60th — the deck's own order kept); one step of Undo.
## The count taken out.
func remove_barred() -> int:
	var out: Array = Handicaps.trimmed(player.handicaps, _deck_copies())["out"]
	if out.is_empty():
		return 0
	var before := deck.duplicate_model()
	for card_name in out:
		deck.remove(String(card_name))
	_remember(before, HANDICAPS_REMOVE)
	_dirty = true
	refresh()
	_say("Removed %d card%s for your handicaps" % [out.size(), "" if out.size() == 1 else "s"])
	return out.size()


## The deck on show a name a copy, in its order.
func _deck_copies() -> Array:
	var names: Array = []
	for card_name in deck.names():
		for k in deck.copies_of(card_name):
			names.append(card_name)
	return names


## True when the deck on show has too many copies of a card and the Extra
## Cards box was put up ([param then] runs once they are removed); a builder
## that only looks has nothing to change and is never asked. The window's
## own close asks too ([method _on_window_close_request]).
func _ask_extra_cards(then: Callable) -> bool:
	if looking or deck.over_duplicate_limit(_with_tome(), _copy_rule()).is_empty():
		return false
	_open_extra_cards(then)
	return true


## THE WINDOW'S OWN CLOSE asks as Done does (it went past the Extra Cards
## box: a deck with too many copies was written, saved, and duelled with
## after the next load). With a window already up the box cannot open — one
## dialog at a time — so the status line says what to do.
func _on_window_close_request() -> void:
	if _refused_leave():
		return
	if _ask_handicaps(_on_window_close_request):
		return
	if looking or deck.over_duplicate_limit(_with_tome(), _copy_rule()).is_empty():
		_end_process()
		return
	if _dialog_busy():
		_say("This deck has too many copies of a card: close the open window first, then close again.", true)
		return
	_open_extra_cards(_end_process)


func _end_process() -> void:
	write_back()
	exit_requested.emit()
