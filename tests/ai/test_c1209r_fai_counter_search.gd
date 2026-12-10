extends GameTest
## THE COUNTER SEARCH GOES ON PAST A REFUSAL (campaign 1209r, fai A2,
## duel-037).
##
## WHAT WAS WRONG. [method AiPlayer._try_counter] walks the counters in
## hand in [method AiPlayer._counter_order] and `return`ed the first
## [method AiPlayer._cast_response] it reached — even when that came back
## "" because the engine refused the cast. The second counter in hand was
## never asked, and the refused card (marked in the refusal memo) sat at
## the head of the order for the rest of the step, so the spell resolved.
##
## The reproduction is the ranking's own pick: Withering Boon ("As an
## additional cost to cast this spell, pay 3 life. Counter target creature
## spell.") is the narrow card and sorts ahead of Counterspell, and at two
## life the engine refuses it (CR 119.4: a player can't pay more life than
## they have). The Counterspell beside it is the answer.
##
## A MALFUNCTION, not a capability: no knob — where the first counter is
## cast, nothing changes.


func before_each() -> void:
	CardPacks.set_enabled("pack-8", true)   # Withering Boon (Mirage)
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)


func _ai(seat := 1) -> AiPlayer:
	var ai := AiPlayer.new(seat, AiProfile.wizard())
	g.set_agent(seat, ai)
	return ai


## Seat 0 casts [param card_name] and passes priority to seat 1.
func _they_cast(card_name: String) -> CardInstance:
	var spell := give_hand(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	var cost := spell.data.cost
	for colour in cost.colored:
		add_mana(0, int(colour), int(cost.colored[colour]))
	if cost.generic > 0:
		add_mana(0, Mtg.ManaColor.C, cost.generic)
	assert_ok(g.cast_spell(0, spell, []))
	assert_ok(g.pass_priority(0))
	return spell


func _lands() -> void:
	for _i in 2:
		put_battlefield(1, "Island")
	for _i in 2:
		put_battlefield(1, "Swamp")


func test_the_ranking_puts_the_narrow_counter_first() -> void:
	# The premise: with both payable, the Boon leads the order.
	var ai := _ai()
	_lands()
	var boon := give_hand(1, "Withering Boon")
	give_hand(1, "Counterspell")
	_they_cast("Serra Angel")
	var top: StackItem = g.stack.back()
	var order: Array = ai._counter_order(g, top, TargetRef.card(top.card))
	assert_eq(order[0], boon, "the narrow card sorts ahead of Counterspell")


func test_a_refused_counter_hands_the_spell_to_the_next_one() -> void:
	var ai := _ai()
	_lands()
	var boon := give_hand(1, "Withering Boon")
	var counter := give_hand(1, "Counterspell")
	g.players[1].life = 2   # the Boon's three life cannot be paid
	var angel := _they_cast("Serra Angel")
	assert_string_contains(ai._try_counter(g), "Counterspell",
		"the engine refused the Boon; the Counterspell answers")
	assert_eq(boon.zone, Mtg.Zone.HAND, "the refused card stays in hand")
	assert_ne(counter.zone, Mtg.Zone.HAND)
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "the Serra Angel is countered")


func test_the_refused_card_is_skipped_on_the_next_priority() -> void:
	# The refusal memo already names the Boon (an earlier pass this step):
	# the search goes straight to the next card.
	var ai := _ai()
	_lands()
	var boon := give_hand(1, "Withering Boon")
	give_hand(1, "Counterspell")
	g.players[1].life = 2
	_they_cast("Serra Angel")
	ai._refused[str(boon.id)] = true
	assert_string_contains(ai._try_counter(g), "Counterspell")


func test_a_payable_first_counter_is_still_the_one_cast() -> void:
	# The null where nothing is refused: the Boon at twenty life is cast,
	# as it always was.
	var ai := _ai()
	_lands()
	var boon := give_hand(1, "Withering Boon")
	var counter := give_hand(1, "Counterspell")
	_they_cast("Serra Angel")
	assert_string_contains(ai._try_counter(g), "Withering Boon")
	assert_ne(boon.zone, Mtg.Zone.HAND)
	assert_eq(counter.zone, Mtg.Zone.HAND)


func test_no_counter_left_is_still_nothing() -> void:
	# Every counter refused: "" and the spell resolves, as before.
	var ai := _ai()
	_lands()
	give_hand(1, "Withering Boon")
	g.players[1].life = 2
	_they_cast("Serra Angel")
	assert_eq(ai._try_counter(g), "")
