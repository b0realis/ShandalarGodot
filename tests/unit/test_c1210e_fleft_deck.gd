extends GameTest
## Rules-engine campaign 2026-12-10 (fleft): `decks/variants/healing_circles.deck`,
## the measurement deck for the 1997 damage prevention step — prevention and
## regeneration MAINDECK, every card from the base pool (no card pack), forty
## cards like the starter decks it is measured against, filed where the
## project's own decks go (Playable variants).

const PATH := "res://decks/variants/healing_circles.deck"
## The sets of the 1997 game's own pool (no numbered pack).
const BASE_SETS := ["2ed", "4ed", "arn", "atq", "drk", "leg", "past", "phpr"]

## Window effects the deck must hold maindeck: prevention and regeneration.
const PREVENTION := ["Circle of Protection: Red", "Circle of Protection: Black",
	"Circle of Protection: Green", "Circle of Protection: Blue", "Healing Salve",
	"Samite Healer", "Reverse Damage", "Eye for an Eye"]
const REGENERATION := ["Regeneration", "Death Ward", "Wall of Brambles",
	"Clergy of the Holy Nimbus"]


func _names(deck: DeckList) -> Dictionary:
	var out := {}
	for name in deck.cards:
		out[name] = int(out.get(name, 0)) + 1
	return out


func test_it_loads_strictly_from_the_base_pool() -> void:
	var deck := DeckList.load_file(PATH)
	assert_eq(deck.errors.size(), 0, "every name is a card of the pool, no proxy: %s" % [deck.errors])
	assert_eq(deck.required_packs.size(), 0, "no card pack needed")
	assert_eq(deck.cards.size(), 40, "forty, like the starters")
	assert_eq(deck.deck_name, "Healing Circles")
	for name in _names(deck):
		var data := CardRegistry.get_card(name)
		assert_not_null(data, name)
		if data != null:
			assert_true(BASE_SETS.has(data.script_set), "%s is a base-pool card (%s)" % [name, data.script_set])


func test_it_holds_prevention_and_regeneration_maindeck() -> void:
	var names := _names(DeckList.load_file(PATH))
	var window := 0
	for card in PREVENTION + REGENERATION:
		assert_true(names.has(card), "%s maindeck" % card)
		window += int(names.get(card, 0))
	assert_gte(window, 15, "enough window effects to meet the step in most games")


func test_it_is_filed_under_the_playable_variants() -> void:
	assert_eq(DeckGroups.of(PATH), DeckGroups.VARIANTS)
	assert_true(DeckStore.all_deck_paths().has(PATH), "the Deck Builder and the setup picker list it")


func test_a_duel_with_it_plays_to_an_end_under_the_1997_rules() -> void:
	# One headless duel against Mountain Artillery under the fifth preset:
	# the prevention step opens and the duel ends.
	var mine := DeckList.load_file(PATH)
	var theirs := DeckList.load_file("res://decks/mountain_artillery.deck")
	var game := MtgGame.new()
	game.setup(mine.cards, theirs.cards, "Circles", "Artillery", 20, 20, 1210)
	game.rules.set_edition("fifth")
	var ai0 := AiPlayer.new(0, AiProfile.wizard())
	var ai1 := AiPlayer.new(1, AiProfile.wizard())
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	game.start(0)
	assert_true(AiPlayer.play_out(game, ai0, ai1), "the duel ended")
	assert_true("\n".join(game.log_lines).contains("Damage prevention"),
		"the 1997 prevention step opened")
