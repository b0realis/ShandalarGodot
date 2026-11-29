extends GameTest
## THE NEW HELD QUESTIONS AT A NETWORK TABLE (SGManalink, protocol 32
## unchanged). The referee ([SgPracticeMatch]) is the one engine of a LAN
## duel; each seat sends ops and is sent its own view. These pin that
##  * the OPPONENT's mode of "An opponent chooses one —" (Misfortune) is
##    put to the other seat and answered with the existing "choice" op,
##  * Fatal Lore's targets follow as the caster's questions,
##  * "Which regeneration shield?" holds the combat damage step for the
##    creature's controller,
## each as an existing question kind (OPTION, CARD), with nothing shown to
## the seat that is not asked, and that the same ops replay the same duel.

const B := Mtg.ManaColor.B
const C := Mtg.ManaColor.C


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


func _pass_both(duel: SgPracticeMatch) -> void:
	for n in 2:
		if g.awaiting_choice == null and not g.game_over:
			assert_ok(duel.act(g.priority_player, {"op": "pass"}))


## The ops of one Misfortune, the other seat choosing [param mode]; what
## both seats end up seeing.
func _misfortune_played(mode: int) -> Dictionary:
	before_each()
	var duel := referee()
	var mine := put_battlefield(0, "Grizzly Bears")
	var theirs := put_battlefield(1, "Hill Giant")
	var spell := give_hand(0, "Misfortune")
	add_mana(0, B); add_mana(0, Mtg.ManaColor.R); add_mana(0, Mtg.ManaColor.G); add_mana(0, C)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, spell)}))
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the cast waits for the other seat")
	if asked == null: return {}
	var caster_view := duel.view(0)
	var chooser_view := duel.view(1)
	assert_eq(caster_view.mode, "choice")
	assert_eq(int(caster_view.actor), 1, "both seats are told who decides")
	assert_eq(int(chooser_view.actor), 1)
	assert_eq(caster_view.choice, {}, "the caster is shown no question")
	assert_eq((chooser_view.choice.options as Array).size(), 2, "the other seat's two modes")
	assert_false(bool(chooser_view.choice.cancel), "it must be answered")
	assert_eq(String(chooser_view.choice.source), "Misfortune")
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_refused(duel.act(0, {"op": "choice", "picks": [0]}))
	assert_refused(duel.act(0, {"op": "pass"}))
	assert_refused(duel.act(1, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(1, {"op": "choice", "picks": [2]}))
	assert_ok(duel.act(1, {"op": "choice", "picks": [mode]}))
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.STACK)
	var on_stack := duel.view(1)
	assert_eq((on_stack.stack as Array).size(), 1)
	assert_eq(String(on_stack.stack[0].name), "Misfortune")
	assert_true(String(duel.view(0).stack[0].details).contains("chose: "), "the caster's seat reads the mode chosen")
	assert_true(String(on_stack.stack[0].details).contains("chose: "), "and the chooser's")
	_pass_both(duel)
	assert_null(g.awaiting_choice, "no second question on resolution")
	assert_true(g.stack.is_empty())
	var end0 := duel.view(0)
	var end1 := duel.view(1)
	return {"life": [g.players[0].life, g.players[1].life],
		"mine": mine.counters.duplicate(), "theirs": theirs.counters.duplicate(),
		"seen0": [end0.players[0].life, end0.players[1].life],
		"seen1": [end1.players[0].life, end1.players[1].life],
		"log": g.log_lines.duplicate(), "rng": g.rng.state}


func test_the_other_seat_answers_misfortunes_mode() -> void:
	var hurt := _misfortune_played(1)
	if hurt.is_empty(): return
	assert_eq(hurt.life, [20, 16], "the mode the other seat chose")
	assert_eq(int(hurt.theirs.get("-1/-1", 0)), 1)
	assert_true(hurt.mine.is_empty())
	assert_eq(hurt.seen0, hurt.life, "both views end on the referee's state")
	assert_eq(hurt.seen1, hurt.life)
	var again := _misfortune_played(1)
	assert_eq(again.log, hurt.log, "the same ops replay the same duel")
	assert_eq(again.rng, hurt.rng)
	var kind := _misfortune_played(0)
	assert_eq(kind.life, [24, 20])
	assert_eq(int(kind.mine.get("+1/+1", 0)), 1)


func test_fatal_lores_mode_then_the_casters_targets() -> void:
	var duel := referee()
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	var spell := give_hand(0, "Fatal Lore")
	add_mana(0, B, 4)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, spell)}))
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_ok(duel.act(1, {"op": "choice", "picks": [1]}))
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 0}, "now the caster's targets")
	assert_eq(duel.actions.choice_view(1), {}, "never the other seat")
	var view: Dictionary = duel.view(0).choice
	assert_eq((view.options as Array).size(), 3, "two creatures and the decline line")
	assert_eq(String(view.source), "Fatal Lore")
	assert_eq(String(view.prompt), "Fatal Lore: Select target creature that player controls (1 of up to 2, optional).")
	var local: Array = DuelScreen.choice_options(g.awaiting_choice)
	assert_eq(local.size(), 3, "the local overlay lists the same three lines")
	var giant_line := _line(view, "Hill Giant")
	assert_ne(giant_line, -1)
	assert_eq(String(view.cards[giant_line]), duel._handle(0, giant), "the line names the board card")
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_ok(duel.act(0, {"op": "choice", "picks": [giant_line]}))
	view = duel.view(0).choice
	assert_eq((view.options as Array).size(), 2, "the other creature and the decline line")
	assert_ok(duel.act(0, {"op": "choice", "picks": [(view.options as Array).size() - 1]}))
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.STACK)
	for seat in 2:
		var seen: Dictionary = duel.view(seat)
		assert_eq((seen.stack[0].targets as Array).size(), 1, "seat %d sees the target" % seat)
		assert_true(String(seen.stack[0].targets[0]).contains("Hill Giant"))
	_pass_both(duel)
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1}, "how many cards to draw")
	var hand := g.players[1].hand.size()
	assert_ok(duel.act(1, {"op": "choice", "picks": [3]}))
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].hand.size(), hand + 3)
	assert_eq(int(duel.view(0).players[1].hand_count), hand + 3)


func test_fatal_lores_cast_is_withdrawn_with_the_cancel_op() -> void:
	var duel := referee()
	put_battlefield(1, "Grizzly Bears")
	var spell := give_hand(0, "Fatal Lore")
	add_mana(0, B, 4)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, spell)}))
	assert_ok(duel.act(1, {"op": "choice", "picks": [1]}))
	assert_ok(duel.act(0, {"op": "cancel"}))
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_eq(g.players[0].mana_pool.total(), 4)
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0})


func test_the_shield_question_holds_the_damage_step_for_its_seat() -> void:
	var duel := referee()
	var golem := put_battlefield(0, "Matopi Golem")
	add_mana(0, C, 1)
	assert_ok(g.activate_ability(0, golem, 0, []))
	resolve_stack()
	var ward := give_hand(0, "Death Ward")
	add_mana(0, Mtg.ManaColor.W)
	assert_ok(g.cast_spell(0, ward, [TargetRef.card(golem)]))
	resolve_stack()
	assert_eq(golem.regeneration_shields, 2)
	var brute := put_synthetic(1, CardData.new("Test Brute", "{4}", Mtg.CardType.CREATURE).pt(5, 5))
	duel.view(0)
	duel.view(1)
	var guard := 0
	while not g.awaiting_attackers and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(0, {"op": "attack", "cards": [duel._handle(0, golem)]}))
	guard = 0
	while not g.awaiting_blockers and guard < 10:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(1, {"op": "block", "pairs": [[duel._handle(1, brute), duel._handle(1, golem)]]}))
	guard = 0
	while g.awaiting_choice == null and guard < 10 and g.current_step() != Mtg.Step.COMBAT_END:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 0})
	var waiting: Dictionary = duel.view(1)
	assert_eq(waiting.mode, "choice")
	assert_eq(int(waiting.actor), 0)
	assert_eq(waiting.choice, {}, "the other seat only waits")
	var view: Dictionary = duel.view(0).choice
	assert_eq(String(view.prompt), "Which regeneration shield?")
	assert_eq(String(view.source), "Matopi Golem")
	assert_eq((view.options as Array).size(), 2)
	assert_eq(DuelScreen.choice_options(g.awaiting_choice), Array(g.awaiting_choice.options), "the local overlay lists the same lines")
	assert_false(bool(view.cancel))
	assert_refused(duel.act(0, {"op": "cancel"}), "must be answered")
	assert_refused(duel.act(1, {"op": "pass"}))
	assert_eq(golem.damage, 0)
	assert_ok(duel.act(0, {"op": "choice", "picks": [_line(view, "-1/-1")]}))
	assert_null(g.awaiting_choice)
	_pass_both(duel)
	assert_eq(int(golem.counters.get("-1/-1", 0)), 1)
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(brute.damage, 3)
	assert_eq(duel.decision_state().mode, "priority")
