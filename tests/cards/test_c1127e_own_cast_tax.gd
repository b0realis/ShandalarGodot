extends GameTest
## A PERMANENT THAT TAXES EVERY CAST DOES NOT TAX ITS OWN (2026-11-27): the
## spell on the stack was made a listener of its own cast whenever it
## printed any cast trigger — meant for Mana Vortex's "When you cast this
## spell" — so Nether Void countered itself and Spellshock shocked its
## caster. Only a trigger that says so hears its own cast now
## ([member TriggeredAbility.hears_own_cast]).


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func test_nether_void_is_not_countered_by_its_own_toll() -> void:
	var void_card := give_hand(0, "Nether Void")
	add_mana(0, Mtg.ManaColor.B, 4)
	assert_ok(g.cast_spell(0, void_card, []))
	assert_eq(g.stack.size(), 1, "no toll trigger above it")
	resolve_stack()
	assert_eq(void_card.zone, Mtg.Zone.BATTLEFIELD)


func test_spellshock_does_not_shock_its_own_casting() -> void:
	if not CardRegistry.has_card("Spellshock"):
		pass_test("the pack with Spellshock is not on in this run")
		return
	var shock := give_hand(0, "Spellshock")
	add_mana(0, Mtg.ManaColor.R, 3)
	assert_ok(g.cast_spell(0, shock, []))
	resolve_stack()
	assert_eq(shock.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].life, 20)


func test_a_void_on_the_table_still_taxes_the_next_spell() -> void:
	put_battlefield(1, "Nether Void")
	var bears := give_hand(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bears, []))
	assert_eq(g.stack.size(), 2, "the toll goes on above the Bears")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "unpaid: countered")


func test_mana_vortex_still_hears_its_own_cast() -> void:
	put_battlefield(0, "Island")
	var vortex := give_hand(0, "Mana Vortex")
	add_mana(0, Mtg.ManaColor.U, 3)
	assert_ok(g.cast_spell(0, vortex, []))
	assert_eq(g.stack.size(), 2, "its own toll above it")
