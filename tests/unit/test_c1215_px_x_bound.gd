extends GameTest
## THE X LIMIT WORKED OUT BY THE ENGINE (campaign 2026-12-15, X1;
## docs/duel-todo.md §2.5).
##
## `MtgGame.max_x` is the one bound behind every PERSON's X window — the
## local screen's and the LAN referee's (`SgPayment.budget`) — and the rule
## it is held to here is the owner's: `(max: N)` is exactly what the cast
## accepts. So every board below is asked three things:
##
##  1. the bound is the number written beside it (worked out by hand, and
##     checked against real casts by the campaign's probe);
##  2. a REAL cast at that X is paid and accepted — tapped the way a person's
##     double-click taps for it (the priced rows, `MtgGame.counted_plan`);
##  3. a real cast at the next X is refused as unpaid with EVERY source
##     tapped;
##
## and the LAN referee's budget is the same number.
##
## The three places the two windows were apart, each with its board: a
## charged mana battery counts its counters; a bill that comes to nothing
## is paid (Shifting Wall under a Helm of Awakening); Soul Burn's
## black-or-red X is not offered where the pool will not pay it (a North
## Star charge, Celestial Dawn).
##
## NOT moved, and pinned so: the castable mark (`MtgGame.could_afford`) and
## the computer's own count (`ManaPlanner.max_affordable_x`) read a charged
## battery as the one mana it always makes, as before.


func after_each() -> void:
	g = null
	for n in [3, 8, 9, 10]:
		CardPacks.set_enabled("pack-%d" % n, false)


func _packs(numbers: Array) -> void:
	for n in numbers:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()


func _lands(pid: int, card_name: String, count: int) -> Array:
	var out: Array = []
	for _n in count:
		out.append(put_battlefield(pid, card_name))
	return out


func _aura(card_name: String, host: CardInstance) -> CardInstance:
	var aura := give_hand(0, card_name)
	g.attach_aura_from_anywhere(aura, host, 0)
	g.recalculate()
	return aura


func _charged(card_name: String, counters: int) -> CardInstance:
	var battery := put_battlefield(0, card_name)
	battery.counters["charge"] = counters
	return battery


func _main() -> void:
	g.recalculate()
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 0)
	assert_eq(g.priority_player, 0)


func _bill(card: CardInstance, index: int, x: int, targets: Array, mode: int) -> Dictionary:
	return g.ability_payment(0, card, index, x) if index >= 0 \
		else g.spell_payment(0, card.data, x, maxi(targets.size(), 1), card, mode, targets)


func _submit(card: CardInstance, index: int, x: int, targets: Array, mode: int) -> String:
	if index >= 0:
		return g.activate_ability(0, card, index, targets, x)
	return g.cast_spell(0, card, targets, x, mode)


## Pay for X = [param x] as a person's double-click does — the plan over the
## priced rows, a charged battery's step counted — and submit it. With
## [param everything], tap every source that is still untapped as well.
func _pay_and_submit(card: CardInstance, index: int, x: int, targets: Array, mode: int,
		everything: bool) -> String:
	var bill := _bill(card, index, x, targets, mode)
	var cost: ManaCost = bill["cost"]
	var extra := int(bill["extra"])
	var usage: Array = bill["usage"]
	var rows: Array = g.priced_rows(0, ManaPlanner.sources(g, 0))
	var plan := g.counted_plan(0, ManaPlanner.plan_from(rows, cost, extra, usage), rows, cost, extra, usage)
	# The announcement's bracket: what a tap triggers (City of Brass) waits
	# for the spell, as it does for a person's cast.
	g.begin_announcement(0)
	if not everything:
		ManaPlanner.run_plan(g, 0, plan, cost, extra, usage)
	else:
		for step in plan:
			if step[0] != null:
				ManaPlanner.run_step(g, 0, step)
		var seen := {}
		for row in g.priced_rows(0, ManaPlanner.sources(g, 0)):
			if row[0] == null or row.size() > 8 or seen.has(row[0].id):
				continue
			seen[row[0].id] = true
			ManaPlanner.run_step(g, 0, ManaPlanner.step_of(row))
	return _submit(card, index, x, targets, mode)


## One board, built by [param build] (it returns `{card, index, targets,
## mode}`) on a fresh game each time it is asked.
func _check(label: String, build: Callable, want: int, casts := true) -> void:
	var made: Dictionary = build.call()
	_main()
	var card: CardInstance = made["card"]
	var index := int(made.get("index", -1))
	var mode := int(made.get("mode", 0))
	var bound := g.max_x(0, card, index, mode)
	assert_eq(bound, want, "%s: the engine's bound" % label)
	var kind := "spell" if index < 0 else "ability"
	assert_eq(SgPayment.budget(g, 0, card, kind, maxi(index, 0), ManaPlanner.sources(g, 0), 1, mode),
		mini(want, int(made.get("referee", want))), "%s: the LAN referee's budget" % label)
	if not casts:
		return
	var why := _pay_and_submit(card, index, bound, made.get("targets", []), mode,
		bool(made.get("by_hand", false)))
	assert_eq(why, "", "%s: a real cast at X = %d is taken" % [label, bound])
	# ...and the next X, on the same board built again, with everything tapped.
	before_each()
	made = build.call()
	_main()
	card = made["card"]
	why = _pay_and_submit(card, index, bound + 1, made.get("targets", []), mode, true)
	assert_true(MtgGame.is_unpaid_refusal(why),
		"%s: X = %d is refused as unpaid with every source tapped (got '%s')" % [label, bound + 1, why])


func _to_player(card: CardInstance, pid := 1) -> Dictionary:
	return {"card": card, "targets": [TargetRef.player(pid)]}


# ------------------------------------------------------------ the 1997 pool --

func test_plain_lands() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 6)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("six Mountains, Disintegrate", build, 5)


func test_floating_mana_and_lands() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 2)
		advance_to_step(Mtg.Step.MAIN1)
		add_mana(0, Mtg.ManaColor.G, 3)
		return _to_player(give_hand(0, "Fireball"))
	_check("two Mountains and {G}{G}{G} floating, Fireball", build, 4)


func test_a_charged_battery_counts_its_counters() -> void:
	# THE FIRST PLACE THE WINDOWS WERE WRONG: every bound read the battery as
	# the one mana it always makes — `(max: 2)` where the cast takes 5.
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 2)
		_charged("Red Mana Battery", 3)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("two Mountains and a Red Mana Battery with three counters", build, 5)


func test_a_battery_of_another_colour_pays_the_x() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 2)
		_charged("Blue Mana Battery", 3)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("two Mountains and a Blue Mana Battery with three counters", build, 5)


func test_two_charged_batteries() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 1)
		_charged("Red Mana Battery", 2)
		_charged("Blue Mana Battery", 2)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("a Mountain, a Red and a Blue battery with two counters each", build, 6)


func test_a_battery_with_no_counters_is_one_mana() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 2)
		_charged("Red Mana Battery", 0)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("two Mountains and an empty Red Mana Battery", build, 2)


func test_sunglasses_of_urza() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Plains", 5)
		put_battlefield(0, "Sunglasses of Urza")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("five Plains and Sunglasses of Urza, Disintegrate", build, 4)


func test_a_north_star_charge() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Island", 5)
		g.players[0].any_color_spells = 1
		return _to_player(give_hand(0, "Disintegrate"))
	_check("five Islands and a North Star charge, Disintegrate", build, 4)


func test_fellwar_stone() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Island", 3)
		put_battlefield(0, "Fellwar Stone")
		_lands(1, "Mountain", 1)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("three Islands and a Fellwar Stone facing a Mountain", build, 3)


func test_fellwar_stone_with_nothing_opposite() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 3)
		put_battlefield(0, "Fellwar Stone")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("three Mountains and a Fellwar Stone facing no land", build, 2)


func test_gloom_taxes_a_white_spell() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Plains", 8)
		put_battlefield(1, "Gloom")
		return _to_player(give_hand(0, "Alabaster Potion"), 0)
	_check("eight Plains under Gloom, Alabaster Potion", build, 3)


func test_mana_flare() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 3)
		put_battlefield(1, "Mana Flare")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("three Mountains under Mana Flare", build, 5)


func test_wild_growth() -> void:
	var build := func() -> Dictionary:
		var forests := _lands(0, "Forest", 2)
		_aura("Wild Growth", forests[0])
		return _to_player(give_hand(0, "Stream of Life"), 0)
	_check("two Forests, one under Wild Growth, Stream of Life", build, 2)


func test_mishras_workshop_pays_for_no_sorcery() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 2)
		put_battlefield(0, "Mishra's Workshop")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("two Mountains and Mishra's Workshop", build, 1)


func test_drain_life_takes_black_for_its_x() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 3)
		_lands(0, "Mountain", 3)
		return _to_player(give_hand(0, "Drain Life"))
	_check("three Swamps and three Mountains, Drain Life", build, 2)


func test_drain_life_under_a_north_star_charge() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 3)
		_lands(0, "Mountain", 3)
		g.players[0].any_color_spells = 1
		return _to_player(give_hand(0, "Drain Life"))
	_check("three Swamps, three Mountains and a North Star charge, Drain Life", build, 4)


func test_the_monolith_and_the_vault() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 1)
		put_battlefield(0, "Basalt Monolith")
		put_battlefield(0, "Mana Vault")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("a Mountain, Basalt Monolith and Mana Vault", build, 6)


func test_black_lotus() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 1)
		put_battlefield(0, "Black Lotus")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("a Mountain and a Black Lotus", build, 3)


func test_city_of_brass() -> void:
	var build := func() -> Dictionary:
		_lands(0, "City of Brass", 3)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("three City of Brass", build, 2)


func test_the_urza_lands() -> void:
	var build := func() -> Dictionary:
		put_battlefield(0, "Urza's Mine")
		put_battlefield(0, "Urza's Power Plant")
		put_battlefield(0, "Urza's Tower")
		_lands(0, "Mountain", 1)
		return _to_player(give_hand(0, "Disintegrate"))
	_check("the three Urza lands and a Mountain", build, 7)


func test_a_target_creature_spell() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 4)
		var bears := put_battlefield(1, "Grizzly Bears")
		return {"card": give_hand(0, "Howl from Beyond"), "targets": [TargetRef.card(bears)]}
	_check("four Swamps, Howl from Beyond", build, 3)


func test_an_ability_with_x() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Island", 4)
		return {"card": put_battlefield(0, "Aladdin's Lamp"), "index": 0}
	_check("four Islands, Aladdin's Lamp", build, 4)


func test_a_north_star_charge_is_no_ability_s() -> void:
	# The charge is for a SPELL: an ability's bound is the plain one.
	var build := func() -> Dictionary:
		_lands(0, "Island", 4)
		g.players[0].any_color_spells = 1
		return {"card": put_battlefield(0, "Aladdin's Lamp"), "index": 0}
	_check("four Islands and a North Star charge, Aladdin's Lamp", build, 4)


func test_a_charged_battery_pays_an_ability_s_x() -> void:
	var build := func() -> Dictionary:
		_lands(0, "Island", 1)
		_charged("Blue Mana Battery", 2)
		return {"card": put_battlefield(0, "Aladdin's Lamp"), "index": 0}
	_check("an Island and a Blue Mana Battery with two counters, Aladdin's Lamp", build, 4)


# ---------------------------------------------------------------- the packs --

func test_a_medallion_makes_the_x_cheaper() -> void:
	_packs([9])
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 4)
		put_battlefield(0, "Ruby Medallion")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("four Mountains and a Ruby Medallion", build, 4)


func test_sphere_of_resistance() -> void:
	_packs([9])
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 4)
		put_battlefield(1, "Sphere of Resistance")
		return _to_player(give_hand(0, "Disintegrate"))
	_check("four Mountains under Sphere of Resistance", build, 2)


func test_an_x_only_spell_under_a_reduction() -> void:
	# THE SECOND PLACE: {X} less {1} is nothing at X = 1, a plan of no taps
	# read as "cannot be paid", and the local window said `(max: 0)` where
	# the LAN window said 6.
	_packs([8, 9])
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 5)
		put_battlefield(0, "Helm of Awakening")
		return {"card": give_hand(0, "Shifting Wall")}
	_check("five Mountains and a Helm of Awakening, Shifting Wall", build, 6)


func test_an_x_only_spell_under_the_opponents_reduction() -> void:
	_packs([8])
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 4)
		put_battlefield(1, "Helm of Awakening")
		return {"card": give_hand(0, "Phyrexian Marauder")}
	_check("four Swamps, the opponent's Helm of Awakening, Phyrexian Marauder", build, 5)


func test_an_x_only_spell_without_a_reduction() -> void:
	_packs([9])
	var build := func() -> Dictionary:
		_lands(0, "Mountain", 5)
		return {"card": give_hand(0, "Shifting Wall")}
	_check("five Mountains, Shifting Wall", build, 5)


func test_soul_burn_takes_black_or_red_for_its_x() -> void:
	_packs([3])
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 3)
		_lands(0, "Mountain", 2)
		_lands(0, "Forest", 3)
		return _to_player(give_hand(0, "Soul Burn"))
	_check("three Swamps, two Mountains and three Forests, Soul Burn", build, 4)


func test_soul_burn_under_a_north_star_charge_offers_what_the_cast_takes() -> void:
	# THE THIRD PLACE: seven Islands and a charge. A plan counts every Island
	# as black for the X; the pool pays that share in black or red alone, so
	# every X of the `(max: 4)` the windows printed was refused.
	_packs([3])
	var build := func() -> Dictionary:
		_lands(0, "Island", 7)
		g.players[0].any_color_spells = 1
		return _to_player(give_hand(0, "Soul Burn"))
	_check("seven Islands and a North Star charge, Soul Burn", build, 0)


func test_soul_burn_under_a_charge_counts_its_real_black() -> void:
	_packs([3])
	var build := func() -> Dictionary:
		_lands(0, "Swamp", 3)
		_lands(0, "Island", 4)
		g.players[0].any_color_spells = 1
		# PAID BY HAND: three is what the cast takes with all three Swamps
		# tapped, which is the window's promise. The auto-tapper's plan
		# counts an Island as black under the charge and may leave a Swamp
		# untapped — the planner's widened rows, not this bound's.
		var made := _to_player(give_hand(0, "Soul Burn"))
		made["by_hand"] = true
		return made
	_check("three Swamps, four Islands and a North Star charge, Soul Burn", build, 3)


func test_soul_burn_under_celestial_dawn() -> void:
	_packs([3, 8])
	var build := func() -> Dictionary:
		for land in ["Plains", "Island", "Swamp", "Mountain", "Forest"]:
			_lands(0, land, 2)
		put_battlefield(0, "Celestial Dawn")
		return _to_player(give_hand(0, "Soul Burn"))
	_check("two of each basic under your Celestial Dawn, Soul Burn", build, 0)


func test_tolarian_academy() -> void:
	_packs([10])
	var build := func() -> Dictionary:
		put_battlefield(0, "Tolarian Academy")
		for _n in 3:
			put_battlefield(0, "Ornithopter")
		_lands(0, "Island", 2)
		return _to_player(give_hand(0, "Braingeyser"))
	_check("Tolarian Academy with three artifacts and two Islands, Braingeyser", build, 3)


# ------------------------------------------------- the callers of the bound --

func test_dont_auto_tap_sources_are_left_out() -> void:
	_lands(0, "Mountain", 3)
	var battery := _charged("Red Mana Battery", 3)
	var spell := give_hand(0, "Disintegrate")
	_main()
	assert_eq(g.max_x(0, spell), 6, "three Mountains and four from the battery, less the {R}")
	assert_eq(g.max_x(0, spell, -1, 0, {battery.id: true}), 2, "the battery is marked: the lands alone")


func test_a_callers_own_rows_are_priced_too() -> void:
	# The duel screen hands in its own list (what the pending activation
	# needs untapped is out of it), unpriced; the bound prices it.
	_lands(0, "Mountain", 2)
	_charged("Red Mana Battery", 3)
	var spell := give_hand(0, "Disintegrate")
	_main()
	assert_eq(g.max_x(0, spell, -1, 0, {}, ManaPlanner.sources(g, 0)), 5)


func test_an_ability_that_has_gone_has_no_bound() -> void:
	_lands(0, "Island", 4)
	var lamp := put_battlefield(0, "Aladdin's Lamp")
	_main()
	assert_eq(g.max_x(0, lamp, 3), 0, "no such ability")
	assert_eq(g.max_x(0, null), 0)


func test_no_ceiling_but_the_mana() -> void:
	_lands(0, "Mountain", 1)
	var spell := give_hand(0, "Disintegrate")
	_main()
	add_mana(0, Mtg.ManaColor.C, 250)
	assert_eq(g.max_x(0, spell), 250)
	assert_eq(SgPayment.budget(g, 0, spell, "spell", 0, ManaPlanner.sources(g, 0)), 250)


func test_the_referee_keeps_the_views_thousand() -> void:
	_lands(0, "Mountain", 1)
	var spell := give_hand(0, "Disintegrate")
	_main()
	add_mana(0, Mtg.ManaColor.C, 1500)
	assert_eq(g.max_x(0, spell), 1500, "the engine has no ceiling")
	assert_eq(SgPayment.budget(g, 0, spell, "spell", 0, ManaPlanner.sources(g, 0)), 1000,
		"the view's budget field carries at most 1000")


func test_fireballs_extra_targets_are_in_the_referees_bill() -> void:
	# `count`: Fireball's "{1} more for each target beyond the first".
	_lands(0, "Mountain", 6)
	var spell := give_hand(0, "Fireball")
	_main()
	assert_eq(g.max_x(0, spell, -1, 0, {}, null, 1), 5)
	assert_eq(g.max_x(0, spell, -1, 0, {}, null, 3), 3, "two of the six bought the second and third target")
	assert_eq(SgPayment.budget(g, 0, spell, "spell", 0, ManaPlanner.sources(g, 0), 3), 3)


# ----------------------------------------------------------- what did NOT move --

func test_the_castable_mark_and_the_computers_count_are_as_they_were() -> void:
	# The owner's pick was the X window only (2026-12-15): beside a charged
	# battery a six-mana spell is still not marked castable, and the
	# computer's own X is still counted with the battery as one mana.
	_lands(0, "Mountain", 2)
	_charged("Red Mana Battery", 3)
	var dragon := give_hand(0, "Shivan Dragon")
	var bolt := give_hand(0, "Disintegrate")
	_main()
	assert_false(g.could_afford(0, dragon.data, {}, dragon), "the castable mark: as before")
	assert_eq(ManaPlanner.max_affordable_x(g, 0, bolt.data.cost, g.spell_surcharge(0, bolt.data),
		[], 0, g.mana_usage_keys(bolt.data, bolt)), 2, "the computer's count: as before")
	assert_eq(g.max_x(0, bolt), 5, "a person's X window: the counters counted")


# --------------------------------------------------------- the counted plan --

func test_a_counted_plan_spends_the_fewest_counters() -> void:
	# X = 2 of a possible 5: {2}{R} from two Mountains and the battery's one
	# mana — no counter is needed, none is spent and nothing is asked.
	_lands(0, "Mountain", 2)
	var battery := _charged("Red Mana Battery", 3)
	var spell := give_hand(0, "Disintegrate")
	_main()
	assert_eq(_pay_and_submit(spell, -1, 2, [TargetRef.player(1)], 0, false), "")
	assert_eq(int(battery.counters.get("charge", 0)), 3, "no counter spent for X = 2")
	assert_eq(g.players[0].mana_pool.total(), 0, "and nothing left floating")
	assert_null(g.awaiting_choice, "nobody was asked")


func test_a_counted_plan_spends_only_what_the_x_needs() -> void:
	_lands(0, "Mountain", 2)
	var battery := _charged("Red Mana Battery", 3)
	var spell := give_hand(0, "Disintegrate")
	_main()
	assert_eq(_pay_and_submit(spell, -1, 4, [TargetRef.player(1)], 0, false), "")
	assert_eq(int(battery.counters.get("charge", 0)), 1, "two of the three counters paid for X = 4")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_counted_plan_shares_the_bill_between_two_batteries() -> void:
	# Each store is counted with the ones before it already floating: two
	# batteries may not both assume the other pays in full.
	var red := _charged("Red Mana Battery", 2)
	var blue := _charged("Blue Mana Battery", 2)
	var spell := give_hand(0, "Disintegrate")
	_main()
	assert_eq(g.max_x(0, spell), 5)
	assert_eq(_pay_and_submit(spell, -1, 5, [TargetRef.player(1)], 0, false), "")
	assert_eq(int(red.counters.get("charge", 0)) + int(blue.counters.get("charge", 0)), 0)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_plan_without_a_store_is_the_same_plan() -> void:
	_lands(0, "Mountain", 4)
	var spell := give_hand(0, "Disintegrate")
	_main()
	var bill := g.spell_payment(0, spell.data, 3, 1, spell, 0)
	var rows: Array = g.priced_rows(0, ManaPlanner.sources(g, 0))
	var plan := ManaPlanner.plan_from(rows, bill["cost"], int(bill["extra"]), bill["usage"])
	assert_true(is_same(g.counted_plan(0, plan, rows, bill["cost"], int(bill["extra"]), bill["usage"]), plan))
	var listed := ManaPlanner.sources(g, 0)
	assert_true(is_same(g.priced_rows(0, listed), listed), "a board without a store prices nothing: the same list")


# -------------------------------------------------------- the rows, as made --

func test_as_made_rows_are_not_relisted() -> void:
	# What `MtgGame.max_x` fills its tapped-out pool from: every row the
	# colour its tap makes, whatever the seat may spend it as.
	_lands(0, "Plains", 2)
	put_battlefield(0, "Sunglasses of Urza")
	g.players[0].any_color_spells = 1
	g.recalculate()
	var plain := ManaPlanner.sources(g, 0, {}, true, -1, false, true)
	assert_eq(plain.size(), 2, "one row a Plains")
	for row in plain:
		assert_eq(int(row[2]), Mtg.ManaColor.W)
	assert_gt(ManaPlanner.sources(g, 0).size(), 2, "the planning list has them once per colour")
