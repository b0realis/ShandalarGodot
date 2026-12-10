extends GameTest
## THE SORCERY-SPEED KEYWORD PUMPS (campaign 1210, ftricks T2;
## [member AiProfile.times_sorcery_pumps], engine/ai/keyword_pumps.gd
## `main_pump`).
##
## Angelic Blessing, Cloak of Feathers, Wind Sail (Pack 6) and Fit of Rage
## (Pack 8) are sorceries: their only moment is a main phase (CR 307.1), and
## the only main phase they change anything in is the one before our attack.
## The pilot cast them through the generic pricing — at our best creature,
## for the card's printed worth, in either main phase: on a summoning-sick
## body, on one nothing could block anyway, after combat. Now each is tried
## on the search journal before the attack, on each body of ours that will
## attack, and cast when it makes the swing lethal or sets free a body their
## blocks would stop or kill and the damage it adds pays for the card;
## otherwise it is held. Every behaviour is pinned with the knob ON and
## OFF; OFF is the pilot as it shipped.


func before_each() -> void:
	CardPacks.set_enabled("pack-6", true)
	CardPacks.set_enabled("pack-8", true)
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled("pack-8", false)
	CardPacks.set_enabled("pack-6", false)


func _ai(on: bool, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.times_sorcery_pumps = on
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _plains(n: int) -> void:
	for i in n:
		put_battlefield(0, "Plains")


# --------------------------------------------------------------- held --

func test_blessing_waits_for_a_body_that_can_attack() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Grizzly Bears", true)
		_plains(3)
		var blessing := give_hand(0, "Angelic Blessing")
		put_battlefield(1, "Hill Giant")
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_eq(blessing.zone, Mtg.Zone.HAND, "a summoning-sick body attacks nobody")
		else:
			assert_string_contains(did, "cast Angelic Blessing", "the null: cast blindly")


func test_blessing_is_never_cast_after_combat() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Grizzly Bears")
		_plains(3)
		var blessing := give_hand(0, "Angelic Blessing")
		put_battlefield(1, "Hill Giant")
		advance_to_step(Mtg.Step.MAIN2)
		var did := ai.act(g)
		if on:
			assert_eq(blessing.zone, Mtg.Zone.HAND, "no attack is left to change")
		else:
			assert_string_contains(did, "cast Angelic Blessing")


func test_blessing_is_held_when_it_adds_too_little() -> void:
	# Nothing of theirs can block the Bears anyway: three more damage at
	# twenty life is not worth the card.
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Grizzly Bears")
		_plains(3)
		var blessing := give_hand(0, "Angelic Blessing")
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_eq(blessing.zone, Mtg.Zone.HAND)
		else:
			assert_string_contains(did, "cast Angelic Blessing")


# --------------------------------------------------------------- cast --

func test_blessing_makes_the_swing_lethal() -> void:
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	_plains(3)
	var wall := put_battlefield(0, "Wall of Stone", true)   # no attacker: never the target
	var blessing := give_hand(0, "Angelic Blessing")
	put_battlefield(1, "Hill Giant")
	g.players[1].life = 5
	advance_to_step(Mtg.Step.MAIN1)
	assert_string_contains(ai.act(g), "cast Angelic Blessing")
	resolve_stack()
	assert_eq(blessing.zone, Mtg.Zone.GRAVEYARD)
	assert_true(bears.has_keyword(Mtg.Keyword.FLYING), "on the body that attacks")
	assert_false(wall.has_keyword(Mtg.Keyword.FLYING))


func test_fit_of_rage_sets_the_bears_free() -> void:
	# A Hill Giant kills a Grizzly Bears and lives; a 5/5 first striker
	# kills the Giant first, so the Bears attacks.
	var ai := _ai(true)
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Mountain")
	put_battlefield(0, "Mountain")
	give_hand(0, "Fit of Rage")
	put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	assert_string_contains(ai.act(g), "cast Fit of Rage")
	resolve_stack()
	assert_true(bears.has_keyword(Mtg.Keyword.FIRST_STRIKE))


func test_wind_sail_takes_two_bodies_for_lethal() -> void:
	# One flying Bears is two damage of four; two are the game.
	var ai := _ai(true)
	var one := put_battlefield(0, "Grizzly Bears")
	var two := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Island")
	put_battlefield(0, "Island")
	give_hand(0, "Wind Sail")
	put_battlefield(1, "Hill Giant")
	put_battlefield(1, "Hill Giant")
	g.players[1].life = 4
	advance_to_step(Mtg.Step.MAIN1)
	assert_string_contains(ai.act(g), "cast Wind Sail")
	resolve_stack()
	assert_true(one.has_keyword(Mtg.Keyword.FLYING))
	assert_true(two.has_keyword(Mtg.Keyword.FLYING))


func test_cloak_of_feathers_is_kept_without_an_attack_to_change() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Island")
		var cloak := give_hand(0, "Cloak of Feathers")
		put_battlefield(1, "Serra Angel")   # flies: the Bears meets it anyway
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_eq(cloak.zone, Mtg.Zone.HAND)
		else:
			assert_string_contains(did, "cast Cloak of Feathers")


func test_cloak_of_feathers_still_draws_after_combat() -> void:
	# A cantrip's card is not lost with the attack: our second main phase
	# casts it for its draw, on either arm.
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Grizzly Bears")
		put_battlefield(0, "Island")
		give_hand(0, "Cloak of Feathers")
		put_battlefield(1, "Serra Angel")
		advance_to_step(Mtg.Step.MAIN2)
		assert_string_contains(ai.act(g), "cast Cloak of Feathers")
