extends GameTest
## THE MODERN LEGEND RULE AT A NETWORK TABLE (SGManalink, protocol 32
## unchanged). The switch is a rules fork like the others, so the table
## agrees on it the way it agrees on them: one key more in the table rules'
## `forks` dictionary, the same shape on the wire ([SgTableRules]); every
## seat's view carries it ([SgDuelPresentation.RULES]). The referee
## ([SgPracticeMatch]) holds "Keep which ...?" for the legends' controller
## as an existing CARD question, answered with the existing "choice" op;
## the other seat is shown nothing but who decides.

const ACADEMY := "Tolarian Academy"
const FORK := "modern_legend_rule"


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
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
	return duel


func _line(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


# ========================================================= the table rules ==

func test_the_table_carries_the_switch_off_by_default() -> void:
	var standard := SgTableRules.standard()
	assert_true(standard.forks.has(FORK))
	assert_false(standard.forks[FORK], "the standard table plays the 1997 legend rule")
	assert_true(SgDuelPresentation.RULES.has(FORK), "every seat's view carries it")
	var custom := SgTableRules.standard()
	custom.forks[FORK] = true
	assert_true(SgTableRules.valid(custom), "the same shape: a dictionary of yes/no forks")
	assert_eq(SgTableRules.brief(custom), "Custom  ·  20 life")
	assert_string_contains(SgTableRules.summary(custom), "Modern legend rule (choose which to keep): on")
	var game := MtgGame.new()
	SgTableRules.apply(game, custom)
	assert_true(game.rules.get_fork(FORK), "the referee's game plays it")
	var hosted := SgPracticeMatch.new(7, [{}, {}], ["A", "B"], custom)
	assert_true(hosted.game.rules.get_fork(FORK), "a hosted table plays it")
	var wrong := SgTableRules.standard()
	wrong.forks[FORK] = "yes"
	assert_false(SgTableRules.valid(wrong), "a yes/no and nothing else")


func test_a_remembered_older_table_keeps_its_preset() -> void:
	for preset in ["modern", "modern_mana_burn", "fifth"]:
		var options := RulesOptions.new()
		options.set_preset(preset)
		var older := SgTableRules.from_options(30, options)
		older.forks.erase(FORK)
		assert_false(SgTableRules.valid(older), "an older build's table is not this build's shape")
		var upgraded: Dictionary = SgTableRules.upgraded(older)
		assert_true(SgTableRules.valid(upgraded), preset)
		assert_false(upgraded.forks[FORK], preset)
		assert_eq(SgTableRules.preset_label(upgraded), RulesOptions.preset_label(preset))


# ================================================ the question at the table ==

func _second_academy(pick_tapped: bool) -> Dictionary:
	before_each()
	g.rules.set_fork(FORK, true)
	var duel := referee()
	var first := put_battlefield(0, ACADEMY)
	first.tapped = true
	var second := give_hand(0, ACADEMY)
	duel.view(1)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, second)}))
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 0})
	var waiting: Dictionary = duel.view(1)
	assert_eq(waiting.mode, "choice")
	assert_eq(int(waiting.actor), 0, "both seats are told who decides")
	assert_eq(waiting.choice, {}, "the other seat only waits")
	var view: Dictionary = duel.view(0).choice
	assert_eq(String(view.prompt), "Keep which Tolarian Academy?")
	assert_eq(String(view.source), ACADEMY)
	assert_eq((view.options as Array).size(), 2, "the two Academies, no way out")
	assert_false(bool(view.cancel))
	var tapped_line := _line(view, "(tapped)")
	var untapped_line := _line(view, "(untapped)")
	assert_ne(tapped_line, -1, "the lines say which one is tapped: %s" % [view.options])
	assert_ne(untapped_line, -1)
	assert_eq(String(view.cards[tapped_line]), duel._handle(0, first), "the line names the board card")
	assert_eq(String(view.cards[untapped_line]), duel._handle(0, second))
	assert_eq(DuelScreen.choice_options(g.awaiting_choice).size(), 2, "the local overlay lists the same two")
	assert_refused(duel.act(1, {"op": "choice", "picks": [0]}))
	assert_refused(duel.act(0, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(1, {"op": "pass"}))
	assert_refused(duel.act(0, {"op": "choice", "picks": [2]}))
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD, "nothing has gone yet")
	assert_ok(duel.act(0, {"op": "choice", "picks": [tapped_line if pick_tapped else untapped_line]}))
	assert_null(g.awaiting_choice)
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0})
	return {"first": first.zone, "second": second.zone, "log": g.log_lines.duplicate(),
		"rng": g.rng.state}


func test_the_legends_controller_chooses_at_the_table() -> void:
	var kept_tapped := _second_academy(true)
	assert_eq(kept_tapped.first, Mtg.Zone.BATTLEFIELD, "the one the seat chose")
	assert_eq(kept_tapped.second, Mtg.Zone.GRAVEYARD)
	var kept_new := _second_academy(false)
	assert_eq(kept_new.first, Mtg.Zone.GRAVEYARD)
	assert_eq(kept_new.second, Mtg.Zone.BATTLEFIELD)


func test_the_same_ops_replay_the_same_duel() -> void:
	var one := _second_academy(true)
	var two := _second_academy(true)
	assert_eq(one.log, two.log)
	assert_eq(one.rng, two.rng)


func test_off_the_table_asks_nothing() -> void:
	var duel := referee()
	var first := put_battlefield(0, ACADEMY)
	var second := give_hand(0, ACADEMY)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, second)}))
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0})
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD, "the 1997 rule: the newest is buried")
