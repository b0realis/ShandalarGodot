extends GameTest
## "Which regeneration shield?" AT END OF COMBAT — Cockatrice's gaze
## ([method MtgGame.doom_at_end_of_combat]) and the delayed end-of-combat
## actions. The step is HELD for a human seat whose creature its pools
## would destroy with regeneration shields that differ (CR 616.1), exactly
## as the combat damage step is: nothing of the step has happened while
## the question is open, and once every answer is in the pools run exactly
## once, in their order, and play goes on ([RegenerationHold]).

const C := Mtg.ManaColor.C
const PROMPT := "Which regeneration shield?"


## A computer seat that picks the shield whose label contains [member want].
class ShieldSeat extends DecisionAgent:
	var want := ""
	var asked := 0
	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		if prompt != "Which regeneration shield?":
			return super(game, pid, prompt, options, hint)
		asked += 1
		for i in options.size():
			if options[i].contains(want):
				return i
		return hint


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	# The step's own hold is the 1997 answer's: under the modern one the
	# pools are delayed triggers whose resolution asks
	# (test_c1209r_fdelay_holds.gd, rules and AI campaign 2026-12-09).
	g.rules.delayed_effects_at_once = true
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid: int) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


func _priority_to(pid: int) -> void:
	if g.priority_player != pid: assert_ok(g.pass_priority(g.priority_player))


func _cast(pid: int, card_name: String, targets: Array) -> void:
	_priority_to(pid)
	var card := give_hand(pid, card_name)
	for color in Mtg.WUBRG: add_mana(pid, color, 5)
	assert_ok(g.cast_spell(pid, card, targets))
	resolve_stack()
	g.players[pid].mana_pool.clear()


func _minus(inst: CardInstance) -> int:
	return int(inst.counters.get("-1/-1", 0))


func _plus(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0))


## A Golem with its own shield and a Death Ward's, both up this turn.
func _warded_golem(pid := 0) -> CardInstance:
	var golem := put_battlefield(pid, "Matopi Golem")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, golem, 0, []))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(golem)])
	assert_eq(golem.regeneration_shields, 2)
	return golem


func _warded_skeleton(pid := 0) -> CardInstance:
	var skeleton := put_battlefield(pid, "Skeleton Scavengers")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, skeleton, 0, [], 1))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(skeleton)])
	assert_eq(skeleton.regeneration_shields, 2)
	return skeleton


## P0's [param attacker] attacks into P1's Cockatrice, which blocks it (its
## gaze dooms the attacker at end of combat); both pass until a question
## is held or the second main phase is reached.
func _gazed(attacker: CardInstance) -> CardInstance:
	var cockatrice := put_battlefield(1, "Cockatrice")
	_priority_to(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {cockatrice.id: attacker.id}))
	_pass_on()
	return cockatrice


func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 40 \
			and g.current_step() != Mtg.Step.MAIN2:
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(g.active_player, []))
		else:
			assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _shield_index(question: PlayerChoice, part: String) -> int:
	for i in question.options.size():
		if String(question.options[i]).contains(part):
			return i
	return -1


# ------------------------------------------------------------ the hold --

func test_cockatrices_gaze_is_held_on_the_shield_choice() -> void:
	var golem := _warded_golem()
	_human(0)
	var cockatrice := _gazed(golem)
	assert_not_null(g.awaiting_choice, "the end-of-combat step waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Matopi Golem", "the question wears the creature's name")
	assert_eq(question.options.size(), 2)
	assert_false(question.is_cost)
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD, "nothing of the step has happened")
	assert_eq(golem.regeneration_shields, 2)
	assert_eq(golem.damage, 2, "the combat damage, still marked")
	assert_true(g._end_of_combat_doom.has(golem.id), "the doom is still waiting")
	assert_eq(cockatrice.damage, 3)
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(_shield_index(question, "-1/-1")))
	assert_null(g.awaiting_choice)
	assert_true(g._end_of_combat_doom.is_empty(), "the pool ran")
	resolve_stack()   # the Golem's "regenerates this way" trigger
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 1, "the player's own answer: the Golem's shield")
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(golem.damage, 0)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_the_other_answer_spends_the_plain_shield() -> void:
	var golem := _warded_golem()
	_human(0)
	_gazed(golem)
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "nothing more")))
	resolve_stack()
	assert_eq(_minus(golem), 0)
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(golem.regeneration_draws.size(), 1, "the rider stays with the shield left")


func test_two_doomed_creatures_are_asked_and_the_actions_run_once() -> void:
	var golem := _warded_golem()
	var skeleton := _warded_skeleton()
	_human(0)
	g.doom_at_end_of_combat(golem)
	g.doom_at_end_of_combat(skeleton)
	# A delayed end-of-combat ACTION after the dooms (Glyph of Doom's pool).
	g.schedule_end_of_combat_action(func(game: MtgGame) -> void: game.adjust_life(1, -1))
	_pass_on()
	var seen: Array = []
	var guard := 0
	while g.awaiting_choice != null and guard < 5:
		guard += 1
		var question: PlayerChoice = g.awaiting_choice
		assert_eq(question.prompt, PROMPT)
		assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
		seen.append(question.source)
		assert_eq(g.players[1].life, 20, "the action has not run yet")
		assert_eq(golem.regeneration_shields + skeleton.regeneration_shields, 4)
		assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_eq(seen, ["Matopi Golem", "Skeleton Scavengers"], "one question each, in the pool's order")
	assert_eq(g.players[1].life, 19, "the action ran exactly once")
	resolve_stack()
	assert_eq(_minus(golem), 0)
	assert_eq(_plus(skeleton), 1, "no second counter: the plain shield was used")
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(skeleton.regeneration_shields, 1)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 19)


# ------------------------------------------------- where nothing is held --

func test_identical_shields_hold_nothing() -> void:
	var golem := put_battlefield(0, "Matopi Golem")
	add_mana(0, C, 2)
	assert_ok(g.activate_ability(0, golem, 0, []))
	assert_ok(g.activate_ability(0, golem, 0, []))
	resolve_stack()
	_human(0)
	g.doom_at_end_of_combat(golem)
	_pass_on()
	assert_null(g.awaiting_choice)
	resolve_stack()
	assert_eq(_minus(golem), 1)
	assert_true(g.unanswered_choices.is_empty())


func test_a_computer_seat_is_asked_without_a_hold() -> void:
	var golem := _warded_golem()
	var seat := ShieldSeat.new()
	seat.want = "-1/-1"
	g.agents[0] = seat
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_gazed(golem)
	assert_null(g.awaiting_choice, "only the creature's controller is ever held")
	resolve_stack()
	assert_eq(seat.asked, 1, "asked once: no probe reaches a computer seat's count")
	assert_eq(_minus(golem), 1)


# --------------------------------------------------------- determinism --

func _played(want: String, human: bool) -> Dictionary:
	before_each()
	var golem := _warded_golem()
	if human:
		_human(0)
	else:
		var seat := ShieldSeat.new()
		seat.want = want
		g.agents[0] = seat
	var cockatrice := _gazed(golem)
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, want)))
	resolve_stack()
	advance_to_step(Mtg.Step.MAIN2)
	return {"minus": _minus(golem), "shields": golem.regeneration_shields,
		"tapped": golem.tapped, "cockatrice": cockatrice.damage, "rng": g.rng.state,
		"life": [g.players[0].life, g.players[1].life], "turn": g.turn_number,
		"log": g.log_lines.duplicate()}


func test_the_held_step_ends_where_an_unheld_one_does() -> void:
	var held := _played("-1/-1", true)
	var again := _played("-1/-1", true)
	var unheld := _played("-1/-1", false)
	assert_eq(held["log"], again["log"], "the same actions replay the same duel")
	for key in ["minus", "shields", "tapped", "cockatrice", "rng", "life", "turn"]:
		assert_eq(held[key], unheld[key], "%s: the probe left no trace" % key)
