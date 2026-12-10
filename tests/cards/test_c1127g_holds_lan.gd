extends GameTest
## THE NEW SHIELD HOLDS AT A NETWORK TABLE (SGManalink, protocol 32
## unchanged). The referee ([SgPracticeMatch]) is the one engine of a LAN
## duel and routes every decision by `awaiting_choice.pid`. These pin that
## "Which regeneration shield?" held at end of combat, at the end step and
## at the sweep after a mana ability is put to the creature's controller —
## the seat that is NOT acting, when it is theirs — as the existing OPTION
## question with the existing "choice" op, with nothing shown to the seat
## that is not asked, and that the same ops replay the same duel.

const C := Mtg.ManaColor.C


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	# The end-of-combat and end-step holds are the 1997 answer's: under the
	# modern one the pools are delayed triggers whose resolution asks
	# (test_c1209r_fdelay_holds.gd, rules and AI campaign 2026-12-09).
	g.rules.delayed_effects_at_once = true
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	return duel


func _line(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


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


## A Golem of [param pid]'s with its own shield and a Death Ward's — set up
## before the seats become people.
func _warded_golem(pid: int) -> CardInstance:
	var golem := put_battlefield(pid, "Matopi Golem")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, golem, 0, []))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(golem)])
	assert_eq(golem.regeneration_shields, 2)
	return golem


## Pass (attack and block with nothing) through the referee until a
## question is held or [param stop] is reached.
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


## The asked seat sees the question, the other seat only waits, and the
## question must be answered.
func _check_routing(duel: SgPracticeMatch, asked: int, source: String) -> Dictionary:
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": asked})
	var waiting: Dictionary = duel.view(1 - asked)
	assert_eq(waiting.mode, "choice")
	assert_eq(int(waiting.actor), asked)
	assert_eq(waiting.choice, {}, "the other seat only waits")
	var view: Dictionary = duel.view(asked).choice
	assert_eq(String(view.prompt), "Which regeneration shield?")
	assert_eq(String(view.source), source)
	assert_eq((view.options as Array).size(), 2)
	assert_eq(DuelScreen.choice_options(g.awaiting_choice), Array(g.awaiting_choice.options),
		"the local overlay lists the same lines")
	assert_false(bool(view.cancel))
	assert_refused(duel.act(asked, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(1 - asked, {"op": "pass"}))
	assert_refused(duel.act(1 - asked, {"op": "choice", "picks": [0]}))
	return view


# ----------------------------------------------------- end of combat --

## P0's Thicket Basilisk attacks; P1's warded Golem blocks it and is doomed at
## end of combat: the question is P1's while P0 is the active player.
func _gaze_played(part: String) -> Dictionary:
	before_each()
	var golem := _warded_golem(1)
	var basilisk := put_battlefield(0, "Thicket Basilisk")
	_priority_to(0)
	var duel := referee()
	_pass_until(duel, Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(duel.act(0, {"op": "attack", "cards": [duel._handle(0, basilisk)]}))
	var guard := 0
	while not g.awaiting_blockers and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(1, {"op": "block", "pairs": [[duel._handle(1, golem), duel._handle(1, basilisk)]]}))
	_pass_until(duel, Mtg.Step.MAIN2)
	assert_not_null(g.awaiting_choice, "the end of combat waits for P1's shield")
	if g.awaiting_choice == null: return {}
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(g.active_player, 0)
	var view := _check_routing(duel, 1, "Matopi Golem")
	assert_eq(golem.regeneration_shields, 2, "nothing of the step has happened")
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view, part)]}))
	assert_null(g.awaiting_choice)
	_pass_until(duel, Mtg.Step.MAIN2)
	assert_eq(duel.decision_state().mode, "priority")
	return {"minus": int(golem.counters.get("-1/-1", 0)), "shields": golem.regeneration_shields,
		"zone": golem.zone, "seen": duel.view(0).players[1].life,
		"log": g.log_lines.duplicate(), "rng": g.rng.state}


func test_the_gaze_is_asked_of_the_blocking_seat() -> void:
	var own := _gaze_played("-1/-1")
	if own.is_empty(): return
	assert_eq(own.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(own.minus, 1, "P1's own answer")
	assert_eq(own.shields, 1)
	var again := _gaze_played("-1/-1")
	assert_eq(again.log, own.log, "the same ops replay the same duel")
	assert_eq(again.rng, own.rng)
	var plain := _gaze_played("nothing more")
	assert_eq(plain.minus, 0)
	assert_eq(plain.shields, 1)


# ------------------------------------------------------- the end step --

func test_the_end_step_doom_is_asked_of_its_seat() -> void:
	var golem := _warded_golem(0)
	g.doom_at_next_end_step(golem)
	var duel := referee()
	_pass_until(duel, Mtg.Step.CLEANUP)
	assert_not_null(g.awaiting_choice, "the end step waits for the shield")
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.END)
	var view := _check_routing(duel, 0, "Matopi Golem")
	assert_ok(duel.act(0, {"op": "choice", "picks": [_line(view, "-1/-1")]}))
	assert_null(g.awaiting_choice)
	var guard := 0
	while not g.stack.is_empty() and guard < 10:
		assert_ok(duel.act(int(duel.decision_state().actor), {"op": "pass"}))
		guard += 1
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(int(golem.counters.get("-1/-1", 0)), 1)
	assert_eq(duel.decision_state().mode, "priority")


# ------------------------------------------- the sweep after the mana --

func test_the_mana_ops_sweep_is_asked_of_its_seat() -> void:
	var horse := put_battlefield(0, "Workhorse")
	_cast(0, "Death Ward", [TargetRef.card(horse)])
	_cast(1, "Debt of Loyalty", [TargetRef.card(horse)])
	g.deal_damage(put_battlefield(1, "Grizzly Bears"), TargetRef.card(horse), 3)
	_priority_to(0)
	var duel := referee()
	assert_ok(duel.act(0, {"op": "mana", "card": duel._handle(0, horse), "index": 0}))
	assert_not_null(g.awaiting_choice, "the sweep waits for the shield")
	if g.awaiting_choice == null: return
	var view := _check_routing(duel, 0, "Workhorse")
	assert_eq(horse.damage, 3)
	assert_ok(duel.act(0, {"op": "choice", "picks": [_line(view, "gains control")]}))
	assert_null(g.awaiting_choice)
	assert_eq(horse.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(horse.controller_id, 1, "it regenerated this way")
	assert_eq(g.players[0].mana_pool.total(), 1, "the mana stays")
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0})
