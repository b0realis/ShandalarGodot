extends GameTest
## THE COST HOLD COUNTS ONLY THE QUESTIONS OF A SEAT IT CAN HOLD
## (MtgGame._hold_cost_choice). The n-th question of an action is paired
## with the n-th answer the player gave; a question a computer seat answers
## on the spot has no answer in that list, and counted it took the place of
## the human seat's first answer on the replay (the human was asked the same
## question twice). Fatal Lore's own tests (test_c1127e_shields_fatal_lore.gd)
## run on this rule with no work-round of their own.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _option(pid: int) -> PlayerChoice:
	var q := PlayerChoice.new(PlayerChoice.Kind.OPTION, pid, "This or that?")
	q.options = ["This", "That"]
	q.is_cost = true
	return q


func test_a_computer_seats_question_is_not_counted_and_a_humans_is() -> void:
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	g._begin_cost_choices()
	assert_false(g._hold_cost_choice(_option(1), {"kind": "none"}), "never held")
	assert_eq(g._cost_asked, 0, "and so not counted")
	assert_true(g._hold_cost_choice(_option(0), {"kind": "none"}), "the human seat is held")
	assert_eq(g._cost_asked, 1)
	g.awaiting_choice = null
	g._pending_action = {}


func test_the_humans_answer_is_served_to_the_humans_question_on_the_replay() -> void:
	var human := HumanAgent.new()
	g.agents[0] = human
	g.interactive_choices = true
	# The replay of an action that asked the computer first, then the human,
	# with the human's one answer in hand.
	g._cost_values = [1]
	g._cost_answers = 1
	g._replaying_cost = true
	g._begin_cost_choices()
	assert_false(g._hold_cost_choice(_option(1), {"kind": "none"}))
	var mine := _option(0)
	assert_false(g._hold_cost_choice(mine, {"kind": "none"}),
		"answered already: not asked a second time")
	assert_null(g.awaiting_choice)
	assert_eq(human.choose_option(g, 0, mine.options, mine.prompt, 0), 1,
		"and the answer parked is the one the player gave")
	g._cost_answers = 0
	g._cost_values.clear()


func test_camouflage_serves_each_pile_answer_to_its_own_creature() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var ogre := put_battlefield(0, "Gray Ogre")
	var wall := put_battlefield(1, "Wall of Stone")
	var bears := put_battlefield(1, "Grizzly Bears")
	var camo := give_hand(0, "Camouflage")
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [giant.id, ogre.id]))
	resolve_stack()
	add_mana(0, Mtg.ManaColor.G)
	assert_ok(g.cast_spell(0, camo, []))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {}))
	var asked := 0
	var before: int = g.rng.state
	while g.awaiting_choice != null and asked < 5:
		asked += 1
		assert_eq(g.rng.state, before, "no hint is rolled for a held or a served question")
		assert_ok(g.answer_choice(1 if g.awaiting_choice.prompt.contains("Wall") else 2))
	assert_eq(asked, 2, "one question a creature")
	assert_false(g.awaiting_blockers)
	assert_eq(g.combat.blocks.size(), 2, "both went to a pile, and each pile to an attacker")
	assert_ne(g.combat.blocks.get(wall.id, -1), g.combat.blocks.get(bears.id, -1),
		"different piles, different attackers")
