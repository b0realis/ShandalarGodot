extends GutTest
## THE RING COMES HOME WHEN A PLAYERS' WINDOW CLOSES (bug campaign
## 2026-12-22, bui-2). The name question, a player's page, the Inkwells and
## the Players window itself each closed with the keyboard ring inside them,
## and nothing took it back: no ring anywhere, the arrows, Tab and Enter dead
## until the mouse was used — in the Players window after Add player… /
## Rename… / Player record… / Inkwells…, on a player's page after its
## Inkwells and after Clear record, on the title after the Players window.
## The shell's own popups give the ring back to what held it; these do now:
## to the button that opened what closed (Done or Back when that is gone or
## greyed), hidden when the mouse had given it.

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _upright_was: Variant = null
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_all() -> void:
	CardRegistry.ensure_loaded()


## The title's release, waited out here: a title leaving the tree lets the
## canvas go [constant UprightMode.RELEASE_WAIT] later, which must not land
## in the next file (2026-12-21).
func after_all() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	get_window().content_scale_size = UprightMode.LANDSCAPE


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_upright_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)
	_folder = "user://c1222b_bui_ring_home_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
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
	ArcaneInk.read_again()
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


func _tap(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		get_viewport().push_input(key)


func _ring() -> Control:
	return get_viewport().gui_get_focus_owner()


func _button(root: Node, button_name: String) -> Button:
	return root.find_child(button_name, true, false) as Button


func test_the_name_question_gives_the_ring_back_to_its_button() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var add := _button(window, "AddPlayer")
	add.grab_focus()
	_tap(KEY_ENTER)
	await _frames(1)
	var asked := window.get_node_or_null("PlayerName")
	assert_not_null(asked, "Enter on Add player… asks the name")
	_tap(KEY_ESCAPE)
	await _frames(2)
	assert_null(window.get_node_or_null("PlayerName"), "Escape closes the question")
	assert_eq(_ring(), add, "Cancelled: the ring back on Add player…")
	_tap(KEY_RIGHT)
	assert_eq(_ring(), _button(window, "RenamePlayer"), "and the arrows walk from there")
	# Added: the ring is on the window again, never nowhere.
	add.grab_focus()
	var again := window.ask_add()
	await _frames(1)
	(again.find_child("NameField", true, false) as LineEdit).text = "Bob"
	_button(again, "Confirm").pressed.emit()
	await _frames(3)
	assert_eq(PlayerProfiles.count(), 2)
	assert_not_null(_ring(), "a player added: the ring is somewhere")
	assert_true(window.is_ancestor_of(_ring()), "on the Players window")
	window.close()


func test_a_page_and_the_inkwells_give_the_ring_back_to_their_buttons() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var record := _button(window, "PlayerRecord")
	record.grab_focus()
	_tap(KEY_ENTER)
	await _frames(2)
	var page := window.get_node_or_null("PlayerRecordScreen") as ProfileRecordScreen
	assert_not_null(page)
	assert_eq(_ring(), _button(page, "Back"))
	_tap(KEY_ENTER)
	await _frames(3)
	assert_eq(_ring(), record, "Back: the ring on Player record… again")
	var inkwells := _button(window, "Inkwells")
	inkwells.grab_focus()
	_tap(KEY_ENTER)
	await _frames(3)
	var wells := window.get_node_or_null("InkwellsWindow") as InkwellsWindow
	assert_not_null(wells)
	assert_true(wells.is_ancestor_of(_ring()))
	_tap(KEY_ESCAPE)
	await _frames(3)
	assert_eq(_ring(), inkwells, "the Inkwells closed: the ring on Inkwells… again")
	window.close()


func test_a_ring_the_mouse_gave_comes_back_hidden() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var record := _button(window, "PlayerRecord")
	record.grab_focus(true)   # as a click gives it: no ring drawn
	var page := window.open_record()
	await _frames(2)
	page.queue_free()
	await _frames(3)
	assert_eq(_ring(), record)
	assert_false(record.has_focus(true), "no ring drawn where the mouse had it")
	window.close()


func test_a_deleted_player_leaves_the_ring_on_the_window() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(2)
	_button(window, "DeletePlayer").grab_focus()
	_tap(KEY_ENTER)
	await _frames(1)
	var asked := UiChrome.open_popup(window)
	assert_not_null(asked)
	_button(asked, "Delete").pressed.emit()
	await _frames(3)
	assert_eq(PlayerProfiles.count(), 0)
	var ring := _ring()
	assert_not_null(ring, "the ring is somewhere")
	assert_true(window.is_ancestor_of(ring))
	assert_false(ring is Button and (ring as Button).disabled, "and not on a greyed button")
	window.close()


func test_a_players_page_takes_the_ring_back() -> void:
	var page := ProfileRecordScreen.open(_host(), _alice, ProjectSettings.globalize_path(_folder))
	await _frames(2)
	var open := _button(page, "PageInkwells")
	open.grab_focus()
	_tap(KEY_ENTER)
	await _frames(3)
	var wells := page.get_node_or_null("InkwellsWindow") as InkwellsWindow
	assert_not_null(wells)
	_tap(KEY_ESCAPE)
	await _frames(3)
	assert_eq(_ring(), open, "the Inkwells closed: the ring on the page's Inkwells…")
	# Clear record: its button goes with the old record; the ring is Back's.
	page._view.clear_button.grab_focus()
	_tap(KEY_ENTER)
	await _frames(1)
	var asked := UiChrome.open_popup(page)
	assert_not_null(asked, "Enter on Clear record asks first")
	_button(asked, "ClearRecord").pressed.emit()
	await _frames(3)
	assert_not_null(_ring(), "cleared: the ring is somewhere")
	assert_true(page.is_ancestor_of(_ring()), "on the page")
	page.queue_free()


func test_the_title_takes_the_ring_back_from_the_players_window() -> void:
	var title: Control = load("res://game/main.tscn").instantiate()
	add_child(title)
	await _frames(3)
	var strip := title.find_child("ProfileStrip", true, false) as Button
	assert_not_null(strip)
	strip.grab_focus()
	_tap(KEY_ENTER)
	await _frames(2)
	var window := title.find_child("PlayersWindow", true, false)
	assert_not_null(window, "Enter on Player opens the Players window")
	assert_true(window.is_ancestor_of(_ring()))
	_tap(KEY_ESCAPE)
	await _frames(3)
	assert_null(title.find_child("PlayersWindow", true, false))
	assert_eq(_ring(), strip, "closed: the ring on the title's Player button again")
	title.free()
	ShellMusic.stop()
	await _frames(1)
