extends GameTest
## MANA ALREADY FLOATING, SPENT WIDENED (campaign 2026-12-11, fcpay C2).
##
## Sunglasses of Urza: "You may spend white mana as though it were red mana."
## North Star: "For one spell this turn, you may spend mana as though it were
## mana of any type to pay that spell's mana cost." Since 2026-12-10 the
## planner listed an UNTAPPED source widened that way, but mana already
## floating kept its own colour in a plan: a floating white and an untapped
## Mountain for {R}{R} under the Sunglasses lit nothing, and the auto-cast
## and the computer could not plan it. A floating unit is now listed once per
## colour it may pay as, every row of it under one key, so a plan spends the
## unit once, in whichever colour the bill wants.
##
## And the Sunglasses are every payment's: an upkeep, an echo, an "unless"
## cost (`MtgGame.try_pay`) spends a floating white as red and taps a Plains
## for a red pip, for the computer and a person alike. North Star stays a
## SPELL's.
##
## NEVER OVER-REPORT: whatever the highlight lights, the plan's taps cover
## the bill the engine then demands (the sweep below).


## A resolution that asks its controller to pay [member cost_text].
class TollEffect extends EffectBase:
	var cost_text := "{R}"
	var results: Array = []

	func resolve(game: MtgGame, _source: CardInstance, controller: int,
			_target: TargetRef, _x_value: int = 0) -> void:
		results.append(game.try_pay(controller, ManaCost.parse(cost_text)))

	func describe() -> String:
		return "asks its controller to pay"


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)


func _main() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 0)


## Seat 0 activates a real North Star and lets it resolve: one charge.
func _charge_north_star() -> void:
	var star := put_battlefield(0, "North Star")
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_ok(g.activate_ability(0, star, 0, []))
	resolve_stack()
	assert_eq(g.players[0].any_color_spells, 1)


func _synthetic(cost_text: String, artifact := false) -> CardInstance:
	var kind := Mtg.CardType.CREATURE | (Mtg.CardType.ARTIFACT if artifact else 0)
	var data := CardData.new("Bill " + cost_text, cost_text, kind).pt(1, 1)
	return give_synthetic(0, data)


## THE AUTO-CAST, as the duel screen and the LAN autopay run it.
func _auto_cast(inst: CardInstance) -> String:
	var payment := g.spell_payment(0, inst.data, 0, 0, inst)
	if not g.can_afford(0, inst.data, inst):
		var plan := ManaPlanner.plan(g, 0, payment["cost"], int(payment["extra"]), payment["usage"])
		if plan.is_empty():
			return "no plan"
		ManaPlanner.run_plan(g, 0, plan, payment["cost"], int(payment["extra"]), payment["usage"])
	return g.cast_spell(0, inst, [])


## Seat 0 casts a toll of [param cost_text] and it resolves.
func _toll(cost_text: String) -> TollEffect:
	var effect := TollEffect.new()
	effect.cost_text = cost_text
	var data := CardData.new("Toll Test", "{0}", Mtg.CardType.INSTANT).spell(effect)
	var spell := give_synthetic(0, data)
	assert_ok(g.cast_spell(0, spell, []))
	resolve_stack()
	return effect


# ---------------------------------------------- Sunglasses, floating white --

func test_a_floating_white_pays_a_red_pip_beside_an_untapped_mountain() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	add_mana(0, Mtg.ManaColor.W, 1)
	var two := _synthetic("{R}{R}")
	assert_false(g.can_afford(0, two.data, two), "the pool alone is one red")
	assert_true(g.could_afford(0, two.data, {}, two), "the white as red, the Mountain's red")
	assert_ok(_auto_cast(two))
	assert_eq(two.zone, Mtg.Zone.STACK)
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left over")


func test_without_sunglasses_a_floating_white_is_white() -> void:
	_main()
	put_battlefield(0, "Mountain")
	add_mana(0, Mtg.ManaColor.W, 1)
	var two := _synthetic("{R}{R}")
	assert_false(g.could_afford(0, two.data, {}, two))


func test_one_floating_unit_pays_one_pip() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	add_mana(0, Mtg.ManaColor.W, 1)
	var both := _synthetic("{R}{W}")
	assert_false(g.could_afford(0, both.data, {}, both), "one white, never two pips")
	put_battlefield(0, "Plains")
	assert_true(g.could_afford(0, both.data, {}, both), "the floating white and a Plains")
	assert_ok(_auto_cast(both))
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_floating_red_never_pays_a_white_pip() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Plains")
	add_mana(0, Mtg.ManaColor.R, 1)
	var two := _synthetic("{W}{W}")
	assert_false(g.could_afford(0, two.data, {}, two), "the substitution runs one way")


func test_the_computer_casts_with_a_floating_white() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Island")
	add_mana(0, Mtg.ManaColor.W, 1)
	var minotaur := give_hand(0, "Hurloon Minotaur")   # {1}{R}{R}
	assert_true(g.could_afford(0, minotaur.data, {}, minotaur))
	var pilot := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, pilot)
	var guard := 0
	while minotaur.zone == Mtg.Zone.HAND and guard < 6 and g.priority_player == 0 \
			and g.current_step() == Mtg.Step.MAIN1:
		pilot.act(g)
		guard += 1
	assert_ne(minotaur.zone, Mtg.Zone.HAND, "the computer cast the Minotaur")


func test_the_owed_sum_counts_a_floating_unit_once() -> void:
	# The by-hand chooser's "left to pay": a floating white is one unit,
	# not a white and a red.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	add_mana(0, Mtg.ManaColor.W, 1)
	var rows := ManaPlanner.sources(g, 0)
	var owed := ManaPlanner._owed_after_floating(ManaCost.parse("{1}{R}"), 0, rows, [])
	assert_eq(int(owed["generic"]) + (owed["pips"] as Dictionary).size(), 1,
		"one of the two still owed: %s" % str(owed))


# ------------------------------------------------- North Star, floating --

func test_a_charge_spends_floating_mana_as_any_colour() -> void:
	_main()
	_charge_north_star()
	put_battlefield(0, "Forest")
	add_mana(0, Mtg.ManaColor.U, 1)
	var two := _synthetic("{G}{G}")
	assert_true(g.could_afford(0, two.data, {}, two), "the blue as green, the Forest's green")
	assert_ok(_auto_cast(two))
	assert_eq(g.players[0].any_color_spells, 0, "the charge was spent on it")


func test_the_charge_is_for_spells_only_floating_too() -> void:
	_main()
	_charge_north_star()
	put_battlefield(0, "Forest")
	add_mana(0, Mtg.ManaColor.U, 1)
	assert_false(g.can_afford_cost(0, ManaCost.parse("{G}{G}")), "a triggered payment")
	var dragon := put_battlefield(0, "Shivan Dragon")
	assert_true(ManaPlanner.plan(g, 0, ManaCost.parse("{G}{G}"), 0,
		g.ability_mana_usage_keys(dragon)).is_empty(), "an ability")


func test_restricted_floating_mana_stays_restricted_under_a_charge() -> void:
	# Mishra's Workshop's mana (CR 106.6) pays an artifact spell only, as
	# any colour under the charge — never a creature that is no artifact.
	_main()
	_charge_north_star()
	put_battlefield(0, "Forest")
	g.players[0].mana_pool.add_restricted(Mtg.ManaColor.C, 1, "artifact")
	var plain := _synthetic("{G}{G}")
	assert_false(g.could_afford(0, plain.data, {}, plain))
	var golem := _synthetic("{G}{G}", true)
	assert_true(g.could_afford(0, golem.data, {}, golem))
	assert_ok(_auto_cast(golem))


# ---------------------------------- Sunglasses in every payment (try_pay) --

func test_a_computers_toll_spends_a_floating_white_as_red() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	add_mana(0, Mtg.ManaColor.W, 1)
	var toll := _toll("{R}")
	assert_true(bool(toll.results.back()), "white spent as red")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_computers_toll_taps_a_plains_for_a_red_pip() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	var plains := put_battlefield(0, "Plains")
	assert_true(g.can_afford_cost(0, ManaCost.parse("{R}")))
	assert_false(g.can_afford_cost(0, ManaCost.parse("{W}{R}")), "one Plains, one pip")
	var toll := _toll("{R}")
	assert_true(bool(toll.results.back()))
	assert_true(plains.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_persons_toll_too() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	add_mana(0, Mtg.ManaColor.W, 1)
	g.set_agent(0, HumanAgent.new())
	g.interactive_choices = true
	var effect := TollEffect.new()
	effect.cost_text = "{R}{R}"
	var data := CardData.new("Toll Test", "{0}", Mtg.CardType.INSTANT).spell(effect)
	var spell := give_synthetic(0, data)
	assert_ok(g.cast_spell(0, spell, []))
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 10:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_null(g.awaiting_choice, "paid automatically: nothing to ask")
	assert_true(bool(effect.results.back()))
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_without_sunglasses_a_toll_is_not_paid_in_white() -> void:
	_main()
	put_battlefield(0, "Plains")
	add_mana(0, Mtg.ManaColor.W, 1)
	assert_false(g.can_afford_cost(0, ManaCost.parse("{R}")))
	var toll := _toll("{R}")
	assert_false(bool(toll.results.back()))
	assert_eq(g.players[0].mana_pool.amount_of(Mtg.ManaColor.W), 1, "nothing spent")


func test_the_chooser_reads_a_row_counted_as_another_colour_last() -> void:
	# Paid by hand, a Plains under the Sunglasses has a white row and a row
	# counting the same tap as red: the chooser lists the tap's own colour
	# first, so a line names the mana the tap makes.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	var plains := put_battlefield(0, "Plains")
	_opponent_has_two_colours()
	var stone := put_battlefield(0, "Fellwar Stone")
	var seen := {}
	for row in g._payment_rows(0):
		if row[0] == plains:
			seen["plains %d" % int(row[2])] = PlayerCommand._counted_as_other(g, 0, row)
		elif row[0] == stone:
			assert_false(PlayerCommand._counted_as_other(g, 0, row), "a Stone names its colour")
	assert_eq(seen, {"plains %d" % Mtg.ManaColor.W: false, "plains %d" % Mtg.ManaColor.R: true})


func _opponent_has_two_colours() -> void:
	put_battlefield(1, "Forest")
	put_battlefield(1, "Island")


func test_word_of_command_plans_a_floating_white_as_red() -> void:
	# Word of Command's land plan rides the same rows: the controlled
	# player's floating white pays a red pip beside its Mountain.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	add_mana(0, Mtg.ManaColor.W, 1)
	var two := _synthetic("{R}{R}")
	var due := g.spell_payment(0, two.data, 0, 0, two)
	assert_false(PlayerCommand._land_plan(g, 0, due).is_empty())


# ---------------------------------------------------- never over-reported --

func test_what_the_highlight_lights_the_taps_pay() -> void:
	var boards: Array = [
		["Sunglasses of Urza", "Mountain"], ["Sunglasses of Urza", "Plains"],
		["Sunglasses of Urza", "Island", "Forest"], ["Sunglasses of Urza"],
		["Mountain", "Plains"], ["Sunglasses of Urza", "Mountain", "Mountain"],
	]
	var floats: Array = [[Mtg.ManaColor.W], [Mtg.ManaColor.W, Mtg.ManaColor.W],
		[Mtg.ManaColor.R, Mtg.ManaColor.W], [Mtg.ManaColor.U]]
	var spells := ["Lightning Bolt", "Hill Giant", "Hurloon Minotaur", "Shivan Dragon",
		"Disenchant", "Grizzly Bears", "Counterspell", "Serra Angel"]
	var lit := 0
	for charged in [false, true]:
		for board in boards:
			for colors in floats:
				for spell in spells:
					if CardRegistry.get_card(spell) == null:
						continue
					before_each()
					_main()
					if charged:
						_charge_north_star()
					for card_name in board:
						put_battlefield(0, card_name)
					for color in colors:
						add_mana(0, int(color), 1)
					var inst := give_hand(0, spell)
					if not g.could_afford(0, inst.data, {}, inst):
						continue
					lit += 1
					var payment := g.spell_payment(0, inst.data, 0, 0, inst)
					if not g.can_afford(0, inst.data, inst):
						var plan := ManaPlanner.plan(g, 0, payment["cost"],
							int(payment["extra"]), payment["usage"])
						assert_false(plan.is_empty(), "%s on %s + %s: lit, so planned" % [
							spell, board, colors])
						ManaPlanner.run_plan(g, 0, plan, payment["cost"], int(payment["extra"]),
							payment["usage"])
					assert_true(ManaPlanner.pool_covers(g, 0, payment["cost"],
						int(payment["extra"]), payment["usage"]),
						"%s on %s + floating %s (charge %s): the taps cover the bill" % [
							spell, board, colors, charged])
	assert_gt(lit, 60, "the sweep lit enough cases to mean something")


## A Karoo's two mana stand in as floating units while a plan prices it
## whole (`ManaPlanner._plan_with_lump`); a widened floating unit counts
## below them and is not one of them. Counted as one, {R}{G} took the Jungle
## Basin — the floating white as red, the Basin's {G}, and its {C} left over
## to burn — where the Forest pays without a leftover.
func test_a_widened_floating_unit_is_not_a_karoo_stand_in() -> void:
	CardPacks.set_enabled("pack-8", true)
	before_each()   # a fresh game that knows the Basin
	var forest := put_battlefield(0, "Forest")
	var basin := put_battlefield(0, "Jungle Basin")
	resolve_stack()   # the Basin returns the Forest
	if forest.zone == Mtg.Zone.HAND:
		g.discard_cards(0, [forest])
	basin.tapped = false
	put_battlefield(0, "Forest")
	put_battlefield(0, "Sunglasses of Urza")
	_main()
	add_mana(0, Mtg.ManaColor.W, 1)
	var taps: Array = []
	for step in ManaPlanner.plan(g, 0, ManaCost.parse("{R}{G}"), 0):
		if step[0] != null:
			taps.append((step[0] as CardInstance).data.card_name)
	assert_eq(taps, ["Forest"], "the white as red, the Forest's green, nothing left over")
