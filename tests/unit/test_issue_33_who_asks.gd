extends GameTest
## GITHUB ISSUE #33 — WHICH CARD IS ASKING, AND WHAT. The draw step's
## questions wore the step's name (`Draw step`), so the window named no card
## and showed none, and Island Sanctuary's was the 1997 line of a click
## (`Select draw potential.`) over a Yes and a No. The question now carries
## the card whose replacement asks ([member PlayerChoice.asker]) beside the
## name its answer is matched by, and says what Yes does.


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-10", false)


func _human(pid := 0) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


func _advance_until_held(turn: int) -> PlayerChoice:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 400 \
			and not (g.turn_number == turn and g.current_step() == Mtg.Step.MAIN1):
		_advance_once()
		guard += 1
	assert_not_null(g.awaiting_choice, "a question holds the duel")
	return g.awaiting_choice


func test_island_sanctuary_says_who_asks_and_what_yes_does() -> void:
	var sanctuary := put_battlefield(0, "Island Sanctuary")
	_human()
	advance_to_next_turn()
	var asked := _advance_until_held(3)
	if asked == null: return
	assert_eq(asked.asker, sanctuary)
	assert_eq(asked.asker_name(), "Island Sanctuary")
	assert_eq(asked.source, MtgGame.DRAW_STEP_SOURCE, "the answer is matched by the step, as before")
	assert_true(asked.prompt.begins_with("Skip this draw?"), asked.prompt)
	assert_string_contains(asked.prompt, "flying or islandwalk")
	assert_null(g.asking_card(), "nobody is asking once the question is held")
	var hand := g.players[0].hand.size()
	assert_ok(g.answer_choice(true))
	assert_eq(g.players[0].hand.size(), hand, "Yes skips it")


func test_fasting_is_named_too() -> void:
	var fasting := put_battlefield(0, "Fasting")
	_human()
	advance_to_next_turn()
	var asked := _advance_until_held(3)
	if asked == null: return
	assert_eq(asked.asker, fasting)
	assert_eq(asked.prompt, "Skip your draw step to gain 2 life?")


## Each question of one draw names its own card, and the rule's own
## question — which replacement goes first (CR 616.1) — names none.
func test_the_order_question_is_the_rules_and_the_next_the_cards() -> void:
	CardPacks.set_enabled("pack-10", true)
	var sanctuary := put_battlefield(0, "Island Sanctuary")
	var abundance := put_battlefield(0, "Abundance")
	_human()
	advance_to_next_turn()
	var asked := _advance_until_held(3)
	if asked == null: return
	assert_eq(asked.prompt, "Which replacement applies to your draw first?")
	assert_null(asked.asker)
	assert_eq(asked.asker_name(), MtgGame.DRAW_STEP_SOURCE)
	assert_ok(g.answer_choice(asked.options.find("Island Sanctuary")))
	assert_eq(g.awaiting_choice.asker, sanctuary)
	assert_ok(g.answer_choice(false))
	assert_not_null(g.awaiting_choice, "declined: Abundance's turn")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.asker, abundance)


## A discard inside a draw spell's own resolution: the Chains ask, not the
## spell, and the window says so.
func test_chains_ask_for_themselves_inside_a_draw_spell() -> void:
	var chains := put_battlefield(1, "Chains of Mephistopheles")
	_human()
	give_hand(0, "Grizzly Bears")
	give_hand(0, "Hill Giant")
	var recall := give_hand(0, "Ancestral Recall")
	add_mana(0, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(0, recall, [TargetRef.player(0)]))
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 10:
		g.pass_priority(g.priority_player)
		guard += 1
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.DISCARD)
	assert_eq(g.awaiting_choice.source, "Ancestral Recall")
	assert_eq(g.awaiting_choice.asker, chains)


## A one-shot replacement asks for the card that set it up.
func test_aladdins_lamp_asks_for_itself() -> void:
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_human()
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.activate_ability(0, lamp, 0, [], 2))
	resolve_stack()
	assert_null(g.awaiting_choice)
	var recall := give_hand(0, "Ancestral Recall")
	add_mana(0, Mtg.ManaColor.U)
	assert_ok(g.cast_spell(0, recall, [TargetRef.player(0)]))
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 10:
		g.pass_priority(g.priority_player)
		guard += 1
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.asker, lamp)


## A resolving trigger's question is its own, as ever; Sylvan Library's
## says which card the 4 life keeps and where it goes otherwise.
func test_sylvan_library_says_what_no_does() -> void:
	put_battlefield(0, "Sylvan Library")
	_human()
	advance_to_next_turn()
	var asked := _advance_until_held(3)
	if asked == null: return
	assert_eq(asked.source, "Sylvan Library")
	assert_null(asked.asker)
	assert_eq(asked.asker_name(), "Sylvan Library")
	assert_ok(g.answer_choice(true))
	var pick := g.awaiting_choice
	assert_eq(pick.kind, PlayerChoice.Kind.CARD)
	var kept: CardInstance = pick.candidates[0]
	assert_ok(g.answer_choice(kept.id))
	assert_eq(g.awaiting_choice.prompt,
		"Pay 4 life to keep %s? If you don't, it goes on top of your library." % kept.data.card_name)


## Over the wire the question names the card, which the guest's screen finds
## on its own table.
func test_a_lan_seat_reads_the_cards_name() -> void:
	put_battlefield(0, "Island Sanctuary")
	_human()
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	advance_to_next_turn()
	if _advance_until_held(3) == null: return
	var view := referee.view(0)
	assert_true(SgViewProtocol.game(view))
	assert_eq(String(view.choice.source), "Island Sanctuary")
