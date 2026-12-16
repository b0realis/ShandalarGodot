extends GutTest
## THE COMPUTER WAITS UNDER A TRY OUT WINDOW (the bug campaign of
## 2026-12-16, hduel-2; [DuelTryMenu]).
##
## The class note says the duel waits under the block's windows (the card
## windows, the life window), and the screen counted them modal — but the
## computer's clock never asked: it passed, cast and attacked under the
## window. Pinned here: no dwell is armed and an armed one does nothing while
## a window is up; the window's Cancel lets the computer go on (no stall);
## the duel's end puts the window away.

func after_each() -> void:
	await get_tree().process_frame


## A Test hands duel in the computer's first main phase, its priority: it
## holds a Hill Giant and three Mountains.
func _computer_turn_test_duel() -> DuelScreen:
	var p := DuelPosition.new()
	p.add(0, DuelPosition.TABLE, "Forest")
	p.add(0, DuelPosition.TABLE, "Grizzly Bears")
	p.add(0, DuelPosition.HAND, "Giant Growth")
	for i in 3:
		p.add(1, DuelPosition.TABLE, "Mountain")
	p.add(1, DuelPosition.HAND, "Hill Giant")
	p.active_player = 1
	p.step = Mtg.Step.MAIN1
	var base := DuelConfig.hotseat_default()
	base.pilots = [null, AiProfile.wizard()]
	base.player_names = ["Marton", "Cromer"]
	base.pace = 1000.0
	base.rng_seed = 4242
	var config := base.for_test(p, 4242)
	config.pace = 1000.0
	var table: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	table.config = config
	table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(table)
	for i in 3:
		await get_tree().process_frame
	return table


func _state(t: DuelScreen) -> Array:
	var game := t.game
	return [game.current_step(), game.priority_player, game.stack.size(),
		game.players[1].hand.size(), game.log_lines.size()]


func _button(window: Control, words: String) -> Button:
	for node in window.find_children("*", "Button", true, false):
		if (node as Button).text == words:
			return node as Button
	return null


func test_the_computer_waits_under_a_card_window() -> void:
	var t := await _computer_turn_test_duel()
	assert_eq(t._ai_seat_to_act(), 1, "control: the computer is to act")
	t.try_out().open_picker(0, true)
	assert_true(t.try_out_window_open(), "control: the card window is up")
	t._ai_pending = false
	t._maybe_schedule_ai()
	assert_false(t._ai_pending, "no dwell is armed under the window")
	var before := _state(t)
	t._ai_step()
	assert_eq(_state(t), before, "an armed dwell does nothing under the window")
	t.try_out().close_window()


func test_the_computer_waits_under_the_life_window() -> void:
	var t := await _computer_turn_test_duel()
	t.try_out().open_life(1)
	assert_true(t.try_out_window_open(), "control: the life window is up")
	var before := _state(t)
	t._ai_step()
	assert_eq(_state(t), before, "nothing happens under the life window either")
	t.try_out().close_window()


func test_the_windows_cancel_lets_the_computer_go_on() -> void:
	var t := await _computer_turn_test_duel()
	t.try_out().open_picker(0, false)
	var window := t.get_node(DuelTryMenu.WINDOW) as Control
	var cancel := _button(window, "Cancel")
	assert_not_null(cancel, "control: the window has its Cancel")
	t._ai_pending = false
	cancel.pressed.emit()
	assert_false(t.try_out_window_open(), "Cancel puts the window away")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(t._ai_pending, "and the computer's next act is armed again: no stall")
	var before := _state(t)
	t._ai_step()
	assert_ne(_state(t), before, "and it acts")


func test_an_entry_used_lets_the_computer_go_on() -> void:
	var t := await _computer_turn_test_duel()
	t.try_out().open_life(0)
	var window := t.get_node(DuelTryMenu.WINDOW) as Control
	(window.find_child("TryOutLife", true, false) as SpinBox).value = 7
	_button(window, "OK").pressed.emit()
	assert_eq(t.game.players[0].life, 7, "control: the life was set")
	assert_false(t.try_out_window_open())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(t._ai_pending, "the computer's next act is armed after a use too")


func test_the_duels_end_puts_the_window_away() -> void:
	var t := await _computer_turn_test_duel()
	t.try_out().open_picker(1, true)
	assert_true(t.try_out_window_open())
	t.game.concede(0)
	assert_true(t.game.game_over, "control: the duel is over")
	assert_false(t.try_out_window_open(), "the window does not stay up under the End of Duel window")
