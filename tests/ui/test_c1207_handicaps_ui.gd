extends GutTest
## THE BUG CAMPAIGN OF 2026-12-07, HANDICAPS ON SCREEN: Move by color into
## deck under At most 60 cards gives the room to the spells first, the basic
## lands after, and says what a handicap kept out (H3; One copy too); Use
## (a friend's challenge code) asks before it takes the player's own list
## away, as None and Allow all ask (H4).

const GREEN_SPELLS := ["Giant Growth", "Grizzly Bears", "Llanowar Elves", "Scryb Sprites", "Wild Growth",
	"Tranquility", "Shanodin Dryads", "War Mammoth", "Stream of Life", "Regeneration", "Lure", "Fog",
	"Ironroot Treefolk", "Thicket Basilisk", "Craw Wurm", "Durkwood Boars", "Cockatrice", "Sylvan Library",
	"Pradesh Gypsies", "Wanderlust"]


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _labels(node: Node) -> String:
	var out := ""
	if node is Label:
		out += String((node as Label).text) + "\n"
	for child in node.get_children():
		out += _labels(child)
	return out


# ------------------------------------------- H3: Move by color into deck --

func _builder(player: AdventurePlayer) -> AdventureBuilder:
	var builder := AdventureBuilder.new()
	builder.player = player
	add_child_autofree(builder)
	await get_tree().process_frame
	return builder


func _green_hero(handicaps: Dictionary, forests: int, copies := 1) -> Array:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = handicaps
	for i in forests:
		player.cards.append({"card": "Forest", "decks": []})
	var spells: Array[String] = []
	for card_name in GREEN_SPELLS:
		if CardRegistry.has_card(card_name):
			spells.append(card_name)
			for i in copies:
				player.cards.append({"card": card_name, "decks": []})
	return [player, spells]


func test_under_sixty_the_spells_go_in_first_and_the_lands_fill_the_room() -> void:
	var made := _green_hero({Handicaps.MOST_60: true}, 70)
	var spells: Array[String] = made[1]
	assert_gt(spells.size(), 10, "the base cards hold the green spells")
	var builder := await _builder(made[0])
	builder._move_in_by_color([Mtg.ManaColor.G])
	assert_eq(builder.deck.total(), 60)
	for card_name in spells:
		assert_eq(builder.deck.count_of(card_name), 1, "%s went in" % card_name)
	assert_eq(builder.deck.count_of("Forest"), 60 - spells.size(), "the Forests fill what is left")
	assert_eq(builder._status_label.text,
		"Moved 60 cards into the deck — your handicap kept the rest out (At most 60 cards)")


func test_one_copy_says_what_it_kept_out() -> void:
	var made := _green_hero({Handicaps.ONE_COPY: true}, 3, 2)
	var spells: Array[String] = made[1]
	var builder := await _builder(made[0])
	builder._move_in_by_color([Mtg.ManaColor.G])
	assert_eq(builder.deck.total(), spells.size() + 3, "one copy each, every Forest")
	assert_eq(builder._status_label.text,
		"Moved %d cards into the deck — your handicap kept the rest out (One copy of each card)" % (spells.size() + 3))


func test_two_handicaps_are_both_named_and_none_says_nothing_more() -> void:
	var made := _green_hero({Handicaps.ONE_COPY: true, Handicaps.MOST_60: true}, 70, 2)
	var spells: Array[String] = made[1]
	var builder := await _builder(made[0])
	builder._move_in_by_color([Mtg.ManaColor.G])
	assert_eq(builder.deck.total(), 60)
	assert_eq(builder.deck.count_of("Forest"), 60 - spells.size())
	assert_eq(builder._status_label.text,
		"Moved 60 cards into the deck — your handicaps kept the rest out (One copy of each card, At most 60 cards)")
	# No handicap: every copy goes in, and the line is as it was.
	var free := _green_hero({}, 3)
	var plain := await _builder(free[0])
	plain._move_in_by_color([Mtg.ManaColor.G])
	assert_eq(plain.deck.total(), (free[1] as Array).size() + 3)
	assert_eq(plain._status_label.text, "Moved %d cards into the deck" % plain.deck.total())
	# What one move met is not said by the next.
	builder.deck.clear()
	builder.player.handicaps = {}
	builder._move_in_by_color([Mtg.ManaColor.G])
	assert_eq(builder._status_label.text, "Moved %d cards into the deck" % builder.deck.total())


# ------------------------------------- H4: Use asks before the list goes --

func _window() -> Array:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	screen.open_handicaps()
	await get_tree().process_frame
	return [screen, screen._handicaps]


func test_use_asks_before_it_allows_the_list_again() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	for card_name in ["Shivan Dragon", "Serra Angel", "Sengir Vampire"]:
		window.bar(card_name, true)
	var box := window.find_child("CodeBox", true, false) as LineEdit
	box.text = ChallengeCode.encode("Valley", "green", 2, false, {Handicaps.PAUPER: true})
	var use := window.find_child("UseCode", true, false) as Button
	use.grab_focus()
	use.pressed.emit()
	await get_tree().process_frame
	var ask := window.find_child("WipeAsk", true, false)
	assert_not_null(ask, "asked first")
	if ask == null:
		return
	assert_string_contains(_labels(ask), "Use this code, and allow the 3 cards on your list again?")
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), 3, "nothing taken yet")
	assert_ne(screen.setup.seed_text, "Valley")
	(window.find_child("WipeNo", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), 3, "No keeps the list")
	assert_false(Handicaps.on(screen.setup.handicaps, Handicaps.PAUPER), "and takes nothing")
	assert_eq(window.get_viewport().gui_get_focus_owner(), use, "the keys back on Use")
	# Enter in the box asks too; Yes takes the code.
	box.text_submitted.emit(box.text)
	await get_tree().process_frame
	assert_not_null(window.find_child("WipeAsk", true, false), "Enter asks as Use does")
	(window.find_child("WipeYes", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(screen.setup.handicaps, {Handicaps.PAUPER: true}, "taken")
	assert_eq(screen.setup.seed_text, "Valley")
	assert_string_contains((window.find_child("ChallengeCodeLine", true, false) as Label).text, "Challenge taken")


func test_a_code_with_another_list_asks_and_the_same_list_does_not() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	window.bar("Shivan Dragon", true)
	var theirs := ChallengeCode.encode("Hills", "red", 1, false, {Handicaps.EXCLUDED: ["Serra Angel"]})
	assert_false(window.use_code(theirs), "not taken while it asks")
	var ask := window.find_child("WipeAsk", true, false)
	assert_not_null(ask)
	if ask == null:
		return
	assert_string_contains(_labels(ask), "Use this code, and put its list in place of the 1 card on your list?")
	(window.find_child("WipeYes", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_eq(Handicaps.excluded(screen.setup.handicaps), ["Serra Angel"] as Array[String])
	# The same list: nothing to lose, taken at once.
	var same := ChallengeCode.encode("Dunes", "white", 0, false,
		{Handicaps.EXCLUDED: ["Serra Angel"], Handicaps.ONE_COPY: true})
	assert_true(window.use_code(same))
	assert_null(window.find_child("WipeAsk", true, false), "no question")
	assert_eq(screen.setup.seed_text, "Dunes")
	assert_true(Handicaps.on(screen.setup.handicaps, Handicaps.ONE_COPY))
	# No list: taken at once, as before.
	window.clear()
	assert_true(window.use_code(theirs))
	assert_eq(Handicaps.excluded(screen.setup.handicaps), ["Serra Angel"] as Array[String])
