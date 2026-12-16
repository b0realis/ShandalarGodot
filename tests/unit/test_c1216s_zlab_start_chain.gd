extends GutTest
## WHAT EVERY START COMPILES (smoothness campaign 2026-12-16, slab-3 and
## slab-4). The deck model read a card's colours through the duel's card
## widget, and so every start — the game's before its title, every Deck
## Lab process — compiled the duel screen and the Help (78 scripts, 0.8 s
## on the desk); three autoload links compiled the adventure's model in
## every tool (59 scripts, 0.65 s). The reading moved to the model and the
## links act by path on what is loaded; `tools/test_script_entry_points.py`
## (StartCompile) guards the chains. These tests pin that nothing else
## changed.

const TABLES_OF := "res://game/skin_pack.gd"


func test_the_deck_models_colour_reading_is_the_widgets_for_every_card() -> void:
	CardRegistry.ensure_loaded()
	var names := CardRegistry.all_names()
	assert_gt(names.size(), 800, "the pool")
	var differ: Array[String] = []
	var producers := 0
	for card_name in names:
		var d := CardRegistry.get_card(card_name)
		var mine: Array[int] = DeckModel.mana_colors(d)
		if mine != MiniCard.mana_colors(d):
			differ.append(card_name)
		if not mine.is_empty():
			producers += 1
	assert_eq(differ, [] as Array[String])
	assert_gt(producers, 30, "lands, artifacts and creatures that make mana were read")


func test_mana_sources_counts_as_it_did() -> void:
	for path in ["res://decks/big_green.deck", "res://decks/blue_skies.deck", "res://decks/mountain_artillery.deck"]:
		var model := DeckModel.from_deck_list(DeckList.load_file(path))
		var expected := {}
		for color in Mtg.WUBRG:
			expected[color] = 0
		expected[0] = 0
		for card_name in model.counts:
			var d := DeckModel._card(card_name)
			if d == null:
				continue
			var produced := MiniCard.mana_colors(d)
			if produced.is_empty():
				continue
			var colorless_only := true
			for color in produced:
				if expected.has(color):
					expected[color] += int(model.counts[card_name])
					colorless_only = false
			if colorless_only:
				expected[0] += int(model.counts[card_name])
		assert_eq(model.mana_sources(), expected, path)


func test_the_skin_forgets_every_adventure_table_that_is_loaded() -> void:
	var tables: Array = load(TABLES_OF).ADVENTURE_TABLES
	assert_eq(tables.size(), 9)
	for path in tables:
		# Named by class in this test, so compiled: a class reached that way
		# is in the resource cache under its path.
		assert_true(ResourceLoader.has_cached(String(path)), String(path))
		assert_true(_has_static(String(path), "forget"), String(path) + " forgets")
	assert_true(WiseMan != null and CardHints != null and CardValue != null and StarterDeck != null
		and AdventurePacks != null and CardShop != null and CardRiddle != null and CardTrade != null
		and LairEvent != null)
	WiseMan._read = true
	CardHints._read = true
	load(TABLES_OF)._forget_adventure_tables()
	assert_false(WiseMan._read, "the wise man's words are read again")
	assert_false(CardHints._read, "the hints are read again")


func _has_static(path: String, method: String) -> bool:
	for row in (load(path) as Script).get_script_method_list():
		if String(row.get("name", "")) == method:
			return true
	return false
