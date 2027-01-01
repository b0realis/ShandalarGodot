extends GameTest
## GitHub issue #53 (2027-01-01), the engine's half: an attack cost that
## sacrifices permanents by name ([member CardInstance.cur_attack_costs]'s
## `sacrifices`) is counted over the whole declaration, asked of the
## attacker before anything is paid, and never proposed by the computer
## where it cannot be met.


func _to_attack(names: Array) -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	var out: Array = []
	for n in names:
		var inst := put_battlefield(0, n)
		inst.tapped = false
		out.append(inst)
	return out


func test_slots_are_matched_not_just_counted() -> void:
	var two := _to_attack(["Leviathan", "Leviathan"])
	for i in 3: put_battlefield(0, "Island")
	put_battlefield(0, "Forest")
	assert_true(g.attack_sacrifices_fit(0, [two[0]]))
	assert_false(g.attack_sacrifices_fit(0, two), "three Islands are not four; a Forest is no Island")
	put_battlefield(0, "Tropical Island")
	assert_true(g.attack_sacrifices_fit(0, two), "a Tropical Island is one")


func test_a_declaration_it_cannot_pay_is_refused_whole() -> void:
	var two := _to_attack(["Leviathan", "Leviathan"])
	for i in 3: put_battlefield(0, "Island")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ne(g.declare_attackers(0, [two[0].id, two[1].id]), "", "refused")
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size(), 3, "nothing paid")
	assert_eq(g.declare_attackers(0, [two[0].id]), "", "one of them may go")
	assert_eq(g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land()).size(), 1)


func test_the_computer_sends_what_it_can_pay_for() -> void:
	var two := _to_attack(["Leviathan", "Leviathan"])
	var bears := put_battlefield(0, "Grizzly Bears")
	for i in 3: put_battlefield(0, "Island")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var ai := AiPlayer.new(0, AiProfile.wizard())
	var kept: Array = ai._trim_attackers_to_lands(g, [two[0].id, two[1].id, bears.id])
	assert_eq(kept.size(), 2, "one Leviathan and the Bears")
	assert_true(kept.has(bears.id))
	assert_eq(g.declare_attackers(0, kept), "", "and the engine takes it")


func test_the_wizard_and_the_sprites_are_in_the_plan() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Apprentice Wizard")
	var island := put_battlefield(0, "Island")
	assert_true(g.try_pay(0, ManaCost.parse("{3}")), "an Island and the Wizard pay {3}")
	assert_true(island.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)
