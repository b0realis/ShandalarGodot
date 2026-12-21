extends GutTest
## THE EMBLEM PICKER AND THE EMBLEM IN PLACE (campaign 2026-12-21, femb; the
## owner: "player chooses mana symbol and the glyph becomes colored in that
## mana ... glyphs only one should be shown with left right arrows"). Add
## player… and Rename… ask the color with the five mana symbols (white
## first for a new player) and show ONE glyph at a time, large, between ‹
## and ›, with "n of 100" under its name; before the first is the plain
## mana symbol (no glyph). The arrows, a key's or a pad's Left and Right go
## round (past the last is the mana symbol again). Upright everything is a
## finger tall and inside the canvas; sideways the question is as wide as
## it was. The glyph shows, small, wherever the emblem did: the title's
## Player button, the Players window's rows, Magic Battle's seat button and
## its list, the record page and Past Games' filter. Runs with and without
## the skin.

const UPRIGHT: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560)]
const SIDEWAYS := Vector2i(1280, 800)
const FINGER := 44.0

var _folder := ""
var _records := ""
var _alice := ""
var _bob := ""
var _window_was: Vector2i
var _canvas_was: Vector2i
var _profiles_was: Variant = null


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1221e_femb_picker_" + Crypto.new().generate_random_bytes(6).hex_encode()
	_records = ProjectSettings.globalize_path(_folder.path_join("records"))
	DirAccess.make_dir_recursive_absolute(_records)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	SetupScreen.forget_choices()
	_alice = String(PlayerProfiles.add("Alice", "U", "owl")["profile"]["id"])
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


func after_all() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	get_window().content_scale_size = UprightMode.LANDSCAPE


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(count := 2) -> void:
	for i in count: await get_tree().process_frame


func _canvas(size: Vector2i) -> void:
	UprightMode._turn += 1
	get_window().size = size
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


func _panel_of(veil: Node) -> PanelContainer:
	for child in veil.get_children():
		if child is PanelContainer: return child
	return null


func _visible() -> Rect2:
	return get_viewport().get_visible_rect().grow(0.5)


func _assert_fits(node: Node, what: String, least := FINGER) -> void:
	var area := _visible()
	for control in node.find_children("*", "Control", true, false):
		var c := control as Control
		if not c.is_visible_in_tree() or not (c is Button or c is Label or c is LineEdit): continue
		if c is Label and (c as Label).text == "": continue
		var rect := c.get_global_rect()
		assert_true(area.encloses(rect), "%s: %s %s inside %s" % [what, c.name, rect, area])
		if c is Button and least > 0.0:
			assert_gte(rect.size.y, least - 0.5, "%s: %s is a finger tall (%s)" % [what, c.name, rect])


func _glyph(asked: Node) -> ProfileEmblem:
	return asked.find_child("GlyphEmblem", true, false) as ProfileEmblem


func _said(asked: Node, label_name: String) -> String:
	return (asked.find_child(label_name, true, false) as Label).text


func _press(asked: Node, button_name: String) -> void:
	(asked.find_child(button_name, true, false) as Button).pressed.emit()


func _key(action: String) -> void:
	var event := InputEventAction.new()
	event.action = action
	event.pressed = true
	get_viewport().push_input(event)
	var up := InputEventAction.new()
	up.action = action
	up.pressed = false
	get_viewport().push_input(up)


# ---------------------------------------------------------- the question --

func test_add_player_asks_a_color_and_one_glyph_at_a_time() -> void:
	await _canvas(SIDEWAYS)
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var asked := window.ask_add()
	await _frames(1)
	assert_true((asked.find_child("Emblem_W", true, false) as Button).button_pressed, "white first")
	for letter in PlayerProfiles.EMBLEMS: assert_not_null(asked.find_child("Emblem_" + letter, true, false), letter)
	var glyph := _glyph(asked)
	assert_eq(glyph.letter, "W")
	assert_eq(glyph.mark, "", "no glyph yet: the mana symbol")
	assert_eq(glyph.side, PlayersWindow.GLYPH_SIDE, "large")
	assert_eq(_said(asked, "GlyphName"), PlayersWindow.NO_GLYPH)
	_press(asked, "GlyphMore")
	assert_eq(glyph.mark, EmblemArt.mark_at(1))
	assert_eq(_said(asked, "GlyphName"), EmblemArt.words_of(EmblemArt.mark_at(1)))
	assert_eq(_said(asked, "GlyphCount"), "1 of 100")
	_press(asked, "GlyphLess")
	_press(asked, "GlyphLess")
	assert_eq(glyph.mark, EmblemArt.mark_at(100), "before the mana symbol: the last glyph")
	assert_eq(_said(asked, "GlyphCount"), "100 of 100")
	_press(asked, "GlyphMore")
	assert_eq(glyph.mark, "", "after the last: the mana symbol again")
	assert_eq(_said(asked, "GlyphCount"), "")
	(asked.find_child("Emblem_G", true, false) as Button).button_pressed = true
	assert_eq(glyph.letter, "G", "the glyph takes the color chosen")
	for i in EmblemArt.position_of("stag"): _press(asked, "GlyphMore")
	assert_eq(glyph.mark, "stag")
	assert_eq(glyph.letter, "G")
	(asked.find_child("NameField", true, false) as LineEdit).text = "Carol"
	_press(asked, "Confirm")
	await _frames(1)
	var carol := PlayerProfiles.by_name("Carol")
	assert_eq(carol["emblem"], "G")
	assert_eq(carol["mark"], "stag")
	window.close()


func test_no_glyph_is_the_plain_mana_symbol() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var asked := window.ask_add()
	(asked.find_child("Emblem_B", true, false) as Button).button_pressed = true
	(asked.find_child("NameField", true, false) as LineEdit).text = "Dan"
	_press(asked, "Confirm")
	await _frames(1)
	var dan := PlayerProfiles.by_name("Dan")
	assert_eq(dan["emblem"], "B")
	assert_false(dan.has("mark"), "no mark: the mana symbol, as an older build has it")
	window.close()


func test_rename_shows_the_players_own_color_and_glyph() -> void:
	var window := PlayersWindow.open(_host())
	await _frames(1)
	window.choose(_alice)
	var asked := window.ask_rename()
	await _frames(1)
	assert_true((asked.find_child("Emblem_U", true, false) as Button).button_pressed)
	var glyph := _glyph(asked)
	assert_eq(glyph.letter, "U")
	assert_eq(glyph.mark, "owl")
	assert_eq(_said(asked, "GlyphCount"), "%d of 100" % EmblemArt.position_of("owl"))
	(asked.find_child("Emblem_R", true, false) as Button).button_pressed = true
	_press(asked, "GlyphMore")
	var next := EmblemArt.mark_at(EmblemArt.position_of("owl") + 1)
	_press(asked, "Confirm")
	await _frames(1)
	var alice := PlayerProfiles.by_id(_alice)
	assert_eq(alice["emblem"], "R")
	assert_eq(alice["mark"], next)
	window.choose(_bob)
	var bobs := window.ask_rename()
	await _frames(1)
	assert_eq(_glyph(bobs).mark, "", "Bob wears no glyph")
	assert_eq(_said(bobs, "GlyphName"), PlayersWindow.NO_GLYPH)
	bobs.queue_free()
	window.close()


func test_rename_keeps_a_glyph_of_a_later_build_left_alone() -> void:
	var file := JSON.parse_string(FileAccess.get_file_as_string(PlayerProfiles.file)) as Dictionary
	for row in file["profiles"]:
		if String(row["id"]) == _bob: row["mark"] = "glyph_of_tomorrow"
	var out := FileAccess.open(PlayerProfiles.file, FileAccess.WRITE)
	out.store_string(JSON.stringify(file))
	out.close()
	PlayerProfiles.read_again()
	var window := PlayersWindow.open(_host())
	await _frames(1)
	window.choose(_bob)
	var asked := window.ask_rename()
	await _frames(1)
	assert_eq(_glyph(asked).mark, "", "unknown here: shown as the mana symbol")
	(asked.find_child("NameField", true, false) as LineEdit).text = "Bobby"
	_press(asked, "Confirm")
	await _frames(1)
	assert_eq(PlayerProfiles.by_id(_bob)["mark"], "glyph_of_tomorrow", "left alone, it is kept")
	window.choose(_bob)
	var again := window.ask_rename()
	await _frames(1)
	_press(again, "GlyphMore")
	_press(again, "Confirm")
	await _frames(1)
	assert_eq(PlayerProfiles.by_id(_bob)["mark"], EmblemArt.mark_at(1), "a glyph chosen replaces it")
	window.close()


func test_keys_and_a_pad_turn_the_glyphs_and_stay_on_the_question() -> void:
	await _canvas(SIDEWAYS)
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var asked := window.ask_add()
	await _frames(1)
	var view := asked.find_child("GlyphView", true, false) as Control
	assert_ne(view.focus_mode, Control.FOCUS_NONE, "the glyph takes the ring")
	view.grab_focus()
	await _frames(1)
	_key("ui_right")
	await _frames(1)
	assert_eq(_glyph(asked).mark, EmblemArt.mark_at(1), "Right: the next glyph")
	assert_eq(get_viewport().gui_get_focus_owner(), view, "the ring stays on the glyph")
	_key("ui_left")
	_key("ui_left")
	await _frames(1)
	assert_eq(_glyph(asked).mark, EmblemArt.mark_at(100), "Left round to the last")
	assert_eq(get_viewport().gui_get_focus_owner(), view)
	var panel := _panel_of(asked)
	for found in panel.find_children("*", "Control", true, false):
		var control := found as Control
		if control.focus_mode == Control.FOCUS_NONE or not control.is_visible_in_tree(): continue
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := control.find_valid_focus_neighbor(side)
			assert_true(next == null or panel.is_ancestor_of(next), "%s side %d -> %s" % [control.name, side,
				next.name if next != null else "none"])
		for next in [control.find_next_valid_focus(), control.find_prev_valid_focus()]:
			assert_true(next == null or panel.is_ancestor_of(next), "%s Tab" % control.name)
	var up := view.find_valid_focus_neighbor(SIDE_TOP)
	assert_true(up != null and String(up.name).begins_with("Emblem_"), "Up from the glyph: the colors")
	var down := view.find_valid_focus_neighbor(SIDE_BOTTOM)
	assert_true(down != null and down.name == "Confirm", "Down from the glyph: the verb")
	asked.queue_free()
	window.close()


func test_sideways_the_question_is_as_wide_as_it_was() -> void:
	await _canvas(SIDEWAYS)
	var window := PlayersWindow.open(_host())
	await _frames(2)
	var asked := window.ask_add()
	await _frames(2)
	assert_eq(_panel_of(asked).size.x, 460.0)
	assert_eq((asked.find_child("Emblem_W", true, false) as Control).size, Vector2(46, 40))
	assert_eq((asked.find_child("Confirm", true, false) as Control).size.y, 38.0)
	_assert_fits(_panel_of(asked), "Add player sideways", 0.0)
	asked.queue_free()
	window.close()


func test_upright_the_question_fits_with_finger_buttons() -> void:
	for size in UPRIGHT:
		await _canvas(size)
		var host := _host()
		var window := PlayersWindow.open(host)
		await _frames(2)
		var asked := window.ask_add()
		await _frames(2)
		_assert_fits(_panel_of(asked), "Add player %s" % size)
		for arrow in ["GlyphLess", "GlyphMore"]:
			var button := asked.find_child(arrow, true, false) as Control
			assert_gte(button.size.x, PlayersWindow.UPRIGHT_ROW, "%s %s a finger wide" % [size, arrow])
		asked.queue_free()
		window.choose(_alice)
		var renamed := window.ask_rename()
		await _frames(2)
		_assert_fits(_panel_of(renamed), "Rename %s" % size)
		renamed.queue_free()
		window.close()
		host.queue_free()
		await _frames(1)


# ------------------------------------------------- the emblem where it shows --

func test_the_glyph_draws_with_and_without_the_skin() -> void:
	var owl := ProfileEmblem.make("U", 24.0, "owl")
	add_child_autofree(owl)
	await _frames(1)
	assert_not_null(owl.picture(), "a glyph is ours: drawn with the skin or without")
	assert_eq(owl.picture().get_size(), Vector2(24, 24))
	var plain := ProfileEmblem.make("U", 24.0)
	add_child_autofree(plain)
	await _frames(1)
	if GameSkin.texture("mana_symbols") != null:
		assert_same(plain.picture(), ManaIcons.symbol("U"), "no glyph: the 1997 mana symbol")
	else:
		assert_null(plain.picture(), "no glyph and no skin: the flat disc, as before")
	var unknown := ProfileEmblem.make("U", 24.0, "glyph_of_tomorrow")
	add_child_autofree(unknown)
	await _frames(1)
	assert_same(unknown.picture(), plain.picture(), "a glyph unknown here: the mana symbol")
	var icon := ProfileEmblem.icon("U", 18, "owl")
	assert_eq(icon.get_size(), Vector2(18, 18))
	assert_eq(icon.get_image().get_data(), EmblemArt.image("owl", "U", 18).get_data(), "the menus' icon is the glyph")


func test_the_glyph_shows_wherever_the_emblem_did() -> void:
	# The title's Player button.
	PlayerProfiles.set_active(_alice)
	var strip := ProfileStrip.new()
	add_child_autofree(strip)
	strip.refresh()
	assert_eq(strip._emblem.letter, "U")
	assert_eq(strip._emblem.mark, "owl")
	PlayerProfiles.set_active("")
	strip.refresh()
	assert_eq(strip._emblem.mark, "", "the guest wears none")
	# The Players window's rows.
	var window := PlayersWindow.open(_host())
	await _frames(1)
	var row := window.find_child("Player_" + _alice, true, false)
	var marks: Array[String] = []
	for emblem in row.find_children("*", "ProfileEmblem", true, false): marks.append((emblem as ProfileEmblem).mark)
	assert_eq(marks, ["owl"] as Array[String])
	window.close()
	# Magic Battle's seat button and its list.
	var field := LineEdit.new()
	var seat := ProfileSeatButton.row_for(field, "Seat 1", 0)
	add_child_autofree(seat)
	await _frames(1)
	var button: ProfileSeatButton = seat.get_meta(&"profile_button")
	field.text = "Alice"
	button.refresh()
	assert_eq(button._emblem.mark, "owl")
	button.open_menu()
	var at := -1
	for i in button._menu.item_count:
		if button._menu.get_item_text(i) == "Alice": at = i
	assert_gte(at, 0)
	assert_eq(button._menu.get_item_icon(at).get_image().get_data(), EmblemArt.image("owl", "U", 18).get_data())
	button._menu.hide()
	# The record page.
	var page := ProfileRecordScreen.open(_host(), _alice, _records)
	await _frames(1)
	var shown: Array[String] = []
	for emblem in page.find_children("*", "ProfileEmblem", true, false): shown.append((emblem as ProfileEmblem).mark)
	assert_true(shown.has("owl"), "the record page")
	page.queue_free()
	# Past Games' player filter.
	var past := PastGamesScreen.new()
	past.archive_directory = _records
	add_child_autofree(past)
	await _frames(1)
	var found := false
	for i in past._player_filter.item_count:
		if past._player_filter.get_item_text(i) == "Alice":
			found = true
			assert_eq(past._player_filter.get_item_icon(i).get_image().get_data(),
				EmblemArt.image("owl", "U", 18).get_data(), "Past Games' filter")
	assert_true(found)
