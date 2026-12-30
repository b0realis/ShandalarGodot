extends GameTest
## THE COMBAT QUESTIONS AT A NETWORK TABLE (campaign 2026-12-09 r, fask R1
## and R4; SGManalink protocol 34 unchanged). The referee
## ([SgPracticeMatch]) is the one engine of a LAN duel and routes every
## decision by `awaiting_choice.pid`. These pin that the damage-order
## question held in the combat damage step (an OPTION question) and "Pay
## for blocker?" (a YES/NO question) reach the asked seat — the one that is
## not acting — with the existing `choice` op, with nothing shown to the
## other seat, and that the same ops replay the same duel.

const DOUBLED := "Furnace of Rath: the damage is doubled"


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	g.rules.set_preset("modern_mana_burn")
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


## Pass through the referee until a question is held or [param stop].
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


func _to_blocks(duel: SgPracticeMatch, attacker: CardInstance) -> void:
	_pass_until(duel, Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(duel.act(0, {"op": "attack", "cards": [duel._handle(0, attacker)]}))
	var guard := 0
	while not g.awaiting_blockers and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1


## The asked seat sees the question, the other seat only waits.
func _check_routing(duel: SgPracticeMatch, asked: int, prompt: String) -> Dictionary:
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": asked})
	var waiting: Dictionary = duel.view(1 - asked)
	assert_eq(waiting.mode, "choice")
	assert_eq(waiting.choice, {}, "the other seat only waits")
	var view: Dictionary = duel.view(asked).choice
	assert_eq(String(view.prompt), prompt)
	assert_false(bool(view.cancel))
	assert_refused(duel.act(asked, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(1 - asked, {"op": "pass"}))
	return view


# ------------------------------------------- R1: the order in combat --

func _order_played(part: String) -> Dictionary:
	before_each()
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[1].damage_prevention = 3
	var duel := referee()
	_to_blocks(duel, bears)
	assert_ok(duel.act(1, {"op": "block", "pairs": []}))
	_pass_until(duel, Mtg.Step.COMBAT_END)
	assert_not_null(g.awaiting_choice, "the damage step waits for P1's order")
	if g.awaiting_choice == null: return {}
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE)
	var view := _check_routing(duel, 1, "Which applies first to the 2 damage from Grizzly Bears?")
	assert_eq(view.options, ["Shield: prevent up to 3", DOUBLED])
	assert_eq(String(view.source), "Grizzly Bears")
	assert_eq(g.players[1].life, 20, "nothing has landed")
	assert_ok(duel.act(1, {"op": "choice", "picks": [_line(view, part)]}))
	assert_null(g.awaiting_choice)
	_pass_until(duel, Mtg.Step.MAIN2)
	return {"life": g.players[1].life, "pool": g.players[1].damage_prevention,
		"log": g.log_lines.duplicate(), "rng": g.rng.state,
		"unanswered": g.unanswered_choices.size()}


func test_the_order_is_asked_of_the_damaged_guest() -> void:
	var own := _order_played("Furnace")
	if own.is_empty(): return
	assert_eq(own.life, 19, "P1's own answer: doubled, then three prevented")
	assert_eq(own.pool, 0)
	assert_eq(own.unanswered, 0)
	var again := _order_played("Furnace")
	assert_eq(again.log, own.log, "the same ops replay the same duel")
	assert_eq(again.rng, own.rng)
	var kept := _order_played("Shield")
	assert_eq(kept.life, 20)
	assert_eq(kept.pool, 1)


# ------------------------------------------- R4: Pay for blocker --

func test_pay_for_blocker_is_asked_of_the_blocking_guest() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var hipparion := put_battlefield(1, "Hipparion")
	put_battlefield(1, "Plains")
	var duel := referee()
	_to_blocks(duel, giant)
	assert_ok(duel.act(1, {"op": "block", "pairs": [[duel._handle(1, hipparion), duel._handle(1, giant)]]}))
	assert_not_null(g.awaiting_choice, "the declaration waits for the payment")
	if g.awaiting_choice == null: return
	var view := _check_routing(duel, 1,
		"Hipparion can't block Hill Giant unless you pay {1}. Pay for blocker?")
	assert_eq(view.options, ["Yes", "No"])
	assert_true(g.awaiting_blockers, "nothing of the declaration has happened")
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))
	assert_null(g.awaiting_choice)
	assert_false(g.awaiting_blockers)
	assert_true(g.combat.blocks.has(hipparion.id), "paid: it blocks")
