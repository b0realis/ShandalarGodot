extends GutTest
## PAUSE → EXIT GAME HANDS THE CLOSE DOWN AS THE WINDOW'S X DOES
## (robustness campaign 2026-12-07, fixer fduel: robduel's closing note).
##
## The quit sent the window's close round the tree with
## [method Node.propagate_notification], which holds each node locked while
## its children hear it: a holder that adds a child as it hears the close
## (the adventure's close-outs show the news or the end) failed with
## "Parent node is busy setting up children" — the window's own close
## hands it down unlocked (tests/ui/test_campaign_fix_persist_window_close.gd).
## Nothing a player sees changes: the game quits at the end of the frame
## either way; the add no longer fails.


## A duel screen whose end of the process is counted, not done.
class QuitScreen:
	extends DuelScreen
	var ends := 0

	func _end_process() -> void:
		ends += 1


## A holder that shows something as it hears the close, as the world's
## close-outs do.
class Holder:
	extends Control
	var heard := 0

	func _notification(what: int) -> void:
		if what == NOTIFICATION_WM_CLOSE_REQUEST:
			heard += 1
			var shown := Control.new()
			shown.name = "ShownOnClose"
			add_child(shown)


var _policy := true


func before_each() -> void:
	_policy = get_tree().auto_accept_quit


func after_each() -> void:
	await get_tree().process_frame
	get_tree().auto_accept_quit = _policy


func test_exit_game_hands_the_close_down_unlocked() -> void:
	var holder := Holder.new()
	add_child_autofree(holder)
	var inner := Holder.new()
	holder.add_child(inner)
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	var screen := QuitScreen.new()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_eq(screen.ends, 1, "control: Exit game ends the process (counted)")
	assert_eq(holder.heard, 1, "the holder heard the close once")
	assert_eq(inner.heard, 1, "and its child after it, once")
	assert_not_null(holder.get_node_or_null("ShownOnClose"), "what it showed as it heard it was added")
	assert_not_null(inner.get_node_or_null("ShownOnClose"), "beneath it too")


func test_the_walk_reaches_each_node_once_and_lets_a_child_be_added() -> void:
	var holder := Holder.new()
	add_child_autofree(holder)
	var middle := Control.new()
	holder.add_child(middle)
	var inner := Holder.new()
	middle.add_child(inner)
	DuelScreen._send_close_down(holder)
	assert_eq(holder.heard, 1)
	assert_eq(inner.heard, 1, "a grandchild hears it once")
	assert_not_null(holder.get_node_or_null("ShownOnClose"))
	assert_not_null(inner.get_node_or_null("ShownOnClose"))
