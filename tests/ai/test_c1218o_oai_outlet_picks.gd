extends GameTest
## THE SACRIFICE OUTLETS' ONE PICK (campaign 2026-12-18, oai; Feature Ledger
## duel-104; engine/ai/outlet_picks.gd, [member
## AiProfile.picks_outlet_fodder]). Seat 0 is the computer; each outlet is
## activated through the engine, which asks the computer which body pays:
##  * a body their spell on the stack kills goes first, and costs nothing in
##    the scorer's price;
##  * a blocker the declared combat kills for nothing is free;
##  * never the outlet whose effect is for itself while another body can pay
##    (a repeatable outlet counts its worth twice, and still trades itself);
##  * never the blocker their next swing needs met;
## each with its off arm (the cheapest body, as before), and the pick does not
## move with the opponent's hand or either library (docs/fair-play.md).

const OP := preload("res://engine/ai/outlet_picks.gd")
const PACKS := ["pack-9", "pack-10"]   # Goblin Bombardment, Stronghold Assassin (Tempest), Phyrexian Ghoul (Urza's Saga)


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null


func _pilot(on := true) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	profile.picks_outlet_fodder = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Their Terror on the stack at [param victim], seat 0 holding priority.
func _terror_at(victim: CardInstance) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	var terror := give_hand(1, "Terror")
	g.players[1].mana_pool.add(Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(1, terror, [TargetRef.card(victim)]))
	assert_ok(g.pass_priority(1))
	assert_eq(g.priority_player, 0)


# ------------------------------------------------------------- the knobs --

func test_a_bare_profile_keeps_it_off() -> void:
	assert_false(AiProfile.new().picks_outlet_fodder)


func test_it_ships_off_a_wash() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_false(p.picks_outlet_fodder, p.profile_name)


# ------------------------------------------------------------ the doomed --

func test_the_body_their_terror_kills_pays_the_cost() -> void:
	_pilot()
	var bombardment := put_battlefield(0, "Goblin Bombardment")
	var elves := put_battlefield(0, "Llanowar Elves")
	var giant := put_battlefield(0, "Hill Giant")
	_terror_at(giant)
	assert_ok(g.activate_ability(0, bombardment, 0, [TargetRef.player(1)]))
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "the doomed Giant paid")
	assert_eq(elves.zone, Mtg.Zone.BATTLEFIELD)


func test_off_arm_feeds_the_cheapest_body() -> void:
	_pilot(false)
	var bombardment := put_battlefield(0, "Goblin Bombardment")
	var elves := put_battlefield(0, "Llanowar Elves")
	var giant := put_battlefield(0, "Hill Giant")
	_terror_at(giant)
	assert_ok(g.activate_ability(0, bombardment, 0, [TargetRef.player(1)]))
	assert_eq(elves.zone, Mtg.Zone.GRAVEYARD, "the cheapest body, as before")
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)


func test_the_doomed_body_costs_nothing_in_the_price() -> void:
	var ai := _pilot()
	var bombardment := put_battlefield(0, "Goblin Bombardment")
	put_battlefield(0, "Llanowar Elves")
	var giant := put_battlefield(0, "Hill Giant")
	var ability: ActivatedAbility = bombardment.cur_activated_abilities[0]
	assert_gt(ai._sacrifice_price(g, bombardment, ability), 0.0, "nothing doomed yet")
	_terror_at(giant)
	assert_eq(ai._sacrifice_price(g, bombardment, ability), 0.0)
	ai.profile.picks_outlet_fodder = false
	assert_gt(ai._sacrifice_price(g, bombardment, ability), 0.0, "off: the Elves' worth")


# ----------------------------------------------------- the declared combat --

func test_a_blocker_dying_for_nothing_is_the_one_that_goes() -> void:
	_pilot()
	var bombardment := put_battlefield(0, "Goblin Bombardment")
	var elves := put_battlefield(0, "Llanowar Elves")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [giant.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(0, {bears.id: giant.id}))
	var guard := 0
	while g.priority_player != 0 and guard < 10:
		guard += 1
		assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.activate_ability(0, bombardment, 0, [TargetRef.player(1)]))
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the Bears die to the Giant anyway")
	assert_eq(elves.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------- the outlet itself --

func test_the_ghoul_never_eats_itself() -> void:
	_pilot()
	var ghoul := put_battlefield(0, "Phyrexian Ghoul")
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.activate_ability(0, ghoul, 0, []))
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(ghoul.zone, Mtg.Zone.BATTLEFIELD, "the pump's own body stays")


func test_off_arm_the_ghoul_eats_itself() -> void:
	_pilot(false)
	var ghoul := put_battlefield(0, "Phyrexian Ghoul")
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(g.activate_ability(0, ghoul, 0, []))
	assert_eq(ghoul.zone, Mtg.Zone.GRAVEYARD, "the cheapest body was the outlet")
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD)


func test_a_repeatable_outlet_still_trades_itself_alone() -> void:
	var ai := _pilot()
	var assassin := put_battlefield(0, "Stronghold Assassin")
	put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	var ability: ActivatedAbility = assassin.cur_activated_abilities[0]
	var price := ai._sacrifice_price(g, assassin, ability)
	assert_lt(price, OP.NEEDED, "its worth twice, not never")
	assert_almost_eq(price, 2.0 * ai._own_value(g, assassin), 0.001)
	assert_false(OP.feeds_itself(assassin, ability))


# ---------------------------------------------------- the blocker we need --

func _blocker_board() -> Dictionary:
	var bombardment := put_battlefield(0, "Goblin Bombardment")
	var elves := put_battlefield(0, "Llanowar Elves")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN2)
	bears.tapped = true   # it attacked: no blocker on their turn
	g.players[0].life = 4
	return {"bombardment": bombardment, "elves": elves, "bears": bears}


func test_the_blocker_their_swing_needs_is_kept() -> void:
	_pilot()
	var b := _blocker_board()
	assert_ok(g.activate_ability(0, b["bombardment"], 0, [TargetRef.player(1)]))
	assert_eq((b["bears"] as CardInstance).zone, Mtg.Zone.GRAVEYARD, "the tapped Bears block nothing")
	assert_eq((b["elves"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, "the Elves chump a Giant next turn")


func test_off_arm_feeds_the_needed_blocker() -> void:
	_pilot(false)
	var b := _blocker_board()
	assert_ok(g.activate_ability(0, b["bombardment"], 0, [TargetRef.player(1)]))
	assert_eq((b["elves"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)


# ---------------------------------------------------------------- fair play --

func test_the_pick_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot()
		var bombardment := put_battlefield(0, "Goblin Bombardment")
		put_battlefield(0, "Llanowar Elves")
		var giant := put_battlefield(0, "Hill Giant")
		_terror_at(giant)
		if variant == 1:
			for card_name in ["Lightning Bolt", "Giant Growth", "Swords to Plowshares"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		var legal: Array[CardInstance] = []
		for body in g.players[0].battlefield:
			if body.is_creature():
				legal.append(body)
		var picked: CardInstance = OP.pick(g, ai, legal, bombardment)
		answers.append(picked.data.card_name)
	assert_eq(answers[0], answers[1], str(answers))
	assert_eq(answers[0], "Hill Giant")
