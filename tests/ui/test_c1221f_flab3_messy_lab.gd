extends GutTest
## A MESSIER LABORATORY (campaign 2026-12-21, flab3; the owner's crop of the
## back shelf's right half: "replace the items in my supplied photo with
## books, a jar of shells, and lots of plants, some items can even overlap,
## some plants hang down. Also behind ink wells some items can overlap. Be
## a bit messy lab"): the geode, the shell, the quill in its inkpot, the
## kettle, the lantern, the mandrake, the funnel flask, the magnifier and
## the crucible are gone from the shelf; books, a glass jar full of shells
## and plants stand there instead, overlapping and unevenly spaced, ivy and
## trailing vines hanging down past the copper pipe and swaying; things
## stand on the counter behind the wells, the wells drawn over them; the
## upright shelf keeps its plants and books first. Both the plan (pure) and
## the built window at 1280x800, 720x1280 and 720x1560 (with the gift line).

const SIZES := [Vector2i(1280, 800), Vector2i(720, 1280), Vector2i(720, 1560)]
## The owner's crop: the pieces that are replaced.
const GONE := ["geode", "shell", "quill", "kettle", "lantern", "mandrake", "vine", "funnel", "magnifier", "crucible"]
## The shelf's left half, which stays.
const LEFT := ["dusty", "jars", "books", "hourglass", "rack", "vials", "mortar", "scrolls"]
const PLANTS := ["fern", "tallplant", "ivy", "trailing", "sprout", "bookstand"]
const BOOKS := ["books", "bookpile", "bookstand"]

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
	InkDrawing.light_forced = 0
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1221f_flab3_lab_" + Crypto.new().generate_random_bytes(6).hex_encode()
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
	InkDrawing.light_forced = -1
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


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _open(size: Vector2i) -> InkwellsWindow:
	get_window().size = size
	get_window().content_scale_size = UprightMode.canvas_for(size) if UprightMode.is_upright_size(size) \
		else UprightMode.LANDSCAPE
	await _frames(2)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var window := InkwellsWindow.open(host, _alice)
	await _frames(4)
	return window


func _named(root: Node, node_name: String) -> Control:
	return root.find_child(node_name, true, false) as Control


## The plan of the window's counter, the wells' boxes beside it.
func _plan(window: Control) -> Dictionary:
	var lab := _named(window, "LabCounter")
	var plan: Dictionary = lab.call("plan_now")
	var out := plan.duplicate()
	out["boxes"] = lab.call("bottles")
	return out


## A sideways plan from the wells' boxes alone (the window's own at 1280x800).
func _sideways() -> Dictionary:
	var wells: Array[Rect2] = []
	for i in 5: wells.append(Rect2(54.7 + 182.0 * i, 120.0, 106.6, 124.0))
	var plan := InkDrawing.lab_plan(Vector2(944, 400), wells, 8.0, false)
	plan["boxes"] = wells
	return plan


## An upright plan, [param wide] the panel's inside.
func _upright(wide: float) -> Dictionary:
	var cell := floorf((wide - 24.0) / 5.0)
	var w := minf(cell, 86.0)
	var x := (wide - (5.0 * cell + 24.0)) * 0.5
	var wells: Array[Rect2] = []
	for i in 5: wells.append(Rect2(x + (cell + 6.0) * i + (cell - w) * 0.5, 98.0, w, 100.0))
	var plan := InkDrawing.lab_plan(Vector2(wide, 300), wells, 8.0, true)
	plan["boxes"] = wells
	return plan


func _kinds(plan: Dictionary) -> Array:
	var out := []
	for piece in plan.get("pieces", []): out.append(String(piece["kind"]))
	return out


func _shelf(plan: Dictionary) -> Array:
	var out := []
	for piece in plan.get("pieces", []):
		if bool(piece.get("shelf", false)): out.append(piece)
	return out


func _shelf_y(plan: Dictionary) -> float:
	for piece in plan.get("pieces", []):
		if String(piece["kind"]) == "shelf": return float((piece["at"] as Vector2).y)
	return -1.0


func _pipe_y(plan: Dictionary) -> float:
	for piece in plan.get("pieces", []):
		if String(piece["kind"]) == "pipe": return float((piece["at"] as Vector2).y)
	return -1.0


func _count(kinds: Array, among: Array) -> int:
	var n := 0
	for kind in among: n += 1 if kinds.has(kind) else 0
	return n


# ------------------------------------------------------- the back shelf --

func test_the_owners_pieces_are_replaced_by_books_a_shell_jar_and_plants() -> void:
	var plan := _sideways()
	var kinds := _kinds(plan)
	for kind in GONE: assert_false(kinds.has(kind), "the %s is gone from the shelf" % kind)
	for kind in LEFT: assert_true(kinds.has(kind), "the left half keeps its %s" % kind)
	assert_true(kinds.has("shelljar"), "a glass jar full of shells")
	assert_gte(_count(kinds, PLANTS), 5, "lots of plants: %s" % [kinds])
	assert_gte(_count(kinds, BOOKS), 3, "books lying, leaning and standing: %s" % [kinds])
	var shelf := _shelf(plan)
	assert_gte(shelf.size(), 16, "a full shelf")
	var right := 0
	for piece in shelf:
		if (piece["at"] as Vector2).x > 944.0 * 0.5 and (String(piece["kind"]) in PLANTS or String(piece["kind"]) in BOOKS \
				or String(piece["kind"]) == "shelljar"):
			right += 1
	assert_gte(right, 7, "the right half is books, the shell jar and plants")


func test_pieces_overlap_and_lie_unevenly_with_a_tilt_or_two() -> void:
	var shelf := _shelf(_sideways())
	assert_gte(shelf.size(), 2)
	var overlaps := 0
	var gaps := []
	for i in shelf.size() - 1:
		var a: Vector2 = shelf[i].get("span", Vector2.ZERO)
		var b: Vector2 = shelf[i + 1].get("span", Vector2.ZERO)
		assert_gt(a.y, a.x, "%s says where it is drawn" % shelf[i]["kind"])
		if a.y > b.x + 1.0: overlaps += 1
		else: gaps.append(b.x - a.y)
	assert_gte(overlaps, 4, "pieces overlap their neighbors")
	gaps.sort()
	assert_true(gaps.size() >= 2 and float(gaps[gaps.size() - 1]) - float(gaps[0]) > 4.0, "not lined up evenly: %s" % [gaps])
	var tilted := 0
	for piece in shelf:
		if absf(float(piece.get("tilt", 0.0))) > 0.02: tilted += 1
	assert_gte(tilted, 2, "a slight tilt here and there")


func test_vines_hang_down_over_the_edge_past_the_pipe_some_long() -> void:
	for plan in [_sideways(), _upright(660.0)]:
		var shelf_y := _shelf_y(plan)
		var pipe_y := _pipe_y(plan)
		var k := float(plan["k"])
		assert_gt(shelf_y, 0.0, "a shelf")
		assert_gt(pipe_y, shelf_y, "the pipe under it")
		var strands := []
		for bit in plan["life"]:
			if String(bit["kind"]) == "strand": strands.append(bit)
		assert_gte(strands.size(), 4, "trailing strands")
		var past := 0
		var longest := 0.0
		for bit in strands:
			var at: Vector2 = bit["at"]
			var bottom := at.y + float(bit["length"])
			assert_lte(absf(at.y - shelf_y), 12.0 * k, "a strand starts on the shelf")
			assert_gt(bottom, shelf_y + 7.0 * k, "and hangs over its edge")
			if bottom > pipe_y + 6.0 * k: past += 1
			longest = maxf(longest, float(bit["length"]))
		assert_gte(past, 3, "down past the copper pipe")
		assert_gte(longest, 50.0 * k, "some long")


func test_the_strands_sway_from_where_they_hang() -> void:
	var strands := []
	for bit in _sideways()["life"]:
		if String(bit["kind"]) == "strand": strands.append(bit)
	assert_false(strands.is_empty())
	if strands.is_empty() or not (InkDrawing as Script).has_method("lab_strand_points"):
		fail_test("no strands to sway")
		return
	var moved := 0
	for bit in strands:
		var a: PackedVector2Array = (InkDrawing as Script).call("lab_strand_points", bit, InkDrawing.LabLife.STILL)
		var most := 0.0
		for later in [0.4, 0.9, 1.3, 2.2]:
			var b: PackedVector2Array = (InkDrawing as Script).call("lab_strand_points", bit, InkDrawing.LabLife.STILL + float(later))
			assert_eq(a[0], b[0], "it hangs from one place")
			assert_eq(a.size(), b.size())
			most = maxf(most, a[a.size() - 1].distance_to(b[b.size() - 1]))
		assert_lt(most, 12.0, "it sways a little")
		if most > 0.5: moved += 1
	assert_eq(moved, strands.size(), "every strand sways")


# ---------------------------------------------- behind the inkwells --

func test_things_stand_behind_the_wells_partly_hidden() -> void:
	for plan in [_sideways(), _upright(660.0)]:
		var boxes: Array = plan["boxes"]
		var kinds := _kinds(plan)
		var counter := kinds.find("counter")
		var still := kinds.find("still")
		var behind := 0
		var wells := {}
		for i in (plan["pieces"] as Array).size():
			var piece: Dictionary = plan["pieces"][i]
			if not bool(piece.get("behind", false)): continue
			behind += 1
			assert_true(i > counter and i < still, "%s stands on the counter, before the still and the gaps' things" % piece["kind"])
			var span: Vector2 = piece["span"]
			var hidden := false
			for j in boxes.size():
				var box: Rect2 = boxes[j]
				if span.y > box.position.x + 4.0 and span.x < box.end.x - 4.0:
					hidden = true
					wells[j] = true
					var foot := float((piece["at"] as Vector2).y)
					assert_gt(foot, box.position.y + box.size.y * 0.40, "%s's foot is behind the well's body" % piece["kind"])
					assert_lt(float(piece["top"]), box.position.y + box.size.y * 0.40, "%s peeks above the well's shoulder" % piece["kind"])
			assert_true(hidden, "%s stands behind a well" % piece["kind"])
		assert_gte(behind, 5, "the counter is cluttered behind the wells: %s" % [kinds])
		assert_gte(wells.size(), 4, "behind most of the wells")


func test_in_the_window_the_wells_stay_on_top_of_the_art() -> void:
	var window := await _open(Vector2i(1280, 800))
	var panel := _named(window, "Panel")
	var column := _named(window, "Wells").get_parent()
	for layer_name in ["LabCounter", "LabLife"]:
		var layer := _named(window, layer_name)
		assert_eq(layer.get_parent(), panel)
		assert_lt(layer.get_index(), column.get_index(), "%s under the wells" % layer_name)
	var plan := _plan(window)
	var behind := 0
	for piece in plan["pieces"]: behind += 1 if bool(piece.get("behind", false)) else 0
	assert_gte(behind, 5, "pieces behind the wells in the built window")
	window.close()


# ------------------------------------------------------------- the fit --

func test_every_size_has_its_plants_and_books_on_the_shelf() -> void:
	ArcaneInk.welcome_back(_alice)
	for size in SIZES:
		ArcaneInk.now_unix += 4 * ArcaneInk.DAY
		var window := await _open(size)
		assert_true(_named(window, "Gift").is_visible_in_tree(), "%s: the gift line shows" % size)
		var plan := _plan(window)
		var kinds := _kinds(plan)
		for kind in GONE: assert_false(kinds.has(kind), "%s: no %s" % [size, kind])
		if _shelf_y(plan) >= 0.0:
			assert_gte(_count(kinds, PLANTS), 5 if size.x > size.y else 4, "%s: plants on the shelf: %s" % [size, kinds])
			assert_gte(_count(kinds, BOOKS), 2, "%s: books: %s" % [size, kinds])
			assert_true(kinds.has("shelljar") or size.x < size.y, "%s: the shell jar" % size)
		var behind := 0
		for piece in plan["pieces"]: behind += 1 if bool(piece.get("behind", false)) else 0
		assert_gte(behind, 4, "%s: things behind the wells" % size)
		window.close()
		await _frames(1)


func test_a_short_upright_shelf_keeps_plants_and_books_first() -> void:
	var plan := _upright(470.0)
	var kinds := _kinds(plan)
	assert_gte(_shelf(plan).size(), 6, "something stands on a short shelf")
	assert_true(kinds.has("fern"), "the fern wins a place: %s" % [kinds])
	assert_true(kinds.has("ivy"), "the hanging ivy wins a place")
	assert_gte(_count(kinds, PLANTS), 3, "plants win places")
	assert_gte(_count(kinds, BOOKS), 1, "books win a place")
	for kind in ["dusty", "hourglass", "scrolls", "mortar", "vials", "candle"]:
		if kinds.has(kind):
			for plant in PLANTS: assert_true(kinds.has(plant), "%s is kept only once every plant is: %s" % [kind, kinds])
