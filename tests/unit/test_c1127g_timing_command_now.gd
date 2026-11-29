extends GameTest
## ROUND 7, THE COMMAND IN ANSWER (engine/ai/spell_timing.gd `_command_now`,
## engine/ai/command_reads.gd `moment`, `_fight`): Word of Command cast BY
## the computer at instant speed, in a response. Until this round a pilot
## that holds instants cast it at their upkeep (or in its own main phase),
## never in answer to a spell or in a fight.
##  1. THE STACK: a spell of theirs on top, a card of their hand lying
##     revealed whose forced play is worth more there and then (their
##     Counterspell at their own spell) — cast in answer.
##  2. THE FIGHT: blocks known, their revealed pump forced on our blocked
##     attacker — cast after blocks.
##  3. HELD where now is worth no more (their Bolt waits for their Bears to
##     land); and FAIR: a hidden hand is never read, so it waits for their
##     upkeep whatever it holds.
## Seat 0 is the pilot; each beside the gate's null arm
## ([member AiProfile.forecasts_tactics] off) or a control.

const READS := preload("res://engine/ai/command_reads.gd")


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _ai(profile: AiProfile = null) -> AiPlayer:
	var p := profile if profile != null else AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.forecasts_tactics = false
	return p


func _holders() -> Array:
	return [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]


## Their main phase: they cast [param spell_name] ([param color] floated for
## exactly its cost) and the pilot answers until the stack is empty. Their
## lands stay as set.
func _their_spell(ai: AiPlayer, spell_name: String, color: int = Mtg.ManaColor.W) -> Array:
	var spell := give_hand(1, spell_name)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 1)
	add_mana(1, color, spell.data.cost.mana_value())
	assert_ok(g.cast_spell(1, spell, []))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and not g.game_over and guard < 30:
		guard += 1
		if g.priority_player == 0:
			lines.append(ai.act(g))
		else:
			g.pass_priority(1)
	return lines


## Our attack: [param attacker] blocked by [param blocker]; the pilot
## answers every priority it gets until combat damage.
func _our_fight(ai: AiPlayer, attacker: CardInstance, blocker: CardInstance) -> Array:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(g.active_player, 0)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 40 and g.current_step() <= Mtg.Step.DECLARE_BLOCKERS:
		guard += 1
		if g.awaiting_blockers:
			assert_ok(g.declare_blockers(1, {blocker.id: attacker.id}))
		elif g.priority_player == 0:
			var line := ai.act(g)
			if line != "pass": lines.append(line)
		else:
			g.pass_priority(1)
	return lines


func _swamps(count := 2) -> void:
	for i in count: put_battlefield(0, "Swamp")


# ------------------------------------------------------------ 1 the stack --

func test_their_revealed_counterspell_answers_their_own_spell() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_swamps()
		var word := give_hand(0, "Word of Command")
		var counter := give_hand(1, "Counterspell")
		put_battlefield(1, "Island")
		put_battlefield(1, "Island")
		put_battlefield(0, "Telepathy")   # their hand, revealed
		var lines := _their_spell(ai, "Serra Angel")
		assert_true(lines.has("responded with Word of Command"),
			"%s: %s" % [profile.profile_name, lines])
		assert_eq(word.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		assert_eq(counter.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		var angel_down := false
		for body in g.players[1].battlefield:
			angel_down = angel_down or body.data.card_name == "Serra Angel"
		assert_false(angel_down, "%s: their Counterspell, at their own Angel" % profile.profile_name)


func test_a_hidden_hand_is_not_answered() -> void:
	# The same public table — two cards they hold, two Islands open — and
	# another hidden hand: the pilot passes either way, and waits.
	for hidden in [["Counterspell"], ["Forest"]]:
		before_each()
		var ai := _ai()
		_swamps()
		var word := give_hand(0, "Word of Command")
		for card_name in hidden:
			give_hand(1, card_name)
		put_battlefield(1, "Island")
		put_battlefield(1, "Island")
		var lines := _their_spell(ai, "Serra Angel")
		assert_false(lines.has("responded with Word of Command"), "%s: %s" % [hidden, lines])
		assert_eq(word.zone, Mtg.Zone.HAND, str(hidden))


func test_the_null_arm_does_not_answer() -> void:
	var ai := _ai(_null())
	_swamps()
	var word := give_hand(0, "Word of Command")
	give_hand(1, "Counterspell")
	put_battlefield(1, "Island")
	put_battlefield(1, "Island")
	put_battlefield(0, "Telepathy")
	var lines := _their_spell(ai, "Serra Angel")
	assert_eq(word.zone, Mtg.Zone.HAND, str(lines))


func test_a_play_the_stack_does_not_improve_waits() -> void:
	# Their revealed Bolt is worth no more on top of their Bears than once
	# the Bears are in: held.
	var ai := _ai()
	_swamps()
	var word := give_hand(0, "Word of Command")
	var bolt := give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	put_battlefield(0, "Telepathy")
	var lines := _their_spell(ai, "Grizzly Bears", Mtg.ManaColor.G)
	assert_eq(word.zone, Mtg.Zone.HAND, str(lines))
	assert_eq(bolt.zone, Mtg.Zone.HAND)


# ------------------------------------------------------------ 2 the fight --

func test_their_revealed_pump_goes_on_our_blocked_attacker() -> void:
	for profile in _holders():
		before_each()
		var ai := _ai(profile)
		_swamps()
		var word := give_hand(0, "Word of Command")
		var growth := give_hand(1, "Giant Growth")
		put_battlefield(1, "Forest")
		put_battlefield(0, "Telepathy")
		var ours := put_battlefield(0, "Hill Giant")
		var theirs := put_battlefield(1, "Hill Giant")
		advance_to_step(Mtg.Step.MAIN1)
		var lines := _our_fight(ai, ours, theirs)
		assert_true(lines.has("responded with Word of Command"),
			"%s: %s" % [profile.profile_name, lines])
		assert_eq(word.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		assert_eq(growth.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)
		advance_to_step(Mtg.Step.MAIN2)
		assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD, "%s: their Growth, on our Giant" % profile.profile_name)
		assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD, profile.profile_name)


func test_the_fight_with_a_hidden_hand_is_left_alone() -> void:
	var ai := _ai()
	_swamps()
	var word := give_hand(0, "Word of Command")
	give_hand(1, "Giant Growth")
	put_battlefield(1, "Forest")
	var ours := put_battlefield(0, "Hill Giant")
	var theirs := put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	var lines := _our_fight(ai, ours, theirs)
	assert_false(lines.has("responded with Word of Command"), str(lines))
	assert_eq(word.zone, Mtg.Zone.HAND)


# ---------------------------------------------------------- 3 the reading --

func test_the_moment_reads_only_what_is_shown_and_leaves_no_trace() -> void:
	var ai := _ai()
	give_hand(1, "Counterspell")
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Island")
	put_battlefield(1, "Island")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(int(READS.moment(g, ai)["known"]), 0, "a hidden hand: nothing read")
	put_battlefield(0, "Telepathy")
	var state := g.rng.state
	var seen: Dictionary = READS.moment(g, ai)
	assert_eq(int(seen["known"]), 2)
	assert_eq(g.rng.state, state)
	assert_null(g.undo_log)
	for land in g.players[1].battlefield:
		assert_false(land.tapped)
	# A quiet table: now is what held is — nothing to answer.
	assert_lt(float(seen["now"]) - float(seen["held"]), 0.5)
