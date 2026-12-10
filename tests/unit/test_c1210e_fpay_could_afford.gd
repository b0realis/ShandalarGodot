extends GameTest
## THE POTENTIAL POOL UNDER SUNGLASSES OF URZA AND NORTH STAR (campaign
## 2026-12-10, fpay P2). `MtgGame.could_afford` — the castable highlight —
## asks the floating pool (`can_afford`, which knows both) and then the
## shared planner over the untapped sources ([ManaPlanner]), which knew
## neither: Plains beside Sunglasses never lit a Lightning Bolt, Islands
## beside a North Star charge never lit Grizzly Bears, and the auto-cast and
## the computer, planning through the same rows, did not see them either.
##
## The planner now lists, for a seat that has such a widening, an untapped
## white source once more as red (Sunglasses: "You may spend white mana as
## though it were red mana") and, while a North Star charge waits, every
## untapped source once per other colour for SPELLS only ("For one spell
## this turn, you may spend mana as though it were mana of any type to pay
## that spell's mana cost") — the same instance, so one tap.
##
## NEVER OVER-REPORT: whatever the highlight lights, the auto-cast (the
## plan, run, then `cast_spell`) casts. Mana already FLOATING keeps its own
## colour in a plan (the narrowed simplification, pinned below).


func after_each() -> void:
	g = null


func _main() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 0)


## Seat 0 activates a real North Star off [param lands] untapped Mountains
## and lets it resolve: one charge waiting.
func _charge_north_star() -> CardInstance:
	var star := put_battlefield(0, "North Star")
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_ok(g.activate_ability(0, star, 0, []))
	resolve_stack()
	assert_eq(g.players[0].any_color_spells, 1, "one spell may be paid with any mana")
	return star


## THE AUTO-CAST, as the duel screen and the LAN autopay run it: the plan
## over the seat's sources, run against the bill, then the cast itself.
func _auto_cast(inst: CardInstance) -> String:
	var payment := g.spell_payment(0, inst.data, 0, 0, inst)
	var plan := ManaPlanner.plan(g, 0, payment["cost"], int(payment["extra"]), payment["usage"])
	if not g.can_afford(0, inst.data, inst):
		if plan.is_empty():
			return "no plan"
		ManaPlanner.run_plan(g, 0, plan, payment["cost"], int(payment["extra"]), payment["usage"])
	return g.cast_spell(0, inst, [])


# ------------------------------------------------------- Sunglasses of Urza --

func test_sunglasses_light_a_red_spell_off_untapped_plains() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	for _i in 4:
		put_battlefield(0, "Plains")
	var giant := give_hand(0, "Hill Giant")
	assert_false(g.can_afford(0, giant.data, giant), "nothing floats")
	assert_true(g.could_afford(0, giant.data, {}, giant),
		"four Plains pay {3}{R}: one of them as red")
	assert_ok(_auto_cast(giant))
	assert_eq(giant.zone, Mtg.Zone.STACK, "the auto-cast cast it")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing left over")


func test_without_sunglasses_the_plains_still_cannot() -> void:
	_main()
	for _i in 4:
		put_battlefield(0, "Plains")
	var giant := give_hand(0, "Hill Giant")
	assert_false(g.could_afford(0, giant.data, {}, giant))


func test_sunglasses_mix_with_real_red() -> void:
	# {R}{R}: a Mountain and a Plains-as-red; the Plains is the one counted
	# as red only because the Mountain alone is short.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Plains")
	var data := CardData.new("Two Red", "{R}{R}", Mtg.CardType.CREATURE).pt(1, 1)
	var two := give_synthetic(0, data)
	assert_true(g.could_afford(0, two.data, {}, two))
	assert_ok(_auto_cast(two))


func test_a_white_pip_is_not_red_mana() -> void:
	# The substitution runs one way: red mana never pays a white pip.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	for _i in 2:
		put_battlefield(0, "Mountain")
	var data := CardData.new("White Pip", "{1}{W}", Mtg.CardType.CREATURE).pt(1, 1)
	var pip := give_synthetic(0, data)
	assert_false(g.could_afford(0, pip.data, {}, pip))


func test_sunglasses_reach_an_ability_too() -> void:
	# "Spend white mana as though it were red" is every payment's: the
	# Shivan Dragon's {R} firebreathing is planned off a Plains.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Plains")
	var dragon := put_battlefield(0, "Shivan Dragon")
	var plan := ManaPlanner.plan(g, 0, ManaCost.parse("{R}"), 0, g.ability_mana_usage_keys(dragon))
	assert_eq(plan.size(), 1, "the Plains pays the {R}")
	ManaPlanner.run_plan(g, 0, plan, ManaCost.parse("{R}"))
	var power := dragon.cur_power
	assert_ok(g.activate_ability(0, dragon, 0, []))
	resolve_stack()
	assert_eq(dragon.cur_power, power + 1)


# -------------------------------------------------------------- North Star --

func test_a_north_star_charge_lights_any_colour_off_untapped_sources() -> void:
	_main()
	_charge_north_star()
	for _i in 2:
		put_battlefield(0, "Island")
	var bears := give_hand(0, "Grizzly Bears")
	assert_true(g.could_afford(0, bears.data, {}, bears), "two Islands pay {1}{G}")
	assert_ok(_auto_cast(bears))
	assert_eq(bears.zone, Mtg.Zone.STACK)
	assert_eq(g.players[0].any_color_spells, 0, "the charge was spent on it")


func test_the_charge_is_for_spells_only() -> void:
	# "…to pay that spell's mana cost": an ability or a triggered payment
	# is never paid with the charge, so the planner never counts it there.
	_main()
	_charge_north_star()
	put_battlefield(0, "Island")
	var dragon := put_battlefield(0, "Shivan Dragon")
	assert_true(ManaPlanner.plan(g, 0, ManaCost.parse("{R}"), 0,
		g.ability_mana_usage_keys(dragon)).is_empty(), "an ability: an Island is blue")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{G}")), "a triggered payment: still blue")


func test_without_a_charge_islands_are_blue() -> void:
	_main()
	put_battlefield(0, "North Star")
	for _i in 2:
		put_battlefield(0, "Island")
	var bears := give_hand(0, "Grizzly Bears")
	assert_false(g.could_afford(0, bears.data, {}, bears))


# --------------------------------------------------- the computer sees it --

func test_the_computer_casts_what_sunglasses_pay_for() -> void:
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	for _i in 4:
		put_battlefield(0, "Plains")
	var giant := give_hand(0, "Hill Giant")
	var pilot := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, pilot)
	var guard := 0
	while giant.zone == Mtg.Zone.HAND and guard < 6 and g.priority_player == 0 \
			and g.current_step() == Mtg.Step.MAIN1:
		pilot.act(g)
		guard += 1
	assert_ne(giant.zone, Mtg.Zone.HAND, "the computer cast the Hill Giant")


# -------------------------------------------------- never over-reported --

func test_what_the_highlight_lights_the_auto_cast_casts() -> void:
	var boards: Array = [
		["Sunglasses of Urza", "Plains"], ["Sunglasses of Urza", "Plains", "Plains"],
		["Sunglasses of Urza", "Plains", "Island"], ["Sunglasses of Urza", "Mountain", "Plains"],
		["Sunglasses of Urza", "Plains", "Plains", "Plains", "Plains"],
		["Sunglasses of Urza", "Island", "Island"], ["Sunglasses of Urza", "Forest", "Plains"],
		["Plains", "Plains"], ["Island", "Forest"],
	]
	var spells := ["Lightning Bolt", "Hill Giant", "Grizzly Bears", "Shivan Dragon",
		"Disenchant", "Giant Growth", "Llanowar Elves", "Goblin Balloon Brigade"]
	var lit := 0
	for charged in [false, true]:
		for board in boards:
			for spell in spells:
				if CardRegistry.get_card(spell) == null:
					continue
				before_each()
				_main()
				if charged:
					_charge_north_star()
				for card_name in board:
					put_battlefield(0, card_name)
				var inst := give_hand(0, spell)
				if not g.could_afford(0, inst.data, {}, inst):
					continue
				lit += 1
				var payment := g.spell_payment(0, inst.data, 0, 0, inst)
				var plan := ManaPlanner.plan(g, 0, payment["cost"], int(payment["extra"]),
					payment["usage"])
				assert_false(plan.is_empty(), "%s on %s: lit, so planned" % [spell, board])
				ManaPlanner.run_plan(g, 0, plan, payment["cost"], int(payment["extra"]),
					payment["usage"])
				var p := g.players[0]
				var paid: bool = p.mana_pool.can_pay(payment["cost"], int(payment["extra"]),
					payment["usage"], p.mana_substitutions) or (p.any_color_spells > 0
					and p.mana_pool.can_pay(payment["cost"], int(payment["extra"]),
						payment["usage"], p.mana_substitutions, true))
				assert_true(paid, "%s on %s (charge %s): the taps cover the bill" % [
					spell, board, charged])
	assert_gt(lit, 20, "the sweep lit enough cases to mean something")


# ------------------------------------------- the narrowed simplification --

func test_mana_already_floating_keeps_its_colour_in_a_plan() -> void:
	# SIMPLIFIED (narrowed): a floating white paying a red pip while an
	# untapped Mountain pays the other is the pool's substitution, which
	# the planner's rows do not carry — under-reported, never over.
	_main()
	put_battlefield(0, "Sunglasses of Urza")
	put_battlefield(0, "Mountain")
	add_mana(0, Mtg.ManaColor.W, 1)
	var data := CardData.new("Two Red", "{R}{R}", Mtg.CardType.CREATURE).pt(1, 1)
	var two := give_synthetic(0, data)
	assert_false(g.could_afford(0, two.data, {}, two))
