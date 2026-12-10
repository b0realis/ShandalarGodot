extends GameTest
## THE X-BURN HOLD FOLLOWS THE DECK'S OWN X SPELLS (campaign 1209r, fai A1,
## duel-035; [member AiProfile.counts_own_x_burn], engine/ai/x_burn_reads.gd).
##
## [method AiPlayer._holds_x_burn] held an X burn spell away from a creature
## by the rung's number alone. It is right on Mountain Artillery — two
## Fireballs beside four Lightning Bolts, two Orcish Artillery, two Rods of
## Ruin — and it cost Crag Hydra, whose eight Fireballs and Disintegrates
## are its removal, −3.9 ±1.7 as a Wizard (docs/ai-difficulty.md §4.6).
## With the knob on the hold asks the seat's OWN registered list whether
## its X burn is the majority of its ways to kill a creature, and stands
## down when it is. The knob off, or a list that holds no X burn at all, is
## the hold as it shipped.


const CRAG := "res://decks/1997/originals/crag_hydra.deck"
const ARTILLERY := "res://decks/mountain_artillery.deck"


func _names(path: String) -> Array[String]:
	var deck := DeckList.load_file(path)
	assert_not_null(deck, path)
	return deck.cards


func _ai(reads_deck: bool, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()   # holds_x_burn 5
	profile.counts_own_x_burn = reads_deck
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


## The row's own reproduction: three Mountains (a reach of two), a Fireball,
## a Grizzly Bears across the table, turn three-ish.
func _board(names: Array[String]) -> CardInstance:
	g.players[0].deck_names.assign(names)
	var ball := give_hand(0, "Fireball")
	for _i in 3:
		put_battlefield(0, "Mountain")
	put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	return ball


# ------------------------------------------------------------ the census --

func test_crag_hydra_is_a_deck_whose_x_burn_is_its_removal() -> void:
	var counted: Dictionary = AiPlayer.X_BURN_READS.census(_names(CRAG))
	assert_eq(int(counted["x"]), 8, "four Fireball, four Disintegrate")
	assert_lt(int(counted["others"]), 8, "two Bolts and the Infernos are fewer")
	assert_true(AiPlayer.X_BURN_READS.x_is_the_removal(counted))


func test_mountain_artillery_keeps_its_fireballs_as_the_reach() -> void:
	var counted: Dictionary = AiPlayer.X_BURN_READS.census(_names(ARTILLERY))
	assert_eq(int(counted["x"]), 2, "two Fireballs")
	assert_gt(int(counted["others"]), 2,
		"Bolts, Orcish Artillery, Rods of Ruin and the Earthquake answer more")
	assert_false(AiPlayer.X_BURN_READS.x_is_the_removal(counted))


func test_the_roles_are_shapes_not_names() -> void:
	var reads = AiPlayer.X_BURN_READS
	assert_eq(reads.role_of(CardRegistry.get_card("Disintegrate")), reads.X_BURN)
	assert_eq(reads.role_of(CardRegistry.get_card("Drain Life")), reads.X_BURN)
	assert_eq(reads.role_of(CardRegistry.get_card("Earthquake")), reads.ANSWER,
		"a sweeper is the other kind")
	assert_eq(reads.role_of(CardRegistry.get_card("Lightning Bolt")), reads.ANSWER)
	assert_eq(reads.role_of(CardRegistry.get_card("Terror")), reads.ANSWER)
	assert_eq(reads.role_of(CardRegistry.get_card("Wrath of God")), reads.ANSWER)
	assert_eq(reads.role_of(CardRegistry.get_card("Orcish Artillery")), reads.ANSWER)
	assert_eq(reads.role_of(CardRegistry.get_card("Disenchant")), reads.NONE,
		"an answer to an artifact is no answer to a creature")
	assert_eq(reads.role_of(CardRegistry.get_card("Unsummon")), reads.NONE)
	assert_eq(reads.role_of(CardRegistry.get_card("Grizzly Bears")), reads.NONE)
	assert_eq(reads.role_of(CardRegistry.get_card("Mountain")), reads.NONE)


# -------------------------------------------------------------- the hold --

func test_crag_hydra_spends_the_fireball_on_the_bear() -> void:
	var ai := _ai(true)
	var ball := _board(_names(CRAG))
	assert_string_contains(ai.act(g), "cast Fireball",
		"the X spells are this deck's removal: nothing else answers the bear")
	assert_ne(ball.zone, Mtg.Zone.HAND)
	assert_eq(g.stack.back().x_value, 2, "still sized to the bear")


func test_mountain_artillery_still_holds_it() -> void:
	var ai := _ai(true)
	var ball := _board(_names(ARTILLERY))
	assert_eq(ai.act(g), "pass", "a reach of two is the finisher thrown away")
	assert_eq(ball.zone, Mtg.Zone.HAND)


func test_the_knob_off_is_the_hold_as_it_shipped() -> void:
	var ai := _ai(false)
	var ball := _board(_names(CRAG))
	assert_eq(ai.act(g), "pass")
	assert_eq(ball.zone, Mtg.Zone.HAND)


func test_a_list_without_x_burn_reads_as_scarce() -> void:
	# The suite's thirty Forests: the Fireball came from nowhere in the list.
	var ai := _ai(true)
	var forests: Array[String] = []
	for _i in 30:
		forests.append("Forest")
	var ball := _board(forests)
	assert_eq(ai.act(g), "pass")
	assert_eq(ball.zone, Mtg.Zone.HAND)


func test_the_reading_follows_the_list_as_it_grows() -> void:
	# The census is keyed by the list: a card that comes in from outside the
	# game (Ring of Ma'rûf writes it into the list) is counted at once.
	var ai := _ai(true)
	var names: Array[String] = ["Lightning Bolt", "Fireball"]
	_board(names)
	assert_false(ai._x_burn_is_the_removal(g), "one Fireball, one Bolt: a tie holds")
	g.players[0].deck_names.append("Disintegrate")
	assert_true(ai._x_burn_is_the_removal(g), "two X spells against one Bolt")
