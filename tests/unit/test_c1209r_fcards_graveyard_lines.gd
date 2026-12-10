extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 d) — A GRAVEYARD CARD IS ITS OWN
## LINE. A question that picks among cards in graveyards (Necromancy's
## "target creature card from a graveyard", a trigger held for a person)
## listed every card outside the battlefield and the hand once per NAME and
## answered with the name, so a Grizzly Bears in each graveyard was one line
## and the answer took whichever came first. A graveyard is public: each card
## is its own line, answered by the card itself, and same-named cards are told
## apart by the pile they lie in and, within one pile, as the hand's copies
## are ("copy 1 of 2") — at a local table (DuelScreen.choice_card_lines) and
## at an SGManalink table (SgDuelActions' choice lines) alike. A library's
## hidden cards stay one line per name.


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)
	CardRegistry.ensure_loaded()
	super()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)


func _bury(pid: int, card_name: String) -> CardInstance:
	var card := give_hand(pid, card_name)
	g.card_to_graveyard_from_anywhere(card)
	assert_eq(card.zone, Mtg.Zone.GRAVEYARD)
	return card


## Necromancy cast by seat 0: its target question held for the person.
func _necromancy() -> PlayerChoice:
	var necro := give_hand(0, "Necromancy")
	add_mana(0, Mtg.ManaColor.B)
	add_mana(0, Mtg.ManaColor.C, 2)
	g.priority_player = 0
	assert_ok(g.cast_spell(0, necro, []))
	for _i in 10:
		if g.awaiting_choice != null: break
		assert_ok(g.pass_priority(g.priority_player))
	assert_not_null(g.awaiting_choice, "the target question is held for the person")
	return g.awaiting_choice


func _labels(lines: Array) -> Array:
	var out: Array = []
	for line in lines: out.append(String(line["label"]))
	return out


func test_each_graveyard_card_is_its_own_line_answered_by_the_card() -> void:
	var mine := _bury(0, "Grizzly Bears")
	var theirs := _bury(1, "Grizzly Bears")
	var choice := _necromancy()
	assert_eq(choice.kind, PlayerChoice.Kind.CARD)
	var lines := DuelScreen.choice_card_lines(choice)
	assert_eq(lines.size(), 2, "one line per card, not per name")
	var answers: Array = []
	for line in lines: answers.append(line["answer"])
	assert_true(answers.has(mine.id) and answers.has(theirs.id), "answered by the card itself")
	var labels := _labels(lines)
	assert_true(labels.has("Grizzly Bears (your graveyard)"), str(labels))
	assert_true(labels.has("Grizzly Bears (opponent's graveyard)"), str(labels))


func test_the_opponents_namesake_is_the_one_raised() -> void:
	var mine := _bury(0, "Grizzly Bears")
	var theirs := _bury(1, "Grizzly Bears")
	var choice := _necromancy()
	var lines := DuelScreen.choice_card_lines(choice)
	var answer: Variant = null
	for line in lines:
		if String(line["label"]).contains("opponent's"): answer = line["answer"]
	assert_eq(answer, theirs.id)
	assert_ok(g.answer_choice(answer))
	resolve_stack()
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD, "the card on the line picked")
	assert_eq(theirs.controller_id, 0)
	assert_eq(mine.zone, Mtg.Zone.GRAVEYARD, "not the first of its name")


func test_two_copies_in_one_graveyard_are_numbered_as_the_hands_are() -> void:
	_bury(0, "Grizzly Bears")
	_bury(0, "Grizzly Bears")
	_bury(0, "Hill Giant")
	var lines := DuelScreen.choice_card_lines(_necromancy())
	var labels := _labels(lines)
	assert_eq(lines.size(), 3)
	assert_true(labels.has("Grizzly Bears (your graveyard, copy 1 of 2)"), str(labels))
	assert_true(labels.has("Grizzly Bears (your graveyard, copy 2 of 2)"), str(labels))
	assert_true(labels.has("Hill Giant"), "a card with no namesake keeps its plain name")


func test_the_network_seat_sees_and_answers_the_same_lines() -> void:
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	var mine := _bury(0, "Grizzly Bears")
	var theirs := _bury(1, "Grizzly Bears")
	_necromancy()
	assert_true(SgViewProtocol.game(referee.view(0)), "the seat's view passes the wire check")
	var view: Dictionary = referee.actions.choice_view(0)
	var options: Array = view.get("options", [])
	assert_eq(options.size(), 2, "one line per card: " + str(options))
	var at := options.find("Grizzly Bears (opponent's graveyard)")
	assert_ne(at, -1, str(options))
	assert_true(options.has("Grizzly Bears (your graveyard)"), str(options))
	assert_eq(view["cards"], ["", ""], "a graveyard card gets no board handle")
	assert_ok(referee.act(0, {"op": "choice", "picks": [at]}))
	resolve_stack()
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(mine.zone, Mtg.Zone.GRAVEYARD)


func test_a_library_search_still_lists_a_name_once() -> void:
	var choice := PlayerChoice.new(PlayerChoice.Kind.CARD, 0, "Search for a card.")
	for _i in 2:
		var card := _make_instance(0, "Grizzly Bears")
		card.zone = Mtg.Zone.LIBRARY
		choice.candidates.append(card)
	var lines := DuelScreen.choice_card_lines(choice)
	assert_eq(lines.size(), 1, "hidden cards: one line per name")
	assert_eq(lines[0]["answer"], "Grizzly Bears")
