extends GameTest
## "[DO SOMETHING] UNLESS [A PLAYER PAYS]" (CR 118.12) — the helper's
## contract as the whole pool needs it (rules-engine campaign 2026-12-10).
##
## [method EffectBase.unless_paid] was the yes/no chain for a MANA cost;
## the pool also prints "{4} and 2 life" (Purgatory), "{1} and 1 life"
## (Mundungu), "any amount of mana" (Power Leak, Errant Minion, Liege of
## the Hollows) and "{1} or 1 life" / "{R}{R} or 2 life" / "{1} or {2}"
## (Erosion, Emberwilde Djinn, Winter's Chill). The same three clauses hold
## for every one of them: a seat that cannot pay is never asked, the seat's
## own agent answers (the hint is only its default), and the payment that
## follows is a real answer — a payment that does not go through pays
## nothing. CR 119.4: life can be paid only from a total at least that big.


## Answers from a script and records every question.
class Seat extends DecisionAgent:
	var say := true
	var pick := -1             # OPTION answer (index); -1 takes the hint
	var asked: Array = []      # [prompt, options-or-null]
	func answer_yes_no(_g: MtgGame, _pid: int, prompt: String, _hint: bool) -> bool:
		asked.append([prompt, null])
		return say
	func answer_option(_g: MtgGame, _pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append([prompt, options.duplicate()])
		return hint if pick < 0 else pick


func _seat(pid := 0) -> Seat:
	var seat := Seat.new()
	g.set_agent(pid, seat)
	return seat


# ------------------------------------------------- unless_paid: the life part --

func test_mana_and_life_are_one_payment() -> void:
	var seat := _seat()
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_true(EffectBase.unless_paid(g, 0, ManaCost.parse("{4}"), "Pay {4} and 2 life?", true, 2))
	assert_eq(seat.asked.size(), 1)
	assert_eq(g.players[0].mana_pool.total(), 0, "the mana came out")
	assert_eq(g.players[0].life, 18, "and the life")


func test_short_of_the_life_it_is_not_asked_and_nothing_is_paid() -> void:
	var seat := _seat()
	add_mana(0, Mtg.ManaColor.C, 4)
	g.players[0].life = 1
	assert_false(EffectBase.unless_paid(g, 0, ManaCost.parse("{4}"), "Pay {4} and 2 life?", true, 2))
	assert_eq(seat.asked, [], "CR 119.4: 2 life cannot be paid from 1")
	assert_eq(g.players[0].mana_pool.total(), 4)
	assert_eq(g.players[0].life, 1)


func test_life_equal_to_the_total_can_be_paid() -> void:
	_seat()
	add_mana(0, Mtg.ManaColor.C)
	g.players[0].life = 2
	assert_true(EffectBase.unless_paid(g, 0, ManaCost.parse("{1}"), "Pay {1} and 2 life?", true, 2))
	assert_eq(g.players[0].life, 0)


func test_short_of_the_mana_it_is_not_asked_and_no_life_is_lost() -> void:
	var seat := _seat()
	assert_false(EffectBase.unless_paid(g, 0, ManaCost.parse("{1}"), "Pay {1} and 1 life?", true, 1))
	assert_eq(seat.asked, [])
	assert_eq(g.players[0].life, 20)


## A cost with no life in it never reads the life total — a seat below 0
## under the 1997 "life is checked at the end of the phase" rule still pays
## an upkeep in mana.
func test_a_mana_only_payment_ignores_a_negative_life_total() -> void:
	var seat := _seat()
	add_mana(0, Mtg.ManaColor.C)
	g.players[0].life = -3
	assert_true(EffectBase.unless_paid(g, 0, ManaCost.parse("{1}"), "Pay {1}?"))
	assert_eq(seat.asked.size(), 1)
	assert_eq(g.players[0].life, -3)


func test_declined_it_pays_neither_part() -> void:
	var seat := _seat()
	seat.say = false
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_false(EffectBase.unless_paid(g, 0, ManaCost.parse("{4}"), "Pay {4} and 2 life?", true, 2))
	assert_eq(g.players[0].mana_pool.total(), 4)
	assert_eq(g.players[0].life, 20)


# ------------------------------------------- "any amount": most_payable / paid_amount --

func test_the_ceiling_is_what_a_payment_can_reach() -> void:
	add_mana(0, Mtg.ManaColor.R, 2)
	put_battlefield(0, "Forest")
	put_battlefield(0, "Sol Ring")
	assert_eq(EffectBase.most_payable(g, 0), 5, "two floating, a Forest, a Sol Ring's two")
	assert_eq(EffectBase.most_payable(g, 0, 3), 3, "a cap bounds the probe")
	assert_eq(EffectBase.most_payable(g, 1), 0)


## The ceiling is the payment's own reach, a charged battery's counters
## included (they join every seat's triggered payment since 2026-12-11,
## MtgGame._payment_rows): its one mana and two counters reach {3}, and no
## more is offered.
func test_the_ceiling_counts_what_a_payment_can_tap() -> void:
	var battery := put_battlefield(0, "Black Mana Battery")
	g.add_counters(battery, "charge", 2)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{3}")), "the premise: try_pay can use it")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{4}")))
	assert_eq(EffectBase.most_payable(g, 0), 3)


func test_any_amount_with_nothing_payable_is_not_asked() -> void:
	var seat := _seat()
	assert_eq(EffectBase.paid_amount(g, 0, 0, "Pay how much?", 0), 0)
	assert_eq(seat.asked, [])


func test_any_amount_is_a_number_question_and_pays_the_number() -> void:
	var seat := _seat()
	seat.pick = 2
	add_mana(0, Mtg.ManaColor.C, 3)
	assert_eq(EffectBase.paid_amount(g, 0, 3, "Pay how much?", 1), 2)
	assert_eq(seat.asked.size(), 1)
	assert_eq(seat.asked[0][1], ["0", "1", "2", "3"], "the numbers themselves")
	assert_eq(g.players[0].mana_pool.total(), 1)


func test_any_amount_that_does_not_go_through_pays_nothing() -> void:
	var seat := _seat()
	seat.pick = 3
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_eq(EffectBase.paid_amount(g, 0, 3, "Pay how much?", 0), 0,
		"{3} cannot be paid from two: no payment at all")
	assert_eq(g.players[0].mana_pool.total(), 2)


func test_any_amount_answered_zero_pays_nothing() -> void:
	var seat := _seat()
	seat.pick = 0
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_eq(EffectBase.paid_amount(g, 0, 2, "Pay how much?", 2), 0)
	assert_eq(g.players[0].mana_pool.total(), 2)


# ------------------------------------------------------ "A or B": paid_way --

const LINES: Array[String] = ["Give it up.", "Pay {1}.", "Pay 1 life."]


func _ways() -> Array:
	return [{}, {"mana": ManaCost.parse("{1}")}, {"life": 1}]


func test_a_way_paid_in_mana() -> void:
	var seat := _seat()
	seat.pick = 1
	add_mana(0, Mtg.ManaColor.C)
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 1), 1)
	assert_eq(seat.asked[0][1], LINES, "the card's own lines, all of them")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.players[0].life, 20)


func test_a_way_paid_in_life() -> void:
	var seat := _seat()
	seat.pick = 2
	add_mana(0, Mtg.ManaColor.C)
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 1), 2)
	assert_eq(g.players[0].mana_pool.total(), 1)
	assert_eq(g.players[0].life, 19)


func test_the_line_that_pays_nothing_is_minus_one() -> void:
	var seat := _seat()
	seat.pick = 0
	add_mana(0, Mtg.ManaColor.C)
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 1), -1)
	assert_eq(g.players[0].mana_pool.total(), 1)
	assert_eq(g.players[0].life, 20)


## A line kept on the list that cannot be paid (Erosion keeps all three
## of the original's lines) is no payment when taken.
func test_an_unpayable_line_taken_pays_nothing() -> void:
	var seat := _seat()
	seat.pick = 1
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 2), -1,
		"no mana for the {1}")
	assert_eq(seat.asked.size(), 1, "asked: the life line could be paid")
	assert_eq(g.players[0].life, 20)


func test_life_below_the_line_is_not_paid() -> void:
	var seat := _seat()
	seat.pick = 2
	add_mana(0, Mtg.ManaColor.C)
	g.players[0].life = 0
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 1), -1,
		"CR 119.4: 1 life cannot be paid from 0")
	assert_eq(g.players[0].life, 0)
	assert_eq(seat.asked.size(), 1, "asked: the mana line could be paid")


func test_with_no_line_payable_it_is_not_asked() -> void:
	var seat := _seat()
	g.players[0].life = 0
	assert_eq(EffectBase.paid_way(g, 0, LINES, _ways(), "Which?", 0), -1)
	assert_eq(seat.asked, [], "no mana and no life: nothing to answer")


func test_a_way_with_mana_and_life_needs_both() -> void:
	var seat := _seat()
	var lines: Array[String] = ["Pay {1} and 2 life.", "Don't pay."]
	var ways: Array = [{"mana": ManaCost.parse("{1}"), "life": 2}, {}]
	add_mana(0, Mtg.ManaColor.C)
	g.players[0].life = 1
	assert_eq(EffectBase.paid_way(g, 0, lines, ways, "Which?", 0), -1)
	assert_eq(seat.asked, [], "the only paying line is short of life")
	g.players[0].life = 5
	assert_eq(EffectBase.paid_way(g, 0, lines, ways, "Which?", 0), 0)
	assert_eq(g.players[0].life, 3)
	assert_eq(g.players[0].mana_pool.total(), 0)
