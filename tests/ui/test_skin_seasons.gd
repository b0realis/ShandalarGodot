extends GutTest
## The seasons' card backs ([constant GameSkin.SEASON_BACKS]): for the week
## up to Halloween and the two weeks over Christmas and the New Year every
## card back is one of the two pictures in `game/art/`; on any other day
## it is what it always was. The suite itself runs on a day in no season
## (`tests/support/pin_calendar.gd`); each test here sets its own day and
## puts that one back. Options → Card back → `Seasonal card backs`
## ([method GameSkin.seasons_on]) switches them off, and the player's own
## picture ([CardBack], `test_card_back.gd`) is worn over them.

var _pinned: Dictionary
var _seasons: Variant = null


func before_each() -> void:
	_pinned = GameSkin.season_date.duplicate()
	_seasons = Settings.get_value(GameSkin.KEY_SEASONS, null) \
		if Settings.has_value(GameSkin.KEY_SEASONS) else null
	Settings.clear_value(GameSkin.KEY_SEASONS)


func after_each() -> void:
	GameSkin.season_date = _pinned
	if _seasons == null:
		Settings.clear_value(GameSkin.KEY_SEASONS)
	else:
		Settings.set_value(GameSkin.KEY_SEASONS, _seasons)


func test_the_seasons_by_the_calendar() -> void:
	assert_eq(GameSkin.season_for(10, 24), "")
	assert_eq(GameSkin.season_for(10, 25), "halloween")
	assert_eq(GameSkin.season_for(10, 31), "halloween")
	assert_eq(GameSkin.season_for(11, 1), "")
	assert_eq(GameSkin.season_for(12, 20), "")
	assert_eq(GameSkin.season_for(12, 21), "christmas")
	assert_eq(GameSkin.season_for(12, 31), "christmas")
	assert_eq(GameSkin.season_for(1, 1), "christmas")
	assert_eq(GameSkin.season_for(1, 3), "christmas")
	assert_eq(GameSkin.season_for(1, 4), "")


func test_a_week_and_two_weeks_a_year() -> void:
	var days := {"halloween": 0, "christmas": 0, "": 0}
	var lengths := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	for month in 12:
		for day in lengths[month]:
			days[GameSkin.season_for(month + 1, day + 1)] += 1
	assert_eq(days.halloween, 7)
	assert_eq(days.christmas, 14)


func test_the_suite_runs_on_a_day_in_no_season() -> void:
	assert_false(_pinned.is_empty(), "the runner pinned the calendar")
	assert_eq(GameSkin.season(), "")


func test_in_season_every_back_is_the_seasons_own() -> void:
	GameSkin.season_date = {"month": 10, "day": 31}
	assert_eq(GameSkin.texture("card_back"), GameSkin.our_art("card_back_moon"))
	GameSkin.season_date = {"month": 12, "day": 25}
	var holly := GameSkin.our_art("card_back_holly")
	assert_eq(GameSkin.texture("card_back"), holly)
	var preview := CardPreview.new()
	add_child_autofree(preview)
	preview.show_back()
	var box := preview._back.get_theme_stylebox("panel") as StyleBoxTexture
	assert_not_null(box, "the big card's back is a picture, skin or no skin")
	if box != null:
		assert_eq(box.texture, holly)
	assert_null(GameSkin.texture("no_such_skin_asset"), "nothing else changes")
	assert_null(GameSkin.our_art("card_back"),
		"the year-round back is still the skin's business")


func test_out_of_season_the_back_is_what_it_was() -> void:
	GameSkin.season_date = {"month": 10, "day": 31}
	var seasonal := GameSkin.texture("card_back")
	GameSkin.season_date = {"month": 6, "day": 15}
	assert_ne(GameSkin.texture("card_back"), seasonal)


func test_the_two_backs_are_card_shaped() -> void:
	for key in GameSkin.SEASON_BACKS.values():
		var tex := GameSkin.our_art(String(key))
		assert_not_null(tex, key)
		if tex == null:
			continue
		assert_eq(Vector2i(tex.get_width(), tex.get_height()), Vector2i(342, 479), key)
		var aspect := float(tex.get_width()) / tex.get_height()
		var card := CardPreview.SIZE.x / CardPreview.SIZE.y
		assert_almost_eq(aspect, card, card * 0.02, "%s is a card's shape" % key)


func test_switched_off_the_back_is_the_year_round_one() -> void:
	GameSkin.season_date = {"month": 10, "day": 31}
	var moon := GameSkin.our_art("card_back_moon")
	assert_true(GameSkin.seasons_on(), "on by default")
	assert_eq(GameSkin.season_back(), moon)
	Settings.set_value(GameSkin.KEY_SEASONS, false)
	assert_null(GameSkin.season_back())
	assert_eq(GameSkin.texture("card_back"), GameSkin.skin_texture("card_back"))
	assert_ne(GameSkin.texture("card_back"), moon)
	Settings.set_value(GameSkin.KEY_SEASONS, "off")
	assert_false(GameSkin.seasons_on(), "a hand-typed off reads as meant")
	Settings.clear_value(GameSkin.KEY_SEASONS)
	assert_eq(GameSkin.texture("card_back"), moon)


# --- the Christmas sweater on the title (2026-12-11) ---

func _title() -> MainScreen:
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await get_tree().process_frame
	return title


func test_the_title_wears_the_sweater_in_the_christmas_weeks_only() -> void:
	GameSkin.season_date = {"month": 6, "day": 15}
	var plain := await _title()
	assert_null(plain.find_child("ChristmasGreeting", true, false), "no greeting on a day in no season")
	GameSkin.season_date = {"month": 10, "day": 31}
	var halloween := await _title()
	assert_null(halloween.find_child("ChristmasGreeting", true, false), "nor at Halloween")
	GameSkin.season_date = {"month": 12, "day": 24, "year": 2026}
	var title := await _title()
	var greeting: Control = title.find_child("ChristmasGreeting", true, false)
	assert_not_null(greeting, "Christmas Eve: the sweater band and the wish")
	var band: Control = greeting.get_node("Band")
	assert_almost_eq(band.position.y, 0.0, 0.5, "across the very top")
	assert_almost_eq(band.size.x, title.size.x, 0.5, "the whole width")
	assert_almost_eq(band.size.y, MainScreen.ChristmasGreeting.ROWS * MainScreen.ChristmasGreeting.STITCH.y, 0.5)
	var words: Label = greeting.get_node("Words")
	assert_true(words.position.y >= band.size.y, "the wish stands under the band")
	assert_eq(words.text, "Merry Christmas and %s 2027" % MainScreen.ChristmasGreeting.WISHES[int(MainScreen.ChristmasGreeting.drawn[1])])
	assert_eq(greeting.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(band.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(words.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the title's buttons are never covered")
	var column: Control = title.find_child("MenuColumn", true, false)
	assert_true(column.get_global_rect().position.y > words.get_global_rect().end.y, "clear of the menu")


func test_switched_off_the_title_has_no_sweater() -> void:
	GameSkin.season_date = {"month": 12, "day": 24, "year": 2026}
	Settings.set_value(GameSkin.KEY_SEASONS, false)
	var title := await _title()
	assert_null(title.find_child("ChristmasGreeting", true, false), "Seasonal card backs off: none")


func test_the_wish_names_the_new_year() -> void:
	assert_eq(MainScreen.ChristmasGreeting.new_year({"year": 2026, "month": 12, "day": 21}), 2027)
	assert_eq(MainScreen.ChristmasGreeting.new_year({"year": 2027, "month": 1, "day": 3}), 2027)
	assert_eq(MainScreen.ChristmasGreeting.words("Lucky", {"year": 2026, "month": 12, "day": 31}),
		"Merry Christmas and Lucky 2027")
	assert_eq(MainScreen.ChristmasGreeting.WISHES, ["Lucky", "Happy", "Healthy"])


func test_one_draw_a_start_of_the_three_bands() -> void:
	GameSkin.season_date = {"month": 12, "day": 26, "year": 2026}
	var was: Array = MainScreen.ChristmasGreeting.drawn.duplicate()
	MainScreen.ChristmasGreeting.drawn = []
	var first := MainScreen.ChristmasGreeting.make()
	var drawn: Array = MainScreen.ChristmasGreeting.drawn.duplicate()
	var again := MainScreen.ChristmasGreeting.make()
	assert_eq(MainScreen.ChristmasGreeting.drawn, drawn, "the same band and wish all through one start")
	assert_eq(again.pattern, first.pattern)
	assert_between(int(drawn[0]), 0, 2, "one of the three bands")
	assert_between(int(drawn[1]), 0, 2, "one of the three wishes")
	first.free()
	again.free()
	MainScreen.ChristmasGreeting.drawn = was


func test_each_band_is_knitted_after_the_photograph() -> void:
	var cg := MainScreen.ChristmasGreeting
	var greeting: MainScreen.ChristmasGreeting = cg.new()
	for index in cg.PATTERNS.size():
		greeting.build(index, "Happy")
		# The red zigzag edges, top and bottom, on the dark green ground.
		assert_eq(greeting.yarn(0, 0), cg.YARN["r"])
		assert_eq(greeting.yarn(0, 1), cg.YARN["g"])
		assert_eq(greeting.yarn(1, 1), cg.YARN["r"])
		assert_eq(greeting.yarn(cg.ROWS - 1, 0), cg.YARN["r"], "the bottom edge mirrors the top")
		assert_true(greeting.yarn(2, 0) == cg.YARN["y"] or greeting.yarn(2, 0) == cg.YARN["w"],
			"a point in the zigzag's valley")
		# The white-and-red double line: the floor under the downward
		# triangle's motif, the top over the upward one's.
		assert_eq(greeting.yarn(3 + cg.HALF, 0), cg.YARN["w"])
		assert_eq(greeting.yarn(3, cg.HALF), cg.YARN["w"])
		assert_eq(greeting.yarn(3 + cg._line(0), 1), cg.YARN["r"], "red one stitch beside the white")
		# Motifs in both triangles, never on the line.
		var down := 0
		var up := 0
		for row in range(3, 3 + 9):
			for col in range(-4, 5):
				if greeting.yarn(row, col) != cg.YARN["g"] and row - 3 != cg._line(col) \
						and row - 3 != cg._line(col - 1):
					down += 1
		for row in range(3 + 4, 3 + 13):
			for col in range(cg.HALF - 4, cg.HALF + 5):
				if greeting.yarn(row, col) != cg.YARN["g"] and row - 3 != cg._line(col) \
						and row - 3 != cg._line(col - 1):
					up += 1
		assert_gt(down, 20, "a snowflake in the downward triangle")
		assert_gt(up, 20, "a tree or a star in the upward one")
		for child in greeting.get_children():
			greeting.remove_child(child)
			child.free()
	greeting.free()


func test_the_wish_is_bold_and_red() -> void:
	GameSkin.season_date = {"month": 12, "day": 24, "year": 2026}
	var title := await _title()
	var words: Label = title.find_child("ChristmasGreeting", true, false).get_node("Words")
	assert_eq(words.get_theme_color("font_color"), MainScreen.ChristmasGreeting.WORDS_COLOR)
	var face := words.get_theme_font("font") as FontVariation
	assert_not_null(face, "the title face, made heavier")
	assert_gt(face.variation_embolden, 0.5)
	assert_eq(words.get_theme_constant("outline_size"), 0, "no outline or shadow behind the letters")
