extends GutTest
## THE PLAYERS WINDOW BY THE KEYS AND A PAD (bug campaign 2026-12-22): Escape
## on the name question wherever its ring is, the list following the ring,
## the ring kept on what stands over the window — and what is pressed before
## the cards are in waits for them (hink-8).

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _upright_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)
	_folder = "user://c1222d_keys_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	PlayerProfiles.set_active(_alice)


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	if _upright_was == null: Settings.clear_value(UprightMode.KEY)
	else: Settings.set_value(UprightMode.KEY, _upright_was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	_erase(_folder)


func _erase(folder: String) -> void:
	for sub in DirAccess.get_directories_at(folder): _erase(folder.path_join(sub))
	for each in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(each))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _press(code: Key, shift := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.shift_pressed = shift
		event.pressed = down
		get_viewport().push_input(event)


func _ring() -> Control:
	return get_viewport().gui_get_focus_owner()


func test_escape_closes_the_name_question_from_every_control() -> void:
	var window := PlayersWindow.open(self)
	await _frames(2)
	for control_name in ["NameField", "Emblem_U", "GlyphView", "Cancel", "Confirm", ""]:
		var asked := window.ask_add()
		await _frames(2)
		if control_name == "": get_viewport().gui_release_focus()
		else: (asked.find_child(control_name, true, false) as Control).grab_focus()
		_press(KEY_ESCAPE)
		await _frames(2)
		assert_null(window.get_node_or_null("PlayerName"), "Escape on %s" % (control_name if control_name != "" else "nothing"))
		assert_true(is_instance_valid(window) and not window.is_queued_for_deletion(), "and the window stays")
	_press(KEY_ESCAPE)
	await _frames(2)
	assert_false(is_instance_valid(window), "the next one closes the window")


func test_the_list_follows_the_ring() -> void:
	for i in 14: PlayerProfiles.add("Player %c" % (66 + i), "W")
	var window := PlayersWindow.open(self)
	await _frames(3)
	(window._rows.get_child(0) as Control).grab_focus()
	for i in 14:
		_press(KEY_DOWN)
		await _frames(1)
	await _frames(2)
	var ring := _ring()
	assert_same(ring.get_parent(), window._rows, "the ring is on a row: %s" % ring.name)
	assert_true(window._scroll.get_global_rect().grow(1.0).encloses(ring.get_global_rect()), "in sight")
	window.queue_free()
	await _frames(2)


## Every arrow, Tab and Shift+Tab, 25 presses from [param start]: the ring
## never leaves [param inside].
func _walk(what: String, inside: Node, start: Control) -> void:
	for way in [[KEY_LEFT, false], [KEY_RIGHT, false], [KEY_UP, false], [KEY_DOWN, false], [KEY_TAB, false], [KEY_TAB, true]]:
		start.grab_focus()
		var left_to := ""
		for i in 25:
			_press(way[0], way[1])
			var ring := _ring()
			if ring == null or not inside.is_ancestor_of(ring):
				left_to = "nobody" if ring == null else String(ring.name)
				break
		assert_eq(left_to, "", "%s: %s%s" % [what, "Shift+" if way[1] else "", OS.get_keycode_string(way[0])])


func test_the_ring_stays_on_a_players_page() -> void:
	var window := PlayersWindow.open(self)
	await _frames(3)
	window._record.grab_focus()
	var page := window.open_record()
	await _frames(3)
	assert_false(window._panel.is_visible_in_tree(), "the window under it is put away")
	for button in page.find_children("*", "Button", true, false):
		if (button as Button).is_visible_in_tree() and not (button as Button).disabled:
			_walk("from %s" % button.name, page, button)
	var past := page.open_past_games()
	await _frames(4)
	_walk("Past Games over the page", past, _ring())
	assert_false(page._page.is_visible_in_tree(), "the page under Past Games is put away")
	page.find_child("PastGames", true, false)
	past.queue_free()
	await _frames(3)
	assert_true(page._page.is_visible_in_tree(), "and back")
	assert_true(page.is_ancestor_of(_ring()), "with the ring")
	page.queue_free()
	await _frames(3)
	assert_true(window._panel.is_visible_in_tree(), "the window is back")
	assert_same(_ring(), window._record, "the ring on the button that opened the page")
	window.queue_free()
	await _frames(2)


func test_past_games_over_the_page_lists_the_player_at_once() -> void:
	var page := ProfileRecordScreen.open(self, _alice)
	await _frames(2)
	var past := page.open_past_games()
	assert_eq(String(past.get("player_filter")), _alice)
	past.queue_free()
	page.queue_free()
	await _frames(3)


func test_what_is_pressed_before_the_cards_are_in_waits() -> void:
	var bob := String(PlayerProfiles.add("Bob", "R")["profile"]["id"])
	var window := PlayersWindow.open(self)
	await _frames(2)
	# The pool as it is while its thread builds it (this thread's own: a
	# question that slipped through would not wait for ever).
	CardRegistry._loader_id = OS.get_thread_caller_id()
	CardRegistry._loaded = false
	assert_true(CardRegistry.is_loading())
	window.choose(bob)
	assert_eq(String(ArcaneInk._doc(bob)["doc"]["starter"]), "", "no starter yet")
	window._inkwells.pressed.emit()
	assert_eq(window._inkwells.text, PlayersWindow.WAITING_TEXT)
	await _frames(3)
	assert_null(window.get_node_or_null("InkwellsWindow"), "not opened yet")
	window._record.pressed.emit()
	assert_eq(window._inkwells.text, "Inkwells…", "the last press wins")
	assert_eq(window._record.text, PlayersWindow.WAITING_TEXT)
	await _frames(2)
	assert_null(window.get_node_or_null("PlayerRecordScreen"))
	CardRegistry._loader_id = -1
	CardRegistry._loaded = true
	await _frames(2)
	assert_not_null(window.get_node_or_null("PlayerRecordScreen"), "opened as the cards came in")
	assert_eq(window._record.text, "Player record…")
	assert_ne(String(ArcaneInk._doc(bob)["doc"]["starter"]), "", "and the starter dealt")
	assert_false(window.is_processing(), "nothing asked each frame any more")
	window.queue_free()
	await _frames(2)


func test_another_player_chosen_lets_the_wait_go() -> void:
	var bob := String(PlayerProfiles.add("Bob", "R")["profile"]["id"])
	var window := PlayersWindow.open(self)
	await _frames(2)
	CardRegistry._loader_id = OS.get_thread_caller_id()
	CardRegistry._loaded = false
	window._inkwells.pressed.emit()
	window.choose(bob)
	assert_eq(window._inkwells.text, "Inkwells…")
	CardRegistry._loader_id = -1
	CardRegistry._loaded = true
	await _frames(2)
	assert_null(window.get_node_or_null("InkwellsWindow"), "Alice's Inkwells are not opened for Bob")
	window.queue_free()
	await _frames(2)
