extends GutTest
## THE TITLE, SMOOTHER (smoothness campaign 2026-12-16, sshell-1, -6, -8):
## its screens compile once the card pool is in, not beside it; the band
## across its top is knitted once and shown again as a picture; and the
## ring comes back to the button the player left by.

var _pinned: Dictionary = {}
var _seasons: Variant = null


func before_each() -> void:
	_pinned = GameSkin.season_date.duplicate()
	_seasons = Settings.get_value(GameSkin.KEY_SEASONS, null) \
		if Settings.has_value(GameSkin.KEY_SEASONS) else null
	Settings.clear_value(GameSkin.KEY_SEASONS)


func after_each() -> void:
	GameSkin.season_date = _pinned
	if _seasons == null:
		Settings.clear_value(GameSkin.KEY_SEASONS)
	else:
		Settings.set_value(GameSkin.KEY_SEASONS, _seasons)
	MainScreen.ChristmasGreeting.knitted.clear()
	MainScreen._left_by = -1
	get_viewport().gui_release_focus()
	CardRegistry.ensure_loaded()
	ShellMusic.stop()


## THE LAST TITLE'S RELEASE, WAITED OUT HERE (2026-12-21): a title leaving
## the tree lets the window's canvas go [constant UprightMode.RELEASE_WAIT]
## later ([method UprightMode.release]), and GUT frees a test's
## add_child_autofree title only after [method after_each] — so the last
## test's release was still waiting as the next file began and reset that
## file's upright canvas in the middle of a test (the Players window's
## Rename question in test_c1218o_fprof_screens.gd). Each release makes the
## older waits stale, so the last one is the only one that can land.
func after_all() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	get_window().content_scale_size = UprightMode.LANDSCAPE


func _await_pool(limit_ms := 30000) -> bool:
	var started := Time.get_ticks_msec()
	while not CardRegistry.poll():
		if Time.get_ticks_msec() - started > limit_ms:
			return false
		await get_tree().process_frame
	return true


func _menu_entry(title: Node, text: String) -> Button:
	for child in title.find_child("MenuColumn", true, false).get_children():
		if child is Button and child.text == text:
			return child
	return null


# ------------------------------------- sshell-1: warm-ups after the pool --

func test_the_screens_compile_once_the_pool_is_in() -> void:
	ScreenWarmup.settle()
	var was_cached := {}
	for path in MainScreen.WARM_SCREENS:
		was_cached[path] = ResourceLoader.has_cached(path)
	CardRegistry.unload()
	assert_true(CardRegistry.load_in_background())
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	if CardRegistry.is_loading():
		assert_false(title._warmed, "nothing asked for beside the pool's thread")
		for path in MainScreen.WARM_SCREENS:
			assert_false(ScreenWarmup.pending().has(path), path)
	assert_true(await _await_pool(), "the pool finished within the limit")
	await get_tree().process_frame
	assert_true(title._warmed, "asked for the frame the pool is in")
	for path in MainScreen.WARM_SCREENS:
		if not was_cached[path]:
			assert_true(ScreenWarmup.pending().has(path) or ResourceLoader.has_cached(path), path)
	ScreenWarmup.settle()
	# With the pool in already, a title asks at once, as it always did.
	var again: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(again)
	assert_true(again._warmed)


func test_a_press_held_for_the_pool_opens_with_nothing_beside_it() -> void:
	assert_null(get_tree().current_scene, "the runner has no current scene to replace")
	ScreenWarmup.settle()
	CardRegistry.unload()
	assert_true(CardRegistry.load_in_background())
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	if not CardRegistry.is_loading():
		assert_true(await _await_pool())
		return
	_menu_entry(title, "Magic Battle").pressed.emit()
	assert_eq(title._pending_open, "res://game/setup_screen.tscn")
	assert_true(await _await_pool())
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(title._warmed, "the held screen opened alone")
	var opened := get_tree().current_scene
	assert_not_null(opened)
	if opened != null:
		assert_eq(opened.scene_file_path, "res://game/setup_screen.tscn")
		opened.free()
		get_tree().current_scene = null
	ScreenWarmup.settle()


# ------------------------------------------- sshell-8: the ring comes back --

## The game's own title, as the scene shown.
func _shown_title() -> MainScreen:
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	await get_tree().process_frame
	return title


## [param text] pressed on the title shown, and the title shown again as
## every room's Back does.
func _leave_and_return(title: MainScreen, text: String, hidden: bool) -> MainScreen:
	var button := _menu_entry(title, text)
	button.grab_focus(hidden)
	button.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_ne(get_tree().current_scene, title, "left the title")
	get_tree().change_scene_to_file("res://game/main.tscn")
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene as MainScreen


func _close_scene() -> void:
	var shown := get_tree().current_scene
	if shown != null:
		shown.free()
		get_tree().current_scene = null
	await get_tree().process_frame


func test_the_ring_comes_back_to_the_button_left_by() -> void:
	assert_null(get_tree().current_scene, "the runner has no current scene to replace")
	var title := await _shown_title()
	assert_eq((get_viewport().gui_get_focus_owner() as Button).text, "Magic Battle", "a start begins at the top")
	var back := await _leave_and_return(title, "Options", false)
	assert_not_null(back)
	var held := get_viewport().gui_get_focus_owner() as Button
	assert_not_null(held)
	if held != null:
		assert_eq(held.text, "Options", "back on Options: no walk down again")
		assert_true(held.has_focus(true), "shown, as the keys left it")
	# A click's press shows no ring when it comes back either.
	var again := await _leave_and_return(back, "Options", true)
	assert_not_null(again)
	held = get_viewport().gui_get_focus_owner() as Button
	assert_eq(held.text if held != null else "", "Options")
	if held != null:
		assert_false(held.has_focus(true), "hidden, as the mouse left it")
	await _close_scene()
	# Once: the next title (not left by a button) begins at the top.
	var plain: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(plain)
	await get_tree().process_frame
	held = get_viewport().gui_get_focus_owner() as Button
	assert_eq(held.text if held != null else "", "Magic Battle")


func test_a_title_inside_another_node_notes_nothing() -> void:
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await get_tree().process_frame
	title._note_leaving(_menu_entry(title, "Help"))
	assert_eq(MainScreen._left_by, -1, "not the scene shown: nothing kept")


# ------------------------------------------- sshell-6: the band, once --

func test_the_band_is_knitted_once_and_shown_again() -> void:
	GameSkin.season_date = {"month": 12, "day": 24, "year": 2026}
	var cg := MainScreen.ChristmasGreeting
	cg.knitted.clear()
	var first: MainScreen = load("res://game/main.tscn").instantiate()
	add_child(first)
	await get_tree().process_frame
	var greeting: Control = first.find_child("ChristmasGreeting", true, false)
	assert_not_null(greeting)
	var loom: SubViewport = greeting.get_node("Loom")
	var cloth: Control = loom.get_node("Cloth")
	var band: TextureRect = greeting.get_node("Band")
	assert_gt(cloth.size.x, 0.0, "the first title knits")
	assert_eq(band.texture, loom.get_texture())
	var width := loom.size.x
	var height := loom.size.y
	first.free()
	assert_true(cg.knitted.is_empty(), "no display, no picture to keep: knitted again next time")
	# The picture a display's loom gave, kept for this width.
	var picture := ImageTexture.create_from_image(Image.create(width, height, false, Image.FORMAT_RGBA8))
	cg.knitted[[int(cg.drawn[0]), width]] = picture
	var second: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(second)
	await get_tree().process_frame
	greeting = second.find_child("ChristmasGreeting", true, false)
	band = greeting.get_node("Band")
	loom = greeting.get_node("Loom")
	assert_eq(band.texture, picture, "the kept picture shows")
	assert_eq((loom.get_node("Cloth") as Control).size, Vector2.ZERO, "and nothing is knitted")
	assert_eq(loom.render_target_update_mode, SubViewport.UPDATE_DISABLED, "the loom idle")
	assert_almost_eq(band.size.y, cg.ROWS * cg.STITCH.y, 0.5, "the band as tall as ever")
	# Another width has no picture: knitted as before.
	band.size.x = band.size.x - 40.0
	await get_tree().process_frame
	assert_eq(band.texture, loom.get_texture(), "a new width knits")
	assert_gt((loom.get_node("Cloth") as Control).size.x, 0.0)
