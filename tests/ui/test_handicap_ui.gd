extends GutTest
## HANDICAPS ON SCREEN ([HandicapWindow], [Handicaps]; the owner,
## 2026-12-06: "another button below campaign setting called "Handicap" -
## player side only! (This player side should be explained)"): the
## Embark's button under the Campaign Settings' line and its own line; the
## window saying what "player side only" means, its rows taking effect as
## chosen, None, Escape; the cards' page (no land, a tick a card, Barred
## only, Allow all); the adventure's deck builder refusing a barred card
## and asking before it is left with one; the Nomad's Bazaar trading once.

const SAVES := "user://adventure_tests_handicap_ui"


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()
	AdventurePlayer.saves_folder = SAVES


func after_each() -> void:
	AdventureSetup.forget()
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()


func _embark() -> EmbarkScreen:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _labels(node: Node) -> String:
	var out := ""
	if node is Label:
		out += String((node as Label).text) + "\n"
	for child in node.get_children():
		out += _labels(child)
	return out


# ------------------------------------------------------------ the Embark --

func test_the_button_stands_beside_campaign_settings_its_line_under() -> void:
	var screen := await _embark()
	var button := screen.find_child("Handicap", true, false) as Button
	assert_not_null(button)
	assert_eq(button.get_parent(), screen.settings_button.get_parent(), "on the Campaign Settings' row")
	assert_eq(button.get_index(), screen.settings_button.get_index() + 1, "beside it")
	var row := screen.find_child("CampaignSummaryRow", true, false) as Control
	var line := screen.find_child("HandicapSummary", true, false) as Label
	assert_eq(line.get_index(), row.get_index() + 1, "its line under the settings' line")
	assert_eq(line.text, Handicaps.NONE_WORDS)
	assert_string_contains(button.tooltip_text, "never the wizards' and creatures' decks")
	var magic := screen.find_child("MagicPanel", true, false) as Control
	assert_true(magic.get_global_rect().encloses(line.get_global_rect()), "in its panel")
	assert_true(magic.get_global_rect().encloses(button.get_global_rect()), "in its panel")


func test_the_window_explains_and_takes_each_choice() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	await get_tree().process_frame
	assert_true(screen.handicaps_shown())
	var window := screen.find_child("HandicapWindow", true, false) as Control
	assert_true(window.visible)
	assert_string_contains(_labels(window), "Handicaps bind only you")
	assert_string_contains(_labels(window), "keep their decks as they were built")
	assert_true(screen.get_viewport_rect().encloses(window.get_global_rect()),
		"on the screen: %s in %s" % [window.get_global_rect(), screen.get_viewport_rect()])
	for base in HandicapWindow.ROWS:
		assert_not_null(window.find_child(base, true, false), base)
	var rarity := window.find_child("Rarity", true, false) as OptionButton
	rarity.select(HandicapWindow.RARITY_CHOICES.find(Handicaps.PAUPER))
	rarity.item_selected.emit(rarity.selected)
	(window.find_child("Most60", true, false) as CheckBox).button_pressed = true
	var colors := window.find_child("DeckColors", true, false) as OptionButton
	colors.select(HandicapWindow.COLOR_CHOICES.find("red"))
	colors.item_selected.emit(colors.selected)
	assert_eq(screen.setup.handicaps, {Handicaps.PAUPER: true, Handicaps.MOST_60: true, Handicaps.COLORS: "red"})
	var line := screen.find_child("HandicapSummary", true, false) as Label
	assert_eq(line.text, "One color: red · At most 60 · Pauper")
	assert_string_contains((window.find_child("DeckColorsLine", true, false) as Label).text, "lands that make red or no colored mana")
	# None, then Escape (the window's Done).
	(window.find_child("NoHandicaps", true, false) as Button).pressed.emit()
	assert_eq(screen.setup.handicaps, {})
	assert_eq(line.text, Handicaps.NONE_WORDS)
	assert_eq(rarity.selected, 0, "Every rarity again")
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	screen._unhandled_input(escape)
	assert_false(screen.handicaps_shown(), "Escape is Done")


func test_the_cards_page_bars_any_card_but_a_land() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	var window := screen._handicaps
	window.open_cards()
	await get_tree().process_frame
	assert_true(window.picking())
	var listed := window.listed()
	assert_gt(listed.size(), 400)
	assert_false(listed.has("Forest") or listed.has("Tundra"), "no land")
	window.bar("Shivan Dragon")
	window.bar("Serra Angel")
	assert_eq(Handicaps.excluded(screen.setup.handicaps), ["Serra Angel", "Shivan Dragon"] as Array[String])
	(window.find_child("BarredOnly", true, false) as CheckBox).button_pressed = true
	assert_eq(window.listed(), ["Serra Angel", "Shivan Dragon"] as Array[String])
	var tree := window.find_child("CardList", true, false) as Tree
	assert_eq(tree.get_root().get_child_count(), 2)
	assert_true(tree.get_root().get_child(0).is_checked(0), "ticked: barred")
	assert_string_contains((window.find_child("BarredCount", true, false) as Label).text, "2 cards")
	assert_eq((screen.find_child("HandicapSummary", true, false) as Label).text, "2 cards barred")
	(window.find_child("AllowAll", true, false) as Button).pressed.emit()
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), 2, "asked first")
	(window.find_child("WipeYes", true, false) as Button).pressed.emit()
	assert_eq(screen.setup.handicaps, {})
	# Escape: the cards' page back to the handicaps, then the window shut.
	screen.close_handicaps()
	assert_false(window.picking())
	assert_true(screen.handicaps_shown())
	screen.close_handicaps()
	assert_false(screen.handicaps_shown())


# ------------------------------------------------------ the deck builder --

func _builder(player: AdventurePlayer) -> AdventureBuilder:
	var builder := AdventureBuilder.new()
	builder.player = player
	add_child_autofree(builder)
	await get_tree().process_frame
	return builder


func test_the_builder_refuses_a_barred_card() -> void:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = {Handicaps.COLORS: "red", Handicaps.ONE_COPY: true}
	for card_name in ["Lightning Bolt", "Lightning Bolt", "Serra Angel", "Mountain", "Mountain"]:
		player.cards.append({"card": card_name, "decks": []})
	var builder := await _builder(player)
	assert_true(builder._add_one("Lightning Bolt"))
	assert_false(builder._add_one("Lightning Bolt"), "one copy of each card")
	assert_false(builder._add_one("Serra Angel"), "not red")
	assert_true(builder._add_one("Mountain"))
	assert_true(builder._add_one("Mountain"), "basic lands aside")
	assert_eq(builder.deck.total(), 3)
	assert_string_contains(builder.keeps_text(), "Handicaps")


func test_the_builder_asks_before_it_leaves_with_a_barred_card() -> void:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = {Handicaps.NO_POWER_NINE: true}
	for card_name in ["Lightning Bolt", "Black Lotus", "Mountain"]:
		player.cards.append({"card": card_name, "decks": [0]})
	var builder := await _builder(player)
	var closed := [0]
	builder.closed.connect(func() -> void: closed[0] += 1)
	builder._exit()
	assert_eq(closed[0], 0, "the builder stays")
	assert_eq(builder.open_dialogs().size(), 1)
	var box := builder.open_dialogs()[0] as Control
	assert_string_contains(_labels(box), "Black Lotus")
	assert_string_contains((box.find_child("HandicapsGoing", true, false) as Label).text, "Black Lotus",
		"the copies it takes out named")
	(box.find_child("RemoveBarred", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(closed[0], 1, "Remove These Cards, and on out")
	assert_false(player.deck_cards().has("Black Lotus"))
	assert_eq(player.cards.size(), 3, "the card is still the hero's")


# ------------------------------------------------------- the Nomad's Bazaar --

func _hero() -> AdventurePlayer:
	var setup := AdventureSetup.new()
	setup.player_name = "Goya"
	setup.color = "red"
	setup.difficulty = 1
	setup.walker = "male"
	setup.seed_text = "12345"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.gold = 5000
	return player


func test_the_bazaar_trades_once_under_the_handicap() -> void:
	for once in [false, true]:
		var player := _hero()
		if once:
			player.handicaps = {Handicaps.BAZAAR_ONE: true}
		var pane := CardTradePane.new()
		pane.player = player
		pane.way = CardTrade.BAZAAR
		add_child_autofree(pane)
		await get_tree().process_frame
		var finished := [0]
		pane.done.connect(func() -> void: finished[0] += 1)
		var held := player.cards.filter(func(c: Dictionary) -> bool: return c["card"] == "Grizzly Bears").size()
		pane.choose("Grizzly Bears")
		pane.trade_chosen()
		assert_eq(player.cards.filter(func(c: Dictionary) -> bool: return c["card"] == "Grizzly Bears").size(),
			held + 1, "traded: %s" % pane._note.text)
		assert_eq(pane.taken, once)
		assert_eq(finished[0], 1 if once else 0, "the pane goes after one card only under the handicap")


func test_the_lair_offers_only_leave_after_the_one_card() -> void:
	var player := _hero()
	player.handicaps = {Handicaps.BAZAAR_ONE: true}
	var pane := LairPane.new()
	pane.player = player
	pane.event = {"event": LairEvent.BAZAAR, "name": "Nomad's Bazaar"}
	add_child_autofree(pane)
	await get_tree().process_frame
	pane.traded(true, "You trade 120 gold pieces for Grizzly Bears.")
	assert_null(pane.find_child("Choice_bazaar", true, false), "no second trade")
	assert_not_null(pane.find_child("Choice_leave", true, false))
	assert_string_contains(_labels(pane), Handicaps.BAZAAR_DONE)


func test_the_list_stops_at_its_most_and_keeps_what_it_holds() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	var window := screen._handicaps
	var many: Array[String] = []
	for i in Handicaps.EXCLUDED_MOST:
		many.append("Card %04d" % i)
	screen.setup.handicaps = {Handicaps.EXCLUDED: many}
	assert_false(window.bar("Aardvark"), "refused when full")
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), Handicaps.EXCLUDED_MOST)
	assert_false(Handicaps.excluded(screen.setup.handicaps).has("Aardvark"))
	assert_true(Handicaps.excluded(screen.setup.handicaps).has("Card 0999"), "nothing dropped")


func test_a_barred_card_not_installed_is_listed_to_allow_again() -> void:
	var screen := await _embark()
	screen.setup.handicaps = {Handicaps.EXCLUDED: ["Nowhere Card"]}
	screen.open_handicaps()
	var window := screen._handicaps
	window.open_cards()
	(window.find_child("BarredOnly", true, false) as CheckBox).button_pressed = true
	assert_eq(window.listed(), ["Nowhere Card"] as Array[String])
	window.close_cards()
	window.close()
	await get_tree().process_frame
	assert_eq(screen.get_viewport().gui_get_focus_owner(), screen.handicap_button, "the keys back on the button")


func test_a_won_town_prize_they_bar_is_said() -> void:
	var player := _hero()
	player.handicaps = {Handicaps.COLORS: "green"}
	player.cards.append({"card": "Serra Angel", "decks": []})
	assert_false(RuledTowns._into_deck(player, "Serra Angel"))
	assert_true(RuledTowns._into_deck(player, "Grizzly Bears"), "a card they allow")


# --------------------------------------------- the second list (2026-12-06) --

func test_the_new_rows_stand_in_two_columns_on_the_screen() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	await get_tree().process_frame
	var window := screen.find_child("HandicapWindow", true, false) as Control
	var left := window.find_child("CardsOut", true, false) as Control
	var right := window.find_child("DeckAndDuels", true, false) as Control
	for base in HandicapWindow.LEFT_ROWS:
		assert_true(left.is_ancestor_of(window.find_child(base, true, false)), base + " on the left")
	for base in HandicapWindow.RIGHT_ROWS:
		assert_true(right.is_ancestor_of(window.find_child(base, true, false)), base + " on the right")
	assert_true(screen.get_viewport_rect().encloses(window.get_global_rect()),
		"on the screen: %s" % window.get_global_rect())
	(window.find_child("NoAnteCards", true, false) as CheckBox).button_pressed = true
	(window.find_child("NoMulligans", true, false) as CheckBox).button_pressed = true
	var rarity := window.find_child("Rarity", true, false) as OptionButton
	rarity.select(HandicapWindow.RARITY_CHOICES.find(Handicaps.PEASANT))
	rarity.item_selected.emit(rarity.selected)
	assert_eq(screen.setup.handicaps, {Handicaps.NO_ANTE_CARDS: true, Handicaps.NO_MULLIGANS: true,
		Handicaps.PEASANT: true})
	assert_eq((screen.find_child("HandicapSummary", true, false) as Label).text,
		"Peasant · No mulligans · No ante cards")
	assert_string_contains((window.find_child("RarityLine", true, false) as Label).text, "common or an uncommon")
	assert_true(window.get_viewport().gui_get_focus_owner() == null
		or window.is_ancestor_of(window.get_viewport().gui_get_focus_owner()), "the keys in the window")


func test_a_challenge_code_is_copied_and_a_friends_is_used() -> void:
	var screen := await _embark()
	screen.setup.seed_text = "102231"
	screen.choose_color("red")
	screen.choose_difficulty(1)
	screen.open_handicaps()
	await get_tree().process_frame
	var window := screen._handicaps
	window.choose(Handicaps.ONE_COPY, true)
	var box := window.find_child("CodeBox", true, false) as LineEdit
	assert_eq(box.text, ChallengeCode.encode("102231", "red", 1, false, {Handicaps.ONE_COPY: true}),
		"the box holds the choices' code")
	(window.find_child("CopyCode", true, false) as Button).pressed.emit()
	assert_eq((window.find_child("ChallengeCodeLine", true, false) as Label).text, HandicapWindow.CODE_COPIED)
	# A friend's code: their seed, color, difficulty, Ironman and handicaps.
	var friends := ChallengeCode.encode("Valley", "green", 3, true,
		{Handicaps.PAUPER: true, Handicaps.COLORS: "green", Handicaps.NO_MULLIGANS: true})
	box.text = friends
	(window.find_child("UseCode", true, false) as Button).pressed.emit()
	assert_eq([screen.setup.seed_text, screen.setup.color, screen.setup.difficulty, screen.setup.ironman],
		["Valley", "green", 3, true])
	assert_eq(screen.setup.handicaps, {Handicaps.PAUPER: true, Handicaps.COLORS: "green", Handicaps.NO_MULLIGANS: true})
	assert_eq((screen.find_child("WorldSeed", true, false) as LineEdit).text, "Valley", "the Embark shows the seed")
	assert_eq((screen.find_child("HandicapSummary", true, false) as Label).text,
		"One color: green · Pauper · No mulligans")
	assert_string_contains((window.find_child("ChallengeCodeLine", true, false) as Label).text,
		"Challenge taken: World seed Valley, green, Wizard, Ironman")
	assert_true(screen.ironman_button.button_pressed, "Ironman shown")
	# A stranger's words change nothing.
	var before := screen.setup.handicaps.duplicate(true)
	box.text = "SHC-HELLO-WORLD"
	assert_false(window.use_code(box.text))
	assert_eq((window.find_child("ChallengeCodeLine", true, false) as Label).text, ChallengeCode.NOT_A_CODE)
	assert_eq(screen.setup.handicaps, before)
	assert_eq(screen.setup.seed_text, "Valley")


func test_the_hall_shows_how_many_handicaps_a_win_was_under() -> void:
	var lines: Array[Dictionary] = [
		{"id": "a", "name": "Kiri", "portrait": "", "color": "red", "difficulty": 2, "score": 900, "days": 40,
			"wins": 30, "date": "2026-12-06T10:00:00Z", "life_rule": AdventurePlayer.LIFE_RELOAD,
			"handicaps": "One color: red · Pauper · No mulligans", "handicap_count": 3},
		{"id": "b", "name": "Ola", "portrait": "", "color": "blue", "difficulty": 2, "score": 800, "days": 40,
			"wins": 30, "date": "2026-12-06T10:00:00Z", "life_rule": AdventurePlayer.LIFE_RELOAD,
			"handicaps": "", "handicap_count": 0}]
	var pane := HallOfFamePane.new()
	pane.show_entries(lines)
	add_child_autofree(pane)
	await get_tree().process_frame
	var shown := pane.lines()
	assert_eq(shown[0][HallOfFamePane.COLUMNS.size() - 1], "3")
	assert_eq(shown[1][HallOfFamePane.COLUMNS.size() - 1], "", "none: empty")
	assert_eq(shown[0][4], "Sorcerer", "the level as it was")
	var cell := pane.find_child("Handicaps", true, false) as Label
	assert_string_contains(cell.tooltip_text, "Won under 3 handicaps: One color: red · Pauper · No mulligans")


func test_the_lists_question_says_one_card_and_comes_once() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	await get_tree().process_frame
	var window := screen._handicaps
	window.bar("Shivan Dragon")
	var none := window.find_child("NoHandicaps", true, false) as Button
	none.grab_focus()
	none.pressed.emit()
	none.pressed.emit()
	await get_tree().process_frame
	var asks := window.find_children("WipeAsk", "", true, false)
	assert_eq(asks.size(), 1, "one question at a time")
	assert_string_contains(_labels(asks[0]), "allow the 1 card on your list again?")
	(window.find_child("WipeNo", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(window.get_viewport().gui_get_focus_owner(), none, "the keys back on None")
	assert_eq(Handicaps.excluded(screen.setup.handicaps), ["Shivan Dragon"] as Array[String], "No keeps the list")


func test_escape_in_the_code_box_is_done() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	await get_tree().process_frame
	var box := screen.find_child("CodeBox", true, false) as LineEdit
	box.grab_focus()
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	screen._handicaps._input(escape)
	assert_false(screen.handicaps_shown(), "the window closed")
