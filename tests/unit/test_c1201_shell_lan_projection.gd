extends GameTest
## THE GUEST'S SCREEN KNOWS IT IS AT A NETWORK TABLE (campaign 2026-12-01,
## lan L3). The referee refuses Shahrazad at a LAN table ([LanUnsupported])
## and its view marks the card unplayable, but the guest's duel screen asks
## its own projection ([SgDuelProjection]) for the card's rider
## (`cast_timing_refusal`, the hand click and a pile's castable ring), and
## the projection had never been marked: it answered "", the click started
## a cast the referee then refused, and a Shahrazad playable from a pile
## wore the ring. A projection is marked as the referee marks its game.


func before_all() -> void:
	var ids: Array[String] = ["pack-1"]
	CardPacks.set_enabled_many(ids, true)


func after_all() -> void:
	var ids: Array[String] = ["pack-1"]
	CardPacks.set_enabled_many(ids, false)


func test_a_projection_is_a_network_tables_game() -> void:
	var projection := SgDuelProjection.new()
	assert_true(LanUnsupported.is_lan(projection), "marked from the start")
	assert_false(LanUnsupported.is_lan(MtgGame.new()), "a local game is not")


func test_the_guests_projection_refuses_shahrazad_in_the_referees_words() -> void:
	assert_not_null(CardRegistry.get_card("Shahrazad"), "Pack 1 is on")
	var spell := give_hand(0, "Shahrazad")
	put_battlefield(0, "Plains")
	put_battlefield(0, "Plains")
	advance_to_step(Mtg.Step.MAIN1)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	var view := duel.view(0)
	var row: Dictionary = {}
	for card: Dictionary in view.hand:
		if card.name == "Shahrazad": row = card
	assert_false(bool(row.get("playable", true)), "the referee's view: not playable")
	var projection := SgDuelProjection.new()
	projection.ingest({"seat": 0, "game": view, "names": ["Ann", "Bob"], "deck": {}})
	var mine: CardInstance = null
	for inst in projection.players[0].hand:
		if inst.data.card_name == "Shahrazad": mine = inst
	assert_not_null(mine)
	if mine == null:
		return
	assert_eq(projection.cast_timing_refusal(0, mine), LanUnsupported.sentence("Shahrazad"),
		"the guest's screen refuses at once, with the table's own sentence")
	assert_eq(g.cast_timing_refusal(0, spell), LanUnsupported.sentence("Shahrazad"), "as the referee does")
	# Another card of the hand is not touched by the mark.
	var bears := give_hand(0, "Grizzly Bears")
	assert_eq(g.cast_timing_refusal(0, bears), "")
