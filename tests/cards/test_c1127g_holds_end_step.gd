extends GameTest
## "Which regeneration shield?" AT THE BEGINNING OF THE END STEP — the
## delayed "destroy it at the beginning of the next end step" pool
## ([method MtgGame.doom_at_next_end_step]: Stone Giant, Berserk, Glyph of
## Destruction), followed by the step's delayed tokens and actions. The
## step is HELD for a human seat whose creature the pool would destroy with
## regeneration shields that differ (CR 616.1), as the combat damage step
## is: nothing of the step has happened while the question is open, and
## once every answer is in the doom, the tokens and the actions happen
## exactly once, in that order ([RegenerationHold]).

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


## Pass (attacking with nothing) until a question is held or the end step
## has begun.
func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 60 \
			and g.current_step() != Mtg.Step.END:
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


static func _egg_token() -> CardData:
	return CardData.new("Test Roc", "", Mtg.CardType.CREATURE).pt(4, 4)


func _tokens(pid: int, card_name: String) -> int:
	var n := 0
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name: n += 1
	return n


# ------------------------------------------------------------ the hold --

func test_stone_giants_throw_is_held_on_the_shield_choice() -> void:
	var skeleton := _warded_skeleton()
	var giant := put_battlefield(0, "Stone Giant")
	_priority_to(0)
	assert_ok(g.activate_ability(0, giant, 0, [TargetRef.card(skeleton)]))
	resolve_stack()
	assert_true(g.is_doomed_at_end_step(skeleton))
	_human(0)
	_pass_on()
	assert_not_null(g.awaiting_choice, "the end step waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Skeleton Scavengers")
	assert_false(question.is_cost)
	assert_eq(g.current_step(), Mtg.Step.END)
	assert_eq(skeleton.zone, Mtg.Zone.BATTLEFIELD, "nothing of the step has happened")
	assert_eq(skeleton.regeneration_shields, 2)
	assert_true(g.is_doomed_at_end_step(skeleton), "the doom is still waiting")
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_null(g.awaiting_choice)
	assert_false(g.is_doomed_at_end_step(skeleton), "the pool ran")
	resolve_stack()
	assert_eq(skeleton.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_plus(skeleton), 1, "the Death Ward's shield: no second counter")
	assert_eq(skeleton.regeneration_shields, 1)
	assert_true(skeleton.tapped)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_the_own_shield_answer_takes_the_counter() -> void:
	var skeleton := _warded_skeleton()
	g.doom_at_next_end_step(skeleton)
	_human(0)
	_pass_on()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "+1/+1")))
	resolve_stack()
	assert_eq(_plus(skeleton), 2, "its own shield: the counter rides it")
	assert_eq(skeleton.regeneration_shields, 1)


func test_the_doom_the_tokens_and_the_actions_happen_once_in_order() -> void:
	var golem := _warded_golem()
	var skeleton := _warded_skeleton()
	g.doom_at_next_end_step(golem)
	g.doom_at_next_end_step(skeleton)
	g.schedule_end_step_token(0, _egg_token())   # Rukh Egg's pool
	g.schedule_end_step_action(g.adjust_life.bind(1, -1))   # Rakalite's pool
	_human(0)
	_pass_on()
	var seen: Array = []
	var guard := 0
	while g.awaiting_choice != null and guard < 5:
		guard += 1
		var question: PlayerChoice = g.awaiting_choice
		assert_eq(g.current_step(), Mtg.Step.END)
		seen.append(question.source)
		assert_eq(_tokens(0, "Test Roc"), 0, "no token yet")
		assert_eq(g.players[1].life, 20, "no action yet")
		assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_eq(seen, ["Matopi Golem", "Skeleton Scavengers"], "one question each, in the pool's order")
	assert_eq(_tokens(0, "Test Roc"), 1, "the token, exactly once")
	assert_eq(g.players[1].life, 19, "the action, exactly once")
	resolve_stack()
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(skeleton.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 0)
	assert_eq(_plus(skeleton), 1)
	advance_to_next_turn()
	assert_eq(_tokens(0, "Test Roc"), 1)
	assert_eq(g.players[1].life, 19)


# ------------------------------------------------- where nothing is held --

func test_a_sacrifice_doom_asks_nothing() -> void:
	var golem := _warded_golem()
	g.doom_at_next_end_step(golem, false, false, true)
	_human(0)
	_pass_on()
	assert_null(g.awaiting_choice, "a sacrifice is no destruction (CR 701.17)")
	assert_eq(golem.zone, Mtg.Zone.GRAVEYARD)


func test_a_computer_seat_is_asked_without_a_hold() -> void:
	var golem := _warded_golem()
	g.doom_at_next_end_step(golem)
	var seat := ShieldSeat.new()
	seat.want = "-1/-1"
	g.agents[0] = seat
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_pass_on()
	assert_null(g.awaiting_choice, "only the creature's controller is ever held")
	resolve_stack()
	assert_eq(seat.asked, 1, "asked once: no probe reaches a computer seat's count")
	assert_eq(_minus(golem), 1)


# --------------------------------------------------------- determinism --

func _played(want: String, human: bool) -> Dictionary:
	before_each()
	var golem := _warded_golem()
	g.doom_at_next_end_step(golem)
	g.schedule_end_step_token(0, _egg_token())
	if human:
		_human(0)
	else:
		var seat := ShieldSeat.new()
		seat.want = want
		g.agents[0] = seat
	_pass_on()
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, want)))
	resolve_stack()
	advance_to_next_turn()
	return {"minus": _minus(golem), "shields": golem.regeneration_shields,
		"zone": golem.zone, "tokens": _tokens(0, "Test Roc"), "rng": g.rng.state,
		"life": [g.players[0].life, g.players[1].life], "turn": g.turn_number,
		"log": g.log_lines.duplicate()}


func test_the_held_step_ends_where_an_unheld_one_does() -> void:
	var held := _played("-1/-1", true)
	var again := _played("-1/-1", true)
	var unheld := _played("-1/-1", false)
	assert_eq(held["log"], again["log"], "the same actions replay the same duel")
	for key in ["minus", "shields", "zone", "tokens", "rng", "life", "turn"]:
		assert_eq(held[key], unheld[key], "%s: the probe left no trace" % key)
