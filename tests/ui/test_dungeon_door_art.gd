extends GutTest
## THE PICTURE AT A DUNGEON'S DOOR ([DungeonDoorArt]; the owner, 2026-12-05:
## "Can we make B and C randomly chosen and when players click enter the
## dungeon it goes to normal dungeon background as in A?"). The door's pane
## wears, at random, the cave's ground lit up or the stalagmites' corner of
## the cave with the open book; the board keeps the dark ground (the skin's
## own picture, untouched); without the pictures the door is as before. The
## pictures here are made up: flat colours, no 1997 art.

const GROUND := Color8(40, 30, 30)
const STALAGMITE := Color8(120, 60, 30)
const BOOK := Color8(200, 200, 200)
const CITY := Color8(10, 90, 10)

var _kept := {}


func before_each() -> void:
	DungeonDoorArt.clear_cache()
	for key in [DungeonDoorArt.GROUND_KEY, DungeonDoorArt.CAVE_KEY, "visit_city"]:
		_kept[key] = GameSkin._texture_cache.get(key, "absent")


func after_each() -> void:
	for key in _kept:
		if _kept[key] is String and _kept[key] == "absent":
			GameSkin._texture_cache.erase(key)
		else:
			GameSkin._texture_cache[key] = _kept[key]
	DungeonDoorArt.clear_cache()


## The ground flat [constant GROUND]; the cave [constant BOOK] with a black
## edge over its top 15 rows and the stalagmites' corner [constant
## STALAGMITE] — at [param scale] times 1997's pixels, drawn at 640 x 480.
func _pictures(scale := 1, with_cave := true) -> void:
	var ground := Image.create(640 * scale, 480 * scale, false, Image.FORMAT_RGB8)
	ground.fill(GROUND)
	GameSkin._texture_cache[DungeonDoorArt.GROUND_KEY] = GameSkin.texture_of(ground, Vector2i(640, 480))
	if not with_cave:
		GameSkin._texture_cache[DungeonDoorArt.CAVE_KEY] = null
		return
	var cave := Image.create(640 * scale, 480 * scale, false, Image.FORMAT_RGB8)
	cave.fill(BOOK)
	cave.fill_rect(Rect2i(Vector2i.ZERO, Vector2i(640, 15) * scale), Color.BLACK)
	cave.fill_rect(Rect2i(Vector2i(0, 15) * scale, Vector2i(300, 164) * scale), STALAGMITE)
	GameSkin._texture_cache[DungeonDoorArt.CAVE_KEY] = GameSkin.texture_of(cave, Vector2i(640, 480))


func _pane(picture: String) -> VisitPane:
	var pane := VisitPane.new()
	pane.place = {"kind": "dungeon", "slot": 5, "name": "The Crypt", "subtitle": "Dungeon",
		"picture": picture, "lines": ["The way down into the Crypt."],
		"actions": [["enter", "Enter the dungeon", true], ["leave", "Leave", true]]}
	add_child_autofree(pane)
	await get_tree().process_frame
	await get_tree().process_frame
	return pane


func _art(pane: VisitPane) -> Texture2D:
	return (pane.find_child("Art", true, false) as TextureRect).texture


func _same(a: Color, b: Color) -> bool:
	return a.r8 == b.r8 and a.g8 == b.g8 and a.b8 == b.b8


func test_lit_is_the_ground_brighter_and_the_skins_ground_stays_dark() -> void:
	_pictures()
	var lit := DungeonDoorArt.texture(DungeonDoorArt.LIT)
	assert_not_null(lit)
	assert_eq(lit.get_size(), Vector2(640, 480), "the ground's own size")
	var pixel := lit.get_image().get_pixel(320, 240)
	assert_gt(pixel.r8, GROUND.r8 * 2, "lit up: %s" % pixel)
	var ground := GameSkin.texture(DungeonDoorArt.GROUND_KEY)
	assert_true(_same(ground.get_image().get_pixel(320, 240), GROUND),
		"the board's ground is the skin's own, still dark")


func test_stalagmites_are_the_corner_clear_of_the_edge_and_the_book() -> void:
	_pictures()
	var corner := DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)
	assert_not_null(corner)
	assert_eq(corner.get_size(), Vector2(300, 164), "the door picture's shape, 512 x 280")
	var img := corner.get_image()
	for at in [Vector2i(0, 0), Vector2i(299, 0), Vector2i(0, 163), Vector2i(299, 163), Vector2i(150, 80)]:
		assert_true(_same(img.get_pixel(at.x, at.y), STALAGMITE), "stalagmite at %s" % at)


func test_hi_res_skin_cuts_at_its_own_pixels() -> void:
	_pictures(2)
	var corner := DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)
	assert_eq(corner.get_size(), Vector2(300, 164), "drawn at the 1997 size")
	assert_eq(corner.get_image().get_size(), Vector2i(600, 328), "twice the pixels")
	assert_eq(GameSkin.scale_of(corner), 2)
	assert_true(_same(corner.get_image().get_pixel(599, 0), STALAGMITE), "no black edge at 2x")
	var lit := DungeonDoorArt.texture(DungeonDoorArt.LIT)
	assert_eq(lit.get_size(), Vector2(640, 480))
	assert_eq(lit.get_image().get_size(), Vector2i(1280, 960))


func test_a_skin_without_the_cave_gives_the_lit_ground() -> void:
	_pictures(1, false)
	var look := DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)
	assert_not_null(look)
	assert_eq(look, DungeonDoorArt.texture(DungeonDoorArt.LIT), "the other look")


func test_without_the_ground_no_look() -> void:
	GameSkin._texture_cache[DungeonDoorArt.GROUND_KEY] = null
	GameSkin._texture_cache[DungeonDoorArt.CAVE_KEY] = null
	assert_null(DungeonDoorArt.texture(DungeonDoorArt.LIT))
	assert_null(DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES))


func test_each_look_is_made_once_per_skin() -> void:
	_pictures()
	var first := DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)
	assert_eq(DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES), first, "kept")
	_pictures()
	assert_ne(DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES), first, "a skin worn anew: made anew")


func test_both_looks_come_up() -> void:
	seed(20261205)
	var seen := {}
	for i in 40:
		seen[DungeonDoorArt.random_look()] = true
	assert_eq(seen.keys().size(), DungeonDoorArt.LOOKS, "both looks: %s" % [seen.keys()])


func test_a_dungeons_door_wears_a_look() -> void:
	_pictures()
	var pane: VisitPane = await _pane(DungeonDoorArt.GROUND_KEY)
	var shown := _art(pane)
	assert_not_null(shown)
	assert_ne(shown, GameSkin.texture(DungeonDoorArt.GROUND_KEY), "not the bare ground")
	assert_true(shown in [DungeonDoorArt.texture(DungeonDoorArt.LIT), DungeonDoorArt.texture(DungeonDoorArt.STALAGMITES)],
		"one of the two looks")


func test_other_places_keep_their_picture() -> void:
	_pictures()
	var city := Image.create(512, 280, false, Image.FORMAT_RGB8)
	city.fill(CITY)
	var own := ImageTexture.create_from_image(city)
	GameSkin._texture_cache["visit_city"] = own
	var pane: VisitPane = await _pane("visit_city")
	assert_eq(_art(pane), own)


func test_without_the_pictures_the_door_is_as_before() -> void:
	GameSkin._texture_cache[DungeonDoorArt.GROUND_KEY] = null
	GameSkin._texture_cache[DungeonDoorArt.CAVE_KEY] = null
	var pane: VisitPane = await _pane(DungeonDoorArt.GROUND_KEY)
	assert_null(_art(pane), "no picture, as before")
