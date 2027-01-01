extends GameTest
## GITHUB ISSUE #62 (2027-01-01): Take back mana left a Timberline Ridge
## tapped, because its tap also puts a depletion counter on it. What a tap
## did to the source ITSELF — its own counters, an untap step to miss —
## shows nobody anything and goes back with the tap ([ManaTakeback],
## [method MtgGame.take_back_mana_tap]'s `own`). Whatever else a tap did
## still makes it stand; the last test walks every mana source of the packs.

## [method _capture] and [method _drift]: the whole-state differ.
const Rule := preload("res://tests/unit/test_c1215_pundo_takeback_rule.gd")
const PACKS: Array[String] = [FallenEmpiresPack.ID, IceAgePack.ID, AlliancesPack.ID, MirageBlockPack.ID,
	TempestBlockPack.ID, UrzaBlockPack.ID]

## The duel log only ever grows: the take-back of a tap it told adds a line.
const THE_LOG: Array[String] = ["MtgGame.log_lines", "MtgGame.log_meta"]

var takeback: ManaTakeback
var differ: GutTest


func before_each() -> void:
	for pack in PACKS:
		CardPacks.set_enabled(pack, true)
	super()
	differ = autofree(Rule.new())
	takeback = ManaTakeback.new()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for pack in PACKS:
		CardPacks.set_enabled(pack, false)


func _tap(inst: CardInstance, index := 0) -> String:
	return takeback.tap(g, 0, inst, index, g.tap_for_mana.bind(0, inst, index))


func _pool() -> ManaPool:
	return g.players[0].mana_pool


func _goes_back(inst: CardInstance, what: String) -> void:
	assert_eq(takeback.offers(g, 0), [inst.id], "%s is offered back" % what)
	assert_eq(takeback.take_back(g, 0, inst), "", what)
	assert_false(inst.tapped, "%s: untapped" % what)
	assert_eq(_pool().total(), 0, "%s: its mana left the pool" % what)


func _stands(inst: CardInstance, what: String) -> void:
	assert_eq(takeback.offers(g, 0), [], "%s: nothing is offered back" % what)
	assert_true(takeback.stands(g, 0, inst), "%s: the click can say why" % what)
	assert_eq(takeback.take_back(g, 0, inst), ManaTakeback.NOT_PLAIN % inst.data.card_name)
	assert_true(inst.tapped, what)


# ---------------------------------------------------------- what goes back --

func test_a_depletion_land_goes_back_with_its_counter() -> void:
	var ridge := put_battlefield(0, "Timberline Ridge")
	g.recalculate()
	var before: Array = differ._capture(g)
	var told: Array = []
	g.event_occurred.connect(func(event: GameEvent) -> void:
		if event.data.get("taken_back", false):
			told.append([event.type, event.data.get("kind", ""), event.data.get("removed", 0)]))
	assert_ok(_tap(ridge))
	assert_eq(int(ridge.counters.get("depletion", 0)), 1, "control: the counter")
	assert_true(ridge.cur_skips_untap, "control: it would not untap")
	_goes_back(ridge, "Timberline Ridge")
	assert_false(ridge.counters.has("depletion"), "the counter went with the tap")
	assert_false(ridge.cur_skips_untap, "and its lock with the counter")
	assert_eq(differ._drift(before).filter(func(what: String) -> bool: return not what in THE_LOG), [],
		"the game is as it was before the tap")
	assert_eq(told, [[Mtg.EventType.COUNTERS_REMOVED, "depletion", 1], [Mtg.EventType.BECAME_UNTAPPED, "", 0]],
		"the record and the screen hear of both")
	assert_string_contains(String(g.log_lines[-1]), "Timberline Ridge's tap is taken back (depletion counters: now 0)")


func test_a_counter_that_was_there_before_stays() -> void:
	var ridge := put_battlefield(0, "Timberline Ridge")
	g.add_counters(ridge, "depletion", 2)
	assert_ok(_tap(ridge))
	assert_eq(int(ridge.counters["depletion"]), 3, "control")
	_goes_back(ridge, "Timberline Ridge")
	assert_eq(int(ridge.counters["depletion"]), 2)


func test_several_go_back_in_any_order() -> void:
	var ridge := put_battlefield(0, "Timberline Ridge")
	var hollows := put_battlefield(0, "Mogg Hollows")
	var forest := put_battlefield(0, "Forest")
	g.recalculate()
	assert_ok(_tap(ridge))
	assert_ok(_tap(hollows, 1))
	assert_ok(_tap(forest))
	assert_eq(takeback.offers(g, 0), [ridge.id, hollows.id, forest.id])
	assert_eq(takeback.take_back(g, 0, ridge), "")
	assert_eq(takeback.offers(g, 0), [hollows.id, forest.id], "the others stay good")
	assert_eq(takeback.take_back(g, 0, forest), "")
	assert_eq(takeback.take_back(g, 0, hollows), "")
	assert_eq(hollows.skip_untap_for, [] as Array[int])
	assert_eq(_pool().total(), 0)
	assert_eq([ridge.tapped, hollows.tapped, forest.tapped], [false, false, false])


## Its first ability is the plain colorless one; the second adds {R} and
## keeps it tapped through the next untap step.
func test_a_slow_land_untaps_next_turn_as_if_never_tapped() -> void:
	var hollows := put_battlefield(0, "Mogg Hollows")
	g.recalculate()
	var log_before := g.log_lines.size()
	assert_ok(_tap(hollows, 1))
	assert_eq(hollows.skip_untap_for, [0] as Array[int], "control: it would miss a step")
	_goes_back(hollows, "Mogg Hollows")
	assert_eq(hollows.skip_untap_for, [] as Array[int])
	assert_eq(g.log_lines.size(), log_before, "nothing was said, nothing is unsaid")


func test_gemstone_mine_goes_back_until_its_last_counter() -> void:
	var mine := put_battlefield(0, "Gemstone Mine")
	mine.counters["mining"] = 2
	g.recalculate()
	assert_ok(_tap(mine))
	assert_eq(int(mine.counters["mining"]), 1, "control: a counter paid")
	_goes_back(mine, "Gemstone Mine")
	assert_eq(int(mine.counters["mining"]), 2, "the counter back")
	mine.counters["mining"] = 1
	assert_ok(_tap(mine))
	assert_eq(mine.zone, Mtg.Zone.GRAVEYARD, "control: the last one sacrifices it")
	assert_eq(takeback.offers(g, 0), [], "a land given up stays so")
	assert_eq(_pool().total(), 1)


# ------------------------------------------------------------- what stands --

func test_anything_else_beside_it_makes_it_stand() -> void:
	put_battlefield(1, "Mana Flare")
	var ridge := put_battlefield(0, "Timberline Ridge")
	g.recalculate()
	assert_ok(_tap(ridge))
	assert_eq(_pool().total(), 2, "control: the Flare's bonus")
	_stands(ridge, "a depletion land under Mana Flare")
	assert_eq(int(ridge.counters["depletion"]), 1)


func test_a_land_that_acts_later_stands() -> void:
	for card_name: String in ["Undiscovered Paradise", "Rainbow Vale"]:
		var land := put_battlefield(0, card_name)
		g.recalculate()
		assert_ok(_tap(land))
		_stands(land, card_name)


func test_spent_mana_keeps_the_counter() -> void:
	var ridge := put_battlefield(0, "Timberline Ridge")
	g.recalculate()
	var green := -1
	for i in ridge.cur_mana_abilities.size():
		if int(ridge.cur_mana_abilities[i].produces[0][0]) == Mtg.ManaColor.G:
			green = i
	assert_ok(_tap(ridge, green))
	_pool().pay(ManaCost.parse("{G}"))
	assert_eq(_pool().total(), 0, "control: paid")
	assert_eq(takeback.take_back(g, 0, ridge), ManaTakeback.SPENT)
	assert_true(ridge.tapped)
	assert_eq(int(ridge.counters["depletion"]), 1)


# ------------------------------------------------------- every mana source --

func test_every_source_of_the_packs_goes_back_whole_or_stands() -> void:
	var back: Array[String] = []
	var broken: Array[String] = []
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(String(card_name))
		if data == null or not data.is_permanent_type() or data.mana_abilities.is_empty() \
				or not data.mana_abilities.any(func(a: ManaAbility) -> bool:
					return a.side_effect.is_valid() or a.counter_cost_kind != ""):
			continue
		for index in data.mana_abilities.size():
			var game := MtgGame.new()
			var filler: Array = []
			for i in 30:
				filler.append("Forest")
			game.setup(filler, filler, "P0", "P1", 20, 20, 424242)
			game.start(0)
			var inst := CardInstance.new(data, game._next_instance_id, 0)
			game._next_instance_id += 1
			game._instances[inst.id] = inst
			game._put_on_battlefield(inst, 0)
			inst.summoning_sick = false
			game.recalculate()
			if index >= inst.cur_mana_abilities.size():
				continue
			var notes := ManaTakeback.new()
			var before: Array = differ._capture(game)
			if notes.tap(game, 0, inst, index, game.tap_for_mana.bind(0, inst, index)) != "" \
					or game.awaiting_choice != null or notes.offers(game, 0).is_empty():
				continue
			var why := notes.take_back(game, 0, inst)
			var left: Array = differ._drift(before).filter(func(what: String) -> bool: return not what in THE_LOG)
			if why != "" or not left.is_empty():
				broken.append("%s #%d: %s %s" % [card_name, index, why, left])
			elif not String(card_name) in back:
				back.append(String(card_name))
	assert_eq(broken, [] as Array[String], "a tap taken back leaves nothing behind")
	back.sort()
	gut.p("gone back whole with their own change: %s" % ", ".join(PackedStringArray(back)))
	for must: String in ["Land Cap", "Lava Tubes", "River Delta", "Timberline Ridge", "Veldt", "Cinder Marsh",
			"Mogg Hollows", "Rootwater Depths", "Thalakos Lowlands", "Vec Townships", "Gemstone Mine"]:
		assert_has(back, must)
	for never: String in ["Undiscovered Paradise", "Rainbow Vale", "Elves of Deep Shadow"]:
		assert_does_not_have(back, never)
