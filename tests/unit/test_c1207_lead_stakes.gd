extends GutTest
## THE WARNING BEFORE THE LAST STAKE (the owner, 2026-12-07: "Make the ante
## warning B !"; [method DeckRescue.stake_warning]): under handicaps only a
## card they allow is a stake, so the world and the deck builder say it
## while they leave three or fewer — the count, and with none, that the
## next duel ends the quest. Said only when the handicaps are what leave the
## hero short; a plain adventure is told nothing, as in 1997.


func before_all() -> void:
	CardRegistry.ensure_loaded()


func _hero(cards: Array, handicaps: Dictionary) -> AdventurePlayer:
	var player := AdventurePlayer.new()
	player.difficulty = 1
	player.handicaps = Handicaps.cleaned(handicaps)
	for card_name in cards:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


func _barring_the_angel() -> Dictionary:
	return {Handicaps.EXCLUDED: ["Serra Angel"]}


func test_two_allowed_stakes_and_barred_cards_say_the_count() -> void:
	var player := _hero(["Grizzly Bears", "Grizzly Bears", "Serra Angel", "Serra Angel", "Serra Angel",
		"Forest", "Forest"], _barring_the_angel())
	assert_eq(DeckRescue.stakes(player, player.handicaps), 2, "the bears; the angels barred, the forests no stake")
	assert_eq(DeckRescue.stake_warning(player), DeckRescue.STAKES_LOW % "2 cards")


func test_one_allowed_stake_says_one_card() -> void:
	var player := _hero(["Grizzly Bears", "Serra Angel", "Forest"], _barring_the_angel())
	assert_eq(DeckRescue.stake_warning(player), DeckRescue.STAKES_LOW % "1 card")


func test_no_allowed_stake_says_the_next_duel_ends_the_quest() -> void:
	var player := _hero(["Serra Angel", "Serra Angel", "Forest", "Forest"], _barring_the_angel())
	assert_eq(DeckRescue.stakes(player, player.handicaps), 0)
	assert_eq(DeckRescue.stake_warning(player), DeckRescue.STAKES_NONE)
	assert_string_contains(DeckRescue.STAKES_NONE, "the next duel ends your quest")


func test_four_allowed_stakes_say_nothing() -> void:
	var player := _hero(["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Serra Angel"],
		_barring_the_angel())
	assert_eq(DeckRescue.stake_warning(player), "", "more than %d" % DeckRescue.STAKES_FEW)


func test_a_plain_adventure_is_told_nothing() -> void:
	var player := _hero(["Grizzly Bears", "Forest"], {})
	assert_eq(DeckRescue.stake_warning(player), "", "no handicaps: 1997's end, unwarned")


func test_handicaps_that_bar_nothing_the_hero_owns_say_nothing() -> void:
	# The hero is short of stakes, but not for the handicaps: the words
	# ("Your handicaps leave you …") would not be true.
	var player := _hero(["Grizzly Bears", "Grizzly Bears", "Forest"], _barring_the_angel())
	assert_eq(DeckRescue.stake_warning(player), "")


func test_a_card_the_game_does_not_know_is_no_stake() -> void:
	var player := _hero(["Grizzly Bears", "No Such Card Anywhere", "Serra Angel"], _barring_the_angel())
	assert_eq(DeckRescue.stakes(player, player.handicaps), 1)
	assert_eq(DeckRescue.stake_warning(player), DeckRescue.STAKES_LOW % "1 card")


func test_the_count_stops_early() -> void:
	var cards: Array = []
	for i in 40:
		cards.append("Grizzly Bears")
	var player := _hero(cards, _barring_the_angel())
	assert_eq(DeckRescue.stakes(player, player.handicaps), DeckRescue.STAKES_FEW + 1, "enough reads as one past the few")
