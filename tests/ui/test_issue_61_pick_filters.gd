extends GutTest
## GITHUB ISSUE #61 (2027-01-01): the Mindstealer's reward, a duplicate of
## one of the hero's cards, was picked from a list of every card in the bag
## by name alone. A pick from more cards than the list shows at once has the
## traders' color and type chips and their sort; where the cards are the
## hero's own, In a deck and a chip for each deck ([CardListPane]).

const OWNED := {"Forest": [0, 1], "Swamp": [1], "Grizzly Bears": [0], "Llanowar Elves": [0, 1],
	"Hypnotic Specter": [1], "Dark Ritual": [1], "Giant Growth": [0], "Serra Angel": [], "Air Elemental": [],
	"Lightning Bolt": [], "Counterspell": [], "Disenchant": [], "Sol Ring": [0, 1], "Black Lotus": [],
	"Craw Wurm": [], "Shivan Dragon": [], "Wrath of God": [], "Terror": [1], "Fireball": [], "Island": [],
	"Mountain": [], "Plains": [], "Ornithopter": [], "Juggernaut": [], "Scryb Sprites": [], "Unsummon": [],
	"Stone Rain": [], "Regrowth": []}

var over: CanvasLayer
var _sorted_by := 0


func before_each() -> void:
	_sorted_by = CardTradePane.sort_by
	CardTradePane.sort_by = CardTradePane.Sort.NAME
	get_viewport().gui_release_focus()
	over = CanvasLayer.new()
	over.layer = 200
	add_child_autofree(over)


func after_each() -> void:
	CardTradePane.sort_by = _sorted_by
	get_viewport().gui_release_focus()
	Input.flush_buffered_events()


func _hero() -> AdventurePlayer:
	var hero := AdventurePlayer.new()
	hero.deck_names[1] = "Night Shift"
	for card_name: String in OWNED:
		hero.cards.append({"card": card_name, "decks": OWNED[card_name]})
	hero.cards.append({"card": "Terror", "decks": []})
	return hero


func _open(hero: AdventurePlayer, own := true, k := 1.0) -> CardListPane:
	var list := CardListPane.new()
	list.title = "Pick a card"
	list.subtitle = "A copy of one of your own cards."
	list.cards = CardListPane.counted(hero.cards.map(func(c: Dictionary) -> String: return String(c["card"])))
	list.picking = true
	list.k = k
	if own:
		list.own_cards(hero)
	over.add_child(list)
	PaneStyle.centre(list)
	return list


func _press(list: CardListPane, chip: String) -> void:
	var button := list.find_child("Chip_" + chip, true, false) as Button
	assert_not_null(button, chip)
	if button != null:
		button.button_pressed = not button.button_pressed


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for down in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = down
		click.position = at
		click.global_position = at
		get_viewport().push_input(click, true)


func _names(names: Array) -> Array[String]:
	var out: Array[String] = []
	out.assign(names)
	return out


func test_in_a_deck_and_each_deck() -> void:
	var list := _open(_hero())
	assert_eq(list.names().size(), OWNED.size(), "every card, no chip pressed")
	_press(list, "Inadeck")
	assert_eq(list.names(), _names(["Dark Ritual", "Forest", "Giant Growth", "Grizzly Bears", "Hypnotic Specter",
		"Llanowar Elves", "Sol Ring", "Swamp", "Terror"]))
	_press(list, "Deck2")
	assert_eq(list.names(), _names(["Dark Ritual", "Forest", "Hypnotic Specter", "Llanowar Elves", "Sol Ring",
		"Swamp", "Terror"]))
	assert_false((list.find_child("Chip_Inadeck", true, false) as Button).button_pressed, "one chip of a row")
	assert_string_contains((list.find_child("Chip_Deck2", true, false) as Button).tooltip_text, "Night Shift")
	assert_null(list.find_child("Chip_Deck3", true, false), "a deck with no card listed has no chip")
	_press(list, "Black")
	assert_eq(list.names(), _names(["Dark Ritual", "Hypnotic Specter", "Swamp", "Terror"]),
		"with the color (a land its mana's, as at the traders)")
	_press(list, "Instant")
	assert_eq(list.names(), _names(["Dark Ritual", "Terror"]), "and the type, an old interrupt an Instant")
	for chip in ["Deck2", "Black", "Instant"]:
		_press(list, chip)
	assert_eq(list.names().size(), OWNED.size(), "pressed again: every card")
	assert_eq((list.find_child("ListCards", true, false) as ItemList).item_count, OWNED.size())


func test_the_sort_is_the_traders_own() -> void:
	var list := _open(_hero())
	var sort := list.find_child("ListSort", true, false) as Button
	assert_eq(sort.text, "Sort: Name")
	await wait_process_frames(2)
	_press(list, "Summon")
	_click(sort.get_global_rect().get_center())
	assert_eq(sort.text, "Sort: Mana value")
	assert_eq(list.names().slice(0, 3), _names(["Ornithopter", "Llanowar Elves", "Scryb Sprites"]))
	assert_eq(CardTradePane.sort_by, CardTradePane.Sort.MANA_VALUE, "kept for the traders too")
	assert_eq(get_viewport().gui_get_focus_owner(), list.find_child("ListCards", true, false), "the keys back on the list")
	_click(sort.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_eq(sort.text, "Sort: Name", "a right click: the one before")
	list.queue_free()
	CardTradePane.sort_by = CardTradePane.Sort.POWER
	list = _open(_hero())
	assert_eq((list.find_child("ListSort", true, false) as Button).text, "Sort: Power", "the next list opens in it")
	assert_eq(list.names()[0], "Ornithopter")


func test_the_card_chosen_is_kept_while_it_is_listed() -> void:
	var list := _open(_hero())
	var got: Array[String] = []
	list.picked.connect(func(card_name: String) -> void: got.append(card_name))
	list.choose("Terror")
	_press(list, "Black")
	assert_eq(list.chosen, "Terror")
	list.step_sort(1)
	assert_eq(list.chosen, "Terror")
	list.pick()
	assert_eq(got, _names(["Terror"]))
	_press(list, "Green")
	assert_eq(list.chosen, "", "a card no longer listed is not chosen")
	assert_true((list.find_child("ListChoose", true, false) as Button).disabled)


func test_where_the_tools_stand() -> void:
	var hero := _hero()
	var list := _open(hero, false)
	assert_not_null(list.find_child("ListSort", true, false))
	assert_null(list.find_child("Chip_Inadeck", true, false), "not the hero's own cards: no decks")
	list.queue_free()
	for entry: Dictionary in hero.cards:
		entry["decks"] = [0] if entry["card"] == "Forest" else []
	list = _open(hero)
	assert_not_null(list.find_child("Chip_Inadeck", true, false))
	assert_null(list.find_child("Chip_Deck1", true, false), "one deck alone: In a deck says it")
	list.queue_free()
	hero.cards = hero.cards.slice(0, 20)
	list = _open(hero)
	assert_null(list.find_child("ListSort", true, false), "a list seen whole: as it was")
	assert_null(list.find_child("SearchRow", true, false))


func test_the_pane_stays_in_the_window() -> void:
	# The base window, and the big buttons of a touch screen in it.
	for k: float in [1.0, WorldHud.BIG]:
		var hero := _hero()
		for card_name in CardRegistry.all_names().slice(0, 80):
			hero.cards.append({"card": card_name, "decks": [2]})
		var window := SubViewport.new()
		window.size = Vector2i(1280, 800)
		add_child_autofree(window)
		var list := CardListPane.new()
		list.title = "Pick a card"
		list.subtitle = "A copy of one of your own cards."
		list.cards = CardListPane.counted(hero.cards.map(func(c: Dictionary) -> String: return String(c["card"])))
		list.picking = true
		list.k = k
		list.own_cards(hero)
		window.add_child(list)
		PaneStyle.centre(list)
		await wait_process_frames(3)
		assert_true(Rect2(0, 0, 1280, 800).encloses(list.get_global_rect()), "%s at %s" % [list.get_global_rect(), k])
		for row_name in ["Colors", "Types", "Decks", "SearchRow"]:
			var row := list.find_child(row_name, true, false) as Control
			assert_true(list.get_global_rect().encloses(row.get_global_rect()), "%s %s" % [row_name, row.get_global_rect()])


func test_the_duplicate_and_the_wise_mans_copy_list_the_heros_own() -> void:
	# The two callers say so ([method CardListPane.own_cards]).
	for path: String in ["res://game/adventure/world/encounter_pane.gd", "res://game/adventure/world/world_screen.gd"]:
		assert_string_contains(FileAccess.get_file_as_string(path), "own_cards(player)")
