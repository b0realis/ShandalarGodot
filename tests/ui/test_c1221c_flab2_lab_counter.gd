extends GutTest
## THE LABORATORY COUNTER behind the Inkwells (campaign 2026-12-21, flab2;
## the owner's pick "B, the living counter", made busy): a still picture
## drawn under the window's column and a small motion layer over it, both
## behind the five wells, their numbers, words and buttons and the booster
## row, and below the words above the wells; room made above the wells that
## gives way where the window would not fit; the motion moves on a desk and
## holds still on a light device, under the Power saver and while a reveal
## or a booster plays over the window; nothing drawn before the window is
## laid out.

const SIZES := [Vector2i(1280, 800), Vector2i(720, 1280), Vector2i(720, 1560)]
const NOTICE := "The ink file could not be read. It is set aside, not lost, at the next change."

var _folder := ""
var _alice := ""
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO
var _profiles_was: Variant = null
var _saver_was: Variant = null


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_saver_was = Settings.get_value("power_saver", null) if Settings.has_value("power_saver") else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	Settings.set_value("power_saver", false)
	_light(0)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1221c_flab2_lab_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1221
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	ArcaneInk._give_ink(_alice, {"W": 42, "U": 17, "B": 8, "R": 63, "G": 25})


func after_each() -> void:
	_light(-1)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	if _saver_was == null: Settings.clear_value("power_saver")
	else: Settings.set_value("power_saver", _saver_was)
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


## The light-device seam ([member InkDrawing.light_forced]): -1 the
## platform, 0 a desk, 1 a light device. Named by its string so this file
## reads against a game without it (red, not a parse error).
func _light(value: int) -> void:
	if (InkDrawing as Script).get("light_forced") != null:
		(InkDrawing as Script).set("light_forced", value)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _canvas(size: Vector2i) -> void:
	get_window().size = size
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)


func _host() -> Control:
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	return host


func _open(size: Vector2i) -> InkwellsWindow:
	await _canvas(size)
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(4)
	return window


func _named(root: Node, node_name: String) -> Control:
	return root.find_child(node_name, true, false) as Control


## The counter's drawn extent on the canvas, or an empty rect.
func _art(window: Control) -> Rect2:
	var lab := _named(window, "LabCounter")
	if lab == null or not lab.has_method("plan_now"): return Rect2()
	var plan: Dictionary = lab.call("plan_now")
	if plan.is_empty(): return Rect2()
	var art: Rect2 = plan["extent"]
	art.position += lab.global_position
	return art


## Everything of the window the art must stay off: the words above the
## wells and everything from the numbers down.
func _below(window: Control) -> Array[Control]:
	var out: Array[Control] = []
	for color in ArcaneInk.COLORS:
		var count := _named(window, "Count_" + color)
		out.append(count)
		out.append(count.get_parent().get_child(count.get_index() + 1) as Control)   # "red ink"
		out.append(_named(window, "Reveal_" + color))
		out.append(_named(window, "Mix_" + color))
	for node_name in ["Total", "Even", "OpenBooster", "CollectionLine", "Done"]: out.append(_named(window, node_name))
	return out


# ------------------------------------------------------- where it lies --

func test_the_counter_lies_under_the_column_and_takes_no_clicks() -> void:
	var window := await _open(Vector2i(1280, 800))
	var panel := _named(window, "Panel")
	var lab := _named(window, "LabCounter")
	var life := _named(window, "LabLife")
	assert_not_null(lab, "the counter is drawn")
	assert_not_null(life, "and its motion")
	if lab == null or life == null: return
	var column := _named(window, "Wells").get_parent()
	for layer in [lab, life]:
		var control := layer as Control
		assert_eq(control.get_parent(), panel, "%s lies on the stone" % control.name)
		assert_lt(control.get_index(), column.get_index(), "%s is drawn before the column: the wells over it" % control.name)
		assert_eq(control.mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s takes no click" % control.name)
		assert_eq(control.z_index, 0, "%s keeps its place in the order" % control.name)
		assert_false(control.top_level)
	window.close()


func test_the_art_stays_between_the_words_above_and_the_numbers_below() -> void:
	for size in SIZES:
		var window := await _open(size)
		var art := _art(window)
		assert_true(art.has_area(), "%s: the counter is drawn" % size)
		if not art.has_area():
			window.close()
			continue
		for node_name in ["Heading", "About", "InkNote", "Gift"]:
			var words := _named(window, node_name) as Label
			if words.is_visible_in_tree() and words.text != "":
				assert_lte(words.get_global_rect().end.y, art.position.y + 0.5, "%s: %s above the art" % [size, node_name])
		for control in _below(window):
			assert_gte(control.get_global_rect().position.y, art.end.y - 0.5, "%s: %s below the art" % [size, control.name])
		assert_true(_named(window, "Panel").get_global_rect().grow(0.5).encloses(art), "%s: the art stays on the panel" % size)
		var plan: Dictionary = _named(window, "LabCounter").call("plan_now")
		assert_gte((plan["pieces"] as Array).size(), 24 if size.x > size.y else 16, "%s: a busy counter" % size)
		assert_gte((plan["life"] as Array).size(), 7 if size.x > size.y else 6, "%s: and alive" % size)
		window.close()
		await _frames(1)


# ------------------------------------------------------------- the fit --

func test_the_window_fits_with_the_gift_and_a_notice_sideways_and_upright() -> void:
	ArcaneInk.welcome_back(_alice)
	for size in SIZES:
		ArcaneInk.now_unix += 4 * ArcaneInk.DAY
		var window := await _open(size)
		var note := _named(window, "InkNote") as Label
		note.text = NOTICE
		note.visible = true
		window.call("_fit")
		await _frames(4)
		assert_true(_named(window, "Gift").is_visible_in_tree(), "%s: the gift line shows" % size)
		var area := get_viewport().get_visible_rect().grow(0.5)
		assert_true(area.encloses(_named(window, "Panel").get_global_rect()), "%s: the window fits" % size)
		for control in window.find_children("*", "Control", true, false):
			var c := control as Control
			if not c.is_visible_in_tree() or not (c is Button or c is Label): continue
			if c is Label and (c as Label).text == "": continue
			assert_true(area.encloses(c.get_global_rect()), "%s: %s inside" % [size, c.name])
		var room := _named(window, "LabRoom")
		assert_not_null(room, "%s: room above the wells" % size)
		if room != null and size != Vector2i(720, 1560):
			assert_true(room.is_visible_in_tree() and room.size.y >= 60.0, "%s: room for the back shelf (%s)" % [size, room.size])
		var art := _art(window)
		assert_true(art.has_area(), "%s: the counter is drawn" % size)
		window.close()
		await _frames(1)


func test_the_room_gives_way_on_a_short_canvas() -> void:
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.now_unix += 4 * ArcaneInk.DAY
	get_window().size = Vector2i(1280, 660)
	get_window().content_scale_size = Vector2i(1280, 660)
	await _frames(2)
	var window := InkwellsWindow.open(_host(), _alice)
	await _frames(4)
	var room := _named(window, "LabRoom")
	assert_not_null(room)
	if room == null: return
	assert_lt(room.size.y if room.is_visible_in_tree() else 0.0, 100.0, "less room than on a full canvas")
	assert_true(get_viewport().get_visible_rect().grow(0.5).encloses(_named(window, "Panel").get_global_rect()), "the window fits")
	var art := _art(window)
	assert_true(art.has_area(), "the counter is still there")
	assert_lte(_named(window, "About").get_global_rect().end.y, art.position.y + 0.5, "and stays below the words")
	window.close()


# ----------------------------------------------------------- the motion --

func _clock(window: Control) -> float:
	var life := _named(window, "LabLife")
	return float(life.get("t")) if life != null else -1.0


func test_the_motion_moves_on_a_desk() -> void:
	var window := await _open(Vector2i(1280, 800))
	assert_true(window.has_method("lab_moving") and bool(window.call("lab_moving")), "it moves on a desk")
	var before := _clock(window)
	await _frames(8)
	assert_gt(_clock(window), before, "the clock runs")
	window.close()


func test_the_motion_holds_still_on_a_light_device() -> void:
	_light(1)
	var window := await _open(Vector2i(720, 1280))
	assert_true(window.has_method("lab_moving"))
	if window.has_method("lab_moving"): assert_false(bool(window.call("lab_moving")), "the Quest, the browser, a handheld")
	var before := _clock(window)
	await _frames(8)
	assert_ne(before, -1.0, "the motion layer is there")
	assert_eq(_clock(window), before, "the picture holds still")
	window.close()


func test_the_motion_holds_still_under_the_power_saver() -> void:
	Settings.set_value("power_saver", true)
	var window := await _open(Vector2i(1280, 800))
	var before := _clock(window)
	await _frames(8)
	assert_ne(before, -1.0)
	assert_eq(_clock(window), before, "the Power saver draws only what changed")
	window.close()


func test_the_motion_holds_still_while_a_reveal_or_a_booster_plays() -> void:
	ArcaneInk._give_ink(_alice, {"W": 40, "U": 40, "B": 60, "R": 40, "G": 40})
	var window := await _open(Vector2i(1280, 800))
	var stage := window.reveal_card("R")
	await _frames(2)
	var before := _clock(window)
	await _frames(8)
	assert_ne(before, -1.0)
	assert_eq(_clock(window), before, "still under the reveal")
	stage.call("skip")
	stage.call("close")
	await _frames(3)
	var after := _clock(window)
	await _frames(8)
	assert_gt(_clock(window), after, "moving again once it closed")
	var booster := window.open_booster()
	await _frames(2)
	before = _clock(window)
	await _frames(8)
	assert_eq(_clock(window), before, "still under the booster")
	booster.call("close")
	window.close()


func test_on_a_light_device_the_counter_is_one_picture() -> void:
	_light(1)
	var window := await _open(Vector2i(1280, 800))
	var lab := _named(window, "LabCounter")
	assert_true(lab.has_method("one_mesh"), "the counter says how it is drawn")
	if not lab.has_method("one_mesh"): return
	assert_true(bool(lab.call("one_mesh")), "one mesh, one draw call, on the Quest, the browser, a handheld")
	_light(0)
	lab.queue_redraw()
	await _frames(2)
	assert_false(bool(lab.call("one_mesh")), "on a desk the canvas's own soft strokes")
	window.close()


# --------------------------------------------------------- the first frame --

func test_nothing_is_drawn_before_the_window_is_laid_out() -> void:
	var script := InkDrawing as Script
	assert_true(script.has_method("lab_plan"), "the counter's plan")
	if not script.has_method("lab_plan"): return
	var none: Array[Rect2] = []
	assert_true((script.call("lab_plan", Vector2(944, 360), none, 0.0, false) as Dictionary).is_empty(), "no wells")
	var unlaid: Array[Rect2] = [Rect2(), Rect2(), Rect2(), Rect2(), Rect2()]
	assert_true((script.call("lab_plan", Vector2(944, 360), unlaid, 0.0, false) as Dictionary).is_empty(), "wells of no size")
	var wells: Array[Rect2] = []
	for i in 5: wells.append(Rect2(54.5 + 182.0 * i, 120.0, 107.0, 124.0))
	assert_true((script.call("lab_plan", Vector2(0, 0), wells, 0.0, false) as Dictionary).is_empty(), "a counter of no size")
	assert_false((script.call("lab_plan", Vector2(944, 400), wells, 8.0, false) as Dictionary).is_empty(), "laid out: drawn")
	await _canvas(Vector2i(1280, 800))
	var window := InkwellsWindow.open(_host(), _alice)
	var lab := _named(window, "LabCounter")
	assert_true(lab != null and (lab.call("plan_now") as Dictionary).is_empty(), "before the first layout: nothing")
	await _frames(4)
	assert_false((lab.call("plan_now") as Dictionary).is_empty(), "after it: the counter")
	window.close()
