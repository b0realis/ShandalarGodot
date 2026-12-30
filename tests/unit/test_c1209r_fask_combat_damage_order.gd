extends GameTest
## THE DAMAGE-ORDER QUESTION DURING COMBAT DAMAGE (campaign 2026-12-09 r,
## fask R1; the ROADMAP row "The damage-order question during combat
## damage", lifted).
##
## Under the modern answer of `RulesOptions.damage_effects_fixed_order` the
## affected player, or the affected creature's controller, chooses which
## damage effect applies first (CR 616.1). A spell's damage held a person on
## that question; combat damage took the fixed order for them and ledgered
## it ("(decided for P1) ..."). Now both combat damage steps HOLD a
## person's seat on it as the draw step and the regeneration shield do:
## nothing of the step has happened while it is open, each victim's
## question is held one after another, and the damage lands once with every
## answer in hand. So does the 1997 prevention step as it closes on a Custom
## table (the 1997 preset with the order fork on its modern answer).
## Computer seats answer as before; under the 1997 answer nobody is asked.

const DOUBLED := "Furnace of Rath: the damage is doubled"


## A computer seat that records every ordering question and answers with
## the line containing [member want] (the hint when none does).
class Orderer extends DecisionAgent:
	var want := ""
	var prompts: Array[String] = []
	func answer_option(_game: MtgGame, _pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		if not prompt.begins_with("Which applies first"):
			return hint
		prompts.append(prompt)
		for i in options.size():
			if want != "" and options[i].contains(want):
				return i
		return hint


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()
	super.before_each()
	g.rules.set_preset("modern_mana_burn")
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid: int) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


static func _striker(power: int) -> CardData:
	return CardData.new("Test Striker", "{2}", Mtg.CardType.CREATURE) \
		.pt(power, power).with_keywords([Mtg.Keyword.FIRST_STRIKE])


## P0 attacks with [param attackers]; P1 blocks with [param blocks]; both
## pass until a question is held or the combat is over.
func _fight(attackers: Array, blocks: Dictionary = {}) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, blocks))
	_pass_on()


func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 40 \
			and not g.awaiting_damage_assignment \
			and g.current_step() != Mtg.Step.COMBAT_END:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _line(question: PlayerChoice, part: String) -> int:
	for i in question.options.size():
		if String(question.options[i]).contains(part):
			return i
	return -1


func _decided_for_lines() -> int:
	var n := 0
	for line in g.log_lines:
		if String(line).contains("(decided for"):
			n += 1
	return n


## P1 holds a 3-point prevention pool; P0 has a Furnace of Rath and
## attacks with Grizzly Bears, unblocked.
func _bears_into_a_pool() -> void:
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[1].damage_prevention = 3
	_human(1)
	_fight([bears.id])


# ===================================================== the player branch ==

func test_the_damaged_seat_is_held_in_the_combat_damage_step() -> void:
	_bears_into_a_pool()
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the combat damage step waits for the order")
	if question == null: return
	assert_eq(question.kind, PlayerChoice.Kind.OPTION)
	assert_eq(question.pid, 1, "put to the player the damage would hit")
	assert_eq(question.prompt, "Which applies first to the 2 damage from Grizzly Bears?")
	assert_eq(Array(question.options), ["Shield: prevent up to 3", DOUBLED])
	assert_eq(int(question.hint), 0, "the hint is the fixed order")
	assert_eq(question.source, "Grizzly Bears", "the question wears the damage's source")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE)
	assert_eq(g.players[1].life, 20, "nothing of the step has happened")
	assert_eq(g.players[1].damage_prevention, 3)
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(_line(question, "Furnace")))
	assert_null(g.awaiting_choice, "one question, answered")
	assert_eq(g.players[1].life, 19, "doubled to 4, three prevented: 1")
	assert_eq(g.players[1].damage_prevention, 0)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")
	assert_eq(_decided_for_lines(), 0)


func test_the_fixed_order_is_the_player_s_to_keep() -> void:
	_bears_into_a_pool()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(0))
	assert_eq(g.players[1].life, 20, "both points prevented first")
	assert_eq(g.players[1].damage_prevention, 1)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 20, "the damage was dealt exactly once")


# =================================================== the creature branch ==

func test_the_blocker_s_controller_is_held() -> void:
	put_battlefield(0, "Furnace of Rath")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(1, "Craw Wurm")
	wurm.prevention = 2
	_human(1)
	_fight([giant.id], {wurm.id: giant.id})
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question)
	if question == null: return
	assert_eq(question.pid, 1)
	assert_eq(question.prompt, "Which applies first to the 3 damage from Hill Giant to Craw Wurm?")
	assert_eq(Array(question.options), ["Shield: prevent up to 2", DOUBLED])
	assert_eq(wurm.damage, 0)
	assert_eq(giant.damage, 0, "the Wurm has not struck either")
	assert_ok(g.answer_choice(_line(question, "Shield")))
	assert_null(g.awaiting_choice)
	assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(wurm.damage, 2, "two prevented, the 1 left doubled")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "the Wurm's 12 landed with it")


func test_the_first_strike_step_is_held_too() -> void:
	put_battlefield(0, "Furnace of Rath")
	var striker := put_synthetic(0, _striker(2))
	g.players[1].damage_prevention = 3
	_human(1)
	_fight([striker.id])
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.FIRST_STRIKE_DAMAGE)
	assert_eq(g.awaiting_choice.prompt, "Which applies first to the 2 damage from Test Striker?")
	assert_ok(g.answer_choice(_line(g.awaiting_choice, "Furnace")))
	assert_eq(g.players[1].life, 19)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 19, "a first striker deals no regular damage")


func test_two_victims_are_asked_one_after_the_other() -> void:
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(1, "Craw Wurm")
	wurm.prevention = 2
	g.players[1].damage_prevention = 3
	_human(1)
	_fight([bears.id, giant.id], {wurm.id: giant.id})
	var seen: Array = []
	var guard := 0
	while g.awaiting_choice != null and guard < 6:
		guard += 1
		var question: PlayerChoice = g.awaiting_choice
		seen.append(question.prompt)
		assert_eq(g.players[1].life, 20, "nothing has landed while a question is open")
		assert_eq(wurm.damage, 0)
		assert_ok(g.answer_choice(_line(question, "Furnace")))
	assert_eq(seen.size(), 2, "one question per victim: %s" % [seen])
	assert_true(seen.has("Which applies first to the 2 damage from Grizzly Bears?"))
	assert_true(seen.has("Which applies first to the 3 damage from Hill Giant to Craw Wurm?"))
	assert_eq(g.players[1].life, 19, "the Bears: 4, three prevented")
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD, "the Giant: 6, two prevented, 4 is lethal")
	assert_true(g.unanswered_choices.is_empty())


# ======================================================== where nobody is held ==

func test_a_computer_seat_answers_as_before() -> void:
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[1].damage_prevention = 3
	var seat := Orderer.new()
	seat.want = "Furnace"
	g.agents[1] = seat
	g.interactive_choices = true
	_fight([bears.id])
	assert_null(g.awaiting_choice, "a computer seat is never held")
	assert_eq(seat.prompts.size(), 1, "asked once, by the step itself")
	assert_eq(g.players[1].life, 19)


func test_the_1997_answer_asks_nobody() -> void:
	g.rules.damage_effects_fixed_order = true
	_bears_into_a_pool()
	assert_null(g.awaiting_choice, "the fixed order, no question")
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 20, "prevention first: both points")
	assert_eq(g.players[1].damage_prevention, 1)
	assert_eq(_decided_for_lines(), 0, "nor one decided for them")


# ============================================ the 1997 prevention step closing ==

func test_the_prevention_step_closing_on_a_custom_table_is_held() -> void:
	g.rules.set_preset("fifth")
	g.rules.damage_effects_fixed_order = false
	assert_true(g.rules.damage_prevention_window, "the 1997 preset has the step")
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[1].damage_prevention = 3
	_human(1)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {}))
	guard = 0
	while g.awaiting_choice == null and guard < 40 and g.current_step() != Mtg.Step.COMBAT_END:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the landing waits for the order")
	if question == null: return
	assert_eq(question.prompt, "Which applies first to the 2 damage from Grizzly Bears?")
	assert_eq(question.pid, 1)
	assert_false(g.damage_pending.is_empty(), "the packet still waits")
	assert_eq(g.players[1].life, 20)
	assert_ok(g.answer_choice(_line(question, "Furnace")))
	assert_null(g.awaiting_choice)
	assert_true(g.damage_pending.is_empty(), "it landed")
	assert_eq(g.players[1].life, 19)
	assert_true(g.unanswered_choices.is_empty())
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 19, "once")


# ============================================================ determinism ==

func _played(human: bool) -> Dictionary:
	before_each()
	put_battlefield(0, "Furnace of Rath")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[1].damage_prevention = 3
	if human:
		_human(1)
	else:
		var seat := Orderer.new()
		seat.want = "Furnace"
		g.agents[1] = seat
		g.interactive_choices = true
	_fight([bears.id])
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(_line(g.awaiting_choice, "Furnace")))
	advance_to_step(Mtg.Step.MAIN2)
	return {"life": [g.players[0].life, g.players[1].life],
		"pool": g.players[1].damage_prevention, "rng": g.rng.state,
		"turn": g.turn_number, "step": g.current_step()}


func test_the_held_step_ends_where_an_unheld_one_does() -> void:
	var held := _played(true)
	var unheld := _played(false)
	assert_eq(held, unheld, "the probe left no trace")
