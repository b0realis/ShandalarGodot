extends GutTest
## A SHARE OF A COST ONLY CERTAIN COLOURS MAY PAY, UNDER "SPEND AS THOUGH"
## (campaign 2026-12-15b, fpool) — the pool's own payment
## ([method ManaPool.can_pay], [method ManaPool.pay]).
##
## Soul Burn: "Spend only black and/or red mana on X." Primitive Justice:
## "As an additional cost to cast this spell, you may pay {1}{R} and/or
## {1}{G} any number of times." Both are a RESTRICTED SHARE of the bill
## ([member ManaCost.restricted_x_mask]). Three cards let a player spend
## mana as though it were another colour, and the pool spent that share in
## its own colours alone whatever they said:
##
##  * Sunglasses of Urza — "You may spend white mana as though it were red
##    mana": white pays a share red may pay.
##  * Celestial Dawn — "You may spend white mana as though it were mana of
##    any color. You may spend other mana only as though it were colorless
##    mana": white pays the share, black and red do not.
##  * North Star — "For one spell this turn, you may spend mana as though it
##    were mana of any type to pay that spell's mana cost. (Additional costs
##    are still paid normally.)": any mana pays Soul Burn's X, which is in
##    its mana cost; Primitive Justice's share is an additional cost and is
##    paid as it always was.
##
## What the mana WAS is not changed by any of them (CR 609.4b): the record
## the payment hands back names the colours really spent, so Soul Burn's
## life ("not more than the amount of {B} spent on X") counts real black.

const W := Mtg.ManaColor.W
const U := Mtg.ManaColor.U
const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const G := Mtg.ManaColor.G
const C := Mtg.ManaColor.C

## Sunglasses of Urza, as [member MtgPlayer.mana_substitutions] holds it.
const SUNGLASSES := [{"from": W, "to": R}]


func _pool(mana: Dictionary, dawn := false) -> ManaPool:
	var pool := ManaPool.new()
	for color in mana:
		pool.add(int(color), int(mana[color]))
	if dawn:
		pool.spend_as_any = W
		pool.colorless_only = U | B | R | G
	return pool


## Soul Burn at X = [param x]: {2}{B} and X of black and/or red.
func _soul_burn(x: int) -> ManaCost:
	return ManaCost.parse("{X}{2}{B}").plus_colored(B | R, x)


## Primitive Justice with [param extra] more targets: {1}{R}, and for each
## a red or a green as an ADDITIONAL cost (its {1} is the caller's `extra`).
func _justice(extra: int) -> ManaCost:
	var cost := ManaCost.parse("{1}{R}").plus_colored(R | G, extra)
	cost.set("restricted_x_additional", true)
	return cost


# ------------------------------------------------------ Sunglasses of Urza --

func test_white_pays_soul_burns_x_as_red_under_the_sunglasses() -> void:
	var cost := _soul_burn(3)
	assert_false(_pool({B: 1, W: 5}).can_pay(cost), "control: white is not red")
	var pool := _pool({B: 1, W: 5})
	assert_true(pool.can_pay(cost, 0, [], SUNGLASSES), "white as red on X")
	assert_false(pool.can_pay(_soul_burn(4), 0, [], SUNGLASSES), "six mana, seven asked")
	var spent := pool.pay(cost, 0, [], SUNGLASSES)
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(B, 0)), 0, "the one black paid the {B}: none on X")
	assert_eq(int(spent.get(W, 0)), 3, "the record names the mana really spent")


func test_real_black_and_red_are_spent_on_x_before_the_white() -> void:
	var pool := _pool({B: 3, R: 1, W: 3})
	var spent := pool.pay(_soul_burn(4), 0, [], SUNGLASSES)
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(B, 0)), 2, "one black is the {B}, two are on X")
	assert_eq(int(spent.get(R, 0)), 1)
	assert_eq(int(spent.get(W, 0)), 1, "one white as red; the other two paid the {2}")


func test_the_sunglasses_lend_white_only_to_a_share_red_may_pay() -> void:
	var cost := ManaCost.parse("{1}{B}").plus_colored(B | G, 2)
	assert_false(_pool({B: 1, W: 5}).can_pay(cost, 0, [], SUNGLASSES),
		"black and/or green: white as red pays none of it")


func test_the_sunglasses_pay_primitive_justices_extra_target() -> void:
	# {1}{R}, and {1}{R} more: the Mountain's red, three white.
	assert_false(_pool({R: 1, W: 3}).can_pay(_justice(1), 1), "control: white is not red")
	var pool := _pool({R: 1, W: 3})
	assert_true(pool.can_pay(_justice(1), 1, [], SUNGLASSES))
	var spent := pool.pay(_justice(1), 1, [], SUNGLASSES)
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(G, 0)), 0, "white as red is a {1}{R}: no green was paid")


# ---------------------------------------------------------- Celestial Dawn --

func test_white_pays_soul_burns_x_under_celestial_dawn() -> void:
	var pool := _pool({W: 7}, true)
	assert_true(pool.can_pay(_soul_burn(4)))
	assert_false(pool.can_pay(_soul_burn(5)))
	var spent := pool.pay(_soul_burn(4))
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(B, 0)), 0, "no black was spent on X")


func test_black_and_red_pay_no_x_under_celestial_dawn() -> void:
	# "You may spend other mana only as though it were colorless mana."
	assert_false(_pool({B: 4, R: 3}, true).can_pay(_soul_burn(1)))
	var pool := _pool({B: 3, W: 4}, true)
	assert_true(pool.can_pay(_soul_burn(3)), "black pays the {2}; white the {B} and X = 3")
	assert_false(pool.can_pay(_soul_burn(4)), "the third black pays no X")
	pool.pay(_soul_burn(3))
	assert_eq(pool.amount_of(B), 1)
	assert_eq(pool.amount_of(W), 0)


func test_white_pays_primitive_justices_extra_target_under_celestial_dawn() -> void:
	var pool := _pool({W: 4}, true)
	assert_true(pool.can_pay(_justice(1), 1))
	pool.pay(_justice(1), 1)
	assert_eq(pool.total(), 0)


# -------------------------------------------------------------- North Star --

func test_a_charge_pays_soul_burns_x_with_any_mana() -> void:
	var pool := _pool({U: 7})
	assert_false(pool.can_pay(_soul_burn(1)), "control: blue is not black or red")
	assert_true(pool.can_pay(_soul_burn(4), 0, [], [], true), "the X is in the mana cost")
	assert_false(pool.can_pay(_soul_burn(5), 0, [], [], true), "seven mana, eight asked")
	pool.pay(_soul_burn(4), 0, [], [], true)
	assert_eq(pool.total(), 0)


func test_a_charge_spends_the_real_black_on_x_first() -> void:
	var pool := _pool({B: 1, U: 6})
	var spent := pool.pay(_soul_burn(4), 0, [], [], true)
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(B, 0)), 1, "the charge pays the {B}; the black is on X")
	assert_eq(int(spent.get(U, 0)), 0, "blue spent as though black is not black")


func test_a_charge_does_not_reach_an_additional_cost() -> void:
	# "(Additional costs are still paid normally.)"
	assert_false(_pool({U: 4}).can_pay(_justice(1), 1, [], [], true),
		"the second target's red or green is no part of the mana cost")
	var pool := _pool({U: 3, G: 1})
	assert_true(pool.can_pay(_justice(1), 1, [], [], true), "the charge pays {1}{R}, the green the target")
	var spent := pool.pay(_justice(1), 1, [], [], true)
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(G, 0)), 1)


func test_a_charge_and_the_sunglasses_each_pay_their_part() -> void:
	var pool := _pool({U: 3, W: 1})
	assert_false(pool.can_pay(_justice(1), 1, [], [], true), "control: no Sunglasses")
	assert_true(pool.can_pay(_justice(1), 1, [], SUNGLASSES, true),
		"the charge pays {1}{R}; the white, as red, pays the target")


func test_a_discount_still_cannot_erase_the_printed_pip_under_a_charge() -> void:
	# {X}{2}{B} at X = 3 less {5}: the {2} and the X go, the {B} stays.
	var cost := _soul_burn(3)
	assert_false(_pool({}).can_pay(cost, -5, [], [], true))
	var pool := _pool({G: 1})
	assert_true(pool.can_pay(cost, -5, [], [], true))
	pool.pay(cost, -5, [], [], true)
	assert_eq(pool.total(), 0)


# ------------------------------------------------------------ a plain pool --

func test_a_plain_pool_pays_the_share_in_its_own_colours() -> void:
	assert_false(_pool({B: 1, G: 5}).can_pay(_soul_burn(1)))
	assert_false(_pool({B: 1, C: 5}).can_pay(_soul_burn(1)), "colorless is neither")
	var pool := _pool({B: 3, R: 2, C: 2})
	var spent := pool.pay(_soul_burn(4))
	assert_eq(pool.total(), 0)
	assert_eq(int(spent.get(B, 0)), 2)
	assert_eq(int(spent.get(R, 0)), 2)
