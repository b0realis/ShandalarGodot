extends GameTest
## Illusionary Mask's COLOUR CHECK (campaign 2026-11-27, ledger2): "a
## creature card in your hand whose mana cost could be paid by some amount
## of, or all of, the mana you spent on {X}". Until now any creature of
## mana value <= X was offered, whatever paid the X — five colourless mana
## masked a Serra Angel. Each activation now records the mana that paid it
## (`_mana_spent` on its own stack item), the resolution offers only what
## that mana could pay for, and the bill the engine quotes for the X asks
## for the colours of the dearest creature the payer could mask
## ([member ActivatedAbility.x_payment_shapes]) — so the auto-tapper and
## the computer tap the Plains for a Serra Angel without being told.

const W := Mtg.ManaColor.W
const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const C := Mtg.ManaColor.C


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func _log_has(text: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(text):
			return true
	return false


func _lands(pid: int, card_name: String, count: int) -> void:
	for _i in count:
		put_battlefield(pid, card_name)


## What the duel screen's auto-tap does for a pending activation: plan the
## engine's own bill, tap it, submit.
func _auto_pay_and_activate(mask: CardInstance, x: int) -> String:
	var bill := g.ability_payment(0, mask, 0, x)
	var plan := ManaPlanner.plan(g, 0, bill["cost"], int(bill["extra"]), bill["usage"])
	ManaPlanner.run_plan(g, 0, plan, bill["cost"], int(bill["extra"]), bill["usage"])
	return g.activate_ability(0, mask, 0, [], x)


func test_five_colourless_mana_no_longer_mask_a_serra_angel() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	add_mana(0, C, 5)
	assert_ok(g.activate_ability(0, mask, 0, [], 5))
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.HAND, "{3}{W}{W} cannot be paid with five colourless")
	assert_true(_log_has("finds nothing to hide"))


func test_three_and_two_white_mask_the_serra_angel() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	add_mana(0, W, 2)
	add_mana(0, R, 3)
	assert_ok(g.activate_ability(0, mask, 0, [], 5))
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(angel.face_down)


func test_the_activation_records_the_mana_that_paid_it() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	add_mana(0, W, 2)
	add_mana(0, C, 3)
	assert_ok(g.activate_ability(0, mask, 0, [], 5))
	var item: StackItem = g.stack.back()
	var spent: Dictionary = item.cost_paid.get("_mana_spent", {})
	assert_eq(int(spent.get(W, 0)), 2)
	assert_eq(int(spent.get(C, 0)), 3)
	assert_eq(spent.size(), 2, "nothing but what was spent")
	var copy: Dictionary = item.snapshot()["cost_paid"]
	assert_eq(int((copy["_mana_spent"] as Dictionary).get(W, 0)), 2, "the record travels with the item")


func test_two_activations_keep_their_own_records() -> void:
	# Not a sorcery-speed board: the records are read off the stack items.
	var mask := put_battlefield(0, "Illusionary Mask")
	var knight := give_hand(0, "White Knight")     # {W}{W}
	var giant := give_hand(0, "Hill Giant")        # {3}{R}
	add_mana(0, R, 4)
	assert_ok(g.activate_ability(0, mask, 0, [], 4))
	resolve_stack()
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "four red pay {3}{R}")
	assert_eq(knight.zone, Mtg.Zone.HAND, "and never {W}{W}")
	add_mana(0, W, 2)
	assert_ok(g.activate_ability(0, mask, 0, [], 2))
	resolve_stack()
	assert_eq(knight.zone, Mtg.Zone.BATTLEFIELD)


func test_only_the_creatures_the_mana_could_pay_for_are_offered() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")       # {3}{W}{W}
	var giant := give_hand(0, "Hill Giant")        # {3}{R}
	add_mana(0, R, 5)
	assert_ok(g.activate_ability(0, mask, 0, [], 5))
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.HAND)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "the one creature five red can pay for")


func test_some_amount_of_the_mana_is_enough() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var knight := give_hand(0, "White Knight")
	add_mana(0, W, 2)
	add_mana(0, B, 3)
	assert_ok(g.activate_ability(0, mask, 0, [], 5))
	resolve_stack()
	assert_eq(knight.zone, Mtg.Zone.BATTLEFIELD, "{W}{W} out of {W}{W}{B}{B}{B}")


func test_the_bill_asks_for_the_colours_of_the_creature_in_hand() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	give_hand(0, "Serra Angel")
	_lands(0, "Mountain", 5)
	_lands(0, "Plains", 2)
	var bill := g.ability_payment(0, mask, 0, 5)
	var cost: ManaCost = bill["cost"]
	assert_eq(int(cost.colored.get(W, 0)), 2, "the Angel's {W}{W}")
	assert_eq(cost.generic + int(bill["extra"]), 3, "and three more: X is still 5")


func test_auto_payment_taps_the_plains_and_masks_the_angel() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_lands(0, "Mountain", 5)
	_lands(0, "Plains", 2)
	assert_ok(_auto_pay_and_activate(mask, 5))
	assert_eq(g.players[0].mana_pool.total(), 0, "exactly X was tapped")
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(angel.face_down)


func test_a_board_without_the_colours_still_pays_x_as_generic() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_lands(0, "Mountain", 6)
	var bill := g.ability_payment(0, mask, 0, 5)
	assert_true((bill["cost"] as ManaCost).colored.is_empty(), "no Plains: nothing to ask for")
	assert_eq(int(bill["extra"]), 5)
	assert_ok(_auto_pay_and_activate(mask, 5))
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.HAND)


func test_mana_floated_by_hand_is_spent_as_floated() -> void:
	# The player floated {B}{B}{R}{R}{R} for the Vampire: the bill does not
	# send them back to the Plains for the Angel that comes first in hand.
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	var vampire := give_hand(0, "Sengir Vampire")  # {3}{B}{B}
	_lands(0, "Plains", 2)
	add_mana(0, B, 2)
	add_mana(0, R, 3)
	var bill := g.ability_payment(0, mask, 0, 5)
	assert_eq(int((bill["cost"] as ManaCost).colored.get(W, 0)), 0)
	assert_ok(_auto_pay_and_activate(mask, 5))
	for land in g.players[0].battlefield:
		if land.data.card_name == "Plains":
			assert_false(land.tapped, "no land tapped beyond the floating mana")
	assert_eq(g.players[0].mana_pool.total(), 0)
	resolve_stack()
	assert_eq(vampire.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(angel.zone, Mtg.Zone.HAND)


func test_floating_mana_that_fits_nothing_is_still_spent_first() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	give_hand(0, "Serra Angel")
	_lands(0, "Plains", 2)
	add_mana(0, R, 5)
	var bill := g.ability_payment(0, mask, 0, 5)
	assert_true((bill["cost"] as ManaCost).colored.is_empty(), "five floating pay X: no burn for a better mask")
	assert_eq(int(bill["extra"]), 5)


func test_a_larger_pool_spends_the_right_colours_for_a_small_x() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var knight := give_hand(0, "White Knight")
	add_mana(0, R, 4)
	add_mana(0, W, 2)
	assert_ok(g.activate_ability(0, mask, 0, [], 2))
	assert_eq(g.players[0].mana_pool.amount_of(W), 0, "the two white paid, not the plentiful red")
	resolve_stack()
	assert_eq(knight.zone, Mtg.Zone.BATTLEFIELD)


func test_x_zero_and_an_empty_hand_ask_for_nothing() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	_lands(0, "Plains", 2)
	var bill := g.ability_payment(0, mask, 0, 3)
	assert_true((bill["cost"] as ManaCost).colored.is_empty())
	assert_eq(int(bill["extra"]), 3)
	give_hand(0, "Serra Angel")
	bill = g.ability_payment(0, mask, 0, 0)
	assert_true((bill["cost"] as ManaCost).colored.is_empty())
	assert_eq(int(bill["extra"]), 0)


func test_a_free_creature_needs_no_mana_at_all() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var thopter := give_hand(0, "Ornithopter")
	assert_ok(g.activate_ability(0, mask, 0, [], 0))
	resolve_stack()
	assert_eq(thopter.zone, Mtg.Zone.BATTLEFIELD)


func test_the_rules_text_says_what_the_card_prints() -> void:
	var mask := put_battlefield(0, "Illusionary Mask")
	var text: String = mask.cur_activated_abilities[0].text
	assert_string_contains(text, "could be paid")
	assert_false(text.contains("mana value X or less"))
