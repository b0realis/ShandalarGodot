extends GameTest
## THE KEYWORD PUMPS AFTER BLOCKS (campaign 1209r, fai A3, duel-042;
## [member AiProfile.casts_keyword_tricks], engine/ai/keyword_pumps.gd):
## first strike and trample change the combat DAMAGE (CR 510, 702.7,
## 702.19), so they are cast once the block they beat is on the table, and
## priced through the declared combat ([method SpellTiming.forecast]).
## The pool's cards: Guided Strike (Weatherlight, Pack 8) and Fanatical
## Fever (Ice Age, Pack 3).


func before_each() -> void:
	CardPacks.set_enabled("pack-3", true)
	CardPacks.set_enabled("pack-8", true)
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)
	CardPacks.set_enabled("pack-3", false)


func _ai(on: bool, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.casts_keyword_tricks = on
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


## Seat 0 (the pilot) attacks with [param attacker]; seat 1 blocks it with
## [param blocker]; the pilot has priority after blocks.
func _blocked(attacker: CardInstance, blocker: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {blocker.id: attacker.id}))


func test_first_strike_wins_the_trade() -> void:
	# Hill Giant into Hill Giant trades; +1/+0 and first strike, ours lives.
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		var ours := put_battlefield(0, "Hill Giant")
		put_battlefield(0, "Plains")
		put_battlefield(0, "Plains")
		var strike := give_hand(0, "Guided Strike")
		var theirs := put_battlefield(1, "Hill Giant")
		_blocked(ours, theirs)
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Guided Strike wins the combat for Hill Giant")
			resolve_stack()
			advance_to_step(Mtg.Step.COMBAT_END)
			assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD)
			assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)
		else:
			assert_eq(strike.zone, Mtg.Zone.HAND, "the null: never fired")


func test_trample_pushes_the_lethal_point_through() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		var bears := put_battlefield(0, "Grizzly Bears")
		for _i in 4:
			put_battlefield(0, "Forest")
		var fever := give_hand(0, "Fanatical Fever")
		var wall := put_battlefield(1, "Wall of Wood")     # 0/3
		g.players[1].life = 2
		_blocked(bears, wall)
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Fanatical Fever")
			resolve_stack()
			advance_to_step(Mtg.Step.COMBAT_END)
			assert_true(g.game_over, "5 trample over a 0/3 is 2 at 2 life")
		else:
			assert_eq(fever.zone, Mtg.Zone.HAND)


func test_first_strike_is_kept_when_the_block_is_won_anyway() -> void:
	# Our Hill Giant kills their Grizzly Bears and lives: nothing to buy.
	var ai := _ai(true)
	var ours := put_battlefield(0, "Hill Giant")
	put_battlefield(0, "Plains")
	put_battlefield(0, "Plains")
	var strike := give_hand(0, "Guided Strike")
	var theirs := put_battlefield(1, "Grizzly Bears")
	_blocked(ours, theirs)
	ai.act(g)
	assert_eq(strike.zone, Mtg.Zone.HAND)


func test_first_strike_saves_our_blocker() -> void:
	# Their Hill Giant into our blocking Hill Giant: first strike, ours lives.
	var ai := _ai(true, 1)
	var ours := put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Plains")
	put_battlefield(1, "Plains")
	give_hand(1, "Guided Strike")
	var theirs := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [theirs.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {ours.id: theirs.id}))
	assert_ok(g.pass_priority(0))
	assert_string_contains(ai.act(g), "Guided Strike wins the combat for Hill Giant")
