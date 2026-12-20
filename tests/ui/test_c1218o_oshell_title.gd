extends GutTest
## THE TITLE HELD UPRIGHT (campaign 2026-12-18, oshell; the owner's layout
## "B, the thumb table" and scope "Title, Magic Battle, duel"; [UprightMode]).
## With the switch on and the window upright the title lays itself out for
## a thumb: the painting across the top with its lettering whole, the card
## pool and the globe under it, the eight entries in one column of large
## buttons at the foot. Every entry still works; a screen with no upright
## layout is drawn sideways from its first frame and Back finds the title
## upright again; turning the window re-seats the title both ways; and with
## the switch off, or a window held sideways, the title is exactly as it was.

const PHONES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560), Vector2i(1080, 1920)]
const TABLET := Vector2i(1200, 1920)
const SIDEWAYS := Vector2i(1280, 800)

## The title as it was built before the upright layout (measured on the
## campaign's base commit, with and without the 1997 skin alike). The card
## pool's corner has since taken the player's strip above the set badges
## (oprof, the same campaign): it grows up by the strip from the same
## foot, and the badges and the packs stay where they were.
const PINNED := {
	Vector2i(1280, 800): {"MenuColumn": Rect2(781, 444, 228, 330),
		"Manalink": Rect2(1198, 697, 72, 72), "PackBadges": Rect2(10, 710, 384, 82)},
	Vector2i(720, 1280): {"MenuColumn": Rect2(781, 1919, 228, 330),
		"Manalink": Rect2(1198, 2172, 72, 72), "PackBadges": Rect2(10, 2185, 384, 82)},
}
## The base's card pool corner (10, foot - 182, 384, 182) and set plaque.
const CORNER_FOOT := {Vector2i(1280, 800): 792.0, Vector2i(720, 1280): 2267.0}
const PLAQUE_AT := {Vector2i(1280, 800): Vector2(10, 665), Vector2i(720, 1280): Vector2(10, 2140)}
const ENTRIES := ["Magic Battle", "Gauntlet", "Shandalar", "Save / Load", "Deck Builder",
	"Options", "Help", "Exit"]

var _window_was: Vector2i
var _canvas_was: Vector2i
var _mode_was: Variant
var _profiles_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_mode_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	var shown := get_tree().current_scene
	if shown != null:
		shown.free()
		get_tree().current_scene = null
	if _mode_was == null:
		Settings.clear_value(UprightMode.KEY)
	else:
		Settings.set_value(UprightMode.KEY, _mode_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	MainScreen._left_by = -1
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	await get_tree().process_frame


func _window(size: Vector2i, on: bool) -> void:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if on else UprightMode.OFF)
	get_window().size = size
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await get_tree().process_frame


## The title built under the test, at [param size].
func _title(size: Vector2i, on := true) -> MainScreen:
	await _window(size, on)
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await get_tree().process_frame
	await get_tree().process_frame
	return title


## The title as the scene shown, as the game starts it.
func _shown_title() -> MainScreen:
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	await get_tree().process_frame
	await get_tree().process_frame
	return title


func _entry(title: Node, text: String) -> Button:
	for child in title.find_child("MenuColumn", true, false).get_children():
		if child is Button and child.text == text:
			return child
	return null


func _canvas() -> Rect2:
	return get_viewport().get_visible_rect()


## Pixels a millimetre on a 6-inch phone, or a 10-inch tablet.
static func _px_per_mm(size: Vector2i) -> float:
	var inches := 10.0 if size == TABLET else 6.0
	return Vector2(size).length() / (inches * 25.4)


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.grow(-0.5).intersects(b.grow(-0.5))


# ----------------------------------------------------- the layout itself --

func test_upright_title_fits_every_size() -> void:
	for size in PHONES + [TABLET]:
		var title := await _title(size)
		var label := "%dx%d" % [size.x, size.y]
		assert_true(title._upright, label + ": laid out upright")
		assert_eq(get_window().content_scale_size, UprightMode.canvas_for(size), label + ": the upright canvas")
		var canvas := _canvas()
		var scale := float(size.x) / canvas.size.x
		var column: Control = title.find_child("MenuColumn", true, false)
		var pool: Control = title.find_child("CatalogueCorner", true, false)
		var globe: Control = title.find_child("Manalink", true, false)
		var version: Control = title.find_child("Version", true, false)
		var pieces := {"column": column.get_global_rect(), "card pool": pool.get_global_rect(),
			"globe": globe.get_global_rect(), "version": version.get_global_rect()}
		for name in pieces:
			assert_true(canvas.encloses(pieces[name]), "%s: the %s is on the canvas %s" % [label, name, pieces[name]])
		var names: Array = pieces.keys()
		for i in names.size():
			for j in range(i + 1, names.size()):
				assert_false(_overlap(pieces[names[i]], pieces[names[j]]),
					"%s: the %s and the %s do not overlap" % [label, names[i], names[j]])
		# EIGHT ENTRIES, one column, large, under the thumb.
		var buttons: Array[Button] = []
		for child in column.get_children():
			if child is Button:
				buttons.append(child)
		assert_eq(buttons.size(), ENTRIES.size(), label)
		for i in buttons.size():
			var r := buttons[i].get_global_rect()
			assert_eq(buttons[i].text, ENTRIES[i], label + ": the entries in their order")
			assert_true(canvas.encloses(r), "%s: %s on the canvas" % [label, buttons[i].text])
			assert_gte(r.size.y * scale / _px_per_mm(size), 6.0,
				"%s: %s is at least 6 mm tall (%.0f px)" % [label, buttons[i].text, r.size.y * scale])
			assert_gte(r.size.x, 300.0, label + ": a wide target")
			if i > 0:
				assert_false(_overlap(r, buttons[i - 1].get_global_rect()), label + ": entries apart")
				assert_almost_eq(r.position.x, buttons[0].get_global_rect().position.x, 0.5, label + ": one column")
		var col := column.get_global_rect()
		assert_gt(col.get_center().y, canvas.size.y * 0.6, label + ": the column's middle in the lower part")
		assert_lt(canvas.end.y - col.end.y, 48.0, label + ": the column reaches the foot")
		assert_almost_eq(col.get_center().x, canvas.size.x * 0.5, 1.0, label + ": centred for either thumb")
		# THE PAINTING across the top, its lettering whole and clear.
		var painting: TextureRect = title._painting
		if painting != null:
			var picture := painting.get_global_rect()
			assert_almost_eq(picture.size.x, canvas.size.x, 1.0, label + ": the painting across the width")
			assert_almost_eq(picture.size.y, canvas.size.x * 0.75, 1.0, label + ": at its own shape")
			assert_eq(picture.position.y, 0.0, label + ": at the top")
			var lettering := Rect2(picture.position, Vector2(picture.size.x, picture.size.y * MainScreen.LOGO_BOTTOM))
			for name in pieces:
				assert_false(_overlap(lettering, pieces[name]),
					"%s: the %s keeps off MAGIC The Gathering" % [label, name])
		title.free()
		await get_tree().process_frame


func test_the_popups_fit_the_upright_canvas() -> void:
	var title := await _title(Vector2i(720, 1560))
	title._open_pack_notice(CardPacks.ID)
	await get_tree().process_frame
	await get_tree().process_frame
	var veil := UiChrome.open_popup(title)
	assert_not_null(veil, "the pack's notice opened")
	if veil == null:
		return
	var panel: Control = veil.find_children("*", "PanelContainer", false, false)[0]
	assert_true(_canvas().encloses(panel.get_global_rect()), "the notice is on the 480-wide canvas: %s" % panel.get_global_rect())
	for button in panel.find_children("*", "Button", true, false):
		assert_gte((button as Control).size.y, 48.0, "%s a finger tall" % (button as Button).text)
	# Turned sideways with the notice open: the notice as it was made.
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(title._upright)
	assert_eq(panel.custom_minimum_size.x, 620.0, "back to the width it was made at")


# ------------------------------------------------- every entry, and back --

func test_every_entry_opens_its_screen_and_back_finds_the_title_upright() -> void:
	assert_null(get_tree().current_scene, "the runner has no current scene to replace")
	await _window(PHONES[0], true)
	var doors := {
		"Magic Battle": "res://game/setup_screen.tscn",
		"Gauntlet": "res://game/duel/gauntlet_screen.tscn",
		"Shandalar": "res://game/adventure/embark_screen.tscn",
		"Save / Load": "res://game/adventure/load_adventure_screen.tscn",
		"Deck Builder": "res://game/deck_builder/deck_builder_screen.tscn",
		"Options": "res://game/options_screen.tscn",
		"Help": "res://game/help/help_screen.tscn",
	}
	for text in doors:
		var title := await _shown_title()
		assert_true(title._upright, "%s: the title upright" % text)
		_entry(title, text).pressed.emit()
		# The first frame of the screen opened.
		await get_tree().process_frame
		var opened := get_tree().current_scene
		assert_not_null(opened, text)
		if opened == null:
			continue
		assert_eq(opened.scene_file_path, doors[text], text)
		# A test run goes straight into the Gauntlet's first round, whose
		# duel claims the canvas, as a duel does wherever it is played
		# (the Gauntlet's own windows: test_c1218o_oshell_gauntlet.gd).
		var dueling: bool = text == "Gauntlet" and not opened.find_children("*", "DuelScreen", true, false).is_empty()
		if text == "Magic Battle" or dueling:
			assert_true(UprightMode.is_upright_canvas(get_window()),
				"Magic Battle is upright too" if text == "Magic Battle" else "the Gauntlet's round duel is upright")
		else:
			assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE,
				"%s is drawn sideways from its first frame" % text)
		await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
		if text != "Magic Battle" and not dueling:
			assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "%s stays sideways" % text)
		opened.free()
		get_tree().current_scene = null
		await get_tree().process_frame
	var exit_button := _entry(await _shown_title(), "Exit")
	assert_gt(exit_button.pressed.get_connections().size(), 0, "Exit still quits")


func test_title_options_title_round_trip() -> void:
	await _window(PHONES[1], true)
	var title := await _shown_title()
	assert_true(title._upright)
	_entry(title, "Options").pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var options := get_tree().current_scene
	assert_eq(options.scene_file_path, "res://game/options_screen.tscn")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "Options sideways")
	var back: Button = null
	for button in options.find_children("*", "Button", true, false):
		if (button as Button).text == "Back":
			back = button
	assert_not_null(back, "Options has its Back")
	back.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var again := get_tree().current_scene as MainScreen
	assert_not_null(again, "Back to the title")
	if again != null:
		assert_true(again._upright, "the title upright again")
		assert_eq(get_window().content_scale_size, UprightMode.canvas_for(PHONES[1]))
		assert_eq((get_viewport().gui_get_focus_owner() as Button).text, "Options",
			"the ring back on the entry left by")


func test_the_lobby_holds_the_title_sideways() -> void:
	var title := await _title(PHONES[0])
	assert_true(title._upright)
	title._open_manalink_notice()
	await get_tree().process_frame
	assert_false(title._upright, "the title sideways under the lobby")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "the lobby drawn sideways")
	get_window().size = PHONES[1]
	await get_tree().process_frame
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "turning under the lobby keeps it sideways")
	title._manalink_notice.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(title._upright, "the lobby closed: the title upright again")
	assert_eq(get_window().content_scale_size, UprightMode.canvas_for(PHONES[1]))


# ------------------------------------------- turning, and the switch off --

## Every control of [param root] by its path, with its place.
func _snapshot(root: Node) -> Dictionary:
	var out := {}
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree():
			out[String(root.get_path_to(control))] = control.get_global_rect()
	return out


func test_turning_the_title_both_ways_puts_everything_back() -> void:
	var title := await _title(SIDEWAYS)
	assert_false(title._upright, "a sideways window: the title as it was")
	var before := _snapshot(title)
	get_window().size = PHONES[0]
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(title._upright, "turned upright")
	assert_not_null(title.find_child("UprightFoot", true, false))
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(title._upright, "turned back")
	assert_null(title.find_child("UprightFoot", true, false), "the upright nodes gone")
	assert_null(title.find_child("UprightGround", true, false))
	var after := _snapshot(title)
	assert_eq(after.keys(), before.keys(), "the same nodes in the same order")
	for path in before:
		assert_eq(after.get(path), before[path], "%s back in its place" % path)


func test_switch_off_or_sideways_the_title_is_as_it_was() -> void:
	for case in [[SIDEWAYS, false], [SIDEWAYS, true], [PHONES[0], false]]:
		var size: Vector2i = case[0]
		var title := await _title(size, case[1])
		var label := "%dx%d switch %s" % [size.x, size.y, "on" if case[1] else "off"]
		assert_false(title._upright, label)
		assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, label + ": the landscape canvas")
		var pins: Dictionary = PINNED[size]
		for name in pins:
			assert_eq(title.find_child(name, true, false).get_global_rect(), pins[name], "%s: %s" % [label, name])
		# The corner: the base's, grown up by the player's strip above the
		# badges (when the title carries one), nothing else.
		var corner: Control = title.find_child("CatalogueCorner", true, false)
		var grown := 0.0
		var wide := 384.0
		for node in get_tree().get_nodes_in_group(MainScreen.PROFILE_STRIP_GROUP):
			var strip := node as Control
			if strip == null or not corner.is_ancestor_of(strip):
				continue
			grown += strip.get_combined_minimum_size().y + float(corner.get_theme_constant("separation"))
			wide = maxf(wide, strip.get_combined_minimum_size().x)
			var plaque_top: float = PLAQUE_AT[size].y
			assert_almost_eq(strip.get_global_rect().end.y + float(corner.get_theme_constant("separation")),
				plaque_top, 0.5, label + ": the strip just above the badges")
		var foot: float = CORNER_FOOT[size]
		assert_eq(corner.get_global_rect(), Rect2(10, foot - 182.0 - grown, wide, 182.0 + grown),
			label + ": the card pool's corner, the base's and the strip")
		assert_eq(title.find_child("OriginalSetPlaque", true, false).get_global_rect().position,
			PLAQUE_AT[size], label + ": the set badges where they were")
		for name in ["UprightFoot", "UprightGround", "UprightFade"]:
			assert_null(title.find_child(name, true, false), label + ": nothing made for upright")
		title.free()
		await get_tree().process_frame


# ------------------------------------ a player's strip on the title --

## A stand-in for a player's strip, as another part of the title builds it.
func _strip(wide: float) -> Control:
	var strip := Button.new()
	strip.text = "Player"
	strip.custom_minimum_size = Vector2(wide, 36)
	strip.add_to_group(MainScreen.PROFILE_STRIP_GROUP)
	return strip


func _check_strip(title: MainScreen, strip: Control, label: String) -> void:
	var canvas := _canvas()
	var r := strip.get_global_rect()
	var plaque: Control = title.find_child("OriginalSetPlaque", true, false)
	assert_true(canvas.encloses(r), label + ": the strip on the canvas %s" % r)
	assert_lte(r.end.y, plaque.get_global_rect().position.y + 0.5, label + ": above the set badges")
	assert_lt(plaque.get_global_rect().position.y - r.end.y, 16.0, label + ": just above them")
	for name in ["Manalink", "MenuColumn", "Version"]:
		assert_false(_overlap(r, title.find_child(name, true, false).get_global_rect()),
			"%s: the strip clear of %s" % [label, name])
	var wordmark: Control = title.find_child("CatalogueCorner", true, false).get_child(0)
	assert_false(_overlap(r, wordmark.get_global_rect()), label + ": clear of the wordmark")
	if title._painting != null:
		var picture := title._painting.get_global_rect()
		var lettering := Rect2(picture.position, Vector2(picture.size.x, picture.size.y * MainScreen.LOGO_BOTTOM))
		assert_false(_overlap(lettering, r), label + ": clear of the lettering")


func test_a_player_strip_stands_just_above_the_badges() -> void:
	for size in [PHONES[0], PHONES[1], TABLET]:
		var title := await _title(size)
		var corner: Control = title.find_child("CatalogueCorner", true, false)
		var pool_row: Control = corner.find_child("CardPool", false, false)
		# Built in the card pool's corner, above the badges.
		var inside := _strip(300)
		corner.add_child(inside)
		corner.move_child(inside, pool_row.get_index())
		await get_tree().process_frame
		await get_tree().process_frame
		_check_strip(title, inside, "%dx%d in the corner" % [size.x, size.y])
		inside.free()
		await get_tree().process_frame
		# Built on its own, anywhere on the title, and wide.
		var alone := _strip(440)
		alone.set_anchors_preset(Control.PRESET_TOP_LEFT)
		alone.position = Vector2(40, 40)
		title.add_child(alone)
		await get_tree().process_frame
		await get_tree().process_frame
		_check_strip(title, alone, "%dx%d on its own" % [size.x, size.y])
		for child in title.find_child("MenuColumn", true, false).get_children():
			assert_true(_canvas().encloses((child as Control).get_global_rect()), "the entries still on the canvas")
		# Sideways: back where it was built.
		get_window().size = SIDEWAYS
		await get_tree().process_frame
		await get_tree().process_frame
		assert_eq(alone.get_parent(), title, "back on the title")
		assert_eq(alone.get_global_rect(), Rect2(40, 40, 440, 36), "back in its place")
		title.free()
		await get_tree().process_frame
