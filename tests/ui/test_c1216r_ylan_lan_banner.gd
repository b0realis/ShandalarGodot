extends GameTest
## A FINISHED LAN DUEL IS NEVER SUSPENDED (robustness campaign 2026-12-16,
## ylan; rlan-1; game/sgmanalink/duel_view.gd).
##
## The other player clicked OK on their End of Duel window first (the
## `leave` op empties their seat), quit, or never came back: the host
## reports their seat as not connected. The winner, still reading the
## result, saw "Waiting for <name> to reconnect. The duel is suspended."
## over the table with a Reconnect button, and the badge said Suspended.
## Nothing is suspended once the duel is over. A running duel with a seat
## away still is (test_sgmanalink_visual_parity.gd pins that too).

var referee: SgPracticeMatch


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g


func _room(connected := [true, true]) -> Dictionary:
	return {"id": "r1", "name": "Banner table", "seat": 0,
		"names": ["Azure Fox", "Amber Owl"], "revision": 1, "ready": [true, true],
		"connected": connected.duplicate(), "game": referee.view(0),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen() -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.present(_room(), true, false)
	return screen


func test_the_other_seat_leaving_a_finished_duel_suspends_nothing() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var screen := _screen()
	g.concede(1)
	assert_true(g.game_over, "control: the opponent conceded")
	screen.present(_room(), true, false)
	assert_false(screen._connection_banner.visible, "control: no banner while both seats are there")
	# The opponent clicks OK on their result first: their seat is empty.
	screen.present(_room([true, false]), true, false)
	assert_false(screen._connection_banner.visible, "no 'suspended' banner over a finished duel")
	assert_eq(screen._network_badge.text, "Online", "the badge does not say Suspended")
	assert_false(screen._network_badge.tooltip_text.contains("suspended"), screen._network_badge.tooltip_text)
	assert_false(screen._connection_message().contains("reconnect"), screen._connection_message())


func test_this_seat_restored_after_the_end_suspends_nothing() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var screen := _screen()
	g.concede(0)
	screen.present(_room([false, true]), true, false)
	assert_false(screen._connection_banner.visible)
	assert_eq(screen._network_badge.text, "Online")
	assert_false(screen._connection_message().contains("suspended"), screen._connection_message())


func test_a_running_duel_with_a_seat_away_is_still_suspended() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var screen := _screen()
	screen.present(_room([true, false]), true, false)
	assert_true(screen._connection_banner.visible)
	assert_eq(screen._banner_text.text,
		"Waiting for Amber Owl to reconnect. The duel is suspended.\nThe referee keeps the table; play resumes when both seats are back.")
	assert_eq(screen._banner_button.text, "Reconnect")
	assert_eq(screen._network_badge.text, "Suspended")


func test_a_host_gone_after_the_end_is_still_said() -> void:
	# The connection itself lost over a finished duel keeps its banner: the
	# host is gone, and Leave table / Reconnect is the way on.
	advance_to_step(Mtg.Step.MAIN1)
	var screen := _screen()
	g.concede(1)
	screen.present(_room([true, false]), false, false, false, SgLocalServer.HOST_CLOSED, true)
	assert_true(screen._connection_banner.visible)
	assert_eq(screen._banner_button.text, "Leave table")
	assert_eq(screen._network_badge.text, "Offline")
