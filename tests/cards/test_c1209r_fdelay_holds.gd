extends GameTest
## "Which regeneration shield?" WHEN A DOOM IS A TRIGGER ON THE STACK (rules
## and AI campaign 2026-12-09, R3; the question itself is duel-109, 0.70.18).
##
## Under the modern answer of RulesOptions.delayed_effects_at_once a
## Cockatrice's "destroy that creature at end of combat" and a Stone
## Giant's "destroy that creature at the beginning of the next end step"
## are delayed triggers that RESOLVE, so the creature's controller is asked
## which shield a destruction uses exactly as any resolution asks it: the
## resolution is held on the question (the pre-flight), for a person at
## this computer and for a LAN guest alike — filed, like every resolution's
## question, under the resolving trigger's source (the Cockatrice); a
## computer seat answers as it always did. The 1997 answer keeps the step's own hold
## (test_c1127g_holds_end_of_combat.gd / _end_step.gd pin it).

const C := Mtg.ManaColor.C
const PROMPT := "Which regeneration shield?"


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
	var guard := 0
	while not g.stack.is_empty() and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	g.players[pid].mana_pool.clear()


func _minus(inst: CardInstance) -> int:
	return int(inst.counters.get("-1/-1", 0))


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


## P0's [param attacker] attacks into P1's Cockatrice, which blocks it.
func _gazed(attacker: CardInstance) -> void:
	var cockatrice := put_battlefield(1, "Cockatrice")
	_priority_to(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {cockatrice.id: attacker.id}))
	_pass_on(Mtg.Step.MAIN2)


func _pass_on(stop: int) -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 60 \
			and g.current_step() != stop:
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(g.active_player, []))
		elif g.awaiting_blockers:
			assert_ok(g.declare_blockers(g.opponent_of(g.active_player), {}))
		else:
			assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _shield_index(question: PlayerChoice, part: String) -> int:
	for i in question.options.size():
		if String(question.options[i]).contains(part):
			return i
	return -1


# ------------------------------------------------------ at this computer --

func test_the_gaze_trigger_asks_as_it_resolves() -> void:
	var golem := _warded_golem()
	_human(0)
	_gazed(golem)
	assert_not_null(g.awaiting_choice, "the trigger's resolution waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Cockatrice", "filed under the resolving trigger's source, as every resolution's question is")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(g.stack.size(), 1, "the trigger is still on the stack")
	assert_eq(golem.regeneration_shields, 2, "nothing has happened")
	assert_ok(g.answer_choice(_shield_index(question, "-1/-1")))
	assert_null(g.awaiting_choice)
	resolve_stack()   # the Golem's "regenerates this way" rider
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 1, "the player's own answer: the Golem's shield")
	assert_eq(golem.regeneration_shields, 1)
	_pass_on(Mtg.Step.MAIN2)
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


## A Skeleton Scavengers with its own shield and a Death Ward's.
func _warded_skeleton(pid := 0) -> CardInstance:
	var skeleton := put_battlefield(pid, "Skeleton Scavengers")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, skeleton, 0, [], 1))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(skeleton)])
	assert_eq(skeleton.regeneration_shields, 2)
	return skeleton


func test_the_end_step_doom_asks_as_it_resolves() -> void:
	var skeleton := _warded_skeleton()
	var giant := put_battlefield(0, "Stone Giant")
	_priority_to(0)
	assert_ok(g.activate_ability(0, giant, 0, [TargetRef.card(skeleton)]))
	resolve_stack()
	assert_true(g.is_doomed_at_end_step(skeleton))
	_human(0)
	_pass_on(Mtg.Step.CLEANUP)
	assert_not_null(g.awaiting_choice, "the end step's trigger waits for the shield")
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.END)
	assert_eq(g.awaiting_choice.prompt, PROMPT)
	assert_eq(g.awaiting_choice.source, "Stone Giant", "the resolving trigger's source")
	assert_eq(g.stack.size(), 1, "the Stone Giant's trigger is what is resolving")
	assert_eq(g.stack.back().card, giant)
	assert_eq(skeleton.regeneration_shields, 2, "nothing has happened")
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "nothing more")))
	assert_null(g.awaiting_choice)
	resolve_stack()
	assert_eq(skeleton.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(int(skeleton.counters.get("+1/+1", 0)), 1, "the Death Ward's shield: no second counter")
	assert_eq(skeleton.regeneration_shields, 1)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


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
	assert_eq(seat.asked, 1, "asked once")
	assert_eq(_minus(golem), 1)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------ at a LAN table --

func _referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	return duel


func _pass_until(duel: SgPracticeMatch, stop: int) -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 60 \
			and g.current_step() != stop:
		var state := duel.decision_state()
		var actor := int(state.actor)
		match String(state.mode):
			"attack": assert_ok(duel.act(actor, {"op": "attack", "cards": []}))
			"block": assert_ok(duel.act(actor, {"op": "block", "pairs": []}))
			_: assert_ok(duel.act(actor, {"op": "pass"}))
		guard += 1


func _line(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


## P0's Thicket Basilisk attacks; P1's (the guest's) warded Golem blocks and
## is doomed: the trigger is P0's, the question P1's.
func test_a_guest_is_asked_when_the_gaze_trigger_resolves() -> void:
	var golem := _warded_golem(1)
	var basilisk := put_battlefield(0, "Thicket Basilisk")
	_priority_to(0)
	var duel := _referee()
	_pass_until(duel, Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(duel.act(0, {"op": "attack", "cards": [duel._handle(0, basilisk)]}))
	var guard := 0
	while not g.awaiting_blockers and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(1, {"op": "block", "pairs": [[duel._handle(1, golem), duel._handle(1, basilisk)]]}))
	_pass_until(duel, Mtg.Step.MAIN2)
	assert_not_null(g.awaiting_choice, "P1 is asked")
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(g.stack.size(), 1, "the gaze trigger is what is resolving")
	assert_eq(g.stack.back().controller, 0, "the Basilisk's controller's trigger")
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	var waiting: Dictionary = duel.view(0)
	assert_eq(waiting.choice, {}, "the other seat only waits")
	var view: Dictionary = duel.view(1).choice
	assert_eq(String(view.prompt), PROMPT)
	assert_eq(String(view.source), "Thicket Basilisk", "the resolving trigger's source")
	assert_refused(duel.act(0, {"op": "pass"}))
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view, "-1/-1")]}))
	assert_null(g.awaiting_choice)
	_pass_until(duel, Mtg.Step.MAIN2)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 1, "P1's own answer")
	assert_eq(duel.decision_state().mode, "priority")
