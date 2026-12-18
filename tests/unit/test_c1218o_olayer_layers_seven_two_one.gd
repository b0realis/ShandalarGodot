extends GameTest
## The layer system's other leftovers (campaign 2026-12-18, Feature Ledger
## row duel-007), each PINNED: no pair of cards in the pool reaches a
## different answer, so the engine keeps its order and these tests say why.
##
## L3 — a characteristic-defining P/T (CR 613.4a, 7a) shares the 7b clock.
## A CDA is stamped with its own object, and every 7b effect that can reach
## that object is newer (a floating set has to target it, so it is made
## after the object entered) or comes with "loses all abilities" (Humility),
## which removes the CDA first. So 7a still goes before 7b in every case
## the pool can make.
##
## L4 — layer 7c adds, and additions commute: the anthems, the Auras'
## bonuses, the floating pumps and the counters (7d) give the same P/T in
## every entry order. Layer 2: control effects are a per-permanent list in
## timestamp order (ControlLayers), re-applied to a fixed point — so an
## Aura that gives control to "you" follows whoever controls the Aura (CR
## 613.8a: Control Magic depends on the effect that steals it). Layer 1:
## a copy effect replaces the copiable values, the newest last; Volrath's
## Shapeshifter's text is derived first in every pass and only for the
## object that holds it (tests/unit/test_pack_9_engine_E5_graveyard_copy.gd).

const W := Mtg.ManaColor.W


func before_all() -> void:
	CardPacks.set_enabled("pack-9", true)   # Humility, Dauthi Warlord, Steal Enchantment


func after_all() -> void:
	for id in CardPacks.available_ids():
		CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _pt(inst: CardInstance) -> Array:
	return [inst.cur_power, inst.cur_toughness]


func _enchant(pid: int, card_name: String, host: CardInstance) -> CardInstance:
	var aura := _make_instance(pid, card_name)
	g._put_on_battlefield(aura, pid, host)
	return aura


func _queen(target: CardInstance) -> void:
	var queen := put_battlefield(0, "Sorceress Queen")
	assert_ok(g.activate_ability(0, queen, 0, [TargetRef.card(target)]))
	resolve_stack()


# ------------------------------------------------- L3: 7a before 7b --

func test_a_base_pt_set_beats_nightmares_own_definition() -> void:
	for i in 3:
		put_battlefield(0, "Swamp")
	var nightmare := put_battlefield(0, "Nightmare")
	assert_eq(_pt(nightmare), [3, 3], "precondition: its CDA (7a)")
	_queen(nightmare)
	assert_eq(_pt(nightmare), [0, 2], "Sorceress Queen's 7b set applies after it")
	put_battlefield(0, "Swamp")
	assert_eq(_pt(nightmare), [0, 2], "and stays after the count changes")


func test_a_definition_counted_after_layer_six_still_yields_to_a_set() -> void:
	var warlord := put_battlefield(0, "Dauthi Warlord")
	assert_eq(warlord.cur_power, 1, "precondition: it counts its own shadow")
	_queen(warlord)
	assert_eq(_pt(warlord), [0, 2], "7a (after layer 6), then 7b")


func test_humility_older_than_nightmare_makes_it_a_one_one() -> void:
	put_battlefield(1, "Humility")
	for i in 3:
		put_battlefield(0, "Swamp")
	var nightmare := put_battlefield(0, "Nightmare")
	assert_eq(_pt(nightmare), [1, 1], "the CDA is gone, Humility's 7b set stands")


# ------------------------------------------- L4: 7c and 7d commute --

## The same white creature under Crusade, Castle, Holy Strength, a +1/+1
## counter and a Giant Growth, the permanents entering in two opposite
## orders: the same P/T. Layer 7c only adds.
func _pump_board(anthems_first: bool) -> CardInstance:
	var lions: CardInstance = null
	if anthems_first:
		put_battlefield(0, "Crusade")
		put_battlefield(0, "Castle")
		lions = put_battlefield(0, "Savannah Lions")
	else:
		lions = put_battlefield(0, "Savannah Lions")
	_enchant(0, "Holy Strength", lions)
	g.add_counters(lions, "+1/+1", 1)
	g.continuous.add_until_eot_pump(lions.id, 3, 3)
	if not anthems_first:
		put_battlefield(0, "Castle")
		put_battlefield(0, "Crusade")
	g.recalculate()
	return lions


func test_seven_c_additions_commute_in_either_entry_order() -> void:
	var first := _pt(_pump_board(true))
	before_each()
	var second := _pt(_pump_board(false))
	# 2/1 + Crusade 1/1 + Castle 0/2 + Holy Strength 1/2 + counter 1/1 + 3/3
	assert_eq(first, [8, 10])
	assert_eq(second, first, "entry order changes nothing in 7c")


# ---------------------------------------------- L4: layer 2's order --

## Control Magic gives its creature to "you" — the Aura's controller. Steal
## Enchantment on the Control Magic changes what the Control Magic does
## (CR 613.8a), so it applies first: the creature follows the Aura to the
## thief, and back again when the theft ends.
func test_control_magic_follows_whoever_controls_it() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var magic := _enchant(0, "Control Magic", bears)
	g.recalculate()
	assert_eq(bears.controller_id, 0, "precondition: Control Magic")
	var steal := _enchant(1, "Steal Enchantment", magic)
	g.recalculate()
	assert_eq(magic.controller_id, 1, "the Aura is stolen")
	assert_eq(bears.controller_id, 1, "and the creature goes with it")
	g.destroy(steal)
	g.recalculate()
	assert_eq(magic.controller_id, 0)
	assert_eq(bears.controller_id, 0, "back to Control Magic's owner")


## Two control effects on one creature: the newer decides while both last,
## the older again once the newer ends (CR 613.7).
func test_the_newest_control_effect_decides() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var magic := _enchant(0, "Control Magic", bears)
	g.recalculate()
	assert_eq(bears.controller_id, 0)
	g.gain_control_until_eot(bears, 1)
	assert_eq(bears.controller_id, 1, "the newer effect")
	advance_to_next_turn()   # the borrow ends at cleanup
	assert_eq(magic.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(bears.controller_id, 0, "the older Control Magic again")
