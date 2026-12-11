extends GameTest
## WORD OF COMMAND, THE LAST ANSWER (campaign 2026-12-11, fplay P2;
## [member AiProfile.commands_last_answer], spell_timing.gd `command_last`).
##
## In answer the command is cast only on a card of their hand lying
## revealed (`_command_now`): with nothing shown, what a forced play is
## worth is a card by how many cards they hold and how much mana could pay
## for one, which is most at their upkeep — so a hidden hand waits for it,
## and that gate stays (tests/unit/test_c1127g_timing_command_now.gd).
## One moment has no upkeep after it: their spell on the stack, or the
## declared combat, about to kill us (the table's own forecast). Then the
## command goes into their hidden hand as the last answer, after every
## other answer has declined — they have a card and open mana (both
## public), and nothing is lost by it. The hand is looked at by the card's
## own rule as it resolves, and the forced play that saves us, if they
## hold one, is the one picked.
##
## FAIR: the same public table with another hidden hand casts it the same
## way (only the outcome differs). Each beside the switch's null arm.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _holders() -> Array:
	var out := [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out:
		p.mistake_chance = 0.0
		p.develops_late = false
	return out


func _ai(p: AiProfile) -> AiPlayer:
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.mistake_chance = 0.0
	p.develops_late = false
	p.commands_last_answer = false
	return p


## The pilot at [param life] with two Swamps and Word of Command; in their
## first main phase their hand is exactly [param hidden] (hidden; the card
## they drew is set aside) and they have [param islands] Islands (tapped
## when [param tapped]); their Lightning Bolt at the pilot's face, answered
## until the stack is empty. The lines the pilot spoke.
func _their_bolt(p: AiProfile, life: int, hidden: Array, islands := 2,
		tapped := false) -> Array:
	before_each()
	var ai := _ai(p)
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Swamp")
	give_hand(0, "Word of Command")
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 1)
	var them := g.players[1]
	for drawn in them.hand.duplicate():
		them.hand.erase(drawn)
		drawn.zone = Mtg.Zone.GRAVEYARD
		them.graveyard.append(drawn)
	for card_name in hidden:
		give_hand(1, card_name)
	for i in islands:
		var island := put_battlefield(1, "Island")
		island.tapped = tapped
	var bolt := give_hand(1, "Lightning Bolt")
	g.players[0].life = life
	add_mana(1, Mtg.ManaColor.R)
	assert_ok(g.cast_spell(1, bolt, [TargetRef.player(0)]))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < 30:
		guard += 1
		if g.priority_player == 0:
			lines.append(ai.act(g))
		else:
			g.pass_priority(1)
	return lines


func _word() -> CardInstance:
	for zone in [g.players[0].hand, g.players[0].graveyard]:
		for inst in zone:
			if inst.data.card_name == "Word of Command":
				return inst
	return null


# ------------------------------------------------------------ the stack --

func test_their_lethal_bolt_meets_the_command() -> void:
	for p in _holders():
		var lines := _their_bolt(p, 3, ["Counterspell"])
		assert_true(lines.has("responded with Word of Command"), "%s: %s" % [p.profile_name, lines])
		assert_false(g.game_over, "%s: their Counterspell, at their own Bolt" % p.profile_name)
		assert_eq(g.players[0].life, 3, p.profile_name)


func test_another_hidden_hand_is_answered_the_same_way() -> void:
	# The same public table (one card, two Islands): the command is cast
	# whatever the hidden card is. A Forest saves nothing.
	for hidden in [["Counterspell"], ["Forest"], ["Grizzly Bears"]]:
		var lines := _their_bolt(AiProfile.wizard(), 3, hidden)
		assert_true(lines.has("responded with Word of Command"), "%s: %s" % [hidden, lines])
	assert_true(g.game_over, "a Grizzly Bears does not stop a Bolt")


func test_a_bolt_that_does_not_kill_waits_for_their_upkeep() -> void:
	for p in _holders():
		var lines := _their_bolt(p, 10, ["Counterspell"])
		assert_false(lines.has("responded with Word of Command"), "%s: %s" % [p.profile_name, lines])
		assert_eq(_word().zone, Mtg.Zone.HAND, p.profile_name)


func test_no_open_mana_no_command() -> void:
	var lines := _their_bolt(AiProfile.wizard(), 3, ["Counterspell"], 2, true)
	assert_false(lines.has("responded with Word of Command"), str(lines))


func test_an_empty_hand_no_command() -> void:
	var lines := _their_bolt(AiProfile.wizard(), 3, [])
	assert_false(lines.has("responded with Word of Command"), str(lines))


func test_off_the_command_waits_as_before() -> void:
	var lines := _their_bolt(_null(), 3, ["Counterspell"])
	assert_false(lines.has("responded with Word of Command"), str(lines))
	assert_true(g.game_over)


# ------------------------------------------------------------ the fight --

## Their Hill Giant swings at the pilot at three life with nothing to block
## it; their hidden Fog and a Forest open. After the (empty) blocks the
## command forces the Fog.
func test_their_lethal_swing_meets_the_command() -> void:
	for p in _holders():
		before_each()
		var ai := _ai(p)
		put_battlefield(0, "Swamp")
		put_battlefield(0, "Swamp")
		give_hand(0, "Word of Command")
		give_hand(1, "Fog")
		put_battlefield(1, "Forest")
		var giant := put_battlefield(1, "Hill Giant")
		advance_to_next_turn()
		g.players[0].life = 3
		var lines: Array = []
		var turn := g.turn_number
		var guard := 0
		while g.turn_number == turn and not g.game_over and guard < 200:
			guard += 1
			if g.awaiting_attackers:
				assert_ok(g.declare_attackers(1, [giant.id]))
			elif g.awaiting_blockers:
				assert_ok(g.declare_blockers(0, {}))
			elif g.priority_player == 0:
				lines.append(ai.act(g))
			else:
				g.pass_priority(1)
		assert_true(lines.has("responded with Word of Command"), "%s: %s" % [p.profile_name, lines])
		assert_false(g.game_over, "%s: their Fog, forced" % p.profile_name)
		assert_eq(g.players[0].life, 3, p.profile_name)


func test_the_ladder() -> void:
	assert_true(AiProfile.magician().commands_last_answer)
	assert_true(AiProfile.sorcerer().commands_last_answer)
	assert_true(AiProfile.wizard().commands_last_answer)
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("commands_last_answer=off"), "")
	assert_false(profile.commands_last_answer)
