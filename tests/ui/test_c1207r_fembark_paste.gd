extends GutTest
## THE CHALLENGE CODE'S BOX TAKES CODES ONLY (the robustness campaign of
## 2026-12-07, RS-1 and RS-7). A clipboard of text that is no code — a chat
## line with a few emoji, a Japanese page — was put in the box as it was,
## and the box laid out every change of script in it: 868 ms for 483 letters
## of a chat line, 44 s for the most the box held, and emoji between letters
## could stop the game outright in the engine's text box. Now Paste, Ctrl+V, the
## box's own menu and a middle-click read the clipboard first: no code, the
## line says so and the box keeps what it held; a code goes in as the game
## writes it. The box holds no more than the longest real code; the Bar cards'
## name box no more than the longest name. A pasted code stays in the box
## until it is used or edited — a tick before Use no longer swaps it for the
## player's own (RS-7).

var _clip := ""
var _primary := ""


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
	screen._handicaps.set("primary_reader", func() -> String: return _primary)
	return [screen, screen._handicaps]


func _line(window: HandicapWindow) -> String:
	return (window.find_child("ChallengeCodeLine", true, false) as Label).text


func _box(window: HandicapWindow) -> LineEdit:
	return window.find_child("CodeBox", true, false) as LineEdit


## Text that switches script at every letter: an emoji and a letter.
func _mixed(pairs: int) -> String:
	return (String.chr(0x1F600) + "a").repeat(pairs)


func _ctrl_v() -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_V
		key.physical_keycode = KEY_V
		key.ctrl_pressed = true
		key.pressed = pressed
		get_viewport().push_input(key, true)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pressed in [true, false]:
		var press := InputEventMouseButton.new()
		press.button_index = button
		press.pressed = pressed
		press.position = at
		press.global_position = at
		get_viewport().push_input(press, true)


## A code made by a newer game: the version byte one up, the check made again.
func _newer_code() -> String:
	var bytes := ChallengeCode._bytes_of(ChallengeCode.encode("Valley", "green", 1, false, {}))
	var body := bytes.slice(0, bytes.size() - 2)
	body[0] = ChallengeCode.VERSION + 1
	body.append_array(ChallengeCode._check(body))
	return ChallengeCode._written(body)


func test_paste_of_text_that_is_no_code_keeps_the_box_and_says_so() -> void:
	var made: Array = await _window()
	var window: HandicapWindow = made[1]
	var paste := window.find_child("PasteCode", true, false) as Button
	var box := _box(window)
	var own := box.text
	assert_eq(own, ChallengeCode.of(made[0].setup), "the choices' code to begin")
	_clip = _mixed(120)
	var t0 := Time.get_ticks_usec()
	paste.pressed.emit()
	var took := (Time.get_ticks_usec() - t0) / 1000.0
	assert_eq(box.text, own, "a stranger's text is never put in the box")
	assert_eq(_line(window), ChallengeCode.NOT_A_CODE, "the line says why")
	# 240 letters that change script at each one: before, the box laid them
	# out (about 1.4 s on the desk that found it) — or the engine's text box
	# stopped the game outright (an index past the text's end, on this very
	# text). The check alone takes well under a millisecond.
	assert_lt(took, 250.0, "the press is quick: %.1f ms" % took)
	await get_tree().process_frame
	# A code of a newer game: its own words, the box kept.
	_clip = _newer_code()
	paste.pressed.emit()
	assert_eq(box.text, own)
	assert_eq(_line(window), ChallengeCode.NEWER)
	# A real code goes in — as the game writes it, whatever a chat made of
	# its dashes and letters — and the keys go to Use, as before.
	var friends := ChallengeCode.encode("Valley", "green", 3, true, {Handicaps.PAUPER: true})
	_clip = "  " + friends.to_lower().replace("-", " – ") + "\n"
	paste.grab_focus()
	paste.pressed.emit()
	assert_eq(box.text, friends, "the code as the game writes it")
	assert_eq(_line(window), HandicapWindow.CODE_LINE)
	assert_eq(window.get_viewport().gui_get_focus_owner(), window.find_child("UseCode", true, false))


func test_ctrl_v_the_menu_and_a_middle_click_go_through_the_same_check() -> void:
	var made: Array = await _window()
	var window: HandicapWindow = made[1]
	var box := _box(window)
	var own := box.text
	box.grab_focus()
	await get_tree().process_frame
	# Ctrl+V.
	_clip = _mixed(60)
	_ctrl_v()
	assert_eq(box.text, own, "Ctrl+V: no code, the box kept")
	assert_eq(_line(window), ChallengeCode.NOT_A_CODE, "Ctrl+V: the line says so")
	var friends := ChallengeCode.encode("Valley", "green", 3, true, {Handicaps.PAUPER: true})
	_clip = friends + " "
	_ctrl_v()
	assert_eq(box.text, friends, "Ctrl+V: a code goes in")
	assert_eq(window.get_viewport().gui_get_focus_owner(), box, "the keys stay in the box")
	assert_eq(_line(window), HandicapWindow.CODE_LINE)
	# The box's own menu.
	var menu := box.get_menu()
	_clip = "gg " + String.chr(0x1F44D) + " try this"
	menu.id_pressed.emit(LineEdit.MENU_PASTE)
	assert_eq(box.text, friends, "the menu's Paste: no code, the box kept")
	assert_eq(_line(window), ChallengeCode.NOT_A_CODE)
	var second := ChallengeCode.encode("Hills", "red", 1, false, {Handicaps.NO_MULLIGANS: true})
	_clip = second
	menu.id_pressed.emit(LineEdit.MENU_PASTE)
	assert_eq(box.text, second, "the menu's Paste: a code goes in")
	menu.id_pressed.emit(LineEdit.MENU_SELECT_ALL)
	assert_eq(box.get_selected_text(), second, "the menu's other items work as before")
	# A middle-click (the primary selection, Linux).
	var at := box.get_global_rect().get_center()
	_primary = _mixed(30)
	_click(at, MOUSE_BUTTON_MIDDLE)
	assert_eq(box.text, second, "a middle-click: no code, the box kept")
	assert_eq(_line(window), ChallengeCode.NOT_A_CODE)
	_primary = friends
	_click(at, MOUSE_BUTTON_MIDDLE)
	assert_eq(box.text, friends, "a middle-click: a code goes in")
	# Typed text is the box's own, as before.
	box.text = "SHC-TYPED"
	assert_eq(box.text, "SHC-TYPED")


func test_the_boxes_hold_no_more_than_a_real_code_or_a_name() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	var box := _box(window)
	assert_eq(box.max_length, HandicapWindow.CODE_BOX_MOST)
	assert_eq(HandicapWindow.CODE_BOX_MOST, 16384)
	assert_eq(window._find.max_length, Handicaps.NAME_MOST, "the name box: the longest name")
	# The longest code a real list makes fits.
	var names: Array[String] = []
	for row in Handicaps.pickable(["2", "3", "4", "5", "6", "7", "8", "9", "10"]):
		names.append(String(row["name"]))
	names.sort_custom(func(a: String, b: String) -> bool: return a.length() > b.length())
	var longest := ChallengeCode.encode("a seed of some length to be sure", "black", 3, true,
		{Handicaps.EXCLUDED: names.slice(0, Handicaps.EXCLUDED_MOST), Handicaps.PAUPER: true, Handicaps.COLORS: "red"})
	assert_lte(longest.length(), HandicapWindow.CODE_BOX_MOST, "the longest real code: %d letters" % longest.length())
	# A code longer than the box (no real list makes one) is still taken
	# whole by Use.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var strange: Array[String] = []
	for i in 200:
		var word := ""
		for j in Handicaps.NAME_MOST:
			word += char(97 + rng.randi_range(0, 25))
		strange.append(word)
	var long_code := ChallengeCode.encode("Far", "blue", 0, false, {Handicaps.EXCLUDED: strange})
	assert_gt(long_code.length(), HandicapWindow.CODE_BOX_MOST)
	assert_lte(long_code.length(), ChallengeCode.LONGEST)
	_clip = long_code
	(window.find_child("PasteCode", true, false) as Button).pressed.emit()
	assert_eq(box.text.length(), HandicapWindow.CODE_BOX_MOST, "shown as far as the box holds")
	(window.find_child("UseCode", true, false) as Button).pressed.emit()
	assert_eq(screen.setup.seed_text, "Far", "taken whole")
	assert_eq(Handicaps.excluded(screen.setup.handicaps).size(), 200)


func test_tidy_writes_a_code_as_the_game_does() -> void:
	var code := ChallengeCode.encode("Valley", "green", 3, true, {Handicaps.EXCLUDED: ["Serra Angel"]})
	assert_eq(ChallengeCode.tidy(code), code)
	assert_eq(ChallengeCode.tidy(code.to_lower().replace("-", " ")), code)
	assert_eq(ChallengeCode.tidy("SHC-HELLO-WORLD"), "", "no code: nothing")
	assert_eq(ChallengeCode.tidy(_mixed(10)), "")


func test_a_pasted_code_stays_until_it_is_used_or_edited() -> void:
	var made: Array = await _window()
	var screen: EmbarkScreen = made[0]
	var window: HandicapWindow = made[1]
	var box := _box(window)
	var paste := window.find_child("PasteCode", true, false) as Button
	var friends := ChallengeCode.encode("Valley", "green", 3, true, {Handicaps.PAUPER: true})
	_clip = friends
	paste.grab_focus()
	paste.pressed.emit()
	# Choices made before Use.
	(window.find_child("NoMulligans", true, false) as CheckBox).button_pressed = true
	window.choose_color("red")
	await get_tree().process_frame
	assert_eq(box.text, friends, "the friend's code kept through the ticks")
	(window.find_child("UseCode", true, false) as Button).pressed.emit()
	assert_eq(screen.setup.seed_text, "Valley", "Use takes the friend's code")
	assert_eq(screen.setup.handicaps, {Handicaps.PAUPER: true})
	assert_string_contains(_line(window), "Challenge taken: World seed Valley, green")
	# Used: the box follows the choices again.
	window.choose(Handicaps.ONE_COPY, true)
	assert_eq(box.text, ChallengeCode.of(screen.setup), "used: the choices' code again")
	# Edited: the box is the player's own words, as a typed code is.
	paste.pressed.emit()
	assert_eq(box.text, friends)
	box.text_changed.emit(box.text)
	window.choose(Handicaps.ONE_COPY, false)
	assert_eq(box.text, ChallengeCode.of(screen.setup), "edited and left: the choices' code, as before")
	# Copy puts the player's own code in the box, and it follows the choices.
	paste.pressed.emit()
	(window.find_child("CopyCode", true, false) as Button).pressed.emit()
	window.choose(Handicaps.MOST_60, true)
	assert_eq(box.text, ChallengeCode.of(screen.setup), "after Copy: the choices' code")
	# The window shut and opened again: the choices' code.
	paste.pressed.emit()
	window.close()
	screen.open_handicaps()
	assert_eq(box.text, ChallengeCode.of(screen.setup), "opened again: the choices' code")
