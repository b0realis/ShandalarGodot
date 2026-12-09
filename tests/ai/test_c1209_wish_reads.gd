extends GameTest
## THE COMPUTER'S WISH (2026-12-09, engine/ai/wish_reads.gd). The owner,
## on Ring of Ma'rûf: "ai should use it to pull a winning card for them at
## the time - fireball or a powerful Creature they can cast, or mox if mana
## is needed... a little ai decision engine should be here!" Each rung on a
## board of its own, read through [method WISH_READS.pick] as the pick
## question reads it (the Ring paid already: nothing spent) and as the
## "Use?" question reads it (the Ring's {5} still to spend). Two duels play
## the Ring end to end.

const WISH_READS := preload("res://engine/ai/wish_reads.gd")


func after_each() -> void:
	g = null


func _pilot() -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(pid: int, card_name: String, count: int) -> void:
	for _i in count:
		put_battlefield(pid, card_name)


func _wish(ai: AiPlayer, spent := 0) -> Dictionary:
	return WISH_READS.pick(g, ai, CardRegistry.original_names(), spent)


func test_lethal_burn_when_it_kills() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 5)
	g.players[1].life = 4
	var wish := _wish(ai)
	assert_eq(wish["rung"], WISH_READS.LETHAL)
	var data := CardRegistry.get_card(String(wish["name"]))
	assert_false(data.is_permanent_type(), "%s is a spell" % data.card_name)
	assert_true(data.cost.has_x, "five red mana and 4 life: an X burn (%s)" % data.card_name)


func test_no_lethal_burn_when_it_falls_short() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 5)
	g.players[1].life = 20
	assert_ne(_wish(ai)["rung"], WISH_READS.LETHAL)


func test_no_sorcery_burn_after_the_last_main_phase() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 5)
	g.players[1].life = 3
	advance_to_step(Mtg.Step.END)
	var wish := _wish(ai)
	assert_eq(wish["rung"], WISH_READS.LETHAL, "an instant still kills")
	assert_true(CardRegistry.get_card(String(wish["name"])).is_type(Mtg.CardType.INSTANT),
		"%s is an instant" % wish["name"])


func test_the_strongest_creature_castable_now() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Forest", 5)
	var wish := _wish(ai)
	assert_eq(wish["rung"], WISH_READS.CREATURE)
	var data := CardRegistry.get_card(String(wish["name"]))
	assert_true(data.is_creature())
	assert_lte(data.cost.mana_value(), 5, "castable on five Forests")
	for trig in data.triggered_abilities:
		assert_ne(trig.event_type, Mtg.EventType.UPKEEP_START, "no upkeep price: %s" % data.card_name)
	assert_gte(float(wish["value"]), WISH_READS.worth(ai, CardRegistry.get_card("Craw Wurm")) - 3.0,
		"a big body, not a small one")


func test_a_mox_that_pays_for_the_dragon_in_hand() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 5)
	give_hand(0, "Shivan Dragon")
	var wish := _wish(ai)
	assert_eq(wish["rung"], WISH_READS.MANA, "the Dragon is worth more than a five-drop")
	assert_eq(wish["name"], "Mox Ruby", "the Mox of the color the Dragon wants")


func test_a_mox_of_the_missing_color() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 3)
	give_hand(0, "Serra Angel")   # {3}{W}{W}: two white pips, no Plains
	var wish := _wish(ai)
	assert_ne(wish["name"], "Mox Pearl", "one Mox cannot make two white")
	put_battlefield(0, "Plains")
	wish = _wish(ai)
	assert_eq(wish["rung"], WISH_READS.MANA)
	assert_eq(wish["name"], "Mox Pearl", "one Plains and the Mox make {W}{W}")


func test_survive_their_next_swing() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Plains", 4)
	put_battlefield(1, "Craw Wurm")
	g.players[0].life = 5
	var wish := _wish(ai)
	assert_eq(wish["rung"], WISH_READS.SURVIVE)
	var data := CardRegistry.get_card(String(wish["name"]))
	assert_false(data.is_permanent_type(), "%s answers the Wurm" % data.card_name)


func test_no_survive_when_the_swing_leaves_us_alive() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Plains", 4)
	put_battlefield(1, "Craw Wurm")
	g.players[0].life = 20
	assert_ne(_wish(ai)["rung"], WISH_READS.SURVIVE)


func test_later_when_nothing_is_castable_after_the_ring() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Forest", 5)
	var wish := _wish(ai, WISH_READS.RING_COST)
	assert_eq(wish["rung"], WISH_READS.LATER)
	var data := CardRegistry.get_card(String(wish["name"]))
	assert_true(data.is_creature())
	assert_lte(data.cost.mana_value(), 5, "castable next turn on the five Forests")


func test_use_now_unless_the_ring_eats_the_mana_for_the_hand() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := _pilot()
	_lands(0, "Mountain", 6)
	assert_true(WISH_READS.use_now(g, ai), "nothing in hand: the wish for later")
	give_hand(0, "Shivan Dragon")
	assert_false(WISH_READS.use_now(g, ai),
		"the {5} would keep the Dragon in hand and one mana buys nothing as good")
	g.players[1].life = 1
	assert_true(WISH_READS.use_now(g, ai), "a wish that wins is always taken")


## The computer plays its next turn (from their turn) up to its end step.
func _computer_turn(ai: AiPlayer) -> void:
	var guard := 0
	while not g.game_over and guard < 600 \
			and (g.active_player == 1 or g.turn_number < 3 or g.current_step() != Mtg.Step.END):
		var ours := (g.awaiting_attackers and g.active_player == 0) \
			or (g.awaiting_blockers and g.block_chooser() == 0) \
			or (not g.awaiting_attackers and not g.awaiting_blockers and g.priority_player == 0)
		if ours:
			ai.act(g)
		else:
			_advance_once()
		guard += 1
	assert_lt(guard, 600, "the turn was played")


func test_the_computer_wishes_for_the_win_and_casts_it() -> void:
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	_lands(0, "Mountain", 10)
	advance_to_next_turn()   # their turn
	var ai := _pilot()
	g.players[1].life = 4
	_computer_turn(ai)
	assert_eq(ring.zone, Mtg.Zone.EXILE, "the Ring was used")
	assert_true(g.game_over, "the wished burn ended the duel")
	assert_eq(g.winner, 0)


func test_the_computer_wishes_for_a_creature_and_casts_it() -> void:
	var ring := put_battlefield(0, "Ring of Ma'rûf")
	_lands(0, "Forest", 10)
	advance_to_next_turn()   # their turn
	var ai := _pilot()
	_computer_turn(ai)
	assert_eq(ring.zone, Mtg.Zone.EXILE, "the Ring was used")
	var made: Array = []
	for inst in g.players[0].battlefield:
		if inst.is_creature():
			made.append(inst.data.card_name)
	assert_eq(made.size(), 1, "the wished creature was cast the same turn: %s" % [made])
