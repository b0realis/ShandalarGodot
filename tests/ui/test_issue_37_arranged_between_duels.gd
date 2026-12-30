extends GutTest
## GitHub issue #37 (2026-12-30): "Arrange your cards" and "Arrange
## opponent's cards" were off again at every duel. The choice is the
## player's: each half is remembered, and the next duel begins with it.

var _saved := {}


func before_each() -> void:
	for key in [ArrangeButton.KEPT_MINE, ArrangeButton.KEPT_THEIRS]:
		_saved[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)


func after_each() -> void:
	for key in _saved:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])


func _duel(config: DuelConfig = null) -> DuelScreen:
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	if config != null:
		screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	return screen


func test_a_duel_begins_unarranged_until_the_player_asks() -> void:
	var screen := await _duel()
	assert_eq(screen._arranged, [false, false] as Array[bool])
	assert_false(screen._arrange_button.button_pressed)


func test_the_button_is_remembered_by_the_next_duel() -> void:
	var first := await _duel()
	first._arrange_button.button_pressed = true
	assert_eq(first._arranged, [true, true] as Array[bool])
	first.queue_free()
	await get_tree().process_frame
	var next := await _duel()
	assert_eq(next._arranged, [true, true] as Array[bool], "both halves, as they were left")
	next._refresh()
	assert_true(next._arrange_button.button_pressed, "and the button says so")
	next._arrange_button.button_pressed = false
	next.queue_free()
	await get_tree().process_frame
	assert_eq((await _duel())._arranged, [false, false] as Array[bool], "off is remembered as well")


func test_each_half_is_remembered_by_itself() -> void:
	var first := await _duel()
	first._arrange_seat(1, true)
	first.queue_free()
	await get_tree().process_frame
	var next := await _duel()
	assert_eq(next._arranged, [false, true] as Array[bool], "the opponent's half only")
	next._refresh()
	assert_false(next._arrange_button.button_pressed, "the button is for the whole table")


func test_yours_is_yours_in_either_seat() -> void:
	ArrangeButton.keep(true, true)
	var config := DuelConfig.hotseat_default()
	config.pilots = [AiProfile.wizard(), null]
	var screen := await _duel(config)
	assert_eq(screen._human_seat(), 1, "control: the player sits in the second seat")
	assert_eq(screen._arranged, [false, true] as Array[bool])
