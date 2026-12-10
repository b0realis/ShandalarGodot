extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 f) — A STATIC SHIELD PREVENTS WHAT
## ITS TEXT SAYS. MtgGame.add_static_damage_effect wrote `points` 0 over every
## entry, so a static "prevent N of that damage" prevented the whole event;
## Urza's Armor ("If a source would deal damage to you, prevent 1 of that
## damage") was written as a replacement entry around it. A static entry now
## keeps its points as an amount per damage event — never used up, since the
## static is rebuilt with its source — and Urza's Armor is a plain prevention
## entry of 1. Energy Field ("Prevent all damage that would be dealt to you by
## sources you don't control") is the whole event, as printed.


## "If a source would deal damage to you, prevent 2 of that damage."
static func _plate() -> CardData:
	return CardData.new("Test Plate", "{2}", Mtg.CardType.ARTIFACT) \
		.static_ability(StaticAbility.new(_plate_shield,
			"If a source would deal damage to you, prevent 2 of that damage."))


static func _plate_shield(g: MtgGame, s: CardInstance) -> void:
	g.add_static_damage_effect(s, {"kind": &"prevent", "desc": "Test Plate", "points": 2,
		"victims": [{"player": s.controller_id}]})


func _bolt(pid: int, target: TargetRef) -> void:
	var bolt := give_hand(pid, "Lightning Bolt")
	add_mana(pid, Mtg.ManaColor.R)
	g.priority_player = pid
	assert_ok(g.cast_spell(pid, bolt, [target]))
	resolve_stack()


func test_a_static_prevent_two_prevents_two_of_each_event() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	put_synthetic(0, _plate())
	_bolt(1, TargetRef.player(0))
	assert_eq(g.players[0].life, 19, "3 - 2, not the whole Bolt")
	_bolt(1, TargetRef.player(0))
	assert_eq(g.players[0].life, 18, "and again: a static shield is never used up")


func test_a_static_prevent_two_stops_a_smaller_event_whole() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	put_synthetic(0, _plate())
	var bear := put_battlefield(1, "Grizzly Bears")
	g.deal_damage(bear, TargetRef.player(0), 2)
	assert_eq(g.players[0].life, 20)
	g.deal_damage(bear, TargetRef.player(0), 1)
	assert_eq(g.players[0].life, 20)


func test_the_static_entry_keeps_its_points() -> void:
	put_synthetic(0, _plate())
	g.recalculate()
	var found := false
	for e in g.static_damage_effects:
		if String(e["desc"]) == "Test Plate":
			found = true
			assert_eq(int(e["points"]), 2)
	assert_true(found)


func test_urzas_armor_is_a_prevention_of_one() -> void:
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	put_battlefield(0, "Urza's Armor")
	g.recalculate()
	var armor: Dictionary = {}
	for e in g.static_damage_effects:
		if String(e["desc"]) == "Urza's Armor": armor = e
	assert_false(armor.is_empty())
	assert_eq(StringName(armor.get("kind", &"")), &"prevent", "a prevention effect (CR 615)")
	assert_eq(int(armor.get("points", 0)), 1)
	advance_to_step(Mtg.Step.MAIN1)
	_bolt(1, TargetRef.player(0))
	assert_eq(g.players[0].life, 18, "3 - 1")
	assert_true(_logged("Urza's Armor prevents 1 damage from Lightning Bolt"))
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func test_energy_field_still_prevents_the_whole_event() -> void:
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Energy Field")
	_bolt(1, TargetRef.player(0))
	assert_eq(g.players[0].life, 20)
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _logged(text: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(text): return true
	return false
