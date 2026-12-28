extends GutTest
## GitHub issue #32, the Deck Builder's points (1, 2 and 9), the owner's picks
## of 2026-12-28: the mana cost at the bottom left and the copies at the top
## right; for a finger, a tap only shows a card and a drag moves it; the
## deck in five orders; the filters and both orders remembered.

const KEYS: Array[String] = [DeckBuilderScreen.DRAG_SETTING, DeckBuilderScreen.DECK_ORDER_SETTING,
	DeckBuilderScreen.LIST_ORDER_SETTING, DeckBuilderScreen.FILTER_SETTING,
	AdventureBuilder.HERO_FILTER_SETTING, DeckBuilderScreen.COST_SETTING, DeckBuilderScreen.RARITY_SETTING]

var screen: DeckBuilderScreen
var _touch := false
var _panels: Array[CanvasLayer] = []


func before_each() -> void:
	for key in KEYS: Settings.clear_value(key)
	_touch = TouchControls.is_active()
	TouchControls.set_active(false)
	DeckBuilderScreen.remembers_filters = false
	# GUT's own panel lies over the window's right half and takes the clicks.
	for node in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if node.visible and String(node.name).begins_with("Gut"):
			node.visible = false
			_panels.append(node)


func after_each() -> void:
	for key in KEYS: Settings.clear_value(key)
	TouchControls.set_active(_touch)
	DeckBuilderScreen.remembers_filters = false
	for panel in _panels: panel.visible = true
	_panels.clear()


func _open() -> DeckBuilderScreen:
	screen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
	add_child_autofree(screen)
	await wait_process_frames(3)
	return screen


func _cell(area: CardArea, card_name: String) -> CardArea.Cell:
	for cell: CardArea.Cell in area._cells:
		if cell.visible and cell.card_name == card_name:
			return cell
	return null


func _shown(area: CardArea) -> Array[String]:
	var out: Array[String] = []
	for cell: CardArea.Cell in area._cells:
		if cell.visible and cell.data != null: out.append(cell.card_name)
	return out


## A left click on [param cell], from a finger's layer or a mouse.
func _press(area: CardArea, cell: CardArea.Cell, device := 0, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		click.device = device
		area._on_cell_input(click, cell)


# ------------------------------------------------------- 2. tap and drag --

func test_a_finger_only_shows_a_card_and_a_mouse_still_moves_it() -> void:
	await _open()
	var cell: CardArea.Cell = screen._inventory._cells[1]
	var card_name := cell.card_name
	_press(screen._inventory, cell, TouchControls.SYNTH_DEVICE)
	assert_eq(screen.deck.count_of(card_name), 0, "the tap added nothing")
	assert_eq(screen._showcase._shown.data.card_name, card_name, "it shows the card")
	assert_string_contains(screen._status_label.text, "drag it")
	_press(screen._inventory, cell)
	assert_eq(screen.deck.count_of(card_name), 1, "the mouse's click adds, as ever")
	_press(screen._deck_area, _cell(screen._deck_area, card_name), TouchControls.SYNTH_DEVICE)
	assert_eq(screen.deck.count_of(card_name), 1, "nor does a tap take it out")


func test_the_players_word_is_for_every_pointer() -> void:
	await _open()
	assert_eq(screen._menu_text(DeckBuilderScreen.DRAG_COMMAND), "[  ] Drag to move cards")
	screen._run_command(DeckBuilderScreen.DRAG_COMMAND)
	assert_eq(screen._menu_text(DeckBuilderScreen.DRAG_COMMAND), "[x] Drag to move cards")
	var cell: CardArea.Cell = screen._inventory._cells[1]
	_press(screen._inventory, cell)
	assert_eq(screen.deck.count_of(cell.card_name), 0, "a mouse only looks too")
	screen._run_command(DeckBuilderScreen.DRAG_COMMAND)
	_press(screen._inventory, cell, TouchControls.SYNTH_DEVICE)
	assert_eq(screen.deck.count_of(cell.card_name), 1, "switched off, a tap adds")


func test_the_menus_line_says_what_a_finger_gets() -> void:
	TouchControls.set_active(true)
	await _open()
	assert_true(screen.drag_moves())
	assert_true(AdventureBuilder.ALLOWED.has(DeckBuilderScreen.DRAG_COMMAND), "in the adventure's menu")
	assert_true(DraftBuilder.ALLOWED.has(DeckBuilderScreen.DRAG_COMMAND), "and a draft's")


## A drop was taken on bare felt only: a card's own widget stops the mouse
## and the engine asks nothing under it.
func test_a_card_dropped_on_a_card_lands_in_that_pile() -> void:
	await _open()
	screen._add_one("Grizzly Bears")
	var on := _cell(screen._deck_area, "Grizzly Bears")
	var carried := {"card_name": "Giant Growth", "source": "inventory"}
	assert_true(on._can_drop_data(Vector2(20, 20), carried))
	on._drop_data(Vector2(20, 20), carried)
	assert_eq(screen.deck.count_of("Giant Growth"), 1)
	assert_false(on._can_drop_data(Vector2.ZERO, {"card_name": "Giant Growth", "source": "deck"}),
		"not onto its own pile")
	var below: CardArea.Cell = screen._inventory._cells[0]
	below._drop_data(Vector2.ZERO, {"card_name": "Giant Growth", "source": "deck"})
	assert_eq(screen.deck.count_of("Giant Growth"), 0, "and back out on the Inventory's cards")


func test_holding_a_deck_card_opens_its_menu_where_drags_move() -> void:
	await _open()
	for i in 3: screen._add_one("Lightning Bolt")
	Settings.set_value(DeckBuilderScreen.DRAG_SETTING, true)
	_press(screen._deck_area, _cell(screen._deck_area, "Lightning Bolt"), 0, MOUSE_BUTTON_RIGHT)
	assert_eq(screen.deck.count_of("Lightning Bolt"), 3, "the stack is not swept out by a hold")
	assert_eq(screen.open_dialogs().size(), 1, "its menu")
	screen.open_dialogs()[0].dismiss()
	Settings.set_value(DeckBuilderScreen.DRAG_SETTING, false)
	await wait_process_frames(2)
	_press(screen._deck_area, _cell(screen._deck_area, "Lightning Bolt"), 0, MOUSE_BUTTON_RIGHT)
	assert_eq(screen.deck.count_of("Lightning Bolt"), 0, "a mouse's right-click takes the stack out, as ever")


# -------------------------------------------------------- 1. the plates --

func test_the_copies_stand_top_right_and_clear_of_the_other_plates() -> void:
	await _open()
	for card_name in ["Serra Angel", "Serra Angel", "Nicol Bolas", "Nicol Bolas", "Plains", "Plains"]:
		screen._add_one(card_name)
	screen._set_cost_marks(true)
	screen._apply_rarity_marks(true)
	for card_name in ["Serra Angel", "Nicol Bolas", "Plains"]:
		var cell := _cell(screen._deck_area, card_name)
		var badge := cell.badge.get_rect()
		assert_true(cell.badge.visible)
		assert_almost_eq(badge.end.x, MiniCard.SIZE.x - CardArea.PLATE_IN, 0.5, card_name)
		assert_almost_eq(badge.position.y, CardArea.PLATE_IN, 0.5, card_name)
		assert_false(cell.rarity.get_rect().intersects(badge), card_name)
		if cell.cost.visible:
			var cost := cell.cost.get_rect()
			assert_false(cost.intersects(badge) or cost.intersects(cell.rarity.get_rect()), card_name)
			assert_lte(cost.end.x, MiniCard.SIZE.x - CardArea._strength_width(cell),
				"%s: off the power and toughness" % card_name)


func test_the_sideboards_cost_stands_over_its_sb_plate() -> void:
	await _open()
	screen._add_one_side("Serra Angel")
	screen._set_cost_marks(true)
	var cell := _cell(screen._sideboard_area, "Serra Angel")
	if not cell.cost.visible:
		pass_test("no symbols without the 1997 skin")
		return
	assert_true(cell.cost.visible and cell.tag.visible)
	assert_false(cell.cost.get_rect().intersects(cell.tag.get_rect()))


# --------------------------------------------------------- 9. the orders --

const PILE := {"Lightning Bolt": 1, "Shivan Dragon": 1, "Mountain": 4, "Llanowar Elves": 1,
	"Sol Ring": 1, "Wrath of God": 1, "Giant Growth": 1}


func test_the_five_orders() -> void:
	assert_eq(DeckModel.names_in(PILE, DeckModel.ORDER_TYPE), ["Mountain", "Llanowar Elves",
		"Shivan Dragon", "Sol Ring", "Lightning Bolt", "Giant Growth", "Wrath of God"] as Array[String],
		"lands, then each type by cost, a cost's cards by color")
	assert_eq(DeckModel.names_in(PILE, DeckModel.ORDER_COST), ["Mountain", "Llanowar Elves", "Sol Ring",
		"Lightning Bolt", "Giant Growth", "Wrath of God", "Shivan Dragon"] as Array[String])
	assert_eq(DeckModel.names_in(PILE, DeckModel.ORDER_COLOR), DeckModel._sorted_names(PILE), "1997's own")
	assert_eq(DeckModel.names_in(PILE, DeckModel.ORDER_NAME), ["Giant Growth", "Lightning Bolt",
		"Llanowar Elves", "Mountain", "Shivan Dragon", "Sol Ring", "Wrath of God"] as Array[String])
	assert_eq(Array(DeckModel.names_in(PILE, DeckModel.ORDER_ADDED)), PILE.keys())
	var with_proxy := {"No Such Card At All": 1, "Plains": 1, "Air Elemental": 1}
	for order in [DeckModel.ORDER_TYPE, DeckModel.ORDER_COST, DeckModel.ORDER_COLOR, DeckModel.ORDER_NAME]:
		assert_eq(DeckModel.names_in(with_proxy, order)[-1], "No Such Card At All", "a proxy last: %s" % order)


func test_the_deck_opens_by_type_and_keeps_the_order_chosen() -> void:
	await _open()
	for card_name in ["Lightning Bolt", "Shivan Dragon", "Mountain", "Llanowar Elves"]:
		screen._add_one(card_name)
	assert_eq(_shown(screen._deck_area), ["Mountain", "Llanowar Elves", "Shivan Dragon", "Lightning Bolt"] as Array[String])
	assert_eq(screen._menu_text("Sort deck"), "Sort deck (by type)")
	screen._run_command("Sort deck")
	var window := screen.open_dialogs()[0]
	var lines: Array[Button] = []
	for node in window.find_children("*", "Button", true, false):
		if (node as Button).text.strip_edges().trim_prefix("• ") == "As added": lines.append(node)
	assert_eq(lines.size(), 1)
	lines[0].pressed.emit()
	assert_eq(_shown(screen._deck_area), ["Lightning Bolt", "Shivan Dragon", "Mountain", "Llanowar Elves"] as Array[String])
	screen._switch_slot(1)
	assert_eq(screen.deck_order, DeckModel.ORDER_ADDED, "another deck, the same order")
	screen.queue_free()
	await _open()
	assert_eq(screen.deck_order, DeckModel.ORDER_ADDED, "and the next visit")
	Settings.set_value(DeckBuilderScreen.DECK_ORDER_SETTING, "sideways")
	screen.queue_free()
	await _open()
	assert_eq(screen.deck_order, DeckModel.ORDER_TYPE, "a word no order has")


# ---------------------------------------------------------- the memory --

func test_the_opening_state_is_the_filters_own() -> void:
	var fresh := DeckFilter.new()
	for key: String in DeckFilter.OPENING:
		assert_eq(fresh.get(key), DeckFilter.OPENING[key], key)
	assert_eq(fresh.remembered(), {}, "nothing narrowed, nothing written")


func test_the_filters_come_back_and_say_so() -> void:
	DeckBuilderScreen.remembers_filters = true
	await _open()
	assert_ne(screen._status_label.text, DeckBuilderScreen.FILTERS_KEPT)
	var whole := screen._inventory.entry_count()
	screen.filter.toggle_color(Mtg.ManaColor.R)
	screen.filter.toggle_type(Mtg.CardType.LAND)
	screen.filter.tick_rarity(DeckFilter.Rarity.RARE, false)
	screen.filter.cost_mode = DeckFilter.Cost.LE
	screen.filter.cost_value = 3
	screen.filter.sort_mode = DeckFilter.Sort.COST
	screen.filter.set_text("elf")
	screen._refresh_inventory()
	screen.filter.set_text("")
	screen._refresh_inventory()
	var narrowed := _shown(screen._inventory)
	var count := screen._inventory.entry_count()
	assert_lt(count, whole)
	screen.queue_free()
	await _open()
	assert_eq(screen._inventory.entry_count(), count)
	assert_eq(_shown(screen._inventory), narrowed, "the same cards in the same order")
	assert_eq(screen._status_label.text, DeckBuilderScreen.FILTERS_KEPT)
	assert_eq(screen.filter.text, "", "a typed name is a search, not a filter")
	screen.filter.select_all()
	screen._refresh_inventory()
	assert_eq(Settings.get_value(DeckBuilderScreen.FILTER_SETTING, null), {}, "Select All forgets them")


func test_a_file_edited_by_hand_narrows_nothing_it_cannot_name() -> void:
	var filter := DeckFilter.new()
	filter.take_remembered({"gold": "no", "cost_mode": 77, "cost_value": -5, "colors": ["red", 9999, Mtg.ManaColor.G],
		"types": 4, "rarities": [DeckFilter.Rarity.COMMON, 50], "artists": ["Mark Poole", 3], "nonsense": true})
	assert_false(filter.gold)
	assert_eq(filter.cost_mode, DeckFilter.Cost.HAS_X, "held to the last word there is")
	assert_eq(filter.cost_value, 0)
	assert_eq(filter.remembered()["colors"], [Mtg.ManaColor.G])
	assert_false(filter.remembered().has("types"))
	assert_eq(filter.remembered()["rarities"], [DeckFilter.Rarity.COMMON])
	assert_eq(filter.remembered()["artists"], ["Mark Poole"])
	for bad: Variant in [null, 7, "x", []]:
		var untouched := DeckFilter.new()
		untouched.take_remembered(bad)
		assert_eq(untouched.remembered(), {})


func test_dealt_and_won_cards_are_all_on_show() -> void:
	for script in ["draft_builder", "collection_builder"]:
		var builder: DeckBuilderScreen = load("res://game/deck_builder/%s.gd" % script).new()
		assert_eq(builder._filter_memory(), "", script)
		builder.free()
	var swap := TreasureSwapBuilder.new()
	assert_eq(swap._filter_memory(), "")
	swap.free()
	var hero := AdventureBuilder.new()
	assert_eq(hero._filter_memory(), AdventureBuilder.HERO_FILTER_SETTING, "the hero's apart from the free builder's")
	hero.free()
