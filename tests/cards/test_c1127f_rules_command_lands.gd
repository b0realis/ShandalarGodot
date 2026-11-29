extends GameTest
## WORD OF COMMAND: THE CONTROLLER CHOOSES THE LANDS (engine/player_command.gd,
## `_tap_lands` / `_choose_step`). "You control that player … the player can
## activate mana abilities only if they're from lands that player controls":
## which of those lands are tapped, and for what, is a decision of the
## controlled player and so the controller's. Seat 0 casts it at seat 1.


## Answers card questions with the next name of a list, option questions
## with the next word of another; everything else, and an empty list, the
## default. Keeps the questions it was put.
class Scripted extends DecisionAgent:
	var cards: Array[String] = []
	var words: Array[String] = []
	var asked: Array = []          # [pid, prompt, labels]

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		var names: Array = []
		for inst in candidates:
			names.append(inst.data.card_name)
		asked.append([pid, prompt, names])
		if not cards.is_empty():
			var want: String = cards.pop_front()
			for inst in candidates:
				if inst.data.card_name == want:
					return inst
		return super.answer_card(game, pid, candidates, prompt)

	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append([pid, prompt, options.duplicate()])
		if not words.is_empty():
			var want: String = words.pop_front()
			for i in options.size():
				if options[i].contains(want):
					return i
		return super.answer_option(game, pid, prompt, options, hint)


var boss: Scripted
var victim: Scripted


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	boss = Scripted.new()
	victim = Scripted.new()
	g.set_agent(0, boss)
	g.set_agent(1, victim)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _command() -> CardInstance:
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	return word


## The questions put to the controller about a land to tap.
func _land_questions() -> Array:
	var out: Array = []
	for row in boss.asked:
		if String(row[1]).contains("to tap for mana"):
			out.append(row)
	return out


# ------------------------------------------------------------- which land --

func test_the_controller_names_the_land_that_pays_the_generic_mana() -> void:
	var bears := give_hand(1, "Grizzly Bears")
	var forest := put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	var swamp := put_battlefield(1, "Swamp")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Grizzly Bears", "Swamp"]
	_command()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(forest.tapped, "the Forest for {G}")
	assert_true(swamp.tapped, "the land the controller named")
	assert_false(mountain.tapped)
	var lands := _land_questions()
	assert_eq(lands.size(), 1, "one question: after the Swamp only the Forest pays {G}")
	if lands.size() == 1:
		assert_eq(lands[0][0], 1, "asked of the controlled seat, answered by the controller")
		assert_eq((lands[0][2] as Array).size(), 3)
	assert_eq(victim.asked, [], "the controlled seat's own agent is asked nothing")
	assert_eq(g.players[1].mana_pool.total(), 0)


func test_the_first_line_of_every_question_taps_what_the_planner_would() -> void:
	give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Mountain")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Adarkar Wastes")
	advance_to_step(Mtg.Step.MAIN1)
	var bears: CardInstance = g.players[1].hand[0]
	var due := g.spell_payment(1, bears.data, 0, 0, bears, 0, [])
	var planned: Array = []
	for step in PlayerCommand._land_plan(g, 1, due):
		if step[0] != null:
			planned.append(step[0].id)
	boss.cards = ["Grizzly Bears"]
	_command()
	resolve_stack()
	var tapped: Array = []
	for land in g.players[1].battlefield:
		if land.is_land() and land.tapped:
			tapped.append(land.id)
	planned.sort()
	tapped.sort()
	assert_eq(tapped, planned)
	assert_eq(g.players[1].life, 20, "the plan pays without the painland's damage")
	assert_gt(_land_questions().size(), 0, "and the question was still put")


func test_the_controller_may_tap_the_painland_for_the_colored_mana() -> void:
	give_hand(1, "Unsummon")
	var island := put_battlefield(1, "Island")
	var wastes := put_battlefield(1, "Adarkar Wastes")
	var bears := put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Unsummon", "Adarkar Wastes"]
	_command()
	resolve_stack()
	assert_true(wastes.tapped)
	assert_false(island.tapped)
	assert_eq(g.players[1].life, 19, "the Wastes' {U} hurts its controller")
	assert_eq(bears.zone, Mtg.Zone.HAND, "the only creature: their own Bears")


func test_the_controller_names_the_mana_a_painland_makes() -> void:
	var ring := give_hand(1, "Sol Ring")
	var wastes := put_battlefield(1, "Adarkar Wastes")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Sol Ring"]
	boss.words = ["White"]
	_command()
	resolve_stack()
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(wastes.tapped)
	assert_eq(g.players[1].life, 19, "white mana for {1}, at the controller's word")
	assert_eq(_land_questions().size(), 0, "one land: no land to choose")


func test_the_painland_default_is_the_painless_mana() -> void:
	give_hand(1, "Sol Ring")
	put_battlefield(1, "Adarkar Wastes")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Sol Ring"]
	_command()
	resolve_stack()
	assert_eq(g.players[1].life, 20)


# ------------------------------------------------------ nothing to choose --

func test_namesake_lands_are_not_asked_about() -> void:
	give_hand(1, "Lightning Bolt")
	for i in 3:
		put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Lightning Bolt"]
	boss.words = ["P1"]
	_command()
	resolve_stack()
	assert_eq(_land_questions().size(), 0)
	assert_eq(g.players[1].life, 17)


func test_lands_that_must_all_be_tapped_are_not_asked_about() -> void:
	var bears := give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Grizzly Bears"]
	_command()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_land_questions().size(), 0)


func test_a_land_that_cannot_help_is_not_offered() -> void:
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	put_battlefield(1, "Taiga")
	put_battlefield(1, "Island")
	advance_to_step(Mtg.Step.MAIN1)
	boss.cards = ["Lightning Bolt", "Taiga"]
	boss.words = ["P1"]
	_command()
	resolve_stack()
	var lands := _land_questions()
	assert_eq(lands.size(), 1)
	if lands.size() == 1:
		assert_false((lands[0][2] as Array).has("Island"), "an Island pays nothing of {R}")
		assert_eq((lands[0][2] as Array).size(), 2)
	for land in g.players[1].battlefield:
		assert_eq(land.tapped, land.data.card_name == "Taiga")


# ------------------------------------------------------------ a human seat --

func test_a_human_controller_is_held_on_the_land_before_anything_is_tapped() -> void:
	var human := HumanAgent.new()
	g.set_agent(0, human)
	g.interactive_choices = true
	var bears := give_hand(1, "Grizzly Bears")
	var forest := put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	var swamp := put_battlefield(1, "Swamp")
	advance_to_step(Mtg.Step.MAIN1)
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var first := g.awaiting_choice
	assert_not_null(first)
	if first == null:
		return
	assert_eq(g.answer_choice(bears.id), "")
	var land_q := g.awaiting_choice
	assert_not_null(land_q, "then the land")
	if land_q == null:
		return
	assert_eq(land_q.kind, PlayerChoice.Kind.CARD)
	assert_eq(land_q.pid, 0, "the controller's question")
	assert_eq(land_q.candidates.size(), 3)
	assert_false(land_q.optional)
	assert_eq(bears.zone, Mtg.Zone.HAND, "nothing is played before the last answer")
	for land in [forest, mountain, swamp]:
		assert_false(land.tapped)
	assert_eq(g.answer_choice(swamp.id), "")
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_true(swamp.tapped)
	assert_true(forest.tapped)
	assert_false(mountain.tapped)
	assert_eq(g.spells_cast_this_turn[1].size(), 1, "cast once, not once per probe")
	assert_eq(g.unanswered_choices.size(), 0, "nothing was decided for the player")


func test_a_network_table_puts_the_land_to_the_controlling_seat() -> void:
	var referee := SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	advance_to_step(Mtg.Step.MAIN1)
	var bears := give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	var mountain := put_battlefield(1, "Mountain")
	var swamp := put_battlefield(1, "Swamp")
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_ok(referee.act(0, {"op": "choice", "picks": [0]}))
	assert_eq(referee.decision_state(), {"mode": "choice", "actor": 0})
	var options: Array = referee.view(0).get("choice", {}).get("options", [])
	assert_eq(options.size(), 3, "the lands: %s" % str(options))
	assert_true((referee.view(1).get("choice", {}) as Dictionary).is_empty())
	var line := -1
	for i in options.size():
		if String(options[i]).begins_with("Mountain"):
			line = i
	assert_gt(line, -1)
	assert_refused(referee.act(1, {"op": "choice", "picks": [line]}))
	assert_ok(referee.act(0, {"op": "choice", "picks": [line]}))
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_true(mountain.tapped)
	assert_false(swamp.tapped)


# -------------------------------------------------------------- determinism --

func test_a_search_node_unmakes_the_chosen_taps() -> void:
	var bears := give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Mountain")
	var swamp := put_battlefield(1, "Swamp")
	advance_to_step(Mtg.Step.MAIN1)
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	boss.cards = ["Grizzly Bears", "Swamp"]
	var mark := g.make_mark()
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_true(swamp.tapped)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(bears.zone, Mtg.Zone.HAND)
	assert_eq(word.zone, Mtg.Zone.HAND)
	for land in g.players[1].battlefield:
		assert_false(land.tapped)
	assert_eq(g.players[1].mana_pool.total(), 0)
	assert_eq(g._engine_paying, 0)
