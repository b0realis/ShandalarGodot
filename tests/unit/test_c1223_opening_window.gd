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


# ---- the size a player gives it ----

const WINDOWED := DisplayServer.WINDOW_MODE_WINDOWED
const MAXIMIZED := DisplayServer.WINDOW_MODE_MAXIMIZED


func test_the_players_own_size_comes_back_in_the_middle() -> void:
	var room := Rect2i(0, 32, 2560, 1408)
	for chosen in [Vector2i(1000, 640), Vector2i(1280, 800), Vector2i(1700, 900)]:
		var place := GameDisplay.fitted(OPENING, room, CORNER, FRAME, chosen)
		assert_eq(place.size, chosen)
		var whole := Rect2i(place.position - CORNER, place.size + FRAME)
		assert_almost_eq(whole.get_center().x, room.get_center().x, 2)
		assert_almost_eq(whole.get_center().y, room.get_center().y, 2)


func test_a_size_from_a_larger_screen_is_cut_to_this_one() -> void:
	var room := Rect2i(0, 0, 1366, 728)
	var place := GameDisplay.fitted(OPENING, room, CORNER, FRAME, Vector2i(3000, 1800))
	assert_eq(place.size, room.size - FRAME)
	assert_true(room.encloses(Rect2i(place.position - CORNER, place.size + FRAME)))


func test_only_what_the_player_changed_is_kept() -> void:
	var own := Vector2i(2000, 1250)
	assert_eq(GameDisplay.to_keep(WINDOWED, own, own, false), {}, "the game's own size is not written")
	assert_eq(GameDisplay.to_keep(WINDOWED, Vector2i(1500, 900), own, false),
		{GameDisplay.MAXIMIZED_KEY: false, GameDisplay.SIZE_KEY: [1500, 900]})
	assert_eq(GameDisplay.to_keep(MAXIMIZED, Vector2i(2560, 1400), own, false), {GameDisplay.MAXIMIZED_KEY: true},
		"maximized: the size under it stays as it was")
	assert_eq(GameDisplay.to_keep(MAXIMIZED, Vector2i(2560, 1400), own, true), {}, "it opened maximized")
	assert_eq(GameDisplay.to_keep(WINDOWED, own, own, true), {GameDisplay.MAXIMIZED_KEY: false}, "no longer maximized")
	assert_eq(GameDisplay.to_keep(WINDOWED, OPENING, own, true), {GameDisplay.MAXIMIZED_KEY: false},
		"the opening size a desktop falls back to is no choice")
	assert_eq(GameDisplay.to_keep(WINDOWED, OPENING, own, false),
		{GameDisplay.MAXIMIZED_KEY: false, GameDisplay.SIZE_KEY: [1280, 800]}, "chosen, it is")
	for mode in [DisplayServer.WINDOW_MODE_MINIMIZED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]:
		assert_eq(GameDisplay.to_keep(mode, Vector2i(10, 10), own, false), {}, "mode %d is no size" % mode)


func test_a_damaged_size_is_none() -> void:
	assert_eq(GameDisplay.size_from([1500, 900]), Vector2i(1500, 900))
	assert_eq(GameDisplay.size_from([1500.0, 900.0]), Vector2i(1500, 900))
	for bad: Variant in [null, "1500x900", 7, [], [1500], [1500, "900"], [1500, NAN], [INF, 900], [0, 0], [-1500, 900], [20, 900], [1, 2, 3], {}]:
		assert_eq(GameDisplay.size_from(bad), Vector2i.ZERO, str(bad))


func test_no_window_is_no_matter() -> void:
	GameDisplay.fit_window()
	GameDisplay.remember_window()
	assert_false(Settings.has_value(GameDisplay.SIZE_KEY))
	pass_test("silent without a display")
