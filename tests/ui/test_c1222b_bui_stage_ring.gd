extends GutTest
## THE RING IS THE STAGE'S WHILE A REVEAL OR A BOOSTER PLAYS (bug campaign
## 2026-12-22, bui-1 and bui-10). The Inkwells' button that opened it kept the
## keyboard ring under the stage: a focused button takes Space and Enter, so
## "press Space to open it" tore the pack AND pressed "Open a booster" again —
## 60 more ink gone, a second booster over the first, for every Space while
## the ink lasted; with the button greyed the arrows walked the ring under
## the stage, where Space could press Done and close the Inkwells in the
## middle of a booster. And when a reveal or a booster closed, the ring went
## to the first well that could reveal, not to the button that was pressed.

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bui_stage_ring_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1222
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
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


func _window(ink: Dictionary) -> InkwellsWindow:
	ArcaneInk._give_ink(_alice, ink)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var window := InkwellsWindow.open(host, _alice)
	await _frames(3)
	return window


## A key down and up, through the game's own input.
func _tap(keycode: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = down
		get_viewport().push_input(key)


func _stages(window: InkwellsWindow, script_path: String) -> Array:
	var out := []
	for child in window.get_children():
		if DuelRecordBook.is_a(child, script_path) and not child.is_queued_for_deletion(): out.append(child)
	return out


func _ring() -> Control:
	return get_viewport().gui_get_focus_owner()


func _ring_on(stage: Node) -> bool:
	var ring := _ring()
	return ring != null and (ring == stage or stage.is_ancestor_of(ring))


func _ink() -> Dictionary:
	return ArcaneInk.of(_alice)["ink"]


func test_space_on_open_a_booster_opens_one_booster_and_then_tears_it() -> void:
	var window := await _window({"W": 40, "U": 40, "B": 40, "R": 40, "G": 40})
	(window.find_child("OpenBooster", true, false) as Button).grab_focus()
	_tap(KEY_SPACE)
	var first := _stages(window, InkwellsWindow.BOOSTER_SCRIPT)
	assert_eq(first.size(), 1, "Space opens the booster")
	assert_eq(_ink(), {"W": 28, "U": 28, "B": 28, "R": 28, "G": 28})
	var stage := first[0] as InkBooster
	assert_eq(stage.stage, InkBooster.Stage.SEALED)
	_tap(KEY_SPACE)
	assert_eq(_stages(window, InkwellsWindow.BOOSTER_SCRIPT).size(), 1, "the second Space tears the pack: no second booster")
	assert_eq(_ink(), {"W": 28, "U": 28, "B": 28, "R": 28, "G": 28}, "the ink is spent once")
	assert_eq(stage.stage, InkBooster.Stage.TEARING, "press Space to open it")
	_tap(KEY_SPACE)
	_tap(KEY_ENTER)
	assert_eq(_stages(window, InkwellsWindow.BOOSTER_SCRIPT).size(), 1)
	assert_eq(stage.turned, 1, "Space finishes the tearing, Enter turns the first card")
	assert_eq(_ink(), {"W": 28, "U": 28, "B": 28, "R": 28, "G": 28})
	stage.close()
	window.close()


func test_the_ring_stays_on_a_booster_while_it_plays() -> void:
	# Exactly one booster's ink: Open a booster is greyed once it is bought.
	var window := await _window({"W": 12, "U": 12, "B": 12, "R": 12, "G": 12})
	(window.find_child("OpenBooster", true, false) as Button).grab_focus()
	_tap(KEY_ENTER)
	var stage := _stages(window, InkwellsWindow.BOOSTER_SCRIPT)[0] as InkBooster
	assert_true(_ring_on(stage), "the stage holds the ring")
	for key in [KEY_DOWN, KEY_RIGHT, KEY_UP, KEY_LEFT, KEY_TAB]:
		_tap(key)
		assert_true(_ring_on(stage), "the arrows and Tab stay on the stage (%s)" % OS.get_keycode_string(key))
	_tap(KEY_SPACE)
	await _frames(1)
	assert_true(is_instance_valid(window) and window.is_inside_tree() and not window.is_queued_for_deletion(),
		"Space never presses the window's Done under the stage")
	assert_eq(stage.stage, InkBooster.Stage.TEARING)
	stage.show_all()
	assert_eq(_ring(), stage.find_child("Done", true, false), "all shown: the ring on Done")
	stage.close()
	window.close()


func test_no_second_stage_while_one_plays() -> void:
	var window := await _window({"W": 40, "U": 40, "B": 40, "R": 40, "G": 40})
	var first := window.open_booster()
	assert_not_null(first)
	assert_null(window.open_booster(), "no booster over a booster")
	assert_null(window.reveal_card("R"), "no reveal over a booster")
	assert_eq(_ink(), {"W": 28, "U": 28, "B": 28, "R": 28, "G": 28}, "nothing more is spent")
	first.call("close")
	await _frames(1)
	var reveal := window.reveal_card("R")
	assert_not_null(reveal, "once it has closed, a reveal")
	assert_null(window.reveal_card("R"), "no reveal over a reveal")
	assert_null(window.open_booster())
	assert_eq(int(_ink()["R"]), 13)
	reveal.call("close")
	window.close()


func test_the_ring_stays_on_a_reveal_and_comes_back_to_its_well() -> void:
	var window := await _window({"W": 40, "R": 60})
	var red := window.find_child("Reveal_R", true, false) as Button
	red.grab_focus()
	_tap(KEY_ENTER)
	var stage := _stages(window, InkwellsWindow.REVEAL_SCRIPT)[0] as InkReveal
	assert_false(stage.finished())
	assert_true(_ring_on(stage), "the reveal holds the ring while it plays")
	_tap(KEY_DOWN)
	_tap(KEY_TAB)
	assert_true(_ring_on(stage), "the arrows and Tab stay on it")
	_tap(KEY_SPACE)
	assert_true(stage.finished(), "Space plays on to the card")
	assert_eq(_stages(window, InkwellsWindow.REVEAL_SCRIPT).size(), 1)
	assert_eq(int(_ink()["R"]), 45, "spent once")
	assert_eq(_ring(), stage.find_child("Again", true, false))
	_tap(KEY_SPACE)
	assert_eq(int(_ink()["R"]), 30, "Reveal another")
	assert_false(stage.finished(), "the next card rises")
	assert_true(_ring_on(stage), "and the ring is still the stage's")
	_tap(KEY_ENTER)
	assert_true(stage.finished())
	assert_eq(int(_ink()["R"]), 30)
	(stage.find_child("Done", true, false) as Button).pressed.emit()
	await _frames(2)
	assert_eq(_ring(), red, "closed: the ring back on the red well's button, not the first well's")
	window.close()


func test_after_a_booster_the_ring_is_back_on_open_a_booster() -> void:
	var window := await _window({"W": 40, "U": 40, "B": 40, "R": 40, "G": 40})
	var open := window.find_child("OpenBooster", true, false) as Button
	open.grab_focus()
	_tap(KEY_SPACE)
	var stage := _stages(window, InkwellsWindow.BOOSTER_SCRIPT)[0] as InkBooster
	stage.show_all()
	_tap(KEY_ENTER)
	await _frames(2)
	assert_eq(_stages(window, InkwellsWindow.BOOSTER_SCRIPT).size(), 0, "Enter on Done closes it")
	assert_eq(_ring(), open, "the ring back on Open a booster")
	assert_eq(_ink(), {"W": 28, "U": 28, "B": 28, "R": 28, "G": 28}, "and Enter bought nothing")
	window.close()
