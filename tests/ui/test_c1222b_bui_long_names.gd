extends GutTest
## THE PLAYERS' WINDOWS NO WIDER THAN THE SCREEN (bug campaign 2026-12-22,
## bui-4, bui-5, bui-6, bui-7).
##
## bui-4: a heading was one line never cut, so a long name made its window
## as wide as the name. Upright (a 576 or a 480 canvas) a player's page with
## "Maximilian the Great" on it was 565 wide — Past Games cut, Back off the
## screen — and a name of 24 wide letters put the Inkwells' steppers, the
## Rename question and the "Delete …?" and "Clear …'s record?" questions off
## both edges, in the 1997 look and in the memory book. A heading is cut
## with an ellipsis where its words are wider than its window now.
##
## bui-5: an upright window that got narrower (576 to 480) without turning
## was not fitted again.
##
## bui-6: the book's wax seal on a button narrower than tall crossed its own
## ends: "Invalid polygon data" at every redraw, the rim not drawn.
##
## bui-7: the title's Player button was as wide as the name, wider than a
## tall upright canvas.

const UPRIGHT := [Vector2i(720, 1280), Vector2i(720, 1560)]
const LONG := ["Maximilian the Great", "WWWWWWWWWWWWWWWWWWWWWWWW"]

var _folder := ""
var _profiles_was: Variant = null
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bui_long_names_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000


func after_each() -> void:
	ProfileLook.pieces_forced = -1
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


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


## The window at [param size], its canvas as [UprightMode] sets it — as a
## claim does, so a release an earlier file left cannot land here.
func _canvas(size: Vector2i) -> void:
	get_window().size = size
	UprightMode._turn += 1
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


## The buttons and the words of [param root] (not those a list scrolls) that
## are not wholly on the canvas: "name rect".
func _off_screen(root: Node) -> Array[String]:
	var area := get_viewport().get_visible_rect().grow(0.5)
	var out: Array[String] = []
	for found in root.find_children("*", "Control", true, false):
		var control := found as Control
		if not control.is_visible_in_tree() or not (control is Button or control is Label): continue
		if control is Label and (control as Label).text == "": continue
		var scrolled := false
		var up := control.get_parent()
		while up != null and up != root:
			if up is ScrollContainer: scrolled = true
			up = up.get_parent()
		if scrolled: continue
		if not area.encloses(control.get_global_rect()): out.append("%s %s" % [control.name, control.get_global_rect()])
	return out


func _only(name_text: String) -> String:
	for player in PlayerProfiles.all(): PlayerProfiles.delete(String(player["id"]))
	var id := String(PlayerProfiles.add(name_text, "G", "dragon")["profile"]["id"])
	PlayerProfiles.set_active(id)
	return id


func test_upright_a_long_name_keeps_every_window_on_the_screen() -> void:
	for look in [-1, 0]:
		ProfileLook.pieces_forced = look
		for size in UPRIGHT:
			await _canvas(size)
			for name_text in LONG:
				_only(name_text)
				var what := "%s, %s, '%s'" % ["the 1997 look" if ProfileLook.pieces() else "the book", size, name_text]
				var host := _host()
				var players := PlayersWindow.open(host)
				await _frames(3)
				assert_eq(_off_screen(players), [] as Array[String], what + ": the Players window")
				var rename := players.ask_rename()
				await _frames(3)
				assert_eq(_off_screen(rename), [] as Array[String], what + ": the Rename question")
				rename.queue_free()
				var delete := players.ask_delete()
				await _frames(3)
				assert_eq(_off_screen(delete), [] as Array[String], what + ": Delete …?")
				delete.queue_free()
				await _frames(1)
				var wells := players.open_inkwells()
				await _frames(4)
				assert_eq(_off_screen(wells), [] as Array[String], what + ": the Inkwells")
				wells.close()
				await _frames(1)
				var page := players.open_record()
				await _frames(4)
				assert_eq(_off_screen(page), [] as Array[String], what + ": the player's page")
				var clear := page.ask_clear()
				await _frames(3)
				assert_eq(_off_screen(clear), [] as Array[String], what + ": Clear …'s record?")
				page.queue_free()
				players.queue_free()
				host.queue_free()
				await _frames(2)


func test_a_name_that_fits_is_never_cut() -> void:
	for look in [-1, 0]:
		ProfileLook.pieces_forced = look
		for size in [Vector2i(1280, 800), Vector2i(720, 1560)]:
			await _canvas(size)
			var id := _only("Alice")
			var host := _host()
			var wells := InkwellsWindow.open(host, id)
			await _frames(3)
			var heading := wells.find_child("Heading", true, false) as Label
			assert_eq(heading.text, "Alice's Inkwells", "%s: the Inkwells' heading whole" % size)
			wells.close()
			var page := ProfileRecordScreen.open(host, id, ProjectSettings.globalize_path(_folder))
			await _frames(3)
			var player_name := page.find_child("PlayerName", true, false) as Label
			assert_eq(player_name.text, "Alice", "%s: the page's name whole" % size)
			var font := player_name.get_theme_font("font")
			var words := font.get_string_size("Alice", HORIZONTAL_ALIGNMENT_LEFT, -1, player_name.get_theme_font_size("font_size")).x
			var band := player_name.get_theme_stylebox("normal").get_minimum_size().x
			assert_gte(player_name.size.x, words + band - 0.5, "%s: the page's name whole" % size)
			page.queue_free()
			host.queue_free()
			await _frames(2)
	# A long name sideways has the room: whole there too.
	await _canvas(Vector2i(1280, 800))
	var id := _only(LONG[1])
	var host := _host()
	var wells := InkwellsWindow.open(host, id)
	await _frames(3)
	var heading := wells.find_child("Heading", true, false) as Label
	assert_eq(heading.text, LONG[1] + "'s Inkwells", "sideways the long name fits the Inkwells: whole")
	assert_eq(_off_screen(wells), [] as Array[String])
	# Upright it is cut, its first letters and three dots; sideways again, whole again.
	await _canvas(UPRIGHT[1])
	await _frames(3)
	assert_true(heading.text.begins_with("WWWWWW") and heading.text.ends_with("..."), "upright: cut, '%s'" % heading.text)
	assert_lt(heading.text.length(), (LONG[1] + "'s Inkwells").length())
	await _canvas(Vector2i(1280, 800))
	await _frames(3)
	assert_eq(heading.text, LONG[1] + "'s Inkwells", "sideways again: whole again")
	wells.close()


func test_an_upright_window_made_narrower_is_fitted_again() -> void:
	var id := _only("Alice")
	await _canvas(UPRIGHT[0])
	var host := _host()
	var players := PlayersWindow.open(host)
	await _frames(3)
	var wells := players.open_inkwells()
	await _frames(4)
	await _canvas(UPRIGHT[1])
	await _frames(4)
	assert_eq(get_viewport().get_visible_rect().size.x, 480.0, "the canvas is narrower, and still upright")
	assert_eq(_off_screen(wells), [] as Array[String], "the Inkwells fitted to it")
	wells.close()
	await _frames(2)
	assert_eq(_off_screen(players), [] as Array[String], "the Players window fitted to it")
	# Sideways, a shorter canvas: the Inkwells' room for the shelf is measured again.
	players.queue_free()
	await _canvas(Vector2i(1280, 1100))
	var again := InkwellsWindow.open(host, id)
	await _frames(4)
	var gift := again.find_child("Gift", true, false) as Label
	var parts := PackedStringArray()
	for i in 24: parts.append("+3 green ink")
	gift.text = "While you were away (30 days): %s." % ", ".join(parts)   # three lines of gifts
	gift.visible = true
	again._fit()
	await _frames(4)
	var panel := again.find_child("Panel", true, false) as Control
	assert_true(get_viewport().get_visible_rect().encloses(panel.get_global_rect()), "on the tall canvas it fits")
	await _canvas(Vector2i(1280, 800))
	await _frames(4)
	var area := get_viewport().get_visible_rect()
	assert_true(area.encloses(panel.get_global_rect().grow(ProfileLook.binding())), "the panel and its binding on the shorter canvas: %s in %s" % [panel.get_global_rect(), area])
	again.close()


## A turn of the device mid-window: the Inkwells' wells kept their sideways
## gaps upright (22 px, not 6), so the row of five was wider than the window.
func test_windows_turned_mid_window_are_fitted_again() -> void:
	var id := _only("Alice")
	ArcaneInk._give_ink(id, {"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})
	await _canvas(Vector2i(1280, 800))
	var host := _host()
	var players := PlayersWindow.open(host)
	await _frames(3)
	var wells := players.open_inkwells()
	await _frames(4)
	for size in [UPRIGHT[0], Vector2i(1280, 800), UPRIGHT[1], Vector2i(1280, 800)]:
		await _canvas(size)
		await _frames(4)
		assert_eq(_off_screen(wells), [] as Array[String], "%s: the Inkwells, turned" % size)
		var panel := wells.find_child("Panel", true, false) as Control
		assert_true(get_viewport().get_visible_rect().grow(0.5).encloses(panel.get_global_rect()),
			"%s: the Inkwells' panel %s on the canvas" % [size, panel.get_global_rect()])
	wells.close()
	await _frames(2)
	for size in [UPRIGHT[0], Vector2i(1280, 800)]:
		await _canvas(size)
		await _frames(3)
		assert_eq(_off_screen(players), [] as Array[String], "%s: the Players window, turned" % size)
	players.queue_free()


func test_the_wax_seal_never_crosses_its_own_ends() -> void:
	for size in [Vector2(46, 48), Vector2(30, 48), Vector2(48, 48), Vector2(57, 36), Vector2(200, 48)]:
		for grow in [2.2, 0.6]:
			var rim := ProfileLook._stadium(Rect2(Vector2(10, 10), size), grow, 1.4, 1.3)
			assert_gt(Geometry2D.triangulate_polygon(rim).size(), 0, "a seal %s (grown %s) is a polygon that can be drawn" % [size, grow])
	# Drawn: no engine error (the suite fails on one).
	ProfileLook.pieces_forced = 0
	var seal := ProfileLook.button("Done", Vector2(0, 48), 17, true)
	seal.custom_minimum_size = Vector2(40, 48)
	seal.clip_text = true
	var host := _host()
	host.add_child(seal)
	seal.size = Vector2(40, 48)
	await _frames(3)
	assert_eq(seal.size, Vector2(40, 48))
	host.queue_free()


func test_the_titles_player_button_is_never_wider_than_a_tall_canvas() -> void:
	_only(LONG[1])
	var strip := ProfileStrip.new()
	var host := _host()
	host.add_child(strip)
	await _frames(2)
	assert_lte(strip.get_combined_minimum_size().x, 440.0, "24 wide letters: the button holds its width")
	assert_lte(strip.size.x, 440.0)
	var label := strip._name
	assert_true(label.clip_text, "the name is cut with an ellipsis")
	assert_eq(label.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS)
	assert_lte(label.get_global_rect().end.x, strip.get_global_rect().end.x - 8.0, "inside the button")
	_only("Alice")
	strip.refresh()
	await _frames(2)
	assert_false(label.clip_text, "a name that fits is whole")
	var font := label.get_theme_font("font")
	assert_gte(label.size.x, font.get_string_size("Alice", HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x - 0.5)
	strip.queue_free()
