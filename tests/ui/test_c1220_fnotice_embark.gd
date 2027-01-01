extends GutTest
## THE NOTICE DISTANCE AT THE EMBARK (campaign 2026-12-20, builder fnotice;
## the owner, 2026-12-20: *"when notice is on lets have additional setting
## for notice distance so the player can decide to use modern or shorter
## 1997 set distance"*): in the Campaign Settings' Creatures row, beside the
## Creatures list and only while it says Notice, "Notice distance" — Modern
## (the default) or 1997 — its tooltip saying in tiles what each means, the
## row's plain line saying the one chosen. It reaches the record, the next
## visit, the line under the button, its tooltip and the arrival; As 1997
## sets it to 1997 with Hunt (moot until Notice is chosen again); the keys
## reach it; and the window keeps its size, whole on the screen at
## 1280 × 800 with the skin and without the art.

var screen: EmbarkScreen


func before_each() -> void:
	AdventureSetup.forget()
	screen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame


func after_each() -> void:
	AdventureSetup.forget()
	GameSkin.clear_caches()


func _find(node_name: String, under: Node = null) -> Node:
	return (under if under != null else screen).find_child(node_name, true, false)


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func _names(option: OptionButton) -> Array[String]:
	var out: Array[String] = []
	for i in option.item_count:
		out.append(option.get_item_text(i))
	return out


func _key(port: Viewport, code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = pressed
		port.push_input(key, true)
	await _frames(2)


func _embark() -> Dictionary:
	watch_signals(screen)
	(_find("HeroName") as LineEdit).text = "Ysolde Starfall"
	screen.embark()
	return get_signal_parameters(screen, "embarked")[0]


# --------------------------------------------------------------- the row --

func test_the_row_shows_only_under_notice() -> void:
	screen.open_settings()
	await _frames()
	var distance := _find("NoticeDistance") as OptionButton
	var words := _find("NoticeDistanceWords") as Label
	assert_not_null(distance, "the choice")
	assert_not_null(words, "its name")
	assert_true((_find("CreaturesRow") as Control).is_ancestor_of(distance), "in the Creatures row")
	assert_eq(distance.get_parent(), _find("Creatures").get_parent(), "on the Creatures list's own line")
	assert_eq(words.text, "Notice distance", "the rows' own style: no colon")
	assert_eq(_names(distance), ["Modern", "1997"] as Array[String])
	assert_eq(distance.selected, 0, "Modern by default")
	assert_eq(screen.setup.creatures, AdventurePlayer.CREATURES_NOTICE, "control: Notice, the default")
	assert_true(distance.is_visible_in_tree(), "shown under Notice")
	assert_true(words.is_visible_in_tree())
	assert_eq(distance.focus_mode, Control.FOCUS_ALL, "a stop for the keys")
	screen.choose_creatures(AdventurePlayer.CREATURES_HUNT)
	assert_false(distance.is_visible_in_tree(), "hidden under Hunt")
	assert_false(words.is_visible_in_tree())
	assert_eq(distance.focus_mode, Control.FOCUS_NONE, "no stop under Hunt")
	screen.choose_creatures(AdventurePlayer.CREATURES_NOTICE)
	assert_true(distance.is_visible_in_tree(), "back under Notice")
	assert_eq(distance.focus_mode, Control.FOCUS_ALL)


func test_the_tip_says_each_in_tiles() -> void:
	var distance := _find("NoticeDistance") as OptionButton
	var modern := String(EmbarkScreen.NOTICE_DISTANCE_TIPS[AdventurePlayer.NOTICE_MODERN])
	var old := String(EmbarkScreen.NOTICE_DISTANCE_TIPS[AdventurePlayer.NOTICE_1997])
	for words in ["a tile and a half", "four and a half tiles", "the others"]:
		assert_string_contains(modern, words)
	for words in ["three quarters of a tile", "two and a quarter tiles", "the others"]:
		assert_string_contains(old, words)
	assert_eq(distance.get_item_tooltip(0), modern, "each item its own")
	assert_eq(distance.get_item_tooltip(1), old)
	assert_string_contains(distance.tooltip_text, modern, "the closed list tells both")
	assert_string_contains(distance.tooltip_text, old)
	assert_string_contains((_find("NoticeDistanceWords") as Label).tooltip_text, modern, "its name too")


func test_choosing_1997() -> void:
	var distance := _find("NoticeDistance") as OptionButton
	var line := _find("CreaturesLine") as Label
	assert_eq(line.text, String(EmbarkScreen.CREATURE_LINES[AdventurePlayer.CREATURES_NOTICE]), "Modern: the line as before")
	distance.select(1)
	distance.item_selected.emit(1)
	assert_eq(screen.setup.notice_distance, AdventurePlayer.NOTICE_1997)
	assert_eq(line.text, EmbarkScreen.NOTICE_1997_LINE, "the line says the shorter reach")
	assert_string_contains(line.text, "1997")
	assert_string_contains((_find("Creatures") as OptionButton).tooltip_text, "three quarters of a tile",
		"the Creatures tip no longer promises the modern ranges")
	screen.choose_notice_distance("far")
	assert_eq(screen.setup.notice_distance, AdventurePlayer.NOTICE_1997, "an odd one changes nothing")
	var summary := _find("CampaignSummary") as Label
	assert_eq(summary.text, "Steady sieges · %s · Reload allowed" % EmbarkScreen.NOTICE_1997_SHORT,
		"the line under the button")
	assert_string_contains(summary.tooltip_text, "Notice distance: 1997")
	var record := _embark()
	assert_eq(String(record["notice_distance"]), AdventurePlayer.NOTICE_1997, "the record carries it")
	assert_eq(AdventureSetup.restore([] as Array[String]).notice_distance, AdventurePlayer.NOTICE_1997, "the next visit")
	assert_string_contains(screen.summary(record), EmbarkScreen.NOTICE_1997_SUMMARY, "the arrival")
	assert_false(screen.summary(record).contains(String(EmbarkScreen.CREATURE_SUMMARY[AdventurePlayer.CREATURES_NOTICE])),
		"not the modern line as well")
	assert_eq(AdventurePlayer.begin(record, AdventureSetup.make_world(record)).notice_distance,
		AdventurePlayer.NOTICE_1997, "the adventure plays it")


func test_the_defaults_and_hunt_say_nothing_new() -> void:
	var summary := _find("CampaignSummary") as Label
	assert_eq(summary.text, "Steady sieges · Creatures notice · Reload allowed", "the defaults' line as before")
	assert_string_contains(summary.tooltip_text, "Notice distance: Modern")
	var plain := AdventureSetup.new()
	plain.player_name = "Ysolde Starfall"
	var said := screen.summary(plain.resolve({}))
	assert_string_contains(said, String(EmbarkScreen.CREATURE_SUMMARY[AdventurePlayer.CREATURES_NOTICE]))
	assert_false(said.contains(EmbarkScreen.NOTICE_1997_SUMMARY))
	# Under Hunt the distance is kept but moot: said as such, nowhere else.
	screen.choose_notice_distance(AdventurePlayer.NOTICE_1997)
	screen.choose_creatures(AdventurePlayer.CREATURES_HUNT)
	assert_eq(summary.text, "Steady sieges · Creatures hunt · Reload allowed")
	assert_string_contains(summary.tooltip_text, "Notice distance: 1997 (read only under Notice)")
	assert_eq((_find("CreaturesLine") as Label).text, String(EmbarkScreen.CREATURE_LINES[AdventurePlayer.CREATURES_HUNT]))
	var record := _embark()
	assert_eq(String(record["notice_distance"]), AdventurePlayer.NOTICE_1997, "kept in the record")
	assert_false(screen.summary(record).contains(EmbarkScreen.NOTICE_1997_SUMMARY), "the arrival: Hunt only")
	assert_string_contains(screen.summary(record), String(EmbarkScreen.CREATURE_SUMMARY[AdventurePlayer.CREATURES_HUNT]))


func test_as_1997_sets_it_to_1997_with_hunt() -> void:
	assert_eq(String(EmbarkScreen.AS_1997["notice_distance"]), AdventurePlayer.NOTICE_1997)
	assert_string_contains(EmbarkScreen.AS_1997_TIP, "1997 notice distance")
	screen.open_settings()
	await _frames()
	(_find("As1997") as Button).pressed.emit()
	assert_eq(screen.setup.creatures, AdventurePlayer.CREATURES_HUNT, "Hunt: the distance moot")
	assert_eq(screen.setup.notice_distance, AdventurePlayer.NOTICE_1997, "and 1997's, should Notice come back")
	assert_false((_find("NoticeDistance") as Control).is_visible_in_tree(), "hidden under Hunt")
	assert_eq((_find("CampaignSummary") as Label).text,
		"Sieges as 1997 · Creatures hunt · Reload allowed · Copies not counted · Negative life survivable · Borrowed decks unseen · Random quest spell",
		"the line as before")
	screen.choose_creatures(AdventurePlayer.CREATURES_NOTICE)
	var distance := _find("NoticeDistance") as OptionButton
	assert_true(distance.is_visible_in_tree())
	assert_eq(distance.selected, 1, "Notice again: 1997's reach")
	assert_eq((_find("CreaturesLine") as Label).text, EmbarkScreen.NOTICE_1997_LINE)


# ------------------------------------------------------------- the keys --

func test_the_keys_reach_it_under_notice_only() -> void:
	var port := SubViewport.new()
	port.size = Vector2i(1280, 800)
	port.gui_disable_input = false
	port.gui_embed_subwindows = true
	add_child_autofree(port)
	var shown: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	port.add_child(shown)
	await _frames()
	shown.open_settings()
	await _frames()
	(_find("Sieges", shown) as Control).grab_focus()
	await _frames()
	var walked: Array[String] = []
	for i in 4:
		walked.append(String(port.gui_get_focus_owner().name))
		await _key(port, KEY_DOWN)
	assert_eq(walked, ["Sieges", "Creatures", "NoticeDistance", "LifeStart"] as Array[String],
		"Down walks the Creatures list, then the distance beside it")
	(_find("Creatures", shown) as Control).grab_focus()
	await _key(port, KEY_RIGHT)
	assert_eq(String(port.gui_get_focus_owner().name), "NoticeDistance", "Right: the distance beside it")
	await _key(port, KEY_LEFT)
	assert_eq(String(port.gui_get_focus_owner().name), "Creatures", "Left: back")
	await _key(port, KEY_LEFT)
	assert_eq(String(port.gui_get_focus_owner().name), "Creatures", "and no further")
	(_find("NoticeDistance", shown) as Control).grab_focus()
	await _key(port, KEY_ENTER)
	assert_true((_find("NoticeDistance", shown) as OptionButton).get_popup().visible, "Enter opens its list")
	await _key(port, KEY_ESCAPE)
	shown.choose_creatures(AdventurePlayer.CREATURES_HUNT)
	(_find("Sieges", shown) as Control).grab_focus()
	await _frames()
	walked.clear()
	for i in 3:
		walked.append(String(port.gui_get_focus_owner().name))
		await _key(port, KEY_DOWN)
	assert_eq(walked, ["Sieges", "Creatures", "LifeStart"] as Array[String], "under Hunt it is passed over")
	(_find("Creatures", shown) as Control).grab_focus()
	await _key(port, KEY_RIGHT)
	assert_eq(String(port.gui_get_focus_owner().name), "Creatures", "Right: nowhere to go")


# -------------------------------------------------------------- the fit --

func test_the_window_keeps_its_size_and_stays_whole() -> void:
	await _whole(screen, Vector2(1280, 800), "1280 × 800 with the skin as it is")
	await _whole(screen, Vector2(1280, 960), "1280 × 960 with the skin as it is")
	GameSkin._texture_cache[EmbarkScreen.BACKGROUND_KEY] = null
	GameSkin._texture_cache["stat_buttons"] = null
	GameSkin._font_cache["font_title"] = null
	var bare: EmbarkScreen = load("res://game/adventure/embark_screen.tscn").instantiate()
	add_child_autofree(bare)
	await get_tree().process_frame
	await _whole(bare, Vector2(1280, 800), "1280 × 800 without the art")
	await _whole(bare, Vector2(1280, 960), "1280 × 960 without the art")


func _whole(on: EmbarkScreen, size: Vector2, how: String) -> void:
	on.size = size
	on.choose_creatures(AdventurePlayer.CREATURES_HUNT)
	await _frames()
	on.open_settings()
	await _frames()
	var window := _find("CampaignSettingsWindow", on) as Control
	var hunt_height := window.size.y
	var hunt_row := (_find("CreaturesRow", on) as Control).size.y
	on.close_settings()
	on.choose_creatures(AdventurePlayer.CREATURES_NOTICE)
	for distance in AdventurePlayer.NOTICE_DISTANCES:
		on.choose_notice_distance(distance)
		on.open_settings()
		await _frames()
		var what := "%s, %s" % [how, distance]
		assert_eq(window.size.y, hunt_height, "%s: the window no taller than under Hunt" % what)
		var row := _find("CreaturesRow", on) as Control
		assert_eq(row.size.y, hunt_row, "%s: the row no taller" % what)
		assert_eq(row.size.y, (_find("SiegesRow", on) as Control).size.y, "%s: as tall as its neighbor" % what)
		assert_true(Rect2(Vector2.ZERO, size).encloses(window.get_global_rect()), "%s: the window on the screen" % what)
		assert_null(_find("BodyScroll", window), "%s: the window does not scroll" % what)
		assert_true(window.get_global_rect().encloses(row.get_global_rect()), "%s: the row in the window" % what)
		var distance_list := _find("NoticeDistance", on) as OptionButton
		var creatures := _find("Creatures", on) as OptionButton
		var words := _find("NoticeDistanceWords", on) as Label
		assert_true(row.get_global_rect().encloses(distance_list.get_global_rect()), "%s: the choice in its row" % what)
		assert_lte(_width(words), words.size.x + 0.5, "%s: its name whole" % what)
		assert_lte(distance_list.get_combined_minimum_size().x, distance_list.size.x + 0.5, "%s: the choice whole" % what)
		assert_lte(creatures.get_combined_minimum_size().x, creatures.size.x + 0.5, "%s: the Creatures list whole" % what)
		assert_lte(_width_of(creatures, creatures.text), creatures.size.x - 24.0, "%s: Notice readable" % what)
		assert_lte(_width_of(distance_list, distance_list.text), distance_list.size.x - 24.0, "%s: the distance readable" % what)
		assert_gt(distance_list.global_position.x, words.get_global_rect().end.x - 0.5, "%s: after its name" % what)
		assert_gt(words.global_position.x, creatures.get_global_rect().end.x - 0.5, "%s: after the Creatures list" % what)
		var said := _find("CreaturesLine", on) as Label
		assert_lte(_width(said), said.size.x + 0.5, "%s: the row's line whole, on one line" % what)
		on.close_settings()
	on.choose_notice_distance(AdventurePlayer.NOTICE_MODERN)


## The width [param label]'s text takes in its own face.
func _width(label: Label) -> float:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x


## The width [param text] takes in [param control]'s face.
func _width_of(control: Control, text: String) -> float:
	return control.get_theme_font("font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		control.get_theme_font_size("font_size")).x
