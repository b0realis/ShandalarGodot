extends GameTest
## GitHub issue #32, point 8 (the owner's pick A, 2026-12-28): "Brass Man
## seems not to allow user selection of which mana for its upkeep untap
## ability … Bad for a dual colour build." A question whose Yes pays mana
## that could come from more than one place offers a third answer, "Yes,
## choose the mana" (PlayerChoice.by_hand / YES_BY_HAND): that one payment is
## then tapped by the seat, as a card marked "Choose the mana for its
## payments" always is. Yes and No are what they were. Seat 0 is the person.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()
	super.before_each()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid := 0) -> HumanAgent:
	var human := HumanAgent.new()
	g.set_agent(pid, human)
	g.interactive_choices = true
	return human


func _land(card_name: String, pid := 0) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _tapped(pid := 0) -> Array:
	var out: Array = []
	for inst in g.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			out.append(inst.data.card_name)
	out.sort()
	return out


func _until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and not g.game_over and guard < 30:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


## [param men] tapped Brass Men and [param lands] at seat 0's next upkeep, a
## person asked about the first.
func _brass_men(lands: Array, men := 1) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for i in men:
		out.append(put_battlefield(0, "Brass Man"))
	for card_name in lands:
		put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	for man in out:
		g.tap_permanent(man)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	_human()
	_until_held()
	return out


# ----------------------------------------------------------- Brass Man --

func test_brass_man_offers_the_choice_and_taps_the_land_named() -> void:
	var man := _brass_men(["Plains", "Island"])[0]
	var asked: PlayerChoice = g.awaiting_choice
	assert_true(asked.by_hand)
	assert_eq(DuelScreen.choice_options(asked),
		["Pay Upkeep costs.", "Don't pay Upkeep.", "Pay, and choose the mana."])
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	var which: PlayerChoice = g.awaiting_choice
	assert_eq(which.kind, PlayerChoice.Kind.CARD, "which land")
	assert_eq(which.candidates.size(), 2)
	assert_ok(g.answer_choice(_land("Island").id))
	assert_null(g.awaiting_choice)
	assert_eq(_tapped(), ["Island"], "the land named, not the first played")
	assert_false(man.tapped)


func test_yes_and_no_are_what_they_were() -> void:
	var man := _brass_men(["Plains", "Island"])[0]
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice, "nothing more is asked")
	assert_eq(_tapped(), ["Plains"], "the plan's land")
	assert_false(man.tapped)
	before_each()
	man = _brass_men(["Plains", "Island"])[0]
	assert_ok(g.answer_choice(false))
	assert_eq(_tapped(), [])
	assert_true(man.tapped)


func test_no_third_answer_where_there_is_nothing_to_choose() -> void:
	for lands in [["Island"], ["Island", "Island", "Island"]]:
		before_each()
		_brass_men(lands)
		assert_not_null(g.awaiting_choice)
		assert_false(g.awaiting_choice.by_hand, str(lands))
		assert_eq(DuelScreen.choice_options(g.awaiting_choice).size(), 2, str(lands))


func test_one_land_of_two_colors_is_a_choice_only_where_it_matters() -> void:
	_brass_men(["Tundra"])
	assert_false(g.awaiting_choice.by_hand, "{1} from one land: nothing to choose")


func test_a_seat_that_chooses_anyway_is_not_offered_it_twice() -> void:
	var man := put_battlefield(0, "Brass Man")
	for card_name in ["Plains", "Island"]: put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(man)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	_human().set_mana_marks({man.id: true})
	_until_held()
	assert_false(g.awaiting_choice.by_hand, "marked: Yes already asks")
	assert_ok(g.answer_choice(true))
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)


func test_it_holds_for_that_one_payment() -> void:
	_brass_men(["Plains", "Island", "Swamp"], 2)
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	assert_ok(g.answer_choice(_land("Swamp").id))
	_until_held()
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.YES_NO, "the second man's own question")
	assert_true(g.awaiting_choice.by_hand)
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice, "Yes alone pays by the plan again")
	assert_eq(_tapped().size(), 2)
	assert_true(_tapped().has("Swamp"))


func test_the_rest_may_be_left_to_the_game() -> void:
	var vault := put_battlefield(0, "Mana Vault")
	for card_name in ["Island", "Swamp", "Mountain", "Forest", "Plains"]: put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	_human()
	_until_held()
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	assert_ok(g.answer_choice(_land("Plains").id))
	assert_eq(g.awaiting_choice.decline_label, PlayerCommand.TAP_THE_REST)
	assert_ok(g.answer_choice(""))
	assert_null(g.awaiting_choice)
	assert_eq(_tapped().size(), 4)
	assert_true(_tapped().has("Plains"))
	assert_false(vault.tapped)


func test_a_computer_seat_is_never_offered_it() -> void:
	var man := put_battlefield(0, "Brass Man")
	for card_name in ["Plains", "Island"]: put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(man)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	g.interactive_choices = true
	resolve_stack()
	for choice: PlayerChoice in g.choice_log:
		assert_false(choice.by_hand)
	assert_eq(_tapped().size(), 1, "it pays as it did")


# ------------------------------------------------------ the other askers --

func test_an_echo_offers_it() -> void:
	for card_name in ["Mountain", "Mountain", "Mountain", "Island", "Swamp"]: put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	var goblin := put_battlefield(0, "Goblin Patrol")   # echo {R}
	var war := put_battlefield(0, "Goblin War Buggy")    # echo {1}{R}
	g.recalculate()
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.stack.size(), 2, "both owe their echo")
	_human()
	_until_held()
	var seen := {}
	while g.awaiting_choice != null:
		seen[g.awaiting_choice.source] = g.awaiting_choice.by_hand
		assert_ok(g.answer_choice(true))
		_until_held()
	assert_false(bool(seen.get(goblin.data.card_name, true)), "{R} from three alike Mountains")
	assert_true(bool(seen.get(war.data.card_name, false)), "{1}{R} could take the Island or the Swamp")


func test_a_cumulative_upkeep_offers_it() -> void:
	put_battlefield(0, "Mystic Remora")
	for card_name in ["Island", "Swamp"]: put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	_human()
	_until_held()
	assert_true(g.awaiting_choice.by_hand)
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	assert_ok(g.answer_choice(_land("Swamp").id))
	assert_eq(_tapped(), ["Swamp"])


# -------------------------------------------------------------- the taxes --

func _brainwash(host: CardInstance, pid: int) -> void:
	var aura := _make_instance(pid, "Brainwash")
	g._put_on_battlefield(aura, pid, host)
	g.recalculate()


func test_pay_for_attacker_offers_it_for_that_attacker_alone() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var hero := put_battlefield(0, "Benalish Hero")
	for host in [bears, hero]: _brainwash(host, 1)
	for card_name in ["Forest", "Forest", "Island", "Island", "Swamp", "Swamp", "Plains"]: put_battlefield(0, card_name)
	_human()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id, hero.id]))
	assert_true(g.awaiting_choice.by_hand)
	assert_eq(DuelScreen.choice_options(g.awaiting_choice), ["Yes", "No", "Yes, choose the mana"])
	assert_ok(g.answer_choice(PlayerChoice.YES_BY_HAND))
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.YES_NO, "the hero's own question")
	assert_ok(g.answer_choice(true))
	var picked: Array = []
	while g.awaiting_choice != null:
		assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)
		var land := _land("Plains") if picked.is_empty() else (g.awaiting_choice.candidates[0] as CardInstance)
		picked.append(land.data.card_name)
		assert_ok(g.answer_choice(land.id))
	assert_between(picked.size(), 1, 3, "three taps at most: the bears' {3} alone, not the hero's")
	assert_eq(_tapped().size(), 6, "both taxes are paid")
	assert_true(_tapped().has("Plains"))
	assert_true(bears.tapped and hero.tapped, "both attack")


func test_pay_for_attacker_yes_and_no_are_what_they_were() -> void:
	for answer in [true, false]:
		before_each()
		var bears := put_battlefield(0, "Grizzly Bears")
		_brainwash(bears, 1)
		for card_name in ["Forest", "Island", "Swamp", "Plains"]: put_battlefield(0, card_name)
		_human()
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(0, [bears.id]))
		assert_ok(g.answer_choice(answer))
		assert_null(g.awaiting_choice)
		assert_eq(_tapped().size(), 3 if answer else 0)
		assert_eq(bears.tapped, answer)


# ------------------------------------------------------------- LAN table --

func test_a_network_seat_gets_the_third_line_and_is_answered_by_it() -> void:
	var man := _brass_men(["Plains", "Island"])[0]
	assert_not_null(g.awaiting_choice)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(1, HumanAgent.new())
	duel.view(1)
	assert_eq(duel.view(0).choice.options, ["Yes", "No", "Yes, choose the mana"],
		"the third LAST: an older guest's first two lines mean what they meant")
	assert_eq(duel.view(1).choice, {}, "the other seat is shown nothing")
	assert_ok(duel.act(0, {"op": "choice", "picks": [2]}))
	var lines: Array = duel.view(0).choice.options
	var at := -1
	for i in lines.size():
		if String(lines[i]).contains("Island"): at = i
	assert_ok(duel.act(0, {"op": "choice", "picks": [at]}))
	assert_eq(_tapped(), ["Island"])
	assert_false(man.tapped)
