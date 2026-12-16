extends GutTest
## MAGIC BATTLE'S NAME BOX TAKES NO CONTROL CHARACTERS INTO THE DUEL
## (robustness campaign 2026-12-16, rengine-4 and rsave's note). The log's
## card-id marks are the characters U+0001–U+0003; a name holding them (a
## paste, a hand-edited `battle_name_N`) mangled the duel's log. The seat's
## name is cleaned as it is taken into the duel and as a remembered name is
## put back in the box; a name of nothing but them takes the seat's default.

var screen: SetupScreen


func before_each() -> void:
	SetupScreen.forget_choices()
	screen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	SetupScreen.forget_choices()


func test_the_seat_name_is_cleaned_of_control_characters() -> void:
	screen._apply_mode(SetupScreen.BattleMode.HOTSEAT)
	screen._name_edits[0].text = "Le\u0001na\u0003"
	screen._name_edits[1].text = "\u0001\u0002\u0003"
	screen._seed_edit.text = "7"
	var config := screen._build_config()
	assert_not_null(config)
	if config != null:
		assert_eq(config.player_names[0], "Lena")
		assert_eq(config.player_names[1], "Player 2", "nothing left: the seat's default")


func test_a_remembered_name_is_put_back_clean() -> void:
	Settings.set_value(SetupScreen.REMEMBER_PREFIX + "name_0", "Le\u0001na")
	var fresh: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(fresh)
	await get_tree().process_frame
	assert_eq(fresh._name_edits[0].text, "Lena")
