extends GutTest
## THE CARD LISTS BY NAME, AND THE TRADER'S SORT (GitHub issue #28, "Card
## selection should be sorted", the issues round of 2026-12-08): the
## trader's browser ([CardTradePane]: a town, the Nomad's Bazaar, the
## Diamond Mine, the quest's free reward) listed the cards in the card
## registry's order — a plain text sort, "Island Sanctuary" before "Island
## of Wak-Wak" — with every card pack's cards after the base game's. Now
## every such list is by name, case and accents aside ("Æther" among the
## A's), and the trader has a small sort choice — Name, Mana value, Color,
## Type, Power, Toughness, Set, ties by name — remembered for the session,
## on the name box's row (nothing else moves), reached by the mouse, the
## keys (Tab, Enter) and the pad's pointer. A castle's picks are by name.
## The card chosen stays chosen, and in sight, through a new order.

const SAVES := "user://adventure_tests_c1208i_ftrade_sort"
const PANE := "res://game/adventure/world/card_trade_pane.gd"

var viewport: SubViewport
var screen: WorldScreen
var _packs: Array[String] = []
## The pane's script and its numbers, read at run time (the sort's words
## and helpers are this round's: a pane without them fails here, not at
## the script's parse).
var _script: Script = load(PANE)
var _consts: Dictionary = _script.get_script_constant_map()


func before_each() -> void:
	_packs = Settings.enabled_card_packs().duplicate()
	AdventureSetup.forget()
	AdventurePlayer.saves_folder = SAVES
	_remember(0)


func after_each() -> void:
	_remember(0)
	_switch(_packs)
	AdventureSetup.forget()
	CardValue.forget()
	CardShop.forget()
	CardTrade.forget()
	LairEvent.forget()
	AdventurePacks.forget()
	var dir := DirAccess.open(SAVES)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(SAVES)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER


# ------------------------------------------------------------- helpers --

func _switch(on: Array) -> void:
	for id in CardPacks.available_ids():
		if CardPacks.is_enabled(id) != (id in on):
			CardPacks.set_enabled(id, id in on)


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Whether the pane's script has static [param method].
func _has_static(method: String) -> bool:
	for row in _script.get_script_method_list():
		if String(row["name"]) == method:
			return true
	return false


## The session's sort put back to [param order] (0: Name) between tests.
func _remember(order: int) -> void:
	if _has_static("remember_sort"):
		_script.call("remember_sort", order)


func _words() -> Array:
	return _consts.get("SORT_WORDS", [])


## The index of sort [param words] ("Mana value"), -1 for none.
func _order(words: String) -> int:
	return _words().find(words)


func _hero(selected: Array) -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.seed_text = "48271"
	var ids: Array[String] = []
	ids.assign(selected)
	setup.packs = ids
	var versions := {}
	for id in ids:
		versions[id] = "1"
	var record := setup.resolve(versions)
	return AdventurePlayer.begin(record, AdventureSetup.make_world(record))


## A trader of [param player]'s on its own (no world screen).
func _pane(player: AdventurePlayer, way := CardTrade.BAZAAR, trade := 0) -> CardTradePane:
	var pane := CardTradePane.new()
	pane.player = player
	pane.way = way
	pane.trade = trade
	pane.color = "green"
	add_child_autofree(pane)
	return pane


## The Nomad's trader over the world screen in a viewport of its own (the
## real keys reach it).
func _world_trader(k := 1.0) -> CardTradePane:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	viewport.notification(Node.NOTIFICATION_VP_MOUSE_ENTER)
	screen = load("res://game/adventure/world/world_screen.tscn").instantiate()
	screen.record = setup.resolve({})
	viewport.add_child(screen)
	await _frames(3)
	screen.player.gold = 3000
	screen.hud.big = k > 1.0
	var trader := screen.open_trade(CardTrade.BAZAAR)
	await _frames(3)
	return trader


func _key(code: Key, letter := "", shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		key.shift_pressed = shift
		if letter != "":
			key.unicode = letter.unicode_at(0)
		viewport.push_input(key, true)
	await _frames(1)


func _click_at(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	viewport.push_input(motion, true)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = pressed
		click.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) \
			if pressed else 0
		click.position = at
		click.global_position = at
		viewport.push_input(click, true)
	await _frames(2)


func _sort_button(pane: Control) -> Button:
	return pane.find_child("TradeSort", true, false) as Button


func _set_sort(pane: CardTradePane, words: String) -> void:
	assert_true(pane.has_method("set_sort"), "the trader has a sort choice")
	assert_gt(_order(words), -1, "a sort called '%s'" % words)
	if pane.has_method("set_sort") and _order(words) >= 0:
		pane.call("set_sort", _order(words))


# --------------------------------------------------- the keys of a sort --

## The 1997 chips' order of a card's colour (Colorless, Black, Blue, Green,
## Red, White), a card of more than one colour after them.
func _color_rank(f: Dictionary) -> int:
	var bits := int(f.get("color", CardValue.COLORLESS))
	var hues := 0
	var first := 0
	for i in range(1, 6):
		if bits & (1 << i) != 0:
			hues += 1
			if first == 0:
				first = i
	return 6 if hues > 1 else first


## The 1997 type chips' order (Land … Artifact): a card's first chip.
func _type_rank(f: Dictionary) -> int:
	var bits := int(f.get("type", 0))
	for i in CardTradePane.TYPE_CHIPS.size():
		if bits & int(CardTradePane.TYPE_CHIPS[i][1]) != 0:
			return i
	return CardTradePane.TYPE_CHIPS.size()


## What [param card_name] sorts by under [param words] — the order's own
## number first, then the name, case and accents aside.
func _key_of(words: String, card_name: String, f: Dictionary) -> Array:
	var data := CardRegistry.get_card(card_name)
	var creature := data.types & Mtg.CardType.CREATURE != 0
	var rank := 0
	match words:
		"Mana value":
			rank = data.cost.mana_value() if data.cost != null else 0
		"Color":
			rank = _color_rank(f)
		"Type":
			rank = _type_rank(f)
		"Power":
			rank = data.power if creature else 100000
		"Toughness":
			rank = data.toughness if creature else 100000
		"Set":
			var at := CardRegistry.active_set_order().find(data.set_code)
			rank = at if at >= 0 else 100000
		"Rarity":   # the letters the cards wear, the scarcest first (issue #39)
			rank = ["legendary", "rare", "uncommon", "common", ""].find(DeckStats.rarity_tier(data))
	return [rank, DeckFilter.fold(card_name)]


## "" when [param names] stand in [param words]' order, else the first two
## out of it.
func _out_of_order(words: String, names: Array[String], facts: Dictionary) -> String:
	for i in range(1, names.size()):
		var a := _key_of(words, names[i - 1], facts.get(names[i - 1], {}))
		var b := _key_of(words, names[i], facts.get(names[i], {}))
		if a[0] > b[0] or (a[0] == b[0] and String(a[1]) > String(b[1])):
			return "%s (%s) before %s (%s)" % [names[i - 1], a, names[i], b]
	return ""


func _facts_of(player: AdventurePlayer, way: String) -> Dictionary:
	var out := {}
	for row in CardTrade.for_trader(player, way):
		out[String(row["name"])] = row["facts"]
	return out


# ---------------------------------------------------------------- tests --

func test_a_list_of_names_sorts_case_and_accents_aside() -> void:
	assert_true(_has_static("by_name"), "the panes' one name order")
	if not _has_static("by_name"):
		return
	var mixed: Array[String] = ["Zuran Orb", "Juzám Djinn", "Island Sanctuary", "Æther Storm", "Jump",
		"Island of Wak-Wak", "Abu Ja'far", "Juggernaut", "aardvark"]
	var got: Array[String] = _script.call("by_name", mixed)
	assert_eq(got, ["aardvark", "Abu Ja'far", "Æther Storm", "Island of Wak-Wak", "Island Sanctuary",
		"Juggernaut", "Jump", "Juzám Djinn", "Zuran Orb"] as Array[String])
	assert_eq(mixed[0], "Zuran Orb", "the list given is left as it was")


func test_the_trader_lists_by_name_by_default_in_every_trade() -> void:
	var player := _hero([])
	for way in [CardTrade.BAZAAR, CardTrade.MINE, CardTrade.TOWN, CardTrade.REWARD]:
		# A town of every colour's cards, so the whole list.
		var pane := _pane(player, way, 0)
		var names := pane.cards()
		assert_gt(names.size(), 500, "control: the base game's list (%s)" % way)
		assert_eq(_out_of_order("Name", names, {}), "", "by name (%s)" % way)
		var island := names.find("Island of Wak-Wak")
		assert_gt(island, -1, "control: Island of Wak-Wak offered")
		assert_lt(island, names.find("Island Sanctuary"), "case aside: 'of' before 'Sanctuary' (%s)" % way)


func test_a_card_pack_s_cards_stand_among_the_base_game_s() -> void:
	_switch(["pack-8"])
	var player := _hero(["pack-8"])
	var rows := CardTrade.for_trader(player, CardTrade.BAZAAR)
	assert_gt(rows.size(), CardTradePane.ROWS_AT_ONCE, "control: Mirage's cards make a long list")
	var pane := _pane(player)
	var names := pane.cards()
	assert_eq(names.size(), rows.size(), "every card still offered")
	assert_eq(_out_of_order("Name", names, {}), "", "Mirage's cards among the base game's, by name")
	await _frames(30)
	var list := pane.find_child("TradeCards", true, false) as ItemList
	assert_eq(list.item_count, names.size(), "the slices fill the whole list")
	for i in [0, 100, names.size() / 2, names.size() - 1]:
		var text := list.get_item_text(i)
		assert_true(text == names[i] or text.begins_with(names[i] + "-"),
			"row %d set in the order: %s, not %s" % [i, text, names[i]])
	# The quest's reward and a castle read the same list.
	var reward := _pane(player, CardTrade.REWARD)
	assert_eq(_out_of_order("Name", reward.cards(), {}), "", "the reward by name too")


func test_every_sort_orders_its_way_and_ties_by_name() -> void:
	var player := _hero([])
	var pane := _pane(player)
	var facts := _facts_of(player, CardTrade.BAZAAR)
	assert_eq(_words(), ["Name", "Mana value", "Color", "Type", "Power", "Toughness", "Set",
		"Rarity"], "the sorts, Name first")
	var whole := pane.cards().size()
	for words in _words():
		_set_sort(pane, String(words))
		var names := pane.cards()
		assert_eq(names.size(), whole, "%s: the same cards" % words)
		assert_eq(_out_of_order(String(words), names, facts), "", "%s: in its order" % words)
		var button := _sort_button(pane)
		assert_not_null(button, "the sort's button")
		if button != null:
			assert_eq(button.text, "Sort: %s" % words, "the button names the order")
	# A creature's power first, the other cards after them.
	_set_sort(pane, "Power")
	var names := pane.cards()
	var last_creature := -1
	for i in names.size():
		if CardRegistry.get_card(names[i]).types & Mtg.CardType.CREATURE != 0:
			last_creature = i
	assert_gt(last_creature, 0, "control: creatures listed")
	assert_eq(CardRegistry.get_card(names[last_creature + 1]).types & Mtg.CardType.CREATURE, 0,
		"the cards that are no creatures after them")


func test_the_sort_narrows_with_the_chips_and_the_name_box_and_keeps_the_counts() -> void:
	var player := _hero([])
	player.cards.append({"card": "Shivan Dragon", "decks": []})
	var pane := _pane(player)
	_set_sort(pane, "Mana value")
	pane.color_filter = 16
	pane._sync_chips()
	pane._search.text = "dragon"
	pane.refresh()
	var names := pane.cards()
	assert_true("Shivan Dragon" in names, "control: the red dragons")
	assert_eq(_out_of_order("Mana value", names, _facts_of(player, CardTrade.BAZAAR)), "", "narrowed, in order")
	for card_name in names:
		assert_true(card_name.to_lower().contains("dragon"), "the name looked for: %s" % card_name)
	var list := pane.find_child("TradeCards", true, false) as ItemList
	var at := names.find("Shivan Dragon")
	assert_eq(list.get_item_text(at), "Shivan Dragon-1", "the copies owned still read")


func test_the_order_is_remembered_for_the_session() -> void:
	var player := _hero([])
	var first := _pane(player)
	_set_sort(first, "Toughness")
	var order := first.cards()
	var again := _pane(player, CardTrade.MINE)
	var button := _sort_button(again)
	assert_not_null(button)
	if button != null:
		assert_eq(button.text, "Sort: Toughness", "the next trader opens in the order chosen")
	assert_eq(again.cards(), order, "the same order")
	_remember(0)
	var fresh := _pane(player)
	assert_eq(_sort_button(fresh).text if _sort_button(fresh) != null else "", "Sort: Name")


func test_the_card_chosen_stays_chosen_and_in_sight_through_a_new_order() -> void:
	_switch(["pack-8"])
	var player := _hero(["pack-8"])
	var pane := _pane(player)
	pane.size = Vector2(1000, 600)
	await _frames(30)
	var list := pane.find_child("TradeCards", true, false) as ItemList
	var card := "Zombie Master"
	pane.choose(card)
	await _frames(2)
	for words in ["Mana value", "Set", "Color", "Name"]:
		_set_sort(pane, words)
		await _frames(30)
		assert_eq(pane.chosen, card, "%s: still chosen" % words)
		var at := pane._shown.find(card)
		assert_eq(Array(list.get_selected_items()), [at], "%s: selected in its new place" % words)
		var bar := list.get_v_scroll_bar()
		var row := list.get_item_rect(at)
		assert_true(row.position.y >= bar.value - 1.0 and row.end.y <= bar.value + list.size.y + 1.0,
			"%s: in sight (row %s, scroll %s)" % [words, row, bar.value])
	# Nothing chosen: a new order opens at its top.
	pane.choose("")
	list.get_v_scroll_bar().value = 2000
	_set_sort(pane, "Type")
	await _frames(30)
	assert_almost_eq(list.get_v_scroll_bar().value, 0.0, 1.0, "a new order from its top")


func test_the_sort_sits_on_the_name_box_s_row_and_moves_nothing() -> void:
	for k in [1.0, WorldHud.BIG]:
		var trader := await _world_trader(k)
		var button := _sort_button(trader)
		assert_not_null(button, "the sort's button (k %s)" % k)
		if button == null:
			return
		var search := trader.find_child("TradeSearch", true, false) as LineEdit
		assert_same(button.get_parent(), search.get_parent(), "beside the name box")
		var row := search.get_parent() as Control
		assert_eq(row.get_combined_minimum_size().y, search.get_combined_minimum_size().y,
			"the row no taller than the name box (k %s): nothing under it moves" % k)
		var list := trader.find_child("TradeCards", true, false) as ItemList
		assert_almost_eq(list.size.x, (CardTradePane.LAYOUTS[trader.layout][0] as Vector2).x * trader.grown, 2.0,
			"the list as wide as the pane made it (k %s)" % k)
		assert_true(search.size.x >= search.custom_minimum_size.x, "the name box keeps its room")
		var view := Rect2(Vector2.ZERO, Vector2(viewport.size))
		for control: Control in [button, search, list, trader]:
			assert_true(view.encloses(control.get_global_rect()),
				"%s inside the window (k %s): %s" % [control.name, k, control.get_global_rect()])
		# Its words never change its width (the name box does not jump).
		var width := button.size.x
		for words in _words():
			_set_sort(trader, String(words))
			await _frames(1)
			assert_almost_eq(button.size.x, width, 0.5, "'%s' the same width" % words)
			assert_true(button.get_minimum_size().x <= button.size.x + 0.5, "'%s' not cut" % words)
		screen.queue_free()
		viewport.queue_free()
		await _frames(2)


func test_the_mouse_the_keys_and_the_pad_reach_the_sort() -> void:
	var trader := await _world_trader()
	var button := _sort_button(trader)
	assert_not_null(button)
	if button == null:
		return
	var list := trader.find_child("TradeCards", true, false) as ItemList
	var search := trader.find_child("TradeSearch", true, false) as LineEdit
	# The mouse: a click the next order, a right click the one before; the
	# keys stay the list's.
	assert_true(list.has_focus(), "control: the list has the keys as the trader opens")
	await _click_at(button.get_global_rect().get_center())
	assert_eq(button.text, "Sort: Mana value", "a click: the next order")
	assert_true(list.has_focus(), "the keys back on the list after a click")
	await _click_at(button.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
	assert_eq(button.text, "Sort: Name", "a right click: the order before")
	# The keys: Tab from the name box, Enter on it.
	search.grab_focus()
	await _key(KEY_TAB)
	assert_true(button.has_focus(), "Tab from the name box: the sort")
	await _key(KEY_ENTER)
	assert_eq(button.text, "Sort: Mana value", "Enter: the next order")
	await _key(KEY_SPACE)
	assert_eq(button.text, "Sort: Color", "Space too")
	# A letter typed still goes to the name box.
	await _key(KEY_S, "s")
	assert_true(search.has_focus(), "a letter on the sort goes to the name box")
	assert_eq(search.text, "s")
	await _key(KEY_ESCAPE)
	# The pad's pointer lands on it as on any choice.
	assert_true(PadControls._listens(button), "a target of the pad's hop")
	assert_ne(button.mouse_filter, Control.MOUSE_FILTER_IGNORE)


func test_a_castle_s_picks_are_by_name() -> void:
	_switch(["pack-8"])
	var player := _hero(["pack-8"])
	player.monsters = []
	player.siege_active = false
	var pane := CastleWinPane.make(player, CastleWin.beat(player, 2))
	add_child_autofree(pane)
	PaneStyle.centre(pane)
	await _frames(2)
	pane.choose("continue")
	pane.choose("continue")
	await _frames(2)
	assert_eq(pane.step, "pick", "control: at the picks")
	var names := pane.shown()
	var offered := CastleWin.offered(player, [], 3)
	assert_eq(names.size(), offered.size(), "every green card offered")
	assert_eq(_out_of_order("Name", names, {}), "", "the picks by name, Mirage's among them")
	pane.type_filter = CardValue.CREATURE
	pane._refresh()
	var creatures := pane.shown()
	assert_lt(creatures.size(), names.size(), "control: the chip narrows")
	assert_eq(_out_of_order("Name", creatures, {}), "", "narrowed, still by name")


func test_the_order_is_made_once_for_a_list() -> void:
	assert_true(_has_static("in_order"), "the trader's list in an order")
	if not _has_static("in_order"):
		return
	_switch(["pack-3", "pack-5", "pack-8", "pack-9"])
	var player := _hero(["pack-3", "pack-5", "pack-8", "pack-9"])
	var rows := CardTrade.for_trader(player, CardTrade.BAZAAR)
	var began := Time.get_ticks_usec()
	var first: Array = _script.call("in_order", rows, 0)
	var made := Time.get_ticks_usec() - began
	began = Time.get_ticks_usec()
	var again: Array = _script.call("in_order", rows, 0)
	var kept := Time.get_ticks_usec() - began
	gut.p("in_order: %d rows, made in %.1f ms, kept %.3f ms" % [rows.size(), made / 1000.0, kept / 1000.0])
	assert_eq(first.size(), rows.size())
	assert_true(is_same(first, again), "asked again: the order kept, not made again")
	assert_true(is_same(CardTrade.for_trader(player, CardTrade.BAZAAR), rows), "the trade's own list untouched")
	var by_mana: Array = _script.call("in_order", rows, _order("Mana value"))
	assert_false(is_same(by_mana, first), "another order: its own list")
