extends GameTest
## THE MANA BURST ASKS THE COLORS (the bug campaign of 2026-12-16, xai,
## hai-2; engine/ai/keyword_pumps.gd `mana_burst`). An untap on our own
## tapped Sol Ring is a ritual when the mana it stands back up pays for a
## spell in hand. It counted that mana as a plain number, so a Sol Ring's
## {C}{C} was counted toward a Serra Angel's {W}{W}: with three Islands and
## a Plains the computer cast Twiddle on the Ring and then could not cast
## the Angel, the Twiddle thrown away. The burst now plans the spell's cost
## against the mana it would leave: our sources less the untap spell's own
## payment, plus the source's own mana.


func _wizard() -> AiPlayer:
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	return ai


## A tapped Sol Ring, [param lands], Twiddle and Serra Angel in hand, our
## first main phase. The two acts the pilot makes from there, and whether
## the Angel was cast.
func _burst(lands: Array) -> Dictionary:
	before_each()
	var ai := _wizard()
	var ring := put_battlefield(0, "Sol Ring")
	for land in lands: put_battlefield(0, String(land))
	var twiddle := give_hand(0, "Twiddle")
	give_hand(0, "Serra Angel")
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(ring)
	var first := ai.act(g)
	resolve_stack()
	var second := ai.act(g)
	resolve_stack()
	var angels := g.players[0].battlefield.filter(func(c: CardInstance) -> bool:
		return c.data.card_name == "Serra Angel").size()
	return {"first": first, "second": second, "angel": angels, "twiddle": twiddle.zone}


func test_no_burst_for_a_spell_its_colorless_mana_still_cannot_pay() -> void:
	# {U} for the Twiddle leaves {U}{U}{W} and the Ring's {C}{C}: five mana,
	# one white. Serra Angel wants {W}{W}.
	var seen := _burst(["Island", "Island", "Island", "Plains"])
	assert_false(String(seen["first"]).contains("Twiddle"), "no Twiddle for a spell it still cannot pay")
	assert_eq(seen["twiddle"], Mtg.Zone.HAND, "the Twiddle is kept")
	assert_eq(seen["angel"], 0)


func test_the_burst_that_pays_still_comes() -> void:
	# Two Plains: {U} for the Twiddle leaves {U}{W}{W} and {C}{C} — the Angel.
	var seen := _burst(["Island", "Island", "Plains", "Plains"])
	assert_string_contains(String(seen["first"]), "Twiddle")
	assert_eq(seen["angel"], 1, "and the Angel is cast with the Ring's mana")
