extends GameTest
## GitHub issue #29 (2026-12-10): "With 2 swamps in play and a dark ritual in
## hand, Paralyze does not prompt to pay during upkeep. It only prompts once
## you have 4 lands in play. It should prompt to pay if you have non-permanent
## mana sources that can add to 4 mana."
##
## THE 1997 RULE. Duel.hlp, Dark Ritual: "Wizards of the Coast Rulings: This
## spell is a mana source, not an interrupt." Duel.hlp, Casting Spells: "You're
## prompted to provide mana ... At this point, you can draw from your mana
## pool, directly from land, or from any other source you have." And "Nothing
## can interrupt the process of drawing mana from a mana source." So under the
## Fifth Edition rules a payment the game asks for may be made with a mana
## source spell from the hand, and the question is put whenever that makes it
## payable. Mana sources left with the Sixth Edition rules (1999), as the
## damage-prevention step did: [method RulesOptions.mana_sources_while_paying].
##
## THE MODERN RULE (CR 117.1d, 605.3a): only mana abilities may be activated
## while a cost is paid; Dark Ritual is an instant, cast while the trigger
## waits on the Spell Chain, and the floating mana then pays.


func _person(pid: int) -> HumanAgent:
	var human := HumanAgent.new()
	g.agents[pid] = human
	g.interactive_choices = true
	return human


## Seat 1's Grizzly Bears under seat 0's Paralyze; seat 1 holds [param swamps]
## Swamps and, when [param ritual], a Dark Ritual. Returns [bears, ritual].
func _paralyzed(swamps: int, ritual := true) -> Array:
	var bears := put_battlefield(1, "Grizzly Bears")
	var paralyze := give_hand(0, "Paralyze")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.cast_spell(0, paralyze, [TargetRef.card(bears)]))
	resolve_stack()
	assert_true(bears.tapped, "Paralyze taps on arrival")
	for i in swamps:
		put_battlefield(1, "Swamp")
	var dark: CardInstance = give_hand(1, "Dark Ritual") if ritual else null
	return [bears, dark]


## Walk to seat 1's upkeep with its Paralyze trigger waiting on the chain.
func _to_their_upkeep() -> void:
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.UPKEEP
			and not g.stack.is_empty()) and not g.game_over and guard < 400:
		_advance_once()
		guard += 1
	assert_lt(guard, 400, "did not reach seat 1's upkeep with the trigger waiting")


## Both seats pass: the trigger resolves, or is held for seat 1's answer.
func _let_it_resolve() -> void:
	assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.pass_priority(g.priority_player))


func _tapped_swamps(pid: int) -> int:
	var n := 0
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == "Swamp" and inst.tapped:
			n += 1
	return n


# ------------------------------------------------------------ the 1997 rules --

func test_the_1997_rules_ask_when_a_ritual_makes_the_four() -> void:
	g.rules.set_edition("fifth")
	_person(1)
	var got := _paralyzed(2)
	var bears: CardInstance = got[0]
	var dark: CardInstance = got[1]
	_to_their_upkeep()
	_let_it_resolve()
	assert_not_null(g.awaiting_choice, "two Swamps and a Dark Ritual make {4}: asked")
	if g.awaiting_choice == null:
		return
	assert_eq(g.awaiting_choice.kind, PlayerChoice.Kind.YES_NO)
	assert_eq(g.awaiting_choice.pid, 1)
	assert_string_contains(g.awaiting_choice.prompt, "Grizzly Bears")
	assert_eq(dark.zone, Mtg.Zone.HAND, "nothing is spent before the answer")
	assert_ok(g.answer_choice(true))
	assert_false(bears.tapped, "paid: the Bears untap")
	assert_eq(dark.zone, Mtg.Zone.GRAVEYARD, "the Ritual was played as a mana source")
	assert_eq(_tapped_swamps(1), 2, "both Swamps paid: one for the Ritual, one for the {4}")
	assert_eq(g.players[1].mana_pool.total(), 0, "nothing left floating")


func test_the_1997_rules_keep_the_ritual_when_the_answer_is_no() -> void:
	g.rules.set_edition("fifth")
	_person(1)
	var got := _paralyzed(2)
	_to_their_upkeep()
	_let_it_resolve()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(false))
	assert_true((got[0] as CardInstance).tapped, "declined: still locked")
	assert_eq((got[1] as CardInstance).zone, Mtg.Zone.HAND, "the Ritual stays in hand")
	assert_eq(_tapped_swamps(1), 0, "no Swamp tapped")


func test_the_1997_rules_leave_the_ritual_when_the_lands_pay() -> void:
	g.rules.set_edition("fifth")
	_person(1)
	var got := _paralyzed(4)
	_to_their_upkeep()
	_let_it_resolve()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(true))
	assert_false((got[0] as CardInstance).tapped)
	assert_eq((got[1] as CardInstance).zone, Mtg.Zone.HAND,
		"four Swamps pay {4}: the Ritual is not spent")
	assert_eq(_tapped_swamps(1), 4)


func test_the_1997_rules_do_not_ask_when_even_the_ritual_falls_short() -> void:
	g.rules.set_edition("fifth")
	_person(1)
	var got := _paralyzed(1)
	_to_their_upkeep()
	_let_it_resolve()
	assert_null(g.awaiting_choice, "one Swamp and a Ritual make three: nothing to ask")
	assert_true((got[0] as CardInstance).tapped)
	assert_eq((got[1] as CardInstance).zone, Mtg.Zone.HAND)
	assert_eq(_tapped_swamps(1), 0)


func test_the_1997_rules_without_a_ritual_ask_nothing() -> void:
	g.rules.set_edition("fifth")
	_person(1)
	var got := _paralyzed(2, false)
	_to_their_upkeep()
	_let_it_resolve()
	assert_null(g.awaiting_choice, "two Swamps alone cannot pay {4}")
	assert_true((got[0] as CardInstance).tapped)


func test_a_computer_seat_never_spends_its_ritual_on_a_payment() -> void:
	# A seat that answers for itself (the computer, this default agent) plays
	# as before: "You may use other mana sources to pay it off, but are not
	# required to" (Duel.hlp, Power Sink's rulings) — and it does not.
	g.rules.set_edition("fifth")
	var got := _paralyzed(2)
	_to_their_upkeep()
	_let_it_resolve()
	assert_true((got[0] as CardInstance).tapped, "not paid")
	assert_eq((got[1] as CardInstance).zone, Mtg.Zone.HAND, "the Ritual is kept")
	assert_eq(_tapped_swamps(1), 0)


func test_the_1997_rules_reach_an_upkeep_rent_too() -> void:
	# "At the beginning of your upkeep, sacrifice Junún Efreet unless you pay
	# {B}{B}" — one Swamp and a Ritual pay it, with {B} left floating.
	g.rules.set_edition("fifth")
	_person(1)
	advance_to_step(Mtg.Step.MAIN1)
	var efreet := put_battlefield(1, "Junún Efreet")
	put_battlefield(1, "Swamp")
	var dark := give_hand(1, "Dark Ritual")
	var guard := 0
	while not (g.active_player == 1 and g.current_step() == Mtg.Step.UPKEEP
			and not g.stack.is_empty()) and guard < 400:
		_advance_once()
		guard += 1
	_let_it_resolve()
	assert_not_null(g.awaiting_choice, "one Swamp and a Ritual pay {B}{B}: asked")
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(true))
	assert_eq(efreet.zone, Mtg.Zone.BATTLEFIELD, "the rent is paid")
	assert_eq(dark.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].mana_pool.amount_of(Mtg.ManaColor.B), 1,
		"the Ritual's third {B} floats")


# ---------------------------------------------------------- the modern rules --

func test_modern_rules_do_not_cast_a_spell_inside_the_payment() -> void:
	g.rules.set_edition("modern")
	_person(1)
	var got := _paralyzed(2)
	_to_their_upkeep()
	_let_it_resolve()
	assert_null(g.awaiting_choice,
		"an instant cannot be cast while a cost is paid (CR 605.3a): no question")
	assert_true((got[0] as CardInstance).tapped)
	assert_eq((got[1] as CardInstance).zone, Mtg.Zone.HAND)


func test_modern_rules_a_ritual_cast_while_the_trigger_waits_pays() -> void:
	g.rules.set_edition("modern")
	_person(1)
	var got := _paralyzed(2)
	var bears: CardInstance = got[0]
	var dark: CardInstance = got[1]
	_to_their_upkeep()
	assert_eq(g.priority_player, 1, "the trigger waits and seat 1 may answer it")
	var swamp: CardInstance = null
	for inst in g.players[1].battlefield:
		if inst.data.card_name == "Swamp":
			swamp = inst
			break
	assert_ok(g.tap_for_mana(1, swamp, 0))
	assert_ok(g.cast_spell(1, dark))
	_let_it_resolve()   # the Ritual
	assert_eq(g.players[1].mana_pool.amount_of(Mtg.ManaColor.B), 3)
	_let_it_resolve()   # the trigger
	assert_not_null(g.awaiting_choice, "three floating and a Swamp make {4}: asked")
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(true))
	assert_false(bears.tapped, "paid with the floating mana and the second Swamp")
	assert_eq(_tapped_swamps(1), 2)
