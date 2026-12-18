extends GameTest
## Four card-level layer faults the layer-system campaign found (2026-12-18,
## Feature Ledger row duel-007), each against its CR 613 rule:
##
## - Mindbender Spores' grant is an effect made as its trigger resolves:
##   a "loses all abilities" OLDER than it does not take it away, a newer
##   one does (CR 613.7). It used to skip any creature already silenced.
## - Sentinel's measured base toughness is an effect made as the ability
##   resolves (CR 613.7b), not a static at Sentinel's own timestamp: an
##   older Sorceress Queen set no longer beats it.
## - Animate Artifact animates only an ARTIFACT that isn't a creature: once
##   an effect has made its host an enchantment, it applies to nothing.
## - Copy Artifact's "except it's an enchantment" is part of the copiable
##   values (CR 707.9b): a Clone of it is an enchantment too.


## Picks the very instance it is given, wherever a card is chosen.
class InstancePicker extends DecisionAgent:
	var wanted: CardInstance = null

	func answer_card(_game: MtgGame, _pid: int, candidates: Array[CardInstance],
			_prompt: String) -> CardInstance:
		if candidates.has(wanted):
			return wanted
		return null if candidates.is_empty() else candidates[0]


func before_all() -> void:
	CardPacks.set_enabled("pack-8", true)   # Mindbender Spores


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


static func _only(_g: MtgGame, _s: CardInstance, inst: CardInstance, id: int) -> bool:
	return inst.id == id


## A "loses all abilities" on [param victim] made now (a Humble resolving).
func _hush(victim: CardInstance) -> void:
	g.continuous.add_floating_static(victim, StaticAbility.removing_all_abilities(
		_only.bind(victim.id), "Loses all abilities."),
		ContinuousEffects.Duration.INDEFINITE, -1, false, victim.id)
	g.recalculate()


func _spores_block(bear: CardInstance) -> void:
	var spores := put_battlefield(1, "Mindbender Spores")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bear.id]))
	resolve_stack()
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {spores.id: bear.id}))
	resolve_stack()
	assert_eq(int(bear.counters.get("fungus", 0)), 4, "precondition: the trigger resolved")


func _enchant(pid: int, card_name: String, host: CardInstance) -> CardInstance:
	var aura := _make_instance(pid, card_name)
	g._put_on_battlefield(aura, pid, host)
	return aura


# ------------------------------------------------------ Mindbender Spores --

func test_spores_grant_survives_an_older_loss_of_all_abilities() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_hush(bear)
	assert_true(bear.cur_abilities_silenced, "precondition")
	_spores_block(bear)
	g.recalculate()
	assert_true(bear.cur_skips_untap, "the newer grant stands (CR 613.7)")
	assert_eq(bear.cur_triggered_abilities.size(), 1, "and its upkeep trigger")


func test_spores_grant_goes_with_a_newer_loss_of_all_abilities() -> void:
	var bear := put_battlefield(0, "Grizzly Bears")
	_spores_block(bear)
	assert_true(bear.cur_skips_untap, "precondition: granted")
	_hush(bear)
	assert_false(bear.cur_skips_untap, "the newer removal takes it")
	assert_eq(bear.cur_triggered_abilities.size(), 0)


# --------------------------------------------------------------- Sentinel --

func _measure(sentinel: CardInstance, giant: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [sentinel.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(1, {giant.id: sentinel.id}))
	assert_ok(g.activate_ability(0, sentinel, 0, [TargetRef.card(giant)]))
	resolve_stack()


func test_sentinels_measurement_beats_an_older_sorceress_queen() -> void:
	var sentinel := put_battlefield(0, "Sentinel")
	var giant := put_battlefield(1, "Hill Giant")   # 3/3
	var queen := put_battlefield(0, "Sorceress Queen")
	assert_ok(g.activate_ability(0, queen, 0, [TargetRef.card(sentinel)]))
	resolve_stack()
	assert_eq(_pt(sentinel), [0, 2], "precondition: the Queen's 0/2")
	_measure(sentinel, giant)
	assert_eq(_pt(sentinel), [0, 4], "the newer base toughness, the Queen's power")


func test_a_newer_sorceress_queen_beats_the_measurement() -> void:
	var sentinel := put_battlefield(0, "Sentinel")
	var giant := put_battlefield(1, "Hill Giant")
	var queen := put_battlefield(0, "Sorceress Queen")
	_measure(sentinel, giant)
	assert_eq(_pt(sentinel), [1, 4], "precondition")
	assert_ok(g.activate_ability(0, queen, 0, [TargetRef.card(sentinel)]))
	resolve_stack()
	assert_eq(_pt(sentinel), [0, 2])


func test_sentinels_measurement_ends_when_it_leaves() -> void:
	var sentinel := put_battlefield(0, "Sentinel")
	var giant := put_battlefield(1, "Hill Giant")
	_measure(sentinel, giant)
	g.return_to_hand(sentinel)
	g._put_on_battlefield(sentinel, 0)
	assert_eq(_pt(sentinel), [1, 1], "a new object (CR 400.7)")


# ------------------------------------------------------- Animate Artifact --

func test_animate_artifact_lets_go_of_a_host_that_is_no_artifact() -> void:
	var tome := put_battlefield(0, "Jayemdae Tome")
	_enchant(0, "Animate Artifact", tome)
	g.recalculate()
	assert_true(tome.is_creature(), "precondition")
	g.continuous.add_type_change(tome.id, {"set_types": Mtg.CardType.ENCHANTMENT})
	g.recalculate()
	assert_eq(tome.cur_types, Mtg.CardType.ENCHANTMENT,
		"not an enchanted artifact any more: the Aura animates nothing")


# ---------------------------------------------------------- Copy Artifact --

func test_a_clone_of_a_copy_artifact_is_an_enchantment_too() -> void:
	var picker := InstancePicker.new()
	g.set_agent(0, picker)
	var juggernaut := put_battlefield(1, "Juggernaut")
	picker.wanted = juggernaut
	var copy := put_battlefield(0, "Copy Artifact")
	assert_eq(copy.data.card_name, "Juggernaut", "precondition: it copied")
	assert_true(copy.is_type(Mtg.CardType.ENCHANTMENT), "Copy Artifact's exception")
	assert_true(copy.is_type(Mtg.CardType.ARTIFACT) and copy.is_creature())
	picker.wanted = copy
	var clone := put_battlefield(0, "Clone")
	assert_eq(clone.data.card_name, "Juggernaut", "precondition: it copied the copy")
	assert_true(clone.is_type(Mtg.CardType.ENCHANTMENT),
		"the exception is a copiable value (CR 707.9b)")
	assert_false(juggernaut.is_type(Mtg.CardType.ENCHANTMENT), "the original is untouched")
	assert_false(CardRegistry.get_card("Juggernaut").is_type(Mtg.CardType.ENCHANTMENT),
		"and so is the shared definition")


func test_a_copy_artifact_back_in_hand_is_itself_again() -> void:
	var picker := InstancePicker.new()
	g.set_agent(0, picker)
	picker.wanted = put_battlefield(1, "Sol Ring")
	var copy := put_battlefield(0, "Copy Artifact")
	assert_eq(copy.data.card_name, "Sol Ring", "precondition")
	g.return_to_hand(copy)
	assert_eq(copy.data.card_name, "Copy Artifact")
	assert_eq(copy.data.types, Mtg.CardType.ENCHANTMENT)
