extends GutTest
## THE WINDOW FILLS MOST OF THE SCREEN (2026-12-23). A player: "Cant play on
## my laptop text is to small for me to read." The window opened at 1280x800
## pixels on every screen; it grows to the screen now ([method
## GameDisplay.fitted]), in its own shape, and stays as it was where there is
## no room.

const OPENING := Vector2i(1280, 800)
## A window's frame: the picture's corner in it, and its whole size.
const CORNER := Vector2i(8, 37)
const FRAME := Vector2i(16, 45)


func _fitted(room: Rect2i, corner := CORNER, frame := FRAME) -> Rect2i:
	return GameDisplay.fitted(OPENING, room, corner, frame)


func test_the_project_opens_at_1280_by_800() -> void:
	assert_eq(GameDisplay.opening_size(), OPENING)


func test_it_grows_to_most_of_a_larger_screen() -> void:
	for screen in [Vector2i(1920, 1080), Vector2i(2560, 1600), Vector2i(2880, 1800), Vector2i(3440, 1440), Vector2i(3840, 2160)]:
		var room := Rect2i(Vector2i(0, 32), screen - Vector2i(0, 32))
		var place := _fitted(room)
		var whole := Rect2i(place.position - CORNER, place.size + FRAME)
		assert_gt(place.size.x, OPENING.x, "%s: larger" % screen)
		assert_almost_eq(float(place.size.x) / place.size.y, 1.6, 0.005, "%s: its own shape" % screen)
		assert_true(room.encloses(whole), "%s: whole on the screen, title bar and all: %s in %s" % [screen, whole, room])
		var used := maxf(float(whole.size.x) / room.size.x, float(whole.size.y) / room.size.y)
		assert_between(used, 0.93, 0.96, "%s: most of it" % screen)


func test_it_stands_in_the_middle_of_its_own_screen() -> void:
	# The second of two screens, a taskbar of 48 along its foot.
	var room := Rect2i(1920, 0, 2560, 1392)
	var place := _fitted(room)
	var whole := Rect2i(place.position - CORNER, place.size + FRAME)
	assert_almost_eq(whole.get_center().x, room.get_center().x, 2)
	assert_almost_eq(whole.get_center().y, room.get_center().y, 2)


func test_a_screen_without_room_keeps_the_window() -> void:
	for screen in [Vector2i(1366, 768), Vector2i(1280, 800), Vector2i(1280, 1024), Vector2i(1080, 1920), Vector2i(640, 480), Vector2i.ZERO]:
		assert_eq(_fitted(Rect2i(Vector2i.ZERO, screen)).size, OPENING, "%s: as it was" % screen)


func test_a_frame_not_told_yet_leaves_room_for_a_title_bar() -> void:
	var place := _fitted(Rect2i(0, 0, 1920, 1080), Vector2i.ZERO, Vector2i.ZERO)
	assert_gte(place.position.y, GameDisplay.TITLE_BAR)
	assert_lte(place.end.y, 1080)


func test_no_window_is_no_matter() -> void:
	GameDisplay.fit_window()
	pass_test("silent without a display")
