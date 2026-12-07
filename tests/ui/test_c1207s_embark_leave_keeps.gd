extends GutTest
## THE HANDICAPS AND IRONMAN KEPT WHEN THE EMBARK IS LEFT (the smoothness
## campaign of 2026-12-07, F9): the choices were remembered only as the hero
## set out, so a player who barred thirty cards, left the Embark to look at
## something on the title and came back found every handicap off and the
## list empty. Leave (and Escape) now keep the handicaps — the list with them
## — and the Ironman switch the player set; nothing else about remembering
## changes: the other choices are kept as the hero sets out, as before.


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _embark() -> EmbarkScreen:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func test_leave_keeps_the_handicaps_the_list_and_ironman() -> void:
	var screen := await _embark()
	assert_false(screen.setup.ironman, "off at the first level")
	screen.open_handicaps()
	var window := screen._handicaps
	window.choose(Handicaps.NO_MULLIGANS, true)
	window.choose_rarity(Handicaps.PAUPER)
	for card_name in ["Serra Angel", "Shivan Dragon", "Juggernaut"]:
		window.bar(card_name)
	window.close()
	screen.ironman_button.button_pressed = true
	screen.choose_color("red")
	var chosen := screen.setup.handicaps.duplicate(true)
	screen.leave()
	var again := await _embark()
	assert_eq(again.setup.handicaps, chosen, "the handicaps and the list kept")
	assert_eq((again.find_child("HandicapSummary", true, false) as Label).text, Handicaps.summary(chosen))
	assert_true(again.setup.ironman, "Ironman kept")
	assert_true(again.ironman_button.button_pressed, "and shown")
	assert_eq(again.setup.color, "white", "the other choices: remembered as the hero sets out, as before")


func test_escape_leaves_and_keeps_them_too() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	screen._handicaps.bar("Serra Angel")
	screen.close_handicaps()
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	screen._unhandled_input(escape)
	assert_true(screen._leaving, "Escape is Leave")
	var again := await _embark()
	assert_eq(Handicaps.excluded(again.setup.handicaps), ["Serra Angel"] as Array[String])


func test_none_and_ironman_off_are_kept_as_well() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	screen._handicaps.choose(Handicaps.ONE_COPY, true)
	screen.ironman_button.button_pressed = true
	screen.leave()
	var second := await _embark()
	assert_true(Handicaps.on(second.setup.handicaps, Handicaps.ONE_COPY))
	second.open_handicaps()
	second._handicaps.clear()
	second.ironman_button.button_pressed = false
	second.leave()
	var third := await _embark()
	assert_eq(third.setup.handicaps, {}, "None kept")
	assert_false(third.setup.ironman, "Ironman off kept")


func test_ironman_that_came_with_a_difficulty_goes_with_it() -> void:
	# The difficulty is remembered as the hero sets out only: an Ironman that
	# came with a level left behind is not kept without it (the Wizard's
	# default would stand at the first level).
	var screen := await _embark()
	screen.choose_difficulty(3)
	assert_true(screen.setup.ironman, "on by default at Wizard")
	screen.leave()
	var again := await _embark()
	assert_eq(again.setup.difficulty, 0)
	assert_false(again.setup.ironman, "the first level's own default")
	# A challenge code's Ironman is the player's choice: kept.
	again.open_handicaps()
	assert_true(again._handicaps.use_code(ChallengeCode.encode("Hills", "red", 3, true, {Handicaps.PAUPER: true})))
	again.leave()
	var third := await _embark()
	assert_true(third.setup.ironman, "the code's Ironman kept")
	assert_eq(third.setup.handicaps, {Handicaps.PAUPER: true}, "and its handicaps")
	assert_eq(third.setup.difficulty, 0, "its level not: remembered as the hero sets out")


func test_setting_out_remembers_as_before() -> void:
	var screen := await _embark()
	screen.open_handicaps()
	screen._handicaps.choose(Handicaps.MOST_60, true)
	screen.ironman_button.button_pressed = true
	screen.setup.remember()
	var setup := AdventureSetup.restore([])
	assert_true(setup.ironman)
	assert_eq(setup.handicaps, {Handicaps.MOST_60: true})
