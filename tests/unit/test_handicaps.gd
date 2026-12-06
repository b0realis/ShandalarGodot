extends GutTest
## HANDICAPS ([Handicaps]; the owner, 2026-12-06: "self-imposed rules …
## another button below campaign setting called "Handicap" - player side
## only!"): the rules each handicap keeps — the named cards and the
## player's list, one color (gold cards with it, artifacts, lands that make
## it or no colored mana), colorless only, at most 60 cards, one copy,
## Pauper — the value cleaned as any outside word, the deck in use settled,
## a won card kept in the bag, the padding's basic lands, the first deck
## dealt within them, the pre-duel rescue, and the record and the save
## carrying them. The world is never touched: player side only.

const FOLDER := "user://adventure_tests_handicaps"


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER


func after_each() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	AdventurePlayer.forget_saves()
	AdventureSetup.forget()


func _counts(names: Array) -> Dictionary:
	var out := {}
	for name in names:
		out[name] = int(out.get(name, 0)) + 1
	return out


# ------------------------------------------------------------ the value --

func test_the_value_is_cleaned_as_any_outside_word() -> void:
	assert_eq(Handicaps.cleaned(null), {})
	assert_eq(Handicaps.cleaned("pauper"), {})
	var read := Handicaps.cleaned({"pauper": true, "most_60": false, "one_copy": "yes", "colors": "purple",
		"excluded": ["Shivan Dragon", "", 5, "Serra Angel", "Shivan Dragon", "x".repeat(400)], "nonsense": true})
	assert_eq(read, {"pauper": true, "excluded": ["Serra Angel", "Shivan Dragon"]},
		"only true flags, a known color, names once and sorted")
	assert_eq(Handicaps.cleaned({"colors": "colorless"}), {"colors": "colorless"})
	assert_eq(Handicaps.cleaned({"colors": "red"}), {"colors": "red"})
	var many: Array = []
	for i in Handicaps.EXCLUDED_MOST + 20:
		many.append("Card %04d" % i)
	assert_eq((Handicaps.cleaned({"excluded": many})["excluded"] as Array).size(), Handicaps.EXCLUDED_MOST)


# -------------------------------------------------------------- a card --

func test_the_named_cards_and_the_players_list_are_barred() -> void:
	var h := {Handicaps.NO_POWER_NINE: true, Handicaps.NO_HYPNOTIC_SPECTER: true,
		Handicaps.NO_DARK_RITUAL: true, Handicaps.EXCLUDED: ["Shivan Dragon"]}
	for card_name in ["Black Lotus", "Mox Pearl", "Ancestral Recall", "Time Walk", "Timetwister",
			"Hypnotic Specter", "Dark Ritual", "Shivan Dragon"]:
		assert_true(CardRegistry.has_card(card_name), card_name)
		assert_ne(Handicaps.refusal(h, card_name), "", card_name + " barred")
	assert_string_contains(Handicaps.refusal(h, "Black Lotus"), "No Power Nine")
	assert_string_contains(Handicaps.refusal(h, "Shivan Dragon"), "Your list")
	assert_eq(Handicaps.refusal(h, "Serra Angel"), "", "anything else goes")
	assert_eq(Handicaps.refusal({}, "Black Lotus"), "", "no handicaps, nothing barred")


func test_one_color_takes_its_own_gold_artifacts_and_its_lands() -> void:
	var white := {Handicaps.COLORS: "white"}
	assert_eq(Handicaps.refusal(white, "Serra Angel"), "", "white")
	assert_string_contains(Handicaps.refusal(white, "Shivan Dragon"), "is not white")
	assert_eq(Handicaps.refusal(white, "Hazezon Tamar"), "", "a gold card with white in it")
	assert_ne(Handicaps.refusal({Handicaps.COLORS: "blue"}, "Hazezon Tamar"), "", "no blue in it")
	assert_eq(Handicaps.refusal(white, "Juggernaut"), "", "an artifact")
	assert_eq(Handicaps.refusal(white, "Plains"), "")
	assert_string_contains(Handicaps.refusal(white, "Forest"), "makes no white mana")
	assert_eq(Handicaps.refusal(white, "Tundra"), "", "a dual land with white")
	assert_ne(Handicaps.refusal(white, "Badlands"), "", "a dual land without")
	assert_eq(Handicaps.refusal(white, "City of Brass"), "", "every color, white among them")
	assert_eq(Handicaps.refusal(white, "Strip Mine"), "", "no colored mana at all")


func test_colorless_only_takes_artifacts_and_every_land() -> void:
	var none := {Handicaps.COLORS: Handicaps.COLORLESS}
	assert_eq(Handicaps.refusal(none, "Juggernaut"), "")
	assert_eq(Handicaps.refusal(none, "Black Lotus"), "")
	assert_string_contains(Handicaps.refusal(none, "Serra Angel"), "Colorless only")
	for land in ["Forest", "Badlands", "City of Brass", "Strip Mine"]:
		assert_eq(Handicaps.refusal(none, land), "", land)


func test_pauper_takes_a_card_printed_as_a_common_anywhere() -> void:
	var pauper := {Handicaps.PAUPER: true}
	assert_eq(Handicaps.refusal(pauper, "Dark Ritual"), "")
	assert_eq(Handicaps.refusal(pauper, "Hurr Jackal"), "", "common in Arabian Nights, rare later")
	assert_eq(Handicaps.refusal(pauper, "Plains"), "", "basic lands always")
	assert_string_contains(Handicaps.refusal(pauper, "Serra Angel"), "never printed as a common")
	assert_ne(Handicaps.refusal(pauper, "Black Lotus"), "")
	assert_ne(Handicaps.refusal(pauper, "Tundra"), "", "a rare land")


# -------------------------------------------------------------- a deck --

func test_one_copy_and_sixty_cards_are_asked_as_a_card_joins() -> void:
	var h := {Handicaps.ONE_COPY: true, Handicaps.MOST_60: true}
	assert_eq(Handicaps.add_refusal(h, "Grizzly Bears", {}), "")
	assert_string_contains(Handicaps.add_refusal(h, "Grizzly Bears", {"Grizzly Bears": 1}), "One copy")
	assert_eq(Handicaps.add_refusal(h, "Forest", {"Forest": 20}), "", "basic lands aside")
	assert_eq(Handicaps.add_refusal(h, "Llanowar Elves", {"Forest": 59}), "")
	assert_eq(Handicaps.add_refusal(h, "Llanowar Elves", {"Forest": 60}), Handicaps.FULL)
	assert_eq(Handicaps.add_refusal({}, "Grizzly Bears", {"Grizzly Bears": 9}), "", "none: nothing asked")


func test_a_deck_is_judged_and_trimmed() -> void:
	var h := {Handicaps.ONE_COPY: true, Handicaps.COLORS: "green", Handicaps.MOST_60: true}
	var names: Array = ["Grizzly Bears", "Grizzly Bears", "Serra Angel", "Forest", "Forest", "Llanowar Elves"]
	var problems := Handicaps.deck_problems(h, _counts(names))
	assert_eq(problems.size(), 2, str(problems))
	assert_string_contains("\n".join(problems), "2 Grizzly Bears")
	assert_string_contains("\n".join(problems), "Serra Angel is not green")
	var cut := Handicaps.trimmed(h, names)
	assert_eq(cut["kept"], ["Grizzly Bears", "Forest", "Forest", "Llanowar Elves"] as Array[String])
	assert_eq(cut["out"], ["Grizzly Bears", "Serra Angel"] as Array[String])
	var big: Array = []
	for i in 64:
		big.append("Forest")
	assert_string_contains("\n".join(Handicaps.deck_problems(h, _counts(big))), "holds 64")
	assert_eq((Handicaps.trimmed(h, big)["out"] as Array).size(), 4, "the cards past the 60th")
	assert_true(Handicaps.deck_problems(h, _counts(["Forest", "Llanowar Elves"])).is_empty())


func _hero(cards: Array, handicaps: Dictionary) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = handicaps
	for card_name in cards:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


func test_the_deck_in_use_is_settled_into_the_bag() -> void:
	var player := _hero(["Lightning Bolt", "Grizzly Bears", "Grizzly Bears", "Black Lotus", "Mountain"],
		{Handicaps.NO_POWER_NINE: true, Handicaps.ONE_COPY: true})
	player.cards.append({"card": "Black Lotus", "decks": [1]})
	var gone := Handicaps.settle(player)
	assert_eq(gone, ["Grizzly Bears", "Black Lotus"] as Array[String])
	assert_eq(player.deck_cards(), ["Lightning Bolt", "Grizzly Bears", "Mountain"] as Array[String])
	assert_eq(player.cards.size(), 6, "no card taken from the hero")
	assert_eq((player.cards[5] as Dictionary)["decks"], [1], "another deck left as it is")
	assert_true(Handicaps.settle(player).is_empty(), "settled once")
	assert_true(Handicaps.settle(_hero(["Black Lotus"], {})).is_empty(), "no handicaps, no change")


func test_a_won_card_they_bar_waits_in_the_bag() -> void:
	var player := _hero(["Lightning Bolt"], {Handicaps.COLORS: "red", Handicaps.ONE_COPY: true})
	assert_true(Handicaps.may_join(player, "Fireball"))
	assert_false(Handicaps.may_join(player, "Serra Angel"), "not red")
	assert_false(Handicaps.may_join(player, "Lightning Bolt"), "a second copy")
	player.cards.append({"card": "Serra Angel", "decks": []})
	RuledTowns._into_deck(player, "Serra Angel")
	assert_eq((player.cards[-1] as Dictionary)["decks"], [], "kept in the bag")


func test_a_short_deck_is_filled_with_the_basic_lands_they_allow() -> void:
	assert_eq(Handicaps.basics({}), CreatureDeck.BASICS)
	assert_eq(Handicaps.basics({Handicaps.COLORS: "red"}), ["Mountain"] as Array[String])
	assert_eq(Handicaps.basics({Handicaps.COLORS: Handicaps.COLORLESS}), CreatureDeck.BASICS)
	var player := _hero(["Lightning Bolt"], {Handicaps.COLORS: "red"})
	var deck := CreatureMeeting.padded_deck(player, player.deck_cards())
	assert_eq(deck.size(), CreatureMeeting.DECK_LEAST[1])
	for card_name in deck.slice(1):
		assert_eq(card_name, "Mountain")


func test_the_rescue_settles_the_deck_and_fills_within_them() -> void:
	var player := _hero(["Serra Angel", "Plains"], {Handicaps.COLORS: "red"})
	player.cards.append({"card": "Lightning Bolt", "decks": []})
	player.cards.append({"card": "Lightning Bolt", "decks": []})
	player.cards.append({"card": "Shivan Dragon", "decks": []})
	player.cards.append({"card": "Mountain", "decks": []})
	var said := DeckRescue.rescue(player)
	assert_string_contains(said, "Serra Angel")
	var deck := player.deck_cards()
	assert_false(deck.has("Serra Angel"), "settled out")
	assert_false(deck.has("Plains"), "a Plains makes no red")
	assert_true(deck.has("Lightning Bolt") and deck.has("Shivan Dragon") and deck.has("Mountain"), str(deck))
	for card_name in deck:
		assert_eq(Handicaps.refusal(player.handicaps, card_name), "", card_name)


# ------------------------------------------------------- the first deck --

func _dealt(handicaps: Dictionary, difficulty := 3, color := "white") -> Array[String]:
	return StarterDeck.deal(color, difficulty, MsvcRandom.new(4242), false, "", handicaps)


func test_the_first_deck_of_one_color_is_whole_and_of_it() -> void:
	var h := {Handicaps.COLORS: "red"}
	var dealt := _dealt(h)
	assert_gte(dealt.size(), 40, "a Wizard's deck, whole")
	for card_name in dealt:
		assert_eq(Handicaps.refusal(h, card_name), "", card_name)
	assert_true(dealt.has("Mountain") and not dealt.has("Plains"), "red's basic lands")


func test_the_first_colorless_deck_holds_artifacts() -> void:
	var h := {Handicaps.COLORS: Handicaps.COLORLESS}
	var dealt := _dealt(h, 1)
	var spells := 0
	for card_name in dealt:
		assert_eq(Handicaps.refusal(h, card_name), "", card_name)
		if not CardRegistry.get_card(card_name).is_land():
			spells += 1
	assert_gt(spells, 10, "artifacts and artifact creatures to play")


func test_the_first_deck_keeps_pauper_one_copy_and_the_named_cards() -> void:
	var h := {Handicaps.PAUPER: true, Handicaps.ONE_COPY: true, Handicaps.NO_DARK_RITUAL: true}
	for difficulty in 4:
		var dealt := _dealt(h, difficulty, "black")
		var seen := {}
		for card_name in dealt:
			assert_eq(Handicaps.refusal(h, card_name), "", card_name)
			if not CardShop.is_basic_land(card_name):
				assert_false(seen.has(card_name), "one copy of " + card_name)
				seen[card_name] = true
		assert_gte(dealt.size(), 30, "level %d" % difficulty)


func test_no_handicaps_deal_the_deck_as_before() -> void:
	assert_eq(_dealt({}, 2, "green"), StarterDeck.deal("green", 2, MsvcRandom.new(4242)))


# ------------------------------------------------- the record and the save --

func test_the_setup_carries_them_and_remembers_them() -> void:
	var setup := AdventureSetup.new()
	setup.handicaps = {Handicaps.PAUPER: true, Handicaps.COLORS: "blue", "junk": 1}
	assert_eq(setup.resolve({}).get("handicaps"), {Handicaps.PAUPER: true, Handicaps.COLORS: "blue"})
	setup.remember()
	var back := AdventureSetup.restore([])
	assert_eq(back.handicaps, {Handicaps.PAUPER: true, Handicaps.COLORS: "blue"}, "remembered")
	AdventureSetup.forget()
	assert_eq(AdventureSetup.restore([]).handicaps, {}, "none to begin with")


func test_a_save_keeps_them() -> void:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = 6
	for i in 3:
		world.sites.append({"x": 20 + i * 3, "y": 20, "type": ShandalarWorld.TOWN, "trade": 0,
			"status": TownStatus.LINKED})
	world.lair_respawn = [0, 0, 0, 0, 0, 0, 0, 0] as Array[int]
	var player := _hero(["Lightning Bolt", "Mountain"], {Handicaps.COLORS: "red", Handicaps.EXCLUDED: ["Fireball"]})
	player.world = world
	player.adventure_id = "Hand-Hero-0000aa22"
	player.name = "Hand Hero"
	player.position = Vector2i(26 * 32 + 16, 40 * 32 + 16)
	assert_ne(player.autosave(), "")
	var read := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(read.handicaps, {Handicaps.COLORS: "red", Handicaps.EXCLUDED: ["Fireball"]})


func test_the_words_say_what_is_chosen() -> void:
	assert_eq(Handicaps.summary({}), Handicaps.NONE_WORDS)
	assert_eq(Handicaps.words({}), Handicaps.NONE_WORDS)
	var h := {Handicaps.COLORS: "red", Handicaps.MOST_60: true, Handicaps.PAUPER: true,
		Handicaps.EXCLUDED: ["Fireball", "Shivan Dragon"]}
	assert_eq(Handicaps.summary(h), "One color: red · At most 60 · Pauper · 2 cards barred")
	assert_string_contains(Handicaps.words(h), "Barred by you: Fireball, Shivan Dragon")
	var rows := Handicaps.pickable([])
	assert_gt(rows.size(), 400, "the base cards")
	var names := {}
	for row in rows:
		names[String(row["name"])] = true
	assert_false(names.has("Forest") or names.has("Tundra") or names.has("Strip Mine"), "no land")
	assert_true(names.has("Black Lotus") and names.has("Serra Angel"))


# ------------------------------------------- the bug pass of 2026-12-06 --

func test_a_land_of_any_color_it_chooses_goes_with_one_color() -> void:
	if not CardRegistry.has_card("Gem Bazaar"):
		pass_test("no Gem Bazaar in this pool")
		return
	assert_eq(Handicaps.refusal({Handicaps.COLORS: "red"}, "Gem Bazaar"), "")


func test_a_card_the_game_does_not_know_is_neither_counted_nor_moved() -> void:
	var player := _hero(["Forest", "Nowhere Card"], {Handicaps.MOST_60: true, Handicaps.PAUPER: true})
	for i in 59:
		player.cards.append({"card": "Forest", "decks": [0]})
	assert_true(Handicaps.settle(player).is_empty(), "60 known cards: within them")
	assert_eq((player.cards[1] as Dictionary)["decks"], [0], "the unknown card left where it was")
	assert_eq(Handicaps.refusal({Handicaps.PAUPER: true}, "Nowhere Card"), "", "judged by its name alone")
	assert_ne(Handicaps.refusal({Handicaps.EXCLUDED: ["Nowhere Card"]}, "Nowhere Card"), "")


func test_the_rescue_fills_a_stake_first_under_sixty() -> void:
	var player := _hero([], {Handicaps.COLORS: Handicaps.COLORLESS, Handicaps.MOST_60: true})
	for i in 60:
		player.cards.append({"card": "Forest", "decks": [0]})
	for i in 20:
		player.cards.append({"card": "Mountain", "decks": []})
	player.cards.append({"card": "Juggernaut", "decks": []})
	var said := DeckRescue.rescue(player)
	assert_string_contains(said, "Deck 1")
	var deck := player.deck_cards()
	assert_true(deck.has("Juggernaut"), "the card to stake put in, a basic land making room")
	assert_lte(deck.size(), Handicaps.DECK_MOST)
	assert_true(DeckRescue.playable(player, 0))


func test_a_room_that_bars_the_one_color_still_fills_the_deck() -> void:
	var player := _hero(["Juggernaut"], {Handicaps.COLORS: "red"})
	var duel := {"rules": DungeonDuels.NO_COLOR, "color": 4}
	var deck := DungeonDuels.hero_deck(player, duel)
	assert_gte(deck.size(), CreatureMeeting.DECK_LEAST[1], "filled with the room's basic lands")
