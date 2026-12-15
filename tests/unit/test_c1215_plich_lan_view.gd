extends GameTest
## WHAT A LAN SEAT'S VIEW CARRIES FOR THE DUEL-SCREEN CAMPAIGN OF 2026-12-15
## (SGManalink; the protocol's number is the lead's to move, once, for the
## whole campaign):
##
##  * `presentation.players[i].lich_cards` (required) — the Lich Register's
##    number for each seat, counted by the referee, because a view's cards
##    do not say which of them are tokens ([LichRegister.cards_in_play]);
##  * the eight new sound cues, each a key a seat accepts
##    ([constant SgDuelPresentation.CUES]) — a seat refuses a whole view
##    over a cue it does not know.


func _match() -> SgPracticeMatch:
	var match_state := SgPracticeMatch.new(42)
	match_state.game = g
	return match_state


func test_each_seats_view_carries_the_lich_registers_number() -> void:
	put_battlefield(1, "Lich")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	g.create_token(1, CardRegistry.get_card("Grizzly Bears"))
	put_battlefield(0, "Forest")
	var match_state := _match()
	for viewer in 2:
		var view := match_state.view(viewer)
		assert_true(SgViewProtocol.game(view), "seat %d reads its view" % viewer)
		var rows: Array = view.presentation.players
		assert_eq(int(rows[1].lich_cards), 3, "the Lich and two Swamps: a token is not a card")
		assert_eq(int(rows[0].lich_cards), 1, "counted for a seat without a Lich too")


func test_the_number_is_required_and_is_a_number_of_cards() -> void:
	var view := _match().view(0)
	assert_true(SgViewProtocol.game(view))
	for change in [["erase"], [-1], ["many"], [SgProtocol.MAX_CARDS + 1], [1.5]]:
		var broken := view.duplicate(true)
		if str(change[0]) == "erase":
			broken.presentation.players[0].erase("lich_cards")
		else:
			broken.presentation.players[0]["lich_cards"] = change[0]
		assert_false(SgViewProtocol.game(broken), str(change))


func test_the_new_cues_cross_the_table() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var tim := put_battlefield(0, "Prodigal Sorcerer")
	var skeletons := put_battlefield(0, "Drudge Skeletons")
	var match_state := _match()
	match_state.view(0)   # the referee is listening from here
	g.shuffle_library(0)
	g.add_counters(bears, "+1/+1", 1)
	g.set_color(bears, Mtg.ManaColor.U)
	g.change_text(bears, "color_word", Mtg.ManaColor.G, Mtg.ManaColor.U)
	g.change_control(bears, 0)
	assert_ok(g.activate_ability(0, tim, 0, [TargetRef.player(1)]))
	resolve_stack()
	add_mana(0, Mtg.ManaColor.B)
	assert_ok(g.activate_ability(0, skeletons, 0, []))
	resolve_stack()
	g.destroy(skeletons)
	g.exile_permanent(bears)
	for viewer in 2:
		var view := match_state.view(viewer)
		assert_true(SgViewProtocol.game(view), "seat %d accepts every cue" % viewer)
		var keys: Array = []
		for item in view.presentation.cues:
			keys.append(String(item.cue))
		for cue in ["sfx_shuffle", "sfx_counter", "sfx_color_change", "sfx_text_change",
				"sfx_control", "sfx_fast_effect_tap", "sfx_fast_effect", "sfx_regen", "sfx_exile"]:
			assert_has(keys, cue, "seat %d is sent %s" % [viewer, cue])


func test_a_cue_nobody_knows_still_refuses_the_view() -> void:
	var match_state := _match()
	match_state.view(0)
	g.shuffle_library(0)
	var view := match_state.view(0)
	assert_true(SgViewProtocol.game(view))
	var broken := view.duplicate(true)
	broken.presentation.cues[0]["cue"] = "sfx_made_up"
	assert_false(SgViewProtocol.game(broken))
