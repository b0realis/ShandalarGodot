extends GutTest
## THE NOTE UNDER A SEAT'S NAME HOLDS ONE LINE (bug campaign 2026-12-22,
## bui-9). Magic Battle says under a seat's name whose record the seat counts
## for: "Counted for Alice." or "A guest: not counted.". The note wrapped, so
## a player named with 24 wide letters had it on three lines — and the seat's
## dice, which roll another name (a guest's), took two of them back: every
## row under the name moved up 36 px, which is what the dice were to stop
## doing (fdice, 2026-12-21). The two everyday notes hold one line now, cut
## with an ellipsis, whole on the tooltip; the rarer refusals still wrap.

const SIDEWAYS := Vector2i(1280, 800)
const WIDE := "WWWWWWWWWWWWWWWWWWWWWWWW"

var _window_was: Vector2i
var _canvas_was: Vector2i
var _kept := {}
var _folder := ""


func before_all() -> void:
	CardRegistry.ensure_loaded()


## Magic Battle's release, waited out here: a screen leaving the tree lets
## the canvas go [constant UprightMode.RELEASE_WAIT] later, which must not
## land in the next file (2026-12-21).
func after_all() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	get_window().content_scale_size = UprightMode.LANDSCAPE


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_kept = {}
	var keys: Array[String] = [PlayerProfiles.SETTING, UprightMode.KEY, "PlayerTerritoryColor",
		"PlayerTerritoryType", DuelOptions.SEAT_TWO_COLOR_KEY, DuelOptions.SEAT_TWO_TYPE_KEY,
		SetupScreen.PORTRAIT_KEY % 0, SetupScreen.PORTRAIT_KEY % 1]
	for key in SetupScreen.REMEMBERED_KEYS:
		keys.append(SetupScreen.REMEMBER_PREFIX + key)
	for key in keys:
		_kept[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
	SetupScreen.forget_choices()
	_folder = "user://c1222b_bui_seat_note_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	Settings.set_value(PlayerProfiles.SETTING, true)
	UprightMode.set_mode(UprightMode.OFF)


func after_each() -> void:
	var shown := get_tree().current_scene
	if shown != null:
		shown.free()
		get_tree().current_scene = null
	for key in _kept:
		if _kept[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _kept[key])
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_remove(ProjectSettings.globalize_path(_folder))
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _battle(mode: int) -> SetupScreen:
	get_window().size = SIDEWAYS
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await _frames(1)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(2)
	screen._apply_mode(mode)
	await _frames(3)
	return screen


func _rects(screen: SetupScreen) -> Dictionary:
	var out := {".": screen._panel.get_global_rect()}
	for node in screen._panel.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if screen._territory_previews.has(control.get_parent()):
			continue
		out[str(screen._panel.get_path_to(control))] = control.get_global_rect()
	return out


func _moved(before: Dictionary, after: Dictionary, most := 4) -> Array[String]:
	var out: Array[String] = []
	for key in after:
		if before.get(key) != after[key] and out.size() < most:
			out.append("%s: %s -> %s" % [key, before.get(key), after[key]])
	for key in before:
		if not after.has(key) and out.size() < most:
			out.append("%s: %s -> gone" % [key, before[key]])
	return out


func _rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


func test_the_dice_move_nothing_under_a_very_wide_name() -> void:
	PlayerProfiles.set_active(String(PlayerProfiles.add(WIDE, "G")["profile"]["id"]))
	for mode in [SetupScreen.BattleMode.VS_AI, SetupScreen.BattleMode.HOTSEAT]:
		var screen := await _battle(mode)
		var note := screen._profile_buttons[0].note
		assert_eq(screen._name_edits[0].text, WIDE, "the player playing sits in seat 1")
		assert_eq(note.text, "Counted for %s." % WIDE)
		assert_eq(note.get_line_count(), 1, "one line, however wide the name")
		assert_eq(note.tooltip_text, note.text, "the whole note on its tooltip")
		var first := _rects(screen)
		for press in 6:
			screen.randomize_seat(press % 2, _rng(2112 + press))
			await _frames(2)
			var moved := _moved(first, _rects(screen))
			assert_eq(moved, [] as Array[String], "roll %d of seat %d moves nothing" % [press + 1, press % 2 + 1])
			if not moved.is_empty(): break
		assert_eq(note.text, "A guest: not counted.", "the dice rolled a guest's name")
		screen.free()
		await _frames(1)


func test_the_everyday_notes_hold_a_line_and_the_refusals_still_wrap() -> void:
	PlayerProfiles.add(WIDE, "G")
	var field := LineEdit.new()
	field.max_length = 20
	var row := ProfileSeatButton.row_for(field, "Seat 1", 0)
	row.custom_minimum_size.x = 300
	add_child_autofree(row)
	await _frames(2)
	var button := row.get_meta(&"profile_button") as ProfileSeatButton
	var note := button.note
	assert_eq(note.text, "A guest: not counted.")
	assert_eq(note.autowrap_mode, TextServer.AUTOWRAP_OFF, "a guest's note: one line")
	var one_line := note.size.y
	# A name longer than this field takes: the reason, wrapped, as it was.
	button.pick(String(PlayerProfiles.all()[0]["id"]))
	await _frames(2)
	assert_eq(note.text, "%s is too long for this seat: up to 20 letters." % WIDE)
	assert_ne(note.autowrap_mode, TextServer.AUTOWRAP_OFF, "a refusal wraps")
	assert_gt(note.size.y, one_line, "on as many lines as it needs")
	field.text = "Somebody"
	button.refresh()
	await _frames(2)
	assert_eq(note.text, "A guest: not counted.")
	assert_eq(note.size.y, one_line, "and a guest's note is one line again")
