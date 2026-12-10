extends GameTest
## FAIR PLAY FOR THE THREE READINGS OF CAMPAIGN 1209r (fai A1-A3;
## docs/fair-play.md, CONTRIBUTING.md hard rule 8): hidden-state
## substitution and the public-change control.
##
##  * A1 ([method AiPlayer._x_burn_is_the_removal]) reads OUR OWN registered
##    list: their list, their hand and either library's order move nothing.
##  * A2 ([code]counter_threat.gd[/code]) reads the spell on the stack and
##    the two boards: their hidden hand moves nothing; a public change (a
##    flier of ours on the table) does.
##  * A3 ([code]keyword_pumps.gd[/code]) reads our hand and the public board:
##    the card hidden in their hand is not what decides the Jump.


func _wizard(seat := 0) -> AiPlayer:
	var ai := AiPlayer.new(seat, AiProfile.wizard())
	g.set_agent(seat, ai)
	return ai


func test_the_x_census_reads_only_our_own_list() -> void:
	var ai := _wizard()
	var ours: Array[String] = ["Fireball", "Fireball", "Lightning Bolt"]
	g.players[0].deck_names.assign(ours)
	var hidden := give_hand(1, "Giant Growth")
	assert_true(ai._x_burn_is_the_removal(g))
	var theirs: Array[String] = ["Lightning Bolt", "Lightning Bolt", "Terror", "Terror"]
	g.players[1].deck_names.assign(theirs)
	hidden.data = CardRegistry.get_card("Disintegrate")
	g.players[0].library.reverse()
	g.players[1].library.reverse()
	assert_true(ai._x_burn_is_the_removal(g), "their list, hand and order move nothing")


func test_the_threat_price_ignores_their_hidden_hand() -> void:
	var ai := _wizard(1)
	for _i in 4:
		put_battlefield(1, "Island")
	give_hand(1, "Counterspell")
	var hidden := give_hand(0, "Giant Growth")
	var specter := give_hand(0, "Hypnotic Specter")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.B, 2)
	add_mana(0, Mtg.ManaColor.C, 1)
	assert_ok(g.cast_spell(0, specter, []))
	assert_ok(g.pass_priority(0))
	var price: float = AiPlayer.COUNTER_THREAT.price(g, ai, g.stack.back())
	hidden.data = CardRegistry.get_card("Shivan Dragon")
	g.players[0].library.reverse()
	assert_eq(AiPlayer.COUNTER_THREAT.price(g, ai, g.stack.back()), price,
		"a hidden card is not part of the price")
	put_battlefield(1, "Air Elemental")
	assert_ne(AiPlayer.COUNTER_THREAT.price(g, ai, g.stack.back()), price,
		"a public flier of ours is")


func test_the_jump_ignores_their_hidden_hand() -> void:
	var said: Array[String] = []
	for hidden_name in ["Giant Growth", "Shivan Dragon"]:
		before_each()
		var ai := _wizard()
		var giant := put_battlefield(0, "Hill Giant")
		put_battlefield(0, "Island")
		give_hand(0, "Jump")
		put_battlefield(1, "Grizzly Bears")
		give_hand(1, hidden_name)
		g.players[1].life = 3
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(0, [giant.id]))
		said.append(ai.act(g))
	assert_eq(said[0], said[1])
	assert_string_contains(said[0], "Jump")
