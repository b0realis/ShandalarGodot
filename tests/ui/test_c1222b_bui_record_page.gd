extends GutTest
## A PLAYER'S PAGE UNDER WHAT STANDS OVER IT, AND ITS LIST OF GAMES (bug
## campaign 2026-12-22, bui-3 and bui-8).
##
## bui-3: the page is built again when the canvas turns (upright, sideways).
## It was added again as the LAST child — after the Inkwells, Past Games or a
## question standing over it — and took the ring for its Back: the window on
## top was still drawn on top, but every tap went to the page under it and
## the keys to the page's Back. It is built again at its own place now, and
## takes the ring only when nothing stands over it.
##
## bui-8: the arrow keys in the Games list opened a game at once (the list's
## `item_selected`, which the arrows fire): the list could not be walked with
## the keys. A click or a tap opens a game, and Enter on the chosen row.

const SIDEWAYS := Vector2i(1280, 800)
const UPRIGHT := Vector2i(720, 1280)

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO
## The runner's own panel lies over the right half of a sideways canvas, and
## the Inkwells' Done with it: hidden while a tap is asked for.
var _gut_layer: CanvasLayer


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bui_record_page_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	if _gut_layer != null: _gut_layer.visible = true
	_gut_layer = null
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	get_viewport().gui_release_focus()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


## The window at [param size], its canvas as [UprightMode] sets it — as a
## claim does, so a release an earlier file left cannot land here.
func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(3)


func _page() -> ProfileRecordScreen:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var page := ProfileRecordScreen.open(host, _alice, ProjectSettings.globalize_path(_folder))
	await _frames(2)
	return page


func _ring() -> Control:
	return get_viewport().gui_get_focus_owner()


func _tap(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		get_viewport().push_input(key)


## The control the pointer is over at [param at] (a place on the canvas).
func _under(at: Vector2) -> Control:
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	get_viewport().push_input(motion, true)
	return get_viewport().gui_get_hovered_control()


func test_a_page_turned_under_the_inkwells_stays_under_them() -> void:
	_gut_layer = get_tree().root.find_child("GutLayer", true, false) as CanvasLayer
	if _gut_layer != null: _gut_layer.visible = false
	await _canvas(SIDEWAYS)
	var page := await _page()
	var wells := page.open_inkwells()
	await _frames(3)
	assert_true(wells.is_ancestor_of(_ring()), "the Inkwells hold the ring")
	for size in [UPRIGHT, SIDEWAYS]:
		await _canvas(size)
		assert_eq(page._upright, UprightMode.is_upright_size(size), "%s: the page built again for the canvas" % size)
		assert_lt(page._page.get_index(), wells.get_index(), "%s: the page under the Inkwells among the children" % size)
		assert_true(_ring() != null and wells.is_ancestor_of(_ring()), "%s: the ring still the Inkwells'" % size)
		var done := wells.find_child("Done", true, false) as Button
		var hit := _under(done.get_global_rect().get_center())
		assert_eq(hit, done, "%s: a tap on the Inkwells' Done reaches it" % size)
	wells.close()
	await _frames(3)
	assert_true(_ring() != null and page.is_ancestor_of(_ring()), "the Inkwells closed: the ring on the page")
	page.queue_free()


func test_a_page_turned_alone_gives_the_ring_to_back() -> void:
	await _canvas(SIDEWAYS)
	var page := await _page()
	await _canvas(UPRIGHT)
	assert_true(page._upright)
	assert_eq(_ring(), page.find_child("Back", true, false), "nothing over it: Back has the ring, as before")
	page.queue_free()


func test_the_arrows_walk_the_games_and_enter_or_a_click_opens_one() -> void:
	await _canvas(SIDEWAYS)
	var page := await _page()
	# Two games on the list (the rows alone: nothing is opened here).
	page._games.clear()
	page._paths.clear()
	for file_name in ["a.mpn", "b.mpn"]:
		page._paths.append(_folder.path_join(file_name))
		page._games.add_item("Won · HAL 9000 · Dec 17")
	page._games.grab_focus()
	var children := page.get_child_count()
	_tap(KEY_DOWN)
	_tap(KEY_DOWN)
	await _frames(2)
	assert_eq(page.get_child_count(), children, "the arrows open nothing")
	assert_eq(Array(page._games.get_selected_items()), [1], "they choose the row")
	assert_eq(page._games.item_selected.get_connections().size(), 0, "choosing a row is not opening it")
	assert_gt(page._games.item_activated.get_connections().size(), 0, "Enter (or a double click) opens the chosen game")
	assert_gt(page._games.item_clicked.get_connections().size(), 0, "a click or a tap opens a game")
	page.queue_free()
