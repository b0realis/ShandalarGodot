extends GutTest
## THE PLAYERS' SCREENS' FIXES (the bug-fix campaign of 2026-12-18, fprof):
## upright, the Players window, its questions, a player's record page and
## the seat button's list fit the canvas with finger rows, and sideways
## they are as they were (hprof-2 / hwhole-2 / hupright-1); the keys and a
## pad's D-pad stay on the window (hprof-3); a record file that did not
## read is said on both (hprof-12); Magic Battle keeps a player already in
## Seat 2 out of Seat 1 (hprof-5); a name too long for the LAN table is
## not cut into a guest's (hprof-8 / hwhole-9); and an adventure duel
## conceded at its splash counts as a loss (hprof-1). Runs with and
## without the skin.

const UPRIGHT: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560)]
const SIDEWAYS := Vector2i(1280, 800)
const FINGER := 44.0

var _folder := ""
var _alice := ""
var _bob := ""
var _window_was: Vector2i
var _canvas_was: Vector2i
var _profiles_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1218o_fprof_screens_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


## The last screen's release, waited out here (2026-12-21): Magic Battle
## (hprof-5) and the duel (hprof-1), freed by GUT after [method
## after_each], let the window's canvas go [constant UprightMode.RELEASE_WAIT]
## later — in the next file, under a canvas of its own, unless waited out.
func after_all() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	get_window().content_scale_size = UprightMode.LANDSCAPE


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(count := 2) -> void:
	for i in count: await get_tree().process_frame


## The window at [param size], its canvas as [UprightMode] sets it — as a
## claim does, overtaking a release still waiting from a screen an earlier
## file freed ([method UprightMode.release]), which would otherwise put the
## canvas sideways in the middle of a test (2026-12-21).
func _canvas(size: Vector2i) -> void:
	UprightMode._turn += 1
	get_window().size = size
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


## A full-screen host with a few buttons of its own around the edges, as
## the title has under the window.
func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	for corner in [Vector2(4, 4), Vector2(4, 300), Vector2(200, 4)]:
		var button := Button.new()
		button.text = "under"
		button.position = corner
		button.size = Vector2(80, 30)
		host.add_child(button)
	return host


func _visible() -> Rect2:
	return get_viewport().get_visible_rect().grow(0.5)


## Every visible button and label under [param node] lies inside the
## canvas; every button at least [param least] tall.
func _assert_fits(node: Node, what: String, least := FINGER) -> void:
	var area := _visible()
	for control in node.find_children("*", "Control", true, false):
		var c := control as Control
		if not c.is_visible_in_tree() or not (c is Button or c is Label or c is LineEdit): continue
		var rect := c.get_global_rect()
		if c is Label and (c as Label).text == "": continue
		assert_true(area.encloses(rect), "%s: %s %s inside %s" % [what, c.name, rect, area])
		if c is Button and least > 0.0:
			assert_gte(rect.size.y, least - 0.5, "%s: %s is a finger tall (%s)" % [what, c.name, rect])


func _panel_of(veil: Node) -> PanelContainer:
	for child in veil.get_children():
		if child is PanelContainer: return child
	return null


# ------------------------------------- hprof-2 / hwhole-2 / hupright-1 --

func test_upright_the_players_window_and_its_questions_fit_with_finger_rows() -> void:
	for size in UPRIGHT:
		await _canvas(size)
		var host := _host()
		var window := PlayersWindow.open(host)
		await _frames(2)
		_assert_fits(_panel_of(window), "Players %s" % size)
		var asked := window.ask_add()
		await _frames(2)
		_assert_fits(_panel_of(asked), "Add player %s" % size)
		asked.queue_free()
		window.choose(_alice)
		var renamed := window.ask_rename()
		await _frames(2)
		_assert_fits(_panel_of(renamed), "Rename %s" % size)
		renamed.queue_free()
		var question := window.ask_delete()
		await _frames(2)
		_assert_fits(_panel_of(question), "Delete %s" % size)
		UiChrome.dismiss_popup(question)
		window.close()
		host.queue_free()
		await _frames(1)


func test_upright_a_players_record_page_fits_one_column() -> void:
	DuelRecordBook.count_all([{"id": _alice, "duel": {"kind": "battle", "them": "HAL 9000", "level": "Wizard",
		"deck": "White Knights", "rules": "Modern", "result": "won", "rec": "", "at": "2026-12-17T10:00:00Z"}}])
	for size in UPRIGHT:
		await _canvas(size)
		var host := _host()
		var page := ProfileRecordScreen.open(host, _alice, ProjectSettings.globalize_path(_folder))
		await _frames(2)
		for button_name in ["Back", "PastGames", "ClearRecord"]:
			var button := page.find_child(button_name, true, false) as Control
			assert_not_null(button, button_name)
			if button == null: continue
			assert_true(_visible().encloses(button.get_global_rect()), "%s %s: %s inside %s" % [
				size, button_name, button.get_global_rect(), _visible()])
			assert_gte(button.size.y, FINGER - 0.5, "%s %s a finger tall" % [size, button_name])
		assert_lte(page.get_combined_minimum_size().x, _visible().size.x, "no wider than the canvas")
		var question := page.ask_clear()
		await _frames(2)
		_assert_fits(_panel_of(question), "Clear record %s" % size)
		UiChrome.dismiss_popup(question)
		page.queue_free()
		host.queue_free()
		await _frames(1)


func test_upright_the_seat_buttons_list_has_finger_rows() -> void:
	await _canvas(UPRIGHT[0])
	var field := LineEdit.new()
	var row := ProfileSeatButton.row_for(field, "Seat 1", 0)
	add_child_autofree(row)
	await _frames(1)
	var button: ProfileSeatButton = row.get_meta(&"profile_button")
	button.open_menu()
	assert_gte(button._menu.get_theme_font_size("font_size"), 20, "the upright lists' letters")
	assert_gte(button._menu.get_theme_constant("v_separation"), 16, "and their gap")
	button._menu.hide()
	await _canvas(SIDEWAYS)
	button.open_menu()
	assert_eq(button._menu.get_theme_font_size("font_size"), 16, "sideways as it was")
	assert_false(button._menu.has_theme_constant_override("v_separation"))
	button._menu.hide()


func test_sideways_the_players_screens_are_as_they_were() -> void:
	await _canvas(SIDEWAYS)
	var host := _host()
	var window := PlayersWindow.open(host)
	await _frames(2)
	var panel := _panel_of(window)
	assert_eq(panel.size.x, PlayersWindow.WIDTH, "660 wide")
	var actions := ["AddPlayer", "RenamePlayer", "DeletePlayer", "PlayerRecord", "Done"]
	var top := (window.find_child("Done", true, false) as Control).get_global_rect().position.y
	for action in actions:
		var button := window.find_child(action, true, false) as Control
		assert_eq(button.size.y, 38.0, action)
		assert_eq(button.get_global_rect().position.y, top, "%s in one row" % action)
	var left := (window.find_child("AddPlayer", true, false) as Control).get_global_rect().position.x
	var right := (window.find_child("Done", true, false) as Control).get_global_rect().end.x
	var middle := panel.get_global_rect().get_center().x
	assert_almost_eq((left + right) * 0.5, middle, 1.0, "the row centered")
	assert_eq((window.find_child("Guest", true, false) as Control).size.y, 40.0, "rows 40 tall")
	var asked := window.ask_add()
	await _frames(2)
	assert_eq(_panel_of(asked).size.x, 460.0)
	assert_eq((asked.find_child("Confirm", true, false) as Control).size.y, 38.0)
	assert_eq((asked.find_child("Emblem_W", true, false) as Control).size, Vector2(46, 40))
	asked.queue_free()
	window.choose(_alice)
	var question := window.ask_delete()
	await _frames(2)
	assert_eq(_panel_of(question).size.x, 470.0)
	assert_eq((question.find_child("Delete", true, false) as Control).size.y, 38.0)
	UiChrome.dismiss_popup(question)
	var page := window.open_record()
	await _frames(2)
	assert_eq(page.find_children("*", "HSplitContainer", true, false).size(), 1, "games beside the record")
	# The players' look (flook, 2026-12-21): the page's head may stand taller
	# (the quest scroll, the chronicler); its buttons keep their own height.
	assert_eq((page.find_child("Back", true, false) as Control).size.y, 36.0)
	page.queue_free()
	window.close()


# ------------------------------------------------------------- hprof-3 --

func test_the_keys_stay_on_the_players_window_and_its_question() -> void:
	await _canvas(SIDEWAYS)
	var host := _host()
	var window := PlayersWindow.open(host)
	await _frames(2)
	var panel := _panel_of(window)
	_assert_ring(panel, "Players")
	window.choose(_alice)
	_assert_ring(panel, "Players, a player chosen")
	var asked := window.ask_add()
	await _frames(1)
	_assert_ring(_panel_of(asked), "Add player")
	asked.queue_free()
	window.close()


func _assert_ring(panel: Control, what: String) -> void:
	for found in panel.find_children("*", "Control", true, false):
		var control := found as Control
		if control.focus_mode == Control.FOCUS_NONE or not control.is_visible_in_tree(): continue
		if control is Button and (control as Button).disabled: continue
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := control.find_valid_focus_neighbor(side)
			assert_true(next == null or panel.is_ancestor_of(next), "%s: %s, side %d -> %s" % [
				what, control.name, side, next.name if next != null else "none"])
		for next in [control.find_next_valid_focus(), control.find_prev_valid_focus()]:
			assert_true(next == null or panel.is_ancestor_of(next), "%s: %s, Tab -> %s" % [
				what, control.name, (next as Control).name if next != null else "none"])


# ------------------------------------------------------------ hprof-12 --

func test_a_record_file_that_did_not_read_is_said_on_both_screens() -> void:
	var file := FileAccess.open(DuelRecordBook.file, FileAccess.WRITE)
	file.store_string("{ cut")
	file.close()
	var host := _host()
	var window := PlayersWindow.open(host)
	await _frames(1)
	assert_string_contains(_text_of(window), "The record file could not be read.")
	var page := ProfileRecordScreen.open(host, _alice, ProjectSettings.globalize_path(_folder))
	await _frames(1)
	assert_string_contains(_text_of(page), "The record file could not be read.")
	page.queue_free()
	window.close()
	DuelRecordBook.count_all([{"id": _alice, "duel": {"kind": "battle", "them": "HAL 9000", "result": "won",
		"rec": "", "at": "2026-12-18T10:00:00Z"}}])
	var again := PlayersWindow.open(host)
	await _frames(1)
	assert_string_contains(_text_of(again), "duel_record.json.bad", "said after the next duel too")
	again.close()


# ------------------------------------------------------------- hprof-5 --

func test_the_player_playing_now_stays_in_seat_2_when_seat_2_holds_them() -> void:
	Settings.set_value(SetupScreen.REMEMBER_PREFIX + "mode", SetupScreen.BattleMode.HOTSEAT)
	Settings.set_value(SetupScreen.REMEMBER_PREFIX + "name_0", "Alice")
	Settings.set_value(SetupScreen.REMEMBER_PREFIX + "name_1", "Bob")
	PlayerProfiles.set_active(_bob)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(1)
	assert_eq(screen._name_edits[0].text, "Alice", "Seat 1 as it was played")
	assert_eq(screen._name_edits[1].text, "Bob", "Bob stays in his seat")
	assert_eq(screen._profile_buttons[1].note.text, "Counted for Bob.")
	screen._seed_edit.text = "7"
	assert_not_null(screen._build_config(), "Go! deals")
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP): popup.queue_free()
	var carol := String(PlayerProfiles.add("Carol", "G")["profile"]["id"])
	PlayerProfiles.set_active(carol)
	var second: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(second)
	await _frames(1)
	assert_eq(second._name_edits[0].text, "Carol", "a player in neither seat sits in Seat 1, as before")
	assert_eq(second._name_edits[1].text, "Bob")


# -------------------------------------------------- hprof-8 / hwhole-9 --

func test_a_name_too_long_for_the_table_is_said_not_cut() -> void:
	var long := String(PlayerProfiles.add("Alexandra Montgomery-X", "G")["profile"]["id"])
	var field := LineEdit.new()
	field.max_length = SgProtocol.NICKNAME_LIMIT
	field.text = "Fox"
	var row := HBoxContainer.new()
	row.add_child(field)
	var button := ProfileSeatButton.beside(field, "", 0, func() -> String: return "")
	button.name_rule = func(text: String) -> String:
		return "" if SgProtocol.nickname(text) else "%s cannot be a name at the table: up to 20 letters, numbers, spaces, - or _." % text
	row.add_child(button)
	button.note = Label.new()
	row.add_child(button.note)
	add_child_autofree(row)
	await _frames(1)
	button.pick(long)
	assert_eq(field.text, "Fox", "not cut into another name")
	assert_eq(button.note.text, "Alexandra Montgomery-X cannot be a name at the table: up to 20 letters, numbers, spaces, - or _.")
	button.pick(_alice)
	assert_eq(field.text, "Alice")
	assert_eq(button.note.text, "Counted for Alice.")


# ------------------------------------------------------------- hprof-1 --

func test_an_adventure_duel_conceded_at_its_splash_counts_as_a_loss() -> void:
	PlayerProfiles.set_active(_alice)
	var setup := AdventureSetup.new()
	setup.player_name = "Record Keeper"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1218"
	var record := setup.resolve({})
	var player := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	player.monsters = []
	player.monster_timer = 4
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Forest", "Forest", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0
	var meeting := CreatureMeeting.meet(player, 1, 1)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var held := WorldDuels.host(host, CreatureMeeting.duel_config(player, meeting), "Witch")
	await _frames(2)
	held.concede()
	await _frames(3)
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [0, 1, 0, 0], "a concession is a loss")
	assert_eq(DuelRecordBook.book_of(_alice)["by"]["kind"], {"shandalar": [0, 1, 0, 0]})
	Ironman.duel_held = false


## Every label's words under [param node], joined.
func _text_of(node: Node) -> String:
	var said := PackedStringArray()
	for label in node.find_children("*", "Label", true, false): said.append((label as Label).text)
	return "\n".join(said)
