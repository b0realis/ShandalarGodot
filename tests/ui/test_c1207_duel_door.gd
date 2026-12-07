extends GutTest
## THE DUNGEON DOOR'S LOOKS MADE BEFORE THE FIRST DOOR OPENS (bug campaign
## 2026-12-07, duel F4). The first door of a session lit its cave's ground
## on the thread that draws as its pane was built — about 12 ms with the 2x
## skin. The world's pane warm-up ([PaneWarmer]) now makes both looks on a
## worker from the skin's files and keeps them where [DungeonDoorArt] looks
## first, pixel for pixel what the door made itself. The pictures here are
## made up: flat colors written to a scratch folder, no 1997 art.

const FOLDER := "user://c1207_duel_door"
const GROUND := Color8(40, 30, 30)
const STALAGMITE := Color8(120, 60, 30)
const BOOK := Color8(200, 200, 200)

var _kept := {}


func before_each() -> void:
	DungeonDoorArt.clear_cache()
	for key in [DungeonDoorArt.GROUND_KEY, DungeonDoorArt.CAVE_KEY]:
		_kept[key] = GameSkin._texture_cache.get(key, "absent")
	DirAccess.make_dir_recursive_absolute(FOLDER)


func after_each() -> void:
	SkinWarmer.forced = -1
	PaneWarmer.finish_all()
	for key in _kept:
		if _kept[key] is String and _kept[key] == "absent":
			GameSkin._texture_cache.erase(key)
		else:
			GameSkin._texture_cache[key] = _kept[key]
	DungeonDoorArt.clear_cache()


func after_all() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(FOLDER)


## The cave's two pictures at [param scale] times 1997's pixels: written as
## files (what the warm-up decodes) and worn by the skin as textures of the
## same pixels (what the door reads back). Returns the warm-up's entries.
func _pictures(scale: int) -> Array[Dictionary]:
	var ground := Image.create(640 * scale, 480 * scale, false, Image.FORMAT_RGB8)
	ground.fill(GROUND)
	ground.fill_rect(Rect2i(Vector2i(100, 100) * scale, Vector2i(50, 30) * scale), Color8(90, 20, 60))
	var cave := Image.create(640 * scale, 480 * scale, false, Image.FORMAT_RGB8)
	cave.fill(BOOK)
	cave.fill_rect(Rect2i(Vector2i.ZERO, Vector2i(640, 15) * scale), Color.BLACK)
	cave.fill_rect(Rect2i(Vector2i(0, 15) * scale, Vector2i(300, 164) * scale), STALAGMITE)
	var entries: Array[Dictionary] = []
	for one in [[DungeonDoorArt.GROUND_KEY, ground], [DungeonDoorArt.CAVE_KEY, cave]]:
		var key := String(one[0])
		var img: Image = one[1]
		var path := "%s/%s_%d.png" % [FOLDER, key, scale]
		assert_eq(img.save_png(path), OK, "control: %s written" % path)
		GameSkin._texture_cache[key] = GameSkin.texture_of(img, Vector2i(640, 480))
		entries.append({"kind": "door", "key": key, "job": {"key": key, "path": path, "own": ""}, "keep": false})
	return entries


func _same(a: Image, b: Image) -> bool:
	if a == null or b == null or a.get_size() != b.get_size():
		return false
	var x := a.duplicate() as Image
	var y := b.duplicate() as Image
	x.convert(Image.FORMAT_RGBA8)
	y.convert(Image.FORMAT_RGBA8)
	return x.get_data() == y.get_data()


func _check_warmed_is_what_the_door_makes(scale: int) -> void:
	var entries := _pictures(scale)
	for entry in entries:
		PaneWarmer.make(entry)   # the worker's part
	for entry in entries:
		PaneWarmer.keep(entry)   # the main thread's
	var ground := GameSkin.texture(DungeonDoorArt.GROUND_KEY)
	var cave := GameSkin.texture(DungeonDoorArt.CAVE_KEY)
	assert_true(DungeonDoorArt.kept(DungeonDoorArt.LIT, ground), "%dx: the lit ground made before the door" % scale)
	assert_true(DungeonDoorArt.kept(DungeonDoorArt.STALAGMITES, cave), "%dx: the stalagmites too" % scale)
	var warmed := [DungeonDoorArt.texture(DungeonDoorArt.LIT), DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)]
	DungeonDoorArt.clear_cache()
	var made := [DungeonDoorArt.texture(DungeonDoorArt.LIT), DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)]
	for i in 2:
		assert_not_null(warmed[i])
		assert_not_null(made[i])
		if warmed[i] == null or made[i] == null:
			continue
		assert_ne(warmed[i], made[i], "control: the door made its own this time")
		assert_eq(warmed[i].get_size(), made[i].get_size(), "%dx look %d: drawn at the same size" % [scale, i])
		assert_eq(GameSkin.scale_of(warmed[i]), GameSkin.scale_of(made[i]), "%dx look %d: the same scale" % [scale, i])
		assert_true(_same(warmed[i].get_image(), made[i].get_image()), "%dx look %d: the same pixels" % [scale, i])


func test_the_warm_up_makes_what_the_door_made_at_1x() -> void:
	_check_warmed_is_what_the_door_makes(1)


func test_the_warm_up_makes_what_the_door_made_at_2x() -> void:
	_check_warmed_is_what_the_door_makes(2)
	var lit := DungeonDoorArt.texture(DungeonDoorArt.LIT)
	assert_eq(GameSkin.scale_of(lit), 2, "control: a hi-res look")
	assert_eq(lit.get_image().get_size(), Vector2i(1280, 960))


func test_the_skins_ground_stays_dark() -> void:
	var entries := _pictures(1)
	for entry in entries:
		PaneWarmer.make(entry)
		PaneWarmer.keep(entry)
	var ground := GameSkin.texture(DungeonDoorArt.GROUND_KEY).get_image().get_pixel(320, 240)
	assert_eq([ground.r8, ground.g8, ground.b8], [GROUND.r8, GROUND.g8, GROUND.b8],
		"the board's ground is the skin's own, untouched by the lighting")
	var lit := DungeonDoorArt.texture(DungeonDoorArt.LIT).get_image().get_pixel(320, 240)
	assert_gt(lit.r8, GROUND.r8 * 2, "the door's look is lit: %s" % lit)


func test_a_picture_that_changed_meanwhile_is_not_kept() -> void:
	var entries := _pictures(1)
	for entry in entries:
		PaneWarmer.make(entry)
	# A skin worn at 2x arrives before the warm-up keeps its work.
	_pictures(2)
	for entry in entries:
		PaneWarmer.keep(entry)
	assert_false(DungeonDoorArt.kept(DungeonDoorArt.LIT, GameSkin.texture(DungeonDoorArt.GROUND_KEY)),
		"made for the old picture: dropped, the door makes its own")
	assert_eq(GameSkin.scale_of(DungeonDoorArt.texture(DungeonDoorArt.LIT)), 2, "of the picture worn now")


func test_a_cave_too_small_gives_no_corner_and_no_error() -> void:
	var small := Image.create(200, 100, false, Image.FORMAT_RGB8)
	assert_null(DungeonDoorArt.image_of(DungeonDoorArt.STALAGMITES, small, 1, Vector2i(200, 100)))
	assert_null(DungeonDoorArt.image_of(DungeonDoorArt.LIT, null, 1, Vector2i.ZERO))
	DungeonDoorArt.keep(DungeonDoorArt.STALAGMITES, ImageTexture.create_from_image(small), null)
	assert_true(DungeonDoorArt._made.is_empty(), "nothing kept of nothing")


## The warm-up asks for the door's looks only with the cave's ground in the
## skin, and no longer once they are made — with the 1997 skin when it is
## here, with none on a machine without it (CI).
func test_the_warm_up_asks_for_the_looks_once_when_the_skin_has_them() -> void:
	var has_ground := not GameSkin.picture_job(DungeonDoorArt.GROUND_KEY, true).is_empty()
	var entries := PaneWarmer._door_entries()
	if not has_ground:
		assert_eq(entries.size(), 0, "no cave's ground: no door picture to make")
		SkinWarmer.forced = 1
		assert_null(PaneWarmer.warm(self, [] as Array[String], [] as Array[Array], [] as Array[Array]),
			"and nothing else to warm here")
		return
	var keys := []
	for entry in entries:
		keys.append(String(entry["key"]))
		assert_eq(String(entry["kind"]), "door")
	assert_true(DungeonDoorArt.GROUND_KEY in keys, "the ground's look: %s" % [keys])
	SkinWarmer.forced = 1
	var warmer := PaneWarmer.warm(self, [] as Array[String], [] as Array[Array], [] as Array[Array])
	assert_not_null(warmer, "a warm-up for the door alone")
	if warmer == null:
		return
	warmer.finish_now()
	assert_true(DungeonDoorArt.kept(DungeonDoorArt.LIT, GameSkin.texture(DungeonDoorArt.GROUND_KEY)),
		"the skin's lit ground made on the worker")
	assert_eq(PaneWarmer._door_entries().size(), 0, "made once: not asked for again")
	await get_tree().process_frame   # the warmer freed with the frame
