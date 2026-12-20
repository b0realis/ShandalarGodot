extends GutTest
## MAGIC BATTLE'S DICE MOVE NOTHING (campaign 2026-12-21, fdice; the owner:
## "When random button is pressed in magic battle the whole menu resizes and
## distorts a bit", "Random resizes just the sand-coloured window not whole
## screen"). A seat's dice ([method SetupScreen.randomize_seat]) draw a deck,
## a name, a face and a territory background; the panel and every control on
## it keep their place and their size, press after press, for both seats,
## against the computer and at a hotseat table, with the players switched on
## and off, sideways and upright.
##
## WAS: the duelist's caption under the face ("<random from 1997 originals>"
## while a seat holds a pooled row, "Blue duelist" once it holds a deck) set
## the face column's width — 172 px, then 128 — so each seat's first roll took
## 44 px off the panel (1058 -> 1014 -> 970 at 1280x800); and the territory
## color list sized itself to its longest row, `Deck color (green)` one roll
## and `Deck color (red)` the next (180 / 162 px), moving the art list and the
## preview beside it.

const SIDEWAYS := Vector2i(1280, 800)
const UPRIGHT := Vector2i(720, 1280)
const PRESSES := 12

var _window_was: Vector2i
var _canvas_was: Vector2i
var _kept := {}
var _folder := ""


func before_all() -> void:
	CardRegistry.ensure_loaded()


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
	_folder = "user://c1221_fdice_battle_dice_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()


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


## Magic Battle at [param size] (the upright switch [param upright]), the
## players switched [param profiles] — on, with Alice playing — in [param mode].
func _battle(size: Vector2i, upright: bool, profiles: bool, mode: int) -> SetupScreen:
	Settings.set_value(PlayerProfiles.SETTING, profiles)
	if profiles and PlayerProfiles.count() == 0:
		PlayerProfiles.set_active(String(PlayerProfiles.add("Alice", "G")["profile"]["id"]))
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if upright else UprightMode.OFF)
	get_window().size = size
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await _frames(1)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(2)
	screen._apply_mode(mode)
	await _frames(3)
	return screen


## Every control shown on the panel, and the panel itself, by its path: its
## rect on the screen. The territory previews' pictures are left out — each
## repaint makes a new one in the preview's own box, which is measured.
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


## What moved, grew or shrank between [param before] and [param after], or
## came or went: "path: rect -> rect", at most [param most] of them.
func _moved(before: Dictionary, after: Dictionary, most := 6) -> Array[String]:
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


## [constant PRESSES] rolls, the two seats in turn, on a screen laid out as
## in [method _battle]: nothing on the panel moves.
func _assert_rolls_move_nothing(size: Vector2i, upright: bool) -> void:
	for profiles in [false, true]:
		for mode in [SetupScreen.BattleMode.VS_AI, SetupScreen.BattleMode.HOTSEAT]:
			var screen := await _battle(size, upright, profiles, mode)
			var label := "%dx%d %s, players %s, %s" % [size.x, size.y, "upright" if upright else "sideways",
				"on" if profiles else "off", "hotseat" if mode == SetupScreen.BattleMode.HOTSEAT else "vs the computer"]
			assert_eq(screen._upright, upright, label + ": laid out as asked")
			assert_eq(screen._profile_buttons.size(), 2 if profiles else 0, label + ": the player buttons")
			var first := _rects(screen)
			var still := true
			for press in PRESSES:
				var pid := press % 2
				screen.randomize_seat(pid, _rng(2112 + press))
				await _frames(2)
				var moved := _moved(first, _rects(screen))
				if not moved.is_empty():
					still = false
					fail_test("%s: roll %d of seat %d moved %s" % [label, press + 1, pid + 1, "; ".join(moved)])
					break
			if still:
				assert_eq(_rects(screen)["."], first["."], label + ": the panel where it was, as large")
			screen.free()
			await _frames(1)


func test_the_dice_move_nothing_sideways() -> void:
	await _assert_rolls_move_nothing(SIDEWAYS, false)


func test_the_dice_move_nothing_upright() -> void:
	await _assert_rolls_move_nothing(UPRIGHT, true)


## A FIXED FACE BOX: a duelist picture of another size (a skin's own) is
## drawn in the face's box and moves nothing.
func test_a_face_picture_of_another_size_keeps_the_box() -> void:
	var screen := await _battle(SIDEWAYS, false, false, SetupScreen.BattleMode.VS_AI)
	var first := _rects(screen)
	var big := Image.create(200, 150, false, Image.FORMAT_RGBA8)
	big.fill(Color(0.4, 0.2, 0.1))
	screen._face_rects[0].texture = ImageTexture.create_from_image(big)
	await _frames(2)
	assert_eq(_moved(first, _rects(screen)), [] as Array[String], "the face's box and the panel as they were")
	assert_eq(screen._face_rects[0].get_global_rect().size, SetupScreen.FACE_SIZE, "120x88")
	screen.free()
