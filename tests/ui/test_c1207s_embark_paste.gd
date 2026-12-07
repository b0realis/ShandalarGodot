extends GutTest
## A FRIEND'S CODE PASTED WITH A BUTTON (the smoothness campaign of
## 2026-12-07, F8): a handheld's on-screen keyboard has no Paste key and no
## Ctrl, so a challenge code had to be typed letter by letter (23 letters
## with no list, near a thousand with fifty cards barred). Paste stands
## between Copy and Use, in the code row's Left/Right walk, and fills the box
## from the clipboard — no more than the box holds, the text as any other
## pasted text — the keys then on Use.

var _clip := ""


func before_each() -> void:
	CardRegistry.ensure_loaded()
	AdventureSetup.forget()


func after_each() -> void:
	AdventureSetup.forget()


func _window() -> Array:
	var screen: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	screen.open_handicaps()
	await get_tree().process_frame
	screen._handicaps.clipboard_reader = func() -> String: return _clip
	return [screen, screen._handicaps]


func test_paste_stands_between_copy_and_use_and_in_their_walk() -> void:
	var made: Array = await _window()
	var window: HandicapWindow = made[1]
	var box := window.find_child("CodeBox", true, false) as LineEdit
	var copy := window.find_child("CopyCode", true, false) as Button
	var paste := window.find_child("PasteCode", true, false) as Button
	var use := window.find_child("UseCode", true, false) as Button
	assert_not_null(paste, "a Paste button")
	if paste == null:
		return
	assert_eq(paste.text, "Paste")
	assert_eq(paste.get_parent(), use.get_parent(), "in the code's row")
	assert_eq(paste.get_index(), copy.get_index() + 1, "after Copy")
	assert_eq(use.get_index(), paste.get_index() + 1, "before Use")
	assert_eq(paste.size.x, use.size.x, "the size of its neighbours")
	# Left and Right: the box, Copy, Paste, Use, round.
	var across: Array[Control] = [box, copy, paste, use]
	for i in across.size():
		var here := across[i]
		assert_eq(here.get_node(here.focus_neighbor_right), across[(i + 1) % across.size()], "%s: Right" % here.name)
		assert_eq(here.get_node(here.focus_neighbor_left), across[(i + 3) % across.size()], "%s: Left" % here.name)
	# Up and Down as Copy's and Use's; Tab through the row to None.
	var none := window.find_child("NoHandicaps", true, false) as Control
	assert_eq(paste.get_node(paste.focus_neighbor_bottom), none)
	assert_eq(paste.get_node(paste.focus_neighbor_top), copy.get_node(copy.focus_neighbor_top))
	assert_eq(copy.get_node(copy.focus_next), paste)
	assert_eq(paste.get_node(paste.focus_next), use)
	assert_eq(use.get_node(use.focus_previous), paste)
	assert_eq(paste.get_node(paste.focus_previous), copy)
	# The window still on the screen, its row on one line.
	var dialog := window.find_child("HandicapWindow", true, false) as Control
	assert_true(window.get_viewport_rect().encloses(dialog.get_global_rect()), "on the screen: %s in %s" % [dialog.get_global_rect(), window.get_viewport_rect()])
	assert_true(dialog.get_global_rect().encloses(use.get_global_rect()), "Use inside the window")
	assert_almost_eq(paste.get_global_rect().position.y, box.get_global_rect().position.y, 8.0, "one line")


func test_paste_fills_the_box_and_use_takes_the_code() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	var paste := window.find_child("PasteCode", true, false) as Button
	assert_not_null(paste)
	if paste == null:
		return
	var friends := ChallengeCode.encode("Valley", "green", 3, true, {Handicaps.PAUPER: true})
	_clip = "  %s\n" % friends
	paste.grab_focus()
	paste.pressed.emit()
	var box := window.find_child("CodeBox", true, false) as LineEdit
	assert_eq(box.text, friends, "the clipboard's code in the box, its blanks and line end left out")
	assert_eq((window.find_child("ChallengeCodeLine", true, false) as Label).text, HandicapWindow.CODE_LINE)
	var use := window.find_child("UseCode", true, false) as Button
	assert_eq(window.get_viewport().gui_get_focus_owner(), use, "the keys on Use")
	use.pressed.emit()
	assert_eq([screen.setup.seed_text, screen.setup.color, screen.setup.difficulty, screen.setup.ironman],
		["Valley", "green", 3, true], "taken")
	assert_eq(screen.setup.handicaps, {Handicaps.PAUPER: true})


func test_paste_holds_no_more_than_the_box_and_strange_text_changes_nothing() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	var paste := window.find_child("PasteCode", true, false) as Button
	assert_not_null(paste)
	if paste == null:
		return
	var box := window.find_child("CodeBox", true, false) as LineEdit
	var before := screen.setup.handicaps.duplicate(true)
	var seed_before := screen.setup.seed_text
	_clip = "SHC-" + "A\tB\u0001C".repeat(ChallengeCode.LONGEST)
	paste.pressed.emit()
	assert_lte(box.text.length(), ChallengeCode.LONGEST, "no more than the box holds")
	assert_false(box.text.contains("\t") or box.text.contains("\u0001"), "no control characters")
	(window.find_child("UseCode", true, false) as Button).pressed.emit()
	assert_eq((window.find_child("ChallengeCodeLine", true, false) as Label).text, ChallengeCode.NOT_A_CODE)
	assert_eq(screen.setup.handicaps, before)
	assert_eq(screen.setup.seed_text, seed_before)
	# Nothing on the clipboard: the box keeps what it holds, and says so.
	var held := box.text
	_clip = ""
	paste.pressed.emit()
	assert_eq(box.text, held)
	assert_eq((window.find_child("ChallengeCodeLine", true, false) as Label).text, HandicapWindow.NOTHING_TO_PASTE)
