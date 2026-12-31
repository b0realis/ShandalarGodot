extends GameTest
## GitHub issues #40, #42, #43, #44 and #50 (2026-12-31): five boards of one
## player's campaign on which the computer threw a card away.


func after_each() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


func _pilots() -> Array[AiProfile]:
	return [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]


## Seat 0 is the computer in its own turn; seat 1 is the player.
func _table(profile: AiProfile, rules := "modern_mana_burn") -> AiPlayer:
	before_each()
	g.rules.set_preset(rules)
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _attackers(ai: AiPlayer) -> Array[String]:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	ai._declare_attacks(g)
	var out: Array[String] = []
	for id in g.combat.attackers:
		out.append(g.find_instance(id).data.card_name)
	return out


## The computer plays on, seat 1 does nothing, until [param done] or the end
## of turn [param last].
func _play_on(ai: AiPlayer, last: int, done: Callable) -> void:
	for _i in 120:
		if g.game_over or g.turn_number > last or done.call():
			return
		if g.awaiting_attackers:
			if g.active_player == 0: ai._declare_attacks(g)
			else: g.declare_attackers(1, [])
		elif g.awaiting_blockers: g.declare_blockers(1, {})
		elif g.awaiting_discard: return
		elif g.priority_player == 0: ai.act(g)
		else: g.pass_priority(1)


# ------------------------------------------------------------ #40, the turtle

func test_a_turtle_that_shrinks_when_it_taps_stays_home() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		g.players[0].life = 5
		g.players[1].life = 17
		put_battlefield(0, "Giant Tortoise")
		put_battlefield(1, "Grizzly Bears")
		put_battlefield(1, "Ley Druid")
		assert_eq(_attackers(ai), [] as Array[String], profile.profile_name)


func test_castle_is_no_help_to_an_attacker() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		put_battlefield(0, "Castle")
		put_battlefield(0, "Grizzly Bears")   # 2/4 at home, 2/2 once it taps
		put_battlefield(1, "Hill Giant")
		assert_eq(_attackers(ai), [] as Array[String], profile.profile_name)


func test_the_turtle_still_attacks_an_empty_table() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		put_battlefield(0, "Giant Tortoise")
		assert_eq(_attackers(ai), ["Giant Tortoise"] as Array[String], profile.profile_name)


# ------------------------------------------------------- #43, the Giant Badger

func test_a_badger_that_blocks_is_a_four_four() -> void:
	for profile in _pilots():
		for name in ["Hill Giant", "Scathe Zombies"]:
			var ai := _table(profile)
			put_battlefield(0, name)
			put_battlefield(1, "Giant Badger")
			assert_eq(_attackers(ai), [] as Array[String], "%s, %s" % [name, profile.profile_name])


func test_our_own_badger_blocks_as_a_four_four() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		var badger := put_battlefield(0, "Giant Badger")
		var giant := put_battlefield(1, "Hill Giant")
		advance_to_next_turn()
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(1, [giant.id]))
		advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
		ai._declare_blocks(g)
		assert_true(g.combat.blocks.has(badger.id), profile.profile_name)


# ------------------------------------------------- #42, Call from the Grave

func _plays(ai: AiPlayer, card: CardInstance) -> bool:
	advance_to_step(Mtg.Step.MAIN1)
	for _i in 12:
		if card.zone != Mtg.Zone.HAND or g.current_step() != Mtg.Step.MAIN1 or g.priority_player != 0:
			break
		ai.act(g)
	return card.zone != Mtg.Zone.HAND


func _bury(seat: int, card_name: String) -> void:
	var card := give_hand(seat, card_name)
	g.players[seat].hand.erase(card)
	g.players[seat].graveyard.append(card)
	card.zone = Mtg.Zone.GRAVEYARD


func test_call_from_the_grave_waits_for_a_creature_to_raise() -> void:
	for profile in _pilots():
		for board in ["empty", "wolf", "wurm at five life"]:
			var ai := _table(profile)
			for _i in 4:
				put_battlefield(0, "Swamp")
			if board != "empty":
				_bury(1, "Craw Wurm" if board.begins_with("wurm") else "Serra Angel")
				_bury(0, "Hill Giant")
			if board.begins_with("wurm"):
				g.players[0].life = 5   # six damage for the Wurm
			var call := give_hand(0, "Call from the Grave")
			assert_eq(_plays(ai, call), board == "wolf", "%s, %s" % [board, profile.profile_name])


## The general case: a spell the pilot forecasts nothing of, because its
## outcome is a roll or a hand, is still not thrown at a board where
## everybody sees that nothing can come of it.
func test_no_card_is_spent_where_everybody_sees_it_does_nothing() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, true)
	for profile in _pilots():
		for name in ["Storm Seeker", "Recall", "Eureka", "Martyr's Cry", "Nature's Resurgence",
				"Gerrard's Wisdom", "Stunted Growth", "Painful Memories", "Funeral Charm"]:
			if not CardRegistry.has_card(name):
				fail_test("no " + name)
				continue
			var ai := _table(profile)
			for land in ["Plains", "Island", "Swamp", "Forest"]:
				for _i in 3:
					put_battlefield(0, land)
			assert_false(_plays(ai, give_hand(0, name)), "%s, %s" % [name, profile.profile_name])


## ...and what it cannot see stays unread: a hand with cards in it is a hand
## worth asking, whatever lies in it.
func test_a_hand_with_cards_is_not_nothing() -> void:
	for held in ["Forest", "Serra Angel"]:
		for profile in _pilots():
			var ai := _table(profile)
			for _i in 4:
				put_battlefield(0, "Forest")
			for _i in 4:
				give_hand(1, held)
			assert_true(_plays(ai, give_hand(0, "Storm Seeker")), "%s, %s" % [held, profile.profile_name])


# ------------------------------------------------------ #44, Ali from Cairo

## One card for one of two creatures: the pilot that holds its instants
## uses it by the end of their turn, and it is Ali it takes.
func test_terror_goes_to_the_ali_that_keeps_them_alive() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		g.players[1].life = 1
		for _i in 2:
			put_battlefield(0, "Swamp")
		put_battlefield(0, "Hill Giant")
		var ali := put_battlefield(1, "Ali from Cairo")
		var wurm := put_battlefield(1, "Craw Wurm")
		give_hand(0, "Terror")
		advance_to_step(Mtg.Step.MAIN1)
		_play_on(ai, 2, func() -> bool: return ali.zone != Mtg.Zone.BATTLEFIELD)
		assert_ne(ali.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)
		assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)


## With Ali gone the attack at hand is the game: no pilot waits with it.
func test_terror_clears_ali_before_the_attack_that_wins() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		g.players[1].life = 1
		for _i in 2:
			put_battlefield(0, "Swamp")
		put_battlefield(0, "Hill Giant")
		put_battlefield(0, "Gray Ogre")
		put_battlefield(1, "Ali from Cairo")
		put_battlefield(1, "Craw Wurm")
		give_hand(0, "Terror")
		advance_to_step(Mtg.Step.MAIN1)
		_play_on(ai, 1, func() -> bool: return false)
		assert_true(g.game_over, profile.profile_name)


## A Bolt at a face that cannot go below one is a Bolt thrown away.
func test_burn_goes_to_ali_and_not_to_a_face_it_cannot_kill() -> void:
	for profile in _pilots():
		for name in ["Lightning Bolt", "Fireball"]:
			var ai := _table(profile)
			g.players[1].life = 1
			for _i in 4:
				put_battlefield(0, "Mountain")
			var ali := put_battlefield(1, "Ali from Cairo")
			give_hand(0, name)
			advance_to_step(Mtg.Step.MAIN1)
			_play_on(ai, 2, func() -> bool: return ali.zone != Mtg.Zone.BATTLEFIELD)
			assert_ne(ali.zone, Mtg.Zone.BATTLEFIELD, "%s, %s" % [name, profile.profile_name])


## An enchantment that does the same is worth the same: the Disenchant is
## for Worship and not for the bigger artifact beside it.
func test_disenchant_goes_to_worship() -> void:
	CardPacks.set_enabled("pack-10", true)
	for profile in _pilots():
		var ai := _table(profile)
		g.players[1].life = 1
		for _i in 2:
			put_battlefield(0, "Plains")
		put_battlefield(0, "Hill Giant")
		var worship := put_battlefield(1, "Worship")
		put_battlefield(1, "Craw Wurm")
		put_battlefield(1, "Jayemdae Tome")
		give_hand(0, "Disenchant")
		advance_to_step(Mtg.Step.MAIN1)
		_play_on(ai, 2, func() -> bool: return worship.zone != Mtg.Zone.BATTLEFIELD)
		assert_ne(worship.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)


func test_weakness_goes_to_ali_too() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		g.players[1].life = 1
		put_battlefield(0, "Swamp")
		put_battlefield(0, "Hill Giant")
		var ali := put_battlefield(1, "Ali from Cairo")
		put_battlefield(1, "Craw Wurm")
		give_hand(0, "Weakness")
		advance_to_step(Mtg.Step.MAIN1)
		for _i in 20:
			if ali.zone != Mtg.Zone.BATTLEFIELD or g.current_step() > Mtg.Step.MAIN2: break
			if g.priority_player == 0: ai.act(g)
			else: g.pass_priority(1)
		assert_ne(ali.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)


func test_no_attack_for_damage_that_ali_stops() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		g.players[1].life = 1
		put_battlefield(0, "Hill Giant")
		put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Gray Ogre")
		put_battlefield(1, "Ali from Cairo")
		put_battlefield(1, "Craw Wurm")
		assert_eq(_attackers(ai), [] as Array[String], profile.profile_name)


# ------------------------------------------------------ #50, the two knights

func test_two_first_strikers_block_together() -> void:
	for profile in _pilots():
		var ai := _table(profile)
		CardPacks.set_enabled("pack-9", true)
		g.players[0].life = 12
		var small := put_battlefield(0, "White Knight")
		var big := put_battlefield(0, "White Knight")
		attach_holy_strength(big)
		var krakilin := put_battlefield(1, "Krakilin")
		g.add_counters(krakilin, "+1/+1", 5)
		g.recalculate()
		var bird := put_battlefield(1, "Cockatrice")
		put_battlefield(1, "Llanowar Elves")
		put_battlefield(1, "Birds of Paradise")
		advance_to_next_turn()
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(1, [krakilin.id, bird.id]))
		advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
		ai._declare_blocks(g)
		assert_eq(g.combat.blocks.get(small.id, 0), krakilin.id, profile.profile_name)
		assert_eq(g.combat.blocks.get(big.id, 0), krakilin.id, profile.profile_name)


func attach_holy_strength(body: CardInstance) -> void:
	var aura := put_battlefield(body.controller_id, "Holy Strength")
	aura.attached_to = body.id
	body.attachments.append(aura.id)
	g.recalculate()
	assert_eq([body.cur_power, body.cur_toughness], [3, 4])
