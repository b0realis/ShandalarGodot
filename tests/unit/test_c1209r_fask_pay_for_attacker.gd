extends GameTest
## "PAY FOR ATTACKER" / "PAY FOR BLOCKER" (campaign 2026-12-09 r, fask R4).
##
## The 1997 game asked: `@PROMPT_SPECIALFEPHASE`'s "Pay for attacker" and
## `@PROMPT_TURNSEQUENCE[0]`'s "Pay for blocker" (Program/UIStrings.txt,
## promptsX2.txt) are the captions of its pay-to-attack and pay-to-block
## windows, one creature at a time. Until now the engine paid every attack
## and block tax of a declaration on its own. A PERSON's seat that declares
## a taxed attacker or blocker is now asked, per taxed creature, in the
## declaration's order: No — that creature stays out and the rest of the
## declaration stands; Yes — it is paid, by hand when the seat marked the
## card imposing the tax ("Choose the mana for its payments") or pays by
## hand (Options' `Choose mana by hand`), otherwise by the planner as
## before. Yes is offered only while it can be paid. Computer seats are
## unchanged.

const W := Mtg.ManaColor.W


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	CardRegistry.ensure_loaded()
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid: int) -> HumanAgent:
	var agent := HumanAgent.new()
	g.agents[pid] = agent
	g.interactive_choices = true
	return agent


func _brainwash(host: CardInstance, pid: int) -> CardInstance:
	var aura := _make_instance(pid, "Brainwash")
	g._put_on_battlefield(aura, pid, host)
	g.recalculate()
	return aura


func _lands(pid: int, names: Array) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for land_name in names:
		out.append(put_battlefield(pid, String(land_name)))
	return out


func _tapped(lands: Array[CardInstance]) -> int:
	var n := 0
	for land in lands:
		if land.tapped: n += 1
	return n


func _logged(part: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(part):
			return true
	return false


# ================================================================ attackers ==

func test_a_taxed_attacker_is_asked_and_nothing_is_paid_while_asked() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_brainwash(bears, 1)
	var forests := _lands(0, ["Forest", "Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the declaration waits for the answer")
	if question == null: return
	assert_eq(question.kind, PlayerChoice.Kind.YES_NO)
	assert_eq(question.pid, 0)
	assert_eq(question.prompt,
		"Grizzly Bears can't attack unless its controller pays {3}. Pay for attacker?")
	assert_eq(question.source, "Grizzly Bears", "the question wears the attacker's name")
	assert_true(bool(question.hint), "the hint pays, as the engine always did")
	assert_true(g.awaiting_attackers, "nothing of the declaration has happened")
	assert_eq(_tapped(forests), 0)
	assert_false(bears.tapped)
	assert_refused(g.cancel_choice(), "must be answered")
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice)
	assert_false(g.awaiting_attackers)
	assert_true(g.combat.attackers.has(bears.id), "paid: it attacks")
	assert_eq(_tapped(forests), 3, "the planner paid the {3}")
	assert_true(g.unanswered_choices.is_empty())


func test_no_keeps_that_creature_home_and_the_rest_attacks() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	_brainwash(bears, 1)
	var forests := _lands(0, ["Forest", "Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id, giant.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(false))
	assert_null(g.awaiting_choice)
	assert_false(g.combat.attackers.has(bears.id), "not paid for: it stays home")
	assert_true(g.combat.attackers.has(giant.id), "the rest of the declaration stands")
	assert_false(bears.tapped)
	assert_eq(_tapped(forests), 0, "nothing was paid")


func test_yes_is_offered_only_while_it_can_be_paid() -> void:
	# Propaganda: {2} for each attacker. Three Forests pay for one of two.
	put_battlefield(1, "Propaganda")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var forests := _lands(0, ["Forest", "Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id, giant.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.source, "Grizzly Bears", "in the declaration's order")
	assert_eq(g.awaiting_choice.prompt,
		"Grizzly Bears can't attack unless its controller pays {2} (Propaganda). Pay for attacker?")
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice, "the Giant's {2} can no longer be paid: not asked")
	assert_true(g.combat.attackers.has(bears.id))
	assert_false(g.combat.attackers.has(giant.id))
	assert_eq(_tapped(forests), 2)
	assert_true(_logged("Hill Giant does not attack"), "the log says why")


func test_after_a_no_the_next_one_is_asked() -> void:
	put_battlefield(1, "Propaganda")
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	_lands(0, ["Forest", "Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id, giant.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(false))
	assert_not_null(g.awaiting_choice, "the Giant can still be paid for")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.source, "Hill Giant")
	assert_ok(g.answer_choice(true))
	assert_false(g.combat.attackers.has(bears.id))
	assert_true(g.combat.attackers.has(giant.id))
	var said := 0
	for line in g.log_lines:
		if String(line).contains("Grizzly Bears does not attack (not paid for)"):
			said += 1
	assert_eq(said, 1, "said once, however often the held declaration was replayed")


func test_a_computer_seat_pays_as_before() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_brainwash(bears, 1)
	var forests := _lands(0, ["Forest", "Forest", "Forest"])
	g.interactive_choices = true
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	assert_null(g.awaiting_choice, "nobody is asked")
	assert_true(g.combat.attackers.has(bears.id))
	assert_eq(_tapped(forests), 3)


func test_a_creature_that_cannot_pay_at_all_is_refused_as_before() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_brainwash(bears, 1)
	_lands(0, ["Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_refused(g.declare_attackers(0, [bears.id]), "can't attack unless")
	assert_null(g.awaiting_choice)
	assert_true(g.awaiting_attackers)


func test_a_non_mana_cost_is_asked_the_same_way() -> void:
	var leviathan := put_battlefield(0, "Leviathan")
	leviathan.tapped = false
	var islands := _lands(0, ["Island", "Island", "Island"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [leviathan.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt,
		"Leviathan can't attack unless you sacrifice two Islands. Pay for attacker?")
	assert_ok(g.answer_choice(false))
	assert_false(g.combat.attackers.has(leviathan.id))
	for island in islands:
		assert_eq(island.zone, Mtg.Zone.BATTLEFIELD, "no Island was sacrificed")


## A creature that attacks only in a group of two or more (a synthetic one).
static func _pair_only() -> CardData:
	return CardData.new("Test Pair", "{2}", Mtg.CardType.CREATURE).pt(2, 2) \
		.static_ability(StaticAbility.new(func(_g: MtgGame, s: CardInstance) -> void:
			s.cur_min_attack_group = 2, "Attacks only with another creature."))


func test_what_is_left_after_a_no_is_judged_again() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	var pair := put_synthetic(0, _pair_only())
	_brainwash(bears, 1)
	var forests := _lands(0, ["Forest", "Forest", "Forest"])
	_human(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id, pair.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_refused(g.answer_choice(false), "at least 2 attacking creatures")
	assert_null(g.awaiting_choice)
	assert_true(g.awaiting_attackers, "the declaration is open again")
	assert_eq(_tapped(forests), 0)
	assert_false(pair.tapped)


# =============================================================== by hand ==

func _marked_question(mark: bool, mode: bool) -> Dictionary:
	before_each()
	var bears := put_battlefield(0, "Grizzly Bears")
	var aura := _brainwash(bears, 1)
	var lands := _lands(0, ["Forest", "Mountain", "Island", "Plains"])
	var agent := _human(0)
	if mark:
		agent.set_mana_marks({aura.id: true})
	agent.mana_by_hand = mode
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return {}
	assert_ok(g.answer_choice(true))
	return {"bears": bears, "lands": lands}


func test_a_marked_tax_is_tapped_by_hand() -> void:
	var setup := _marked_question(true, false)
	if setup.is_empty(): return
	var lands: Array[CardInstance] = setup.lands
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the seat names the mana")
	if question == null: return
	assert_eq(question.kind, PlayerChoice.Kind.CARD)
	assert_eq(question.prompt, "Pay for attacker: choose a card to tap for mana ({3} left to pay).")
	assert_eq(question.decline_label, PlayerCommand.TAP_THE_REST)
	assert_eq(_tapped(lands), 0, "nothing is tapped while it is asked")
	assert_false(g.combat.attackers.has(setup.bears.id))
	var island: CardInstance = lands[2]
	assert_ok(g.answer_choice(island.id))
	assert_not_null(g.awaiting_choice, "the next tap")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, "Pay for attacker: choose a card to tap for mana ({2} left to pay).")
	assert_ok(g.answer_choice(""))   # Tap the rest for me
	assert_null(g.awaiting_choice)
	assert_true(island.tapped, "the land the player named")
	assert_eq(_tapped(lands), 3, "the planner tapped the rest")
	assert_true(g.combat.attackers.has(setup.bears.id))
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_true(g.unanswered_choices.is_empty())


func test_the_hand_paying_mode_taps_by_hand_too() -> void:
	var setup := _marked_question(false, true)
	if setup.is_empty(): return
	assert_not_null(g.awaiting_choice, "the seat pays by hand")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.CARD)
	var lands: Array[CardInstance] = setup.lands
	var plains: CardInstance = lands[3]
	assert_ok(g.answer_choice(plains.id))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(""))   # Tap the rest for me
	assert_null(g.awaiting_choice)
	assert_true(plains.tapped)
	assert_true(g.combat.attackers.has(setup.bears.id))
	assert_eq(_tapped(lands), 3)


func test_unmarked_the_planner_pays() -> void:
	var setup := _marked_question(false, false)
	if setup.is_empty(): return
	assert_null(g.awaiting_choice)
	assert_true(g.combat.attackers.has(setup.bears.id))
	assert_eq(_tapped(setup.lands), 3)


# ================================================================ blockers ==

func _block_with(blocker_name: String, attacker_name: String, lands: Array) -> Dictionary:
	var attacker := put_battlefield(0, attacker_name)
	var blocker := put_battlefield(1, blocker_name)
	var paid := _lands(1, lands)
	_human(1)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {blocker.id: attacker.id}))
	return {"attacker": attacker, "blocker": blocker, "lands": paid}


func test_a_taxed_blocker_is_asked() -> void:
	var setup := _block_with("Hipparion", "Hill Giant", ["Plains"])
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question)
	if question == null: return
	assert_eq(question.kind, PlayerChoice.Kind.YES_NO)
	assert_eq(question.pid, 1)
	assert_eq(question.prompt, "Hipparion can't block Hill Giant unless you pay {1}. Pay for blocker?")
	assert_eq(question.source, "Hipparion")
	assert_true(g.awaiting_blockers)
	assert_eq(_tapped(setup.lands), 0)
	assert_ok(g.answer_choice(true))
	assert_false(g.awaiting_blockers)
	assert_true(g.combat.blocks.has(setup.blocker.id))
	assert_eq(_tapped(setup.lands), 1)


func test_no_leaves_the_attacker_unblocked() -> void:
	var setup := _block_with("Hipparion", "Hill Giant", ["Plains"])
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(false))
	assert_false(g.awaiting_blockers)
	assert_false(g.combat.blocks.has(setup.blocker.id))
	assert_eq(_tapped(setup.lands), 0)


func test_a_life_tax_is_asked_the_same_way() -> void:
	put_battlefield(0, "Heat Wave")
	var setup := _block_with("Grizzly Bears", "Hill Giant", [])
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt,
		"Grizzly Bears can't block Hill Giant unless you pay 1 life. Pay for blocker?")
	assert_ok(g.answer_choice(true))
	assert_true(g.combat.blocks.has(setup.blocker.id))
	assert_eq(g.players[1].life, 19)


func test_a_computer_defender_pays_as_before() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var hipparion := put_battlefield(1, "Hipparion")
	var plains := put_battlefield(1, "Plains")
	g.interactive_choices = true
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [giant.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {hipparion.id: giant.id}))
	assert_null(g.awaiting_choice)
	assert_true(g.combat.blocks.has(hipparion.id))
	assert_true(plains.tapped)
