extends GameTest
## "SPEND ONLY BLACK AND/OR RED MANA ON X" UNDER "SPEND AS THOUGH"
## (campaign 2026-12-15b, fpool; the owner: "Soul Burn's X under North Star
## or Celestial Dawn is refused by the mana pool. - fix").
##
## The cards that let mana be spent as though it were another kind:
##  * Sunglasses of Urza — "You may spend white mana as though it were red
##    mana."
##  * North Star — "{4}, {T}: For one spell this turn, you may spend mana as
##    though it were mana of any type to pay that spell's mana cost.
##    (Additional costs are still paid normally.)"
##  * Celestial Dawn — "You may spend white mana as though it were mana of
##    any color. You may spend other mana only as though it were colorless
##    mana."
## The cards that say what may pay their X or a part of their cost:
##  * Soul Burn — "Spend only black and/or red mana on X."
##  * Drain Life — "Spend only black mana on X."
##  * Crimson Hellkite — "{X}, {T}: ... Spend only red mana on X."
##  * Crypt Rats — "{X}: ... Spend only black mana on X."
##  * Goblin Polka Band — "{2}, {T}, Pay {R} for each target".
##  * Primitive Justice — "As an additional cost to cast this spell, you may
##    pay {1}{R} and/or {1}{G} any number of times."
##
## THE RULE EVERY BOARD IS HELD TO is the owner's of 2026-12-15: the X
## window's `(max: N)` ([method MtgGame.max_x], and the LAN referee's
## `SgPayment.budget`) is exactly what the cast accepts. So each board is
## asked: the bound is the number worked out by hand beside it; a real cast
## at that X is paid, with the mana tapped during the cast (the plan a
## double-click runs) AND with every source tapped before it (the mana
## already floating); and a real cast at the next X is refused as unpaid
## with every source tapped.
##
## What the mana WAS never changes (CR 609.4b): Soul Burn's life counts the
## black really spent on X.


var _packs_on := false


func after_each() -> void:
	g = null
	_packs_on = false
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, false)


## Ice Age (Soul Burn), Alliances (Primitive Justice) and Mirage (Celestial
## Dawn, Crimson Hellkite, Crypt Rats) — switched on once a test: every
## switch rebuilds the card pool.
func _packs() -> void:
	if _packs_on:
		return
	_packs_on = true
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()


func _lands(card_name: String, count: int, pid := 0) -> Array:
	var out: Array = []
	for _n in count:
		out.append(put_battlefield(pid, card_name))
	return out


func _main() -> void:
	g.recalculate()
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 0)
	assert_eq(g.priority_player, 0)


## Mana already in the pool (a pool empties as a step ends, so the board is
## brought to the main phase first).
func _float(color: int, amount: int) -> void:
	_main()
	add_mana(0, color, amount)


func _charge() -> void:
	g.players[0].any_color_spells = 1


func _bill(card: CardInstance, index: int, x: int, targets: Array) -> Dictionary:
	return g.ability_payment(0, card, index, x) if index >= 0 \
		else g.spell_payment(0, card.data, x, maxi(targets.size(), 1), card, 0, targets)


func _submit(card: CardInstance, index: int, x: int, targets: Array) -> String:
	if index >= 0:
		return g.activate_ability(0, card, index, targets, x)
	return g.cast_spell(0, card, targets, x, 0)


## Tap every source that is still untapped, by hand.
func _tap_everything() -> void:
	var seen := {}
	for row in g.priced_rows(0, ManaPlanner.sources(g, 0)):
		if row[0] == null or row.size() > 8 or seen.has(row[0].id):
			continue
		seen[row[0].id] = true
		ManaPlanner.run_step(g, 0, ManaPlanner.step_of(row))


## Pay as a person's double-click does — the plan over the priced rows, run
## inside the announcement — and submit.
func _plan_and_submit(card: CardInstance, index: int, x: int, targets: Array) -> String:
	var bill := _bill(card, index, x, targets)
	var cost: ManaCost = bill["cost"]
	var extra := int(bill["extra"])
	var usage: Array = bill["usage"]
	var rows: Array = g.priced_rows(0, ManaPlanner.sources(g, 0))
	var plan := g.counted_plan(0, ManaPlanner.plan_from(rows, cost, extra, usage), rows, cost, extra, usage)
	g.begin_announcement(0)
	ManaPlanner.run_plan(g, 0, plan, cost, extra, usage)
	return _submit(card, index, x, targets)


func _made(build: Callable) -> Dictionary:
	before_each()
	_packs()
	var made: Dictionary = build.call()
	_main()
	return made


## One board, built by [param build] (it returns `{card, index, targets}`)
## on a fresh game each time it is asked. [param want] is the X window's
## number; [param castable] false for a board that cannot pay even X = 0.
func _check(label: String, build: Callable, want: int, castable := true) -> void:
	var made := _made(build)
	var card: CardInstance = made["card"]
	var index := int(made.get("index", -1))
	var targets: Array = made.get("targets", [])
	var kind := "spell" if index < 0 else "ability"
	assert_eq(g.max_x(0, card, index, 0), want, "%s: the engine's bound" % label)
	assert_eq(SgPayment.budget(g, 0, card, kind, maxi(index, 0), ManaPlanner.sources(g, 0), 1, 0),
		want, "%s: the LAN referee's budget" % label)
	if castable:
		# 1. Tapped during the cast: the double-click's plan.
		assert_eq(_plan_and_submit(card, index, want, targets), "",
			"%s: a real cast at X = %d is paid by the plan" % [label, want])
		# 2. Floating before the cast: every source tapped by hand first.
		made = _made(build)
		card = made["card"]
		targets = made.get("targets", [])
		_tap_everything()
		assert_eq(g.max_x(0, card, index, 0), want, "%s: the bound with the mana floating" % label)
		assert_eq(SgPayment.budget(g, 0, card, kind, maxi(index, 0), ManaPlanner.sources(g, 0), 1, 0),
			want, "%s: the referee's budget with the mana floating" % label)
		assert_eq(_submit(card, index, want, targets), "",
			"%s: a real cast at X = %d is paid from the floating mana" % [label, want])
	# 3. The next X, with every source tapped.
	made = _made(build)
	card = made["card"]
	targets = made.get("targets", [])
	_tap_everything()
	var why := _submit(card, index, want + 1 if castable else 0, targets)
	assert_true(MtgGame.is_unpaid_refusal(why),
		"%s: X = %d is refused as unpaid with every source tapped (got '%s')" % [
			label, want + 1 if castable else 0, why])


func _at_player(card: CardInstance, pid := 1) -> Dictionary:
	return {"card": card, "targets": [TargetRef.player(pid)]}


func _burn() -> Dictionary:
	return _at_player(give_hand(0, "Soul Burn"))


# ============================================================== Soul Burn ==

func test_soul_burn_with_no_such_effect() -> void:
	_check("three Swamps, two Mountains and three Forests", func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Mountain", 2)
		_lands("Forest", 3)
		return _burn(), 4)
	_check("seven Islands and a Swamp", func() -> Dictionary:
		_lands("Island", 7)
		_lands("Swamp", 1)
		return _burn(), 0)
	_check("seven Islands", func() -> Dictionary:
		_lands("Island", 7)
		return _burn(), 0, false)


func test_soul_burn_under_a_north_star_charge() -> void:
	# THE OWNER'S BOARD: seven Islands and a charge. The X is part of the
	# mana cost, so the charge pays it: {2}{B} and X = 4.
	_check("seven Islands and a charge", func() -> Dictionary:
		_lands("Island", 7)
		_charge()
		return _burn(), 4)
	_check("three Swamps, four Islands and a charge", func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Island", 4)
		_charge()
		return _burn(), 4)
	_check("three blue floating, four Islands and a charge", func() -> Dictionary:
		_lands("Island", 4)
		_charge()
		_float(Mtg.ManaColor.U, 3)
		return _burn(), 4)
	_check("seven colorless floating and a charge", func() -> Dictionary:
		_charge()
		_float(Mtg.ManaColor.C, 7)
		return _burn(), 4)
	_check("two Islands and a charge", func() -> Dictionary:
		_lands("Island", 2)
		_charge()
		return _burn(), 0, false)


func test_soul_burn_under_celestial_dawn() -> void:
	# Every land is a Plains; white is spent as though it were black.
	_check("two of each basic under Celestial Dawn", func() -> Dictionary:
		for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
			_lands(land, 2)
		put_battlefield(0, "Celestial Dawn")
		return _burn(), 7)
	# Black mana is spent "only as though it were colorless": it pays the
	# {2} and no X. Three black and four white: {2} black, {B} and X = 3 white.
	_check("three black floating and four lands under Celestial Dawn", func() -> Dictionary:
		_lands("Swamp", 4)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.B, 3)
		return _burn(), 3)
	_check("three white floating and two lands under Celestial Dawn", func() -> Dictionary:
		_lands("Swamp", 2)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.W, 3)
		return _burn(), 2)
	_check("seven white floating under Celestial Dawn", func() -> Dictionary:
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.W, 7)
		return _burn(), 4)
	_check("seven black floating under Celestial Dawn", func() -> Dictionary:
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.B, 7)
		return _burn(), 0, false)


func test_soul_burn_under_sunglasses_of_urza() -> void:
	# White is spent as though it were red, and red pays the X.
	_check("a Swamp, five Plains and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 1)
		_lands("Plains", 5)
		put_battlefield(0, "Sunglasses of Urza")
		return _burn(), 3)
	_check("three Swamps, three Plains and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Plains", 3)
		put_battlefield(0, "Sunglasses of Urza")
		return _burn(), 3)
	_check("three white floating, three Swamps and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 3)
		put_battlefield(0, "Sunglasses of Urza")
		_float(Mtg.ManaColor.W, 3)
		return _burn(), 3)
	_check("a Swamp, two Plains, three Forests and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 1)
		_lands("Plains", 2)
		_lands("Forest", 3)
		put_battlefield(0, "Sunglasses of Urza")
		return _burn(), 2)
	# The {B} is black's alone: white as red does not pay it.
	_check("six Plains and the Sunglasses", func() -> Dictionary:
		_lands("Plains", 6)
		put_battlefield(0, "Sunglasses of Urza")
		return _burn(), 0, false)


func test_soul_burn_under_a_charge_and_celestial_dawn() -> void:
	# White pays all of it as it stands: the charge is not needed, and a
	# charge that is not needed is not spent.
	var made := _made(func() -> Dictionary:
		_lands("Island", 7)
		put_battlefield(0, "Celestial Dawn")
		_charge()
		return _burn())
	var burn: CardInstance = made["card"]
	assert_eq(g.max_x(0, burn), 4)
	assert_eq(_plan_and_submit(burn, -1, 4, made["targets"]), "")
	assert_eq(g.players[0].any_color_spells, 1, "the charge waits for a spell that needs it")


func test_soul_burns_x_through_a_celestial_prism() -> void:
	# A Swamp, four Islands and a Celestial Prism ("{2}, {T}: Add one mana of
	# any color"): the Swamp is the {B}, two Islands the {2}, and the other
	# two buy a black from the Prism for X = 1. The window's second judge
	# (the pool with every land tapped, which left the Prism out) said 0.
	var build := func() -> Dictionary:
		_lands("Swamp", 1)
		_lands("Island", 4)
		put_battlefield(0, "Celestial Prism")
		return _burn()
	var made := _made(build)
	var burn: CardInstance = made["card"]
	assert_eq(g.max_x(0, burn), 1)
	assert_eq(SgPayment.budget(g, 0, burn, "spell", 0, ManaPlanner.sources(g, 0), 1, 0), 1)
	assert_eq(_plan_and_submit(burn, -1, 1, made["targets"]), "", "X = 1 is paid through the Prism")
	assert_eq(g.players[0].mana_pool.total(), 0)
	made = _made(build)
	var next := _plan_and_submit(made["card"], -1, 2, made["targets"])
	assert_true(MtgGame.is_unpaid_refusal(next), "X = 2 is not (got '%s')" % next)


# ------------------------------------------- the life is for real black only --

func _life_after(build: Callable, x: int, by_hand: bool) -> Array:
	var made := _made(build)
	var burn: CardInstance = made["card"]
	if by_hand:
		_tap_everything()
		assert_ok(g.cast_spell(0, burn, made["targets"], x))
	else:
		assert_ok(_plan_and_submit(burn, -1, x, made["targets"]))
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left floating")
	resolve_stack()
	return [g.players[0].life, g.players[1].life]


func test_blue_spent_as_though_black_gains_no_life() -> void:
	# CR 609.4b: the charge changes how the cost may be paid, not what mana
	# was spent. "Not more than the amount of {B} spent on X": none.
	for by_hand in [false, true]:
		var life := _life_after(func() -> Dictionary:
			_lands("Island", 7)
			_charge()
			return _burn(), 4, by_hand)
		assert_eq(life, [20, 16], "four damage, no life (by hand: %s)" % by_hand)


func test_real_black_spent_on_x_under_a_charge_gains_its_life() -> void:
	# Three Swamps, four Islands, a charge, X = 4: the charge pays the {B}
	# with an Island, so all three black are on X.
	for by_hand in [false, true]:
		var life := _life_after(func() -> Dictionary:
			_lands("Swamp", 3)
			_lands("Island", 4)
			_charge()
			return _burn(), 4, by_hand)
		assert_eq(life, [23, 16], "by hand: %s" % by_hand)


func test_white_spent_as_though_black_gains_no_life_under_celestial_dawn() -> void:
	var life := _life_after(func() -> Dictionary:
		_lands("Swamp", 7)
		put_battlefield(0, "Celestial Dawn")
		return _burn(), 4, false)
	assert_eq(life, [20, 16])


func test_white_spent_as_red_gains_no_life_and_real_black_does() -> void:
	# Three Swamps, three Plains, the Sunglasses, X = 3: one black is the
	# {B}, two black and a white (as red) are the X.
	var life := _life_after(func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Plains", 3)
		put_battlefield(0, "Sunglasses of Urza")
		return _burn(), 3, true)
	assert_eq(life, [22, 17])


func test_a_charge_that_paid_soul_burn_is_spent_and_one_that_was_not_needed_is_kept() -> void:
	var made := _made(func() -> Dictionary:
		_lands("Island", 7)
		_charge()
		return _burn())
	assert_ok(_plan_and_submit(made["card"], -1, 4, made["targets"]))
	assert_eq(g.players[0].any_color_spells, 0, "the charge paid for it")
	made = _made(func() -> Dictionary:
		_lands("Swamp", 7)
		_charge()
		return _burn())
	_tap_everything()
	assert_ok(g.cast_spell(0, made["card"], made["targets"], 4))
	assert_eq(g.players[0].any_color_spells, 1, "seven black pay it as it stands")


# ============================================ the other cards, the same way ==

func _drain() -> Dictionary:
	return _at_player(give_hand(0, "Drain Life"))


func test_drain_life_spend_only_black_mana_on_x() -> void:
	_check("three Swamps and three Mountains", func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Mountain", 3)
		return _drain(), 2)
	_check("six Islands and a charge", func() -> Dictionary:
		_lands("Island", 6)
		_charge()
		return _drain(), 4)
	# The Sunglasses make white red, never black.
	_check("two Swamps, four Plains and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 2)
		_lands("Plains", 4)
		put_battlefield(0, "Sunglasses of Urza")
		return _drain(), 1)
	_check("six lands under Celestial Dawn", func() -> Dictionary:
		_lands("Swamp", 6)
		put_battlefield(0, "Celestial Dawn")
		return _drain(), 4)
	_check("three black floating and three lands under Celestial Dawn", func() -> Dictionary:
		_lands("Swamp", 3)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.B, 3)
		return _drain(), 2)
	_check("three white floating and three lands under Celestial Dawn", func() -> Dictionary:
		_lands("Swamp", 3)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.W, 3)
		return _drain(), 4)


func _hellkite() -> Dictionary:
	var bears := put_battlefield(1, "Grizzly Bears")
	return {"card": put_battlefield(0, "Crimson Hellkite"), "index": 0, "targets": [TargetRef.card(bears)]}


func test_crimson_hellkite_spend_only_red_mana_on_x() -> void:
	_check("two Mountains and two Plains", func() -> Dictionary:
		_lands("Mountain", 2)
		_lands("Plains", 2)
		return _hellkite(), 2)
	_check("four Plains and the Sunglasses", func() -> Dictionary:
		_lands("Plains", 4)
		put_battlefield(0, "Sunglasses of Urza")
		return _hellkite(), 4)
	# A charge is for a spell: an ability's X stays red.
	_check("a Mountain, three Islands and a charge", func() -> Dictionary:
		_lands("Mountain", 1)
		_lands("Island", 3)
		_charge()
		return _hellkite(), 1)
	_check("four lands under Celestial Dawn", func() -> Dictionary:
		_lands("Mountain", 4)
		put_battlefield(0, "Celestial Dawn")
		return _hellkite(), 4)
	_check("two white and two red floating and two lands under Celestial Dawn", func() -> Dictionary:
		_lands("Mountain", 2)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.W, 2)
		add_mana(0, Mtg.ManaColor.R, 2)
		return _hellkite(), 4)


func _rats() -> Dictionary:
	return {"card": put_battlefield(0, "Crypt Rats"), "index": 0}


func test_crypt_rats_spend_only_black_mana_on_x() -> void:
	_check("three Swamps and two Plains", func() -> Dictionary:
		_lands("Swamp", 3)
		_lands("Plains", 2)
		return _rats(), 3)
	_check("a Swamp, four Plains and the Sunglasses", func() -> Dictionary:
		_lands("Swamp", 1)
		_lands("Plains", 4)
		put_battlefield(0, "Sunglasses of Urza")
		return _rats(), 1)
	_check("a Swamp, three Islands and a charge", func() -> Dictionary:
		_lands("Swamp", 1)
		_lands("Island", 3)
		_charge()
		return _rats(), 1)
	_check("four lands under Celestial Dawn", func() -> Dictionary:
		_lands("Island", 4)
		put_battlefield(0, "Celestial Dawn")
		return _rats(), 4)


func _band() -> Dictionary:
	_lands("Grizzly Bears", 4, 1)
	return {"card": put_battlefield(0, "Goblin Polka Band"), "index": 0}


func test_goblin_polka_band_pay_red_for_each_target() -> void:
	_check("two Mountains and three Plains", func() -> Dictionary:
		_lands("Mountain", 2)
		_lands("Plains", 3)
		return _band(), 2)
	_check("five Plains and the Sunglasses", func() -> Dictionary:
		_lands("Plains", 5)
		put_battlefield(0, "Sunglasses of Urza")
		return _band(), 3)
	_check("a Mountain, four Islands and a charge", func() -> Dictionary:
		_lands("Mountain", 1)
		_lands("Island", 4)
		_charge()
		return _band(), 1)
	_check("five lands under Celestial Dawn", func() -> Dictionary:
		_lands("Island", 5)
		put_battlefield(0, "Celestial Dawn")
		return _band(), 3)


func test_an_ordinary_x_under_celestial_dawn_counts_every_floating_unit() -> void:
	# Disintegrate, {X}{R}: the one land's white pays the {R}; the two black
	# and the two colorless floating pay X = 4, each "as though it were
	# colorless". (A black unit listed as colorless shared its plan key
	# with the colorless unit of the same number: the plan counted two.)
	_check("two black and two colorless floating and a land under Celestial Dawn", func() -> Dictionary:
		_lands("Island", 1)
		put_battlefield(0, "Celestial Dawn")
		_float(Mtg.ManaColor.B, 2)
		add_mana(0, Mtg.ManaColor.C, 2)
		return _at_player(give_hand(0, "Disintegrate")), 4)


# ======================================================= Primitive Justice ==

## Primitive Justice at [param count] artifacts of the opponent's:
## `[could the plan pay it, the cast's answer with the plan's taps, the
## cast's answer with every source tapped, the caster's life once it
## resolved (-1 if refused), the charges left]`.
func _justice(build: Callable, count: int) -> Array:
	var out: Array = []
	for by_hand in [false, true]:
		before_each()
		_packs()
		build.call()
		var targets: Array = []
		for card_name in ["Sol Ring", "Jayemdae Tome", "Ornithopter"].slice(0, count):
			targets.append(TargetRef.card(put_battlefield(1, card_name)))
		var spell := give_hand(0, "Primitive Justice")
		_main()
		var bill := g.spell_payment(0, spell.data, 0, count, spell, 0, targets)
		if by_hand:
			_tap_everything()
			out.append(g.cast_spell(0, spell, targets))
		else:
			var plan := ManaPlanner.plan(g, 0, bill["cost"], int(bill["extra"]), bill["usage"])
			out.append(not plan.is_empty())
			g.begin_announcement(0)
			ManaPlanner.run_plan(g, 0, plan, bill["cost"], int(bill["extra"]), bill["usage"])
			out.append(g.cast_spell(0, spell, targets))
			g.end_announcement(0)
	var life := -1
	if out[2] == "":
		resolve_stack()
		life = g.players[0].life
	out.append(life)
	out.append(g.players[0].any_color_spells)
	return out


func test_primitive_justice_with_no_such_effect() -> void:
	var paid := _justice(func() -> void:
		_lands("Mountain", 1)
		_lands("Forest", 3), 2)
	assert_eq(paid, [true, "", "", 21, 0], "{1}{R} and {1}{G}: one life")
	var white := _justice(func() -> void:
		_lands("Mountain", 1)
		_lands("Plains", 3), 2)
	assert_false(white[0], "white pays no red or green: no plan")
	assert_true(MtgGame.is_unpaid_refusal(white[1]) and MtgGame.is_unpaid_refusal(white[2]))


func test_primitive_justice_under_sunglasses_of_urza() -> void:
	# White as red pays "{1}{R}" for the second artifact: no life in it.
	var paid := _justice(func() -> void:
		_lands("Mountain", 1)
		_lands("Plains", 3)
		put_battlefield(0, "Sunglasses of Urza"), 2)
	assert_eq(paid, [true, "", "", 20, 0])
	var three := _justice(func() -> void:
		_lands("Plains", 6)
		put_battlefield(0, "Sunglasses of Urza"), 3)
	assert_eq(three, [true, "", "", 20, 0], "six Plains: {1}{R} three times")


func test_primitive_justice_under_celestial_dawn() -> void:
	# White as though green pays "{1}{G}": "you gain 1 life" for each.
	var paid := _justice(func() -> void:
		_lands("Island", 6)
		put_battlefield(0, "Celestial Dawn"), 3)
	assert_eq(paid, [true, "", "", 22, 0])


func test_a_charge_pays_primitive_justices_mana_cost_and_no_additional_cost() -> void:
	# "(Additional costs are still paid normally.)" One artifact: the charge
	# pays {1}{R} with Islands.
	var one := _justice(func() -> void:
		_lands("Island", 4)
		_charge(), 1)
	assert_eq(one, [true, "", "", 20, 0])
	# Two: the second's red or green is an additional cost, and blue is
	# neither. No plan offers what the cast refuses.
	var two := _justice(func() -> void:
		_lands("Island", 4)
		_charge(), 2)
	assert_false(two[0], "no plan: nothing is offered that the cast refuses")
	assert_true(MtgGame.is_unpaid_refusal(two[1]) and MtgGame.is_unpaid_refusal(two[2]))
	assert_eq(two[4], 1, "and the charge is kept")
	# Two, with a Forest: the charge pays {1}{R}, the Forest the second.
	var forest := _justice(func() -> void:
		_lands("Island", 3)
		_lands("Forest", 1)
		_charge(), 2)
	assert_eq(forest, [true, "", "", 21, 0])
	# Real red and green all the way: the charge is not needed.
	var plain := _justice(func() -> void:
		_lands("Mountain", 1)
		_lands("Forest", 3)
		_charge(), 2)
	assert_eq(plain, [true, "", "", 21, 1], "a charge that is not needed is kept")


func test_a_source_that_makes_two_pays_the_second_artifact_and_more_beside_a_charge() -> void:
	# A Forest and an Island under a Mana Flare, and a charge: the Forest's
	# two green are the second artifact's {G} and one generic, the Island's
	# two blue the {R} (the charge) and the other generic.
	var paid := _justice(func() -> void:
		_lands("Forest", 1)
		_lands("Island", 1)
		put_battlefield(1, "Mana Flare")
		_charge(), 2)
	assert_eq(paid, [true, "", "", 21, 0])
	# Without the Forest nothing pays the second artifact.
	var blue := _justice(func() -> void:
		_lands("Island", 2)
		put_battlefield(1, "Mana Flare")
		_charge(), 2)
	assert_false(blue[0])
	assert_true(MtgGame.is_unpaid_refusal(blue[1]) and MtgGame.is_unpaid_refusal(blue[2]))


func test_a_charge_and_the_sunglasses_pay_primitive_justice_between_them() -> void:
	var paid := _justice(func() -> void:
		_lands("Island", 3)
		_lands("Plains", 1)
		put_battlefield(0, "Sunglasses of Urza")
		_charge(), 2)
	assert_eq(paid, [true, "", "", 20, 0], "the charge {1}{R}; the white, as red, the second artifact")


# ================================================================ the sweep ==

## The largest X the rules let [param card_name] be cast for from the mana
## [param n] (`{colour: count}`, every source tapped), worked out without
## the engine; -1 when not even X = 0 is paid.
func _by_the_rules(card_name: String, n: Dictionary, sunglasses: bool, charge: bool, dawn: bool) -> int:
	var total := 0
	for color in n:
		total += int(n[color])
	var white := int(n.get(Mtg.ManaColor.W, 0))
	var black := int(n.get(Mtg.ManaColor.B, 0))
	var red := int(n.get(Mtg.ManaColor.R, 0))
	var generic := 2 if card_name == "Soul Burn" else 1
	# The mana that may pay the {B}, and the mana that may pay the X.
	var pays_pip := white if dawn else black
	var pays_x := pays_pip
	if card_name == "Soul Burn" and not dawn:
		pays_x += red + (white if sunglasses else 0)
	var best := -1
	if pays_pip >= 1 and total >= 1 + generic:
		best = mini(pays_x - 1, total - 1 - generic)
	if charge and total >= 1 + generic:
		best = maxi(best, total - 1 - generic)
	return best


func test_the_bound_is_what_the_rules_pay_on_every_board_of_a_sweep() -> void:
	_packs()
	var boards := 0
	var wrong: Array = []
	for card_name in ["Soul Burn", "Drain Life"]:
		for effects in 8:
			var sunglasses := (effects & 1) != 0
			var charge := (effects & 2) != 0
			var dawn := (effects & 4) != 0
			for lands in [[0, 0, 1, 0], [2, 0, 1, 0], [0, 3, 0, 0], [2, 2, 0, 1], [1, 0, 3, 2], [3, 1, 2, 0]]:
				for floating in [{}, {Mtg.ManaColor.W: 1, Mtg.ManaColor.B: 1, Mtg.ManaColor.C: 1},
						{Mtg.ManaColor.R: 2, Mtg.ManaColor.U: 1}]:
					boards += 1
					var build := func() -> Dictionary:
						var names := ["Plains", "Island", "Swamp", "Mountain"]
						for i in 4:
							_lands(names[i], int(lands[i]))
						if sunglasses:
							put_battlefield(0, "Sunglasses of Urza")
						if dawn:
							put_battlefield(0, "Celestial Dawn")
						if charge:
							_charge()
						for color in floating:
							_float(int(color), int(floating[color]))
						return _at_player(give_hand(0, card_name))
					var label := "%s %s%s%s lands %s floating %s" % [card_name,
						"S" if sunglasses else "-", "N" if charge else "-", "D" if dawn else "-",
						str(lands), str(floating)]
					var made := _made(build)
					var card: CardInstance = made["card"]
					var window := g.max_x(0, card)
					var referee := SgPayment.budget(g, 0, card, "spell", 0, ManaPlanner.sources(g, 0), 1, 0)
					var planned := _plan_and_submit(card, -1, window, made["targets"])
					made = _made(build)
					card = made["card"]
					_tap_everything()
					var pool := {}
					for color in Mtg.ManaColor.values():
						pool[color] = g.players[0].mana_pool.amount_of(color)
					var rules := _by_the_rules(card_name, pool, sunglasses, charge, dawn)
					var next := g.cast_spell(0, card, made["targets"], maxi(rules, 0) + 1)
					var at := g.cast_spell(0, card, made["targets"], maxi(rules, 0))
					var ok := window == maxi(rules, 0) and referee == window \
						and MtgGame.is_unpaid_refusal(next) \
						and (at == "" and planned == "" if rules >= 0
							else MtgGame.is_unpaid_refusal(at) and MtgGame.is_unpaid_refusal(planned))
					if not ok:
						wrong.append("%s: window %d, referee %d, the rules %d, plan's cast '%s', cast '%s', next '%s'" % [
							label, window, referee, rules, planned, at, next])
	assert_eq(boards, 288)
	assert_eq(wrong.size(), 0, "%d of %d boards apart:\n%s" % [wrong.size(), boards, "\n".join(wrong.slice(0, 12))])
