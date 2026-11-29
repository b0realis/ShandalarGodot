extends RefCounted
## THE MANA AN {X} WAS PAID WITH — for the cards that ask (Illusionary
## Mask: "a creature card in your hand whose mana cost could be paid by
## some amount of, or all of, the mana you spent on {X}").
##
## Three small pieces, all opt-in per ability, none of them state of their
## own:
##  - THE RECORD ([member ActivatedAbility.record_mana_spent]):
##    [method MtgGame.activate_ability] reads the payer's spendable mana
##    before and after it pays and notes the difference —
##    `{Mtg.ManaColor: count}` — on the activation's own cost record as
##    `_mana_spent` ([member StackItem.cost_paid], read back with
##    [method MtgGame.cost_paid]). Quiet: nobody is asked anything. It is
##    the key and the shape the mana-storage lands' asked-for record has
##    ([member ActivatedAbility.capture_mana_spent]), so it travels
##    wherever a stack item travels, as theirs does.
##  - THE TEST ([method could_pay]): could that mana pay this cost?
##  - THE BILL ([member ActivatedAbility.x_payment_shapes], [method shape]):
##    an {X} is generic mana, and the auto-payer — the duel screen's
##    auto-tap, the computer, a triggered payment — would spend whatever
##    is nearest. An ability that cares names the coloured costs it would
##    like the X to cover, best first, and [method MtgGame.ability_payment]
##    quotes the first one the payer can meet AS the bill: `{W}{W}` plus
##    three more for an X of 5 with a Serra Angel in hand. Every payer
##    already plans and pays that bill, so every payer taps the Plains.
##
## FAIR PLAY (CONTRIBUTING.md rule 8): a shaped bill is derived from the
## payer's own hand. [method MtgGame.ability_payment] is the payer's own
## question; a strategy asking it about the OTHER seat's ability must ask
## at X = 0, where nothing is ever shaped.


## What left the pool: [param before] minus [param after], both
## [method ManaPool._spendable] views of one payment.
static func spent(before: Dictionary, after: Dictionary) -> Dictionary:
	var out := {}
	for color in before:
		var gone := int(before[color]) - int(after.get(color, 0))
		if gone > 0:
			out[color] = gone
	return out


## Could [param mana] (`{Mtg.ManaColor: count}`) — some of it, or all —
## pay [param cost] for [param pid]? Under the seat's own spending rules
## (Celestial Dawn, the Sunglasses of Urza), an {X} in the cost at 0.
static func could_pay(game: MtgGame, pid: int, mana: Dictionary, cost: ManaCost) -> bool:
	var own: ManaPool = game.players[pid].mana_pool
	var pool := ManaPool.new()
	pool.spend_as_any = own.spend_as_any
	pool.colorless_only = own.colorless_only
	for color in mana:
		pool.add(int(color), int(mana[color]))
	return pool.can_pay(cost, 0, [], game.players[pid].mana_substitutions)


## The bill for [param ability]'s {X}: `[cost, extra]`, as
## [method MtgGame.ability_payment] hands them out. [param base] and
## [param extra] are the plain bill (the X is in [param extra], as generic
## mana). The total is never changed, only which of it must be coloured.
##
## In order: (1) the first wanted shape the FLOATING mana pays as it is;
## (2) the plain bill, if the floating mana pays that — mana a player
## floated by hand is spent as floated, never topped up from the lands for
## a better shape; (3) the first wanted shape the seat's sources can be
## tapped for; (4) the plain bill. The pool the auto-payer leaves behind
## under (3) answers (1) with the same shape when the activation is paid,
## so the plan and the payment agree.
static func shape(game: MtgGame, pid: int, inst: CardInstance,
		ability: ActivatedAbility, x_value: int, base: ManaCost, extra: int) -> Array:
	var plain: Array = [base, extra]
	if x_value <= 0 or extra <= 0 or not base.colored.is_empty() or base.restricted_x_amount > 0:
		return plain
	var wanted: Array = ability.x_payment_shapes.call(game, pid, inst, x_value)
	if wanted.is_empty():
		return plain
	var shapes: Array = []
	var seen := {}
	for want: ManaCost in wanted:
		var pips := 0
		for color in want.colored:
			pips += int(want.colored[color])
		if pips <= 0 or pips > extra or pips > x_value or seen.has(str(want.colored)):
			continue
		seen[str(want.colored)] = true
		var cost := base
		for color in want.colored:
			cost = cost.plus_colored(int(color), int(want.colored[color]))
		cost.has_x = base.has_x
		cost.x_count = base.x_count
		shapes.append([cost, extra - pips])
	var pool: ManaPool = game.players[pid].mana_pool
	var usage: Array = game.ability_mana_usage_keys(inst)
	var subs: Array = game.players[pid].mana_substitutions
	for row in shapes:
		if pool.can_pay(row[0], int(row[1]), usage, subs):
			return row
	if shapes.is_empty() or pool.can_pay(base, extra, usage, subs):
		return plain
	var sources: Array = ManaPlanner.sources(game, pid)
	for row in shapes:
		if not ManaPlanner.plan_from(sources, row[0], int(row[1]), usage).is_empty():
			return row
	return plain
