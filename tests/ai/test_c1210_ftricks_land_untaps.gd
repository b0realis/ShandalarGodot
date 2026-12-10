extends GameTest
## UNTAPPING A LAND FOR MANA (campaign 1210, ftricks T1;
## [member AiProfile.untaps_lands_for_mana], engine/ai/land_untaps.gd).
##
## Ley Druid's "{T}: Untap target land" is not a mana ability (it targets,
## CR 605.1a), so it uses the stack: tap the land for mana — the mana
## waits in the pool until the step ends (CR 500.4) — untap it with the
## Druid, tap it again. One more land's mana for the creature's tap. The
## pilot never used it: the cast ranking counted only untapped sources, and
## the ability scorer has no arm for an untap. Now the ranking counts each
## such untap as one more tap of a land, and when the spell it chose cannot
## be paid without it, the untapper is bought first (an already-tapped land
## first, so nothing floats) and the spell cast from the pool and the land
## standing back up. A summoning-sick Druid cannot pay {T} (CR 302.6); one
## the defence needs stays home. "Untap up to N lands" (Peregrine Drake,
## Snap …) already untapped our own lands, the biggest first; it now takes
## the land whose color the hand is waiting for. Every behaviour is pinned
## with the knob ON and OFF; OFF is the pilot as it shipped.

const UNTAP := preload("res://cards/sets/usg/_untap.gd")


func _ai(on: bool, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.untaps_lands_for_mana = on
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _forests(n: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(put_battlefield(0, "Forest"))
	return out


# ------------------------------------------------------------ the untapper --

func test_ley_druid_pays_for_the_five_drop() -> void:
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		var druid := put_battlefield(0, "Ley Druid")
		_forests(4)
		var tree := give_hand(0, "Ironroot Treefolk")   # {4}{G}
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Ley Druid untaps Forest")
			assert_true(druid.tapped, "the Druid paid {T}")
			assert_eq(g.players[0].mana_pool.total(), 1, "the Forest's first {G} waits in the pool")
			resolve_stack()
			assert_string_contains(ai.act(g), "cast Ironroot Treefolk")
			resolve_stack()
			assert_eq(tree.zone, Mtg.Zone.BATTLEFIELD)
			assert_eq(g.players[0].mana_pool.total(), 0, "nothing left over to burn")
		else:
			assert_eq(did, "pass", "the null: the Druid is never used")
			assert_false(druid.tapped)
			assert_eq(tree.zone, Mtg.Zone.HAND)


func test_an_already_tapped_land_floats_nothing() -> void:
	# One Forest was spent on the first Bears; the Druid stands it back up
	# for the second, with no mana in the pool meanwhile.
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		put_battlefield(0, "Ley Druid")
		_forests(3)
		var first := give_hand(0, "Grizzly Bears")
		var second := give_hand(0, "Grizzly Bears")
		advance_to_step(Mtg.Step.MAIN1)
		assert_string_contains(ai.act(g), "cast Grizzly Bears")
		resolve_stack()
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Ley Druid untaps Forest")
			assert_eq(g.players[0].mana_pool.total(), 0, "the land was tapped already")
			resolve_stack()
			assert_string_contains(ai.act(g), "cast Grizzly Bears")
			resolve_stack()
			assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
			assert_eq(second.zone, Mtg.Zone.BATTLEFIELD)
		else:
			assert_eq(did, "pass")
			assert_eq(second.zone, Mtg.Zone.HAND)


func test_no_untap_for_a_spell_the_lands_pay_for() -> void:
	var ai := _ai(true)
	var druid := put_battlefield(0, "Ley Druid")
	_forests(4)
	give_hand(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	assert_string_contains(ai.act(g), "cast Grizzly Bears")
	assert_false(druid.tapped, "the Druid is not tapped for mana nobody needs")


func test_a_summoning_sick_druid_cannot() -> void:
	var ai := _ai(true)
	var druid := put_battlefield(0, "Ley Druid", true)
	_forests(4)
	var tree := give_hand(0, "Ironroot Treefolk")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(ai.act(g), "pass")
	assert_false(druid.tapped)
	assert_eq(tree.zone, Mtg.Zone.HAND)


func test_the_druid_stays_home_when_the_defence_needs_it() -> void:
	# At three life against two Grizzly Bears the Druid is a blocker the
	# next turn cannot do without.
	var ai := _ai(true)
	var druid := put_battlefield(0, "Ley Druid")
	_forests(4)
	var tree := give_hand(0, "Ironroot Treefolk")
	put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Grizzly Bears")
	g.players[0].life = 3
	advance_to_step(Mtg.Step.MAIN1)
	ai.act(g)
	assert_false(druid.tapped)
	assert_eq(tree.zone, Mtg.Zone.HAND)


func test_no_floating_mana_at_our_last_life_under_mana_burn() -> void:
	var ai := _ai(true)
	g.rules.mana_burn = true
	var druid := put_battlefield(0, "Ley Druid")
	_forests(4)
	give_hand(0, "Ironroot Treefolk")
	g.players[0].life = 1
	advance_to_step(Mtg.Step.MAIN1)
	ai.act(g)
	assert_false(druid.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_the_untap_is_never_sold_as_an_ability_alone() -> void:
	# Nothing in hand to pay for: the Druid does nothing in either main.
	var ai := _ai(true)
	var druid := put_battlefield(0, "Ley Druid")
	var lands := _forests(2)
	g.tap_permanent(lands[0])
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(lands[0])
	assert_eq(ai.act(g), "pass")
	assert_false(druid.tapped)


# -------------------------------------------------- "untap up to N lands" --

func test_untap_up_to_takes_the_color_the_hand_waits_for() -> void:
	# A tapped Island (older) and a tapped Forest; one may untap. The
	# Bears in hand waits for {G} beside the untapped Mountain.
	for on in [false, true]:
		before_each()
		_ai(on)
		var island := put_battlefield(0, "Island")
		var forest := put_battlefield(0, "Forest")
		put_battlefield(0, "Mountain")
		give_hand(0, "Grizzly Bears")
		advance_to_step(Mtg.Step.MAIN1)
		g.tap_permanent(island)
		g.tap_permanent(forest)
		var source := give_hand(0, "Grizzly Bears")   # only names the question
		var done: int = UNTAP.UntapUpToEffect.untap_lands(g, 0, 1, source)
		assert_eq(done, 1)
		if on:
			assert_false(forest.tapped, "the Forest the Bears waits for")
			assert_true(island.tapped)
		else:
			assert_false(island.tapped, "the null: the engine's order, oldest first")
			assert_true(forest.tapped)


func test_untap_up_to_still_takes_every_land_it_may() -> void:
	var ai := _ai(true)
	var lands := [put_battlefield(0, "Island"), put_battlefield(0, "Forest"),
		put_battlefield(0, "Forest")]
	var theirs := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	for land in lands:
		g.tap_permanent(land)
	g.tap_permanent(theirs)
	give_hand(0, "Merfolk of the Pearl Trident")   # {U}
	give_hand(0, "Grizzly Bears")                  # {1}{G}
	var source := give_hand(0, "Grizzly Bears")
	assert_not_null(ai)
	var done: int = UNTAP.UntapUpToEffect.untap_lands(g, 0, 2, source)
	assert_eq(done, 2)
	assert_true(theirs.tapped, "never an opponent's land")
	assert_false(lands[0].tapped, "the Island the Merfolk waits for")
	var forests_up := 0
	for land in [lands[1], lands[2]]:
		if not land.tapped: forests_up += 1
	assert_eq(forests_up, 1, "and one Forest, not both")


# --------------------------------------------------------- Pack 10's Elder --

func test_argothian_elder_stands_two_lands_back_up() -> void:
	CardPacks.set_enabled("pack-10", true)
	for on in [false, true]:
		before_each()
		var ai := _ai(on)
		var elder := put_battlefield(0, "Argothian Elder")
		_forests(4)
		var wurm := give_hand(0, "Craw Wurm")   # {4}{G}{G}
		advance_to_step(Mtg.Step.MAIN1)
		var did := ai.act(g)
		if on:
			assert_string_contains(did, "Argothian Elder untaps Forest")
			assert_true(elder.tapped)
			resolve_stack()
			assert_string_contains(ai.act(g), "cast Craw Wurm")
			resolve_stack()
			assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD)
		else:
			assert_eq(did, "pass")
			assert_eq(wurm.zone, Mtg.Zone.HAND)
	g = null
	CardPacks.set_enabled("pack-10", false)
