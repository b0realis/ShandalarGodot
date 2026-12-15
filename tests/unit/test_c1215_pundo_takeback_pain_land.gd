extends GameTest
## A PAIN LAND UNDER THE TAKE-BACK (campaign 1215, U1; [ManaTakeback]).
## Adarkar Wastes (Ice Age, pack 3): its colorless tap is a plain {T} and
## goes back; its white or blue comes with a point of damage and stands.


func before_each() -> void:
	CardPacks.set_enabled(IceAgePack.ID, true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	CardPacks.set_enabled(IceAgePack.ID, false)


func test_the_colorless_tap_goes_back_and_the_painful_one_stands() -> void:
	var takeback := ManaTakeback.new()
	var wastes := put_battlefield(0, "Adarkar Wastes")
	g.recalculate()
	var plain := -1
	var painful := -1
	for i in wastes.cur_mana_abilities.size():
		if wastes.cur_mana_abilities[i].pain > 0:
			painful = i
		elif plain == -1:
			plain = i
	assert_gt(plain, -1, "control: a colorless ability")
	assert_gt(painful, -1, "control: a painful one")
	assert_ok(takeback.tap(g, 0, wastes, plain, g.tap_for_mana.bind(0, wastes, plain)))
	assert_eq(takeback.offers(g, 0), [wastes.id], "the colorless tap is plain")
	assert_eq(takeback.take_back(g, 0, wastes), "")
	assert_false(wastes.tapped)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_true(ManaTakeback.pays_more_than_a_tap(wastes.cur_mana_abilities[painful]))
	assert_ok(takeback.tap(g, 0, wastes, painful, g.tap_for_mana.bind(0, wastes, painful)))
	assert_eq(g.players[0].life, 19, "control: the land's damage")
	assert_eq(takeback.offers(g, 0), [], "the painful tap is not offered back")
	assert_true(takeback.stands(g, 0, wastes))
	assert_eq(takeback.take_back(g, 0, wastes), ManaTakeback.NOT_PLAIN % "Adarkar Wastes")
	assert_true(wastes.tapped)
	assert_eq(g.players[0].mana_pool.total(), 1, "its mana stays")
