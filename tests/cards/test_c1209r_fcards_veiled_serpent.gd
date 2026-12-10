extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 i) — VEILED SERPENT'S REFUSAL NAMES
## THE ISLAND. Its granted "This creature can't attack unless defending
## player controls an Island." was exact, but the refusal read a plain "can't
## attack"; it now reads as Sea Serpent's printed clause does — and that
## shared sentence says "an Island" (it read "a Island").


func before_each() -> void:
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _cast_ritual() -> void:
	var ritual := give_hand(0, "Dark Ritual")
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.cast_spell(0, ritual, []))
	resolve_stack()


func test_the_serpents_refusal_names_the_island() -> void:
	var serpent := put_battlefield(1, "Veiled Serpent")
	_cast_ritual()
	assert_true(serpent.is_creature(), "precondition: woken")
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(CombatState.attack_illegality(g, serpent, 0),
		"can't attack unless the defending player controls an Island")
	assert_eq(g.declare_attackers(1, [serpent.id]),
		"Veiled Serpent can't attack: can't attack unless the defending player controls an Island")
	assert_true(serpent.cur_cant_attack, "the readers of the live ban still see it")


func test_sea_serpents_printed_clause_reads_the_same() -> void:
	put_battlefield(1, "Island")   # its own "when you control no Islands"
	var serpent := put_battlefield(1, "Sea Serpent")
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(g.declare_attackers(1, [serpent.id]),
		"Sea Serpent can't attack: can't attack unless the defending player controls an Island")


func test_with_an_island_the_serpent_attacks_and_names_nothing() -> void:
	var serpent := put_battlefield(1, "Veiled Serpent")
	put_battlefield(0, "Island")
	_cast_ritual()
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(CombatState.attack_illegality(g, serpent, 0), "")
	assert_ok(g.declare_attackers(1, [serpent.id]))


func test_humility_arriving_later_removes_the_named_clause_too() -> void:
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	var serpent := put_battlefield(1, "Veiled Serpent")
	_cast_ritual()
	put_battlefield(0, "Humility")
	assert_false(serpent.cur_cant_attack)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(CombatState.attack_illegality(g, serpent, 0), "", "the newer Humility removed it")
