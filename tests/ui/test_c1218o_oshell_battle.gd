extends GutTest
## MAGIC BATTLE HELD UPRIGHT (campaign 2026-12-18, oshell; the owner's
## layout "B, the thumb table"; [UprightMode]). With the switch on and the
## window upright the setup screen fills the canvas in one column: the seats
## one above the other, every list, field and box a finger tall, nothing
## wider than the canvas, `Back` and `Go!` large at the foot. Every control
## is reachable, the lists open on the canvas with finger-tall rows, the
## explanations fit, `Go!` starts the duel, Test hands opens sideways, and
## turning the window re-seats the screen both ways; with the switch off,
## or a window held sideways, the screen is exactly as it was.

const PHONES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560), Vector2i(1080, 1920)]
const TABLET := Vector2i(1200, 1920)
const SIDEWAYS := Vector2i(1280, 800)

## The screen as it was built before the upright layout (measured on the
## campaign's base commit): x and width with and without the 1997 skin
## alike, and at 1280x800 the panel and the action row's height too.
## The panel 88 px narrower since 2026-12-21 (fdice): the duelist's caption
## no longer widens its face column ("<random from 1997 originals>" made it
## 172 wide; the face's own 128 now), so the screen opens as wide as a dice
## roll leaves it — the second seat's deck 44 px further left.
const PINNED := {
	Vector2i(1280, 800): {"panel": Rect2(155, 12, 970, 776), "Back": Rect2(450, 730, 180, 42),
		"Go!": Rect2(650, 730, 180, 42)},
	Vector2i(720, 1280): {"panel_x": Vector2(159, 962), "Back_x": Vector2(450, 180), "Go!_x": Vector2(650, 180)},
}
const MODE_X := {Vector2i(1280, 800): [403, 561, 719], Vector2i(720, 1280): [407, 565, 723]}
const DECK_X := {Vector2i(1280, 800): [319, 791], Vector2i(720, 1280): [323, 795]}

var _window_was: Vector2i
var _canvas_was: Vector2i
var _mode_was: Variant
var _remembered: Dictionary = {}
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
	_remembered = {}
	for key in SetupScreen.REMEMBERED_KEYS:
		var full := SetupScreen.REMEMBER_PREFIX + key
		if Settings.has_value(full):
			_remembered[full] = Settings.get_value(full, null)
	SetupScreen.forget_choices()


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	var shown := get_tree().current_scene
	if shown != null:
		shown.free()
		get_tree().current_scene = null
	SetupScreen.forget_choices()
	for key in _remembered:
		Settings.set_value(key, _remembered[key])
	if _mode_was == null:
		Settings.clear_value(UprightMode.KEY)
	else:
		Settings.set_value(UprightMode.KEY, _mode_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	await get_tree().process_frame


func _window(size: Vector2i, on: bool) -> void:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if on else UprightMode.OFF)
	get_window().size = size
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await get_tree().process_frame


func _battle(size: Vector2i, on := true) -> SetupScreen:
	await _window(size, on)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _canvas() -> Rect2:
	return get_viewport().get_visible_rect()


static func _px_per_mm(size: Vector2i) -> float:
	var inches := 10.0 if size == TABLET else 6.0
	return Vector2(size).length() / (inches * 25.4)


func _overlap(a: Rect2, b: Rect2) -> bool:
	return a.grow(-0.5).intersects(b.grow(-0.5))


## Every control a finger works on, shown now.
func _touchables(screen: SetupScreen) -> Array[Control]:
	var out: Array[Control] = []
	for node in screen._panel.find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		if control is BaseButton or control is LineEdit or control is SpinBox or control is Slider:
			# A SpinBox's own LineEdit is the SpinBox's.
			if control is LineEdit and control.get_parent() is SpinBox:
				continue
			out.append(control)
	return out


func _scroll(screen: SetupScreen) -> ScrollContainer:
	return screen._panel_content.get_parent() as ScrollContainer


# ----------------------------------------------------- the layout itself --

func test_magic_battle_upright_fits_every_size() -> void:
	for size in PHONES + [TABLET]:
		var screen := await _battle(size)
		var label := "%dx%d" % [size.x, size.y]
		assert_true(screen._upright, label + ": laid out upright")
		var canvas := _canvas()
		var scale := float(size.x) / canvas.size.x
		for mode in [SetupScreen.BattleMode.VS_AI, SetupScreen.BattleMode.HOTSEAT, SetupScreen.BattleMode.DEMO]:
			screen._apply_mode(mode)
			await get_tree().process_frame
			await get_tree().process_frame
			var here := "%s mode %d" % [label, mode]
			assert_true(canvas.encloses(screen._panel.get_global_rect()), here + ": the panel on the canvas")
			var scroll := _scroll(screen)
			assert_false(scroll.get_h_scroll_bar().visible, here + ": nothing scrolls sideways")
			assert_lte(screen._panel_content.get_combined_minimum_size().x, scroll.size.x + 0.5,
				here + ": the settings no wider than the panel")
			# `Back` and `Go!` at the foot, large.
			for button in screen._action_row.get_children():
				var r := (button as Control).get_global_rect()
				assert_true(canvas.encloses(r), "%s: %s on the canvas" % [here, button.text])
				assert_gt(r.position.y, canvas.size.y * 0.85, "%s: %s at the foot" % [here, button.text])
				assert_gte(r.size.y * scale / _px_per_mm(size), 6.0, "%s: %s at least 6 mm tall" % [here, button.text])
				assert_gte(r.size.x, 150.0, "%s: %s wide" % [here, button.text])
			# Every control a finger tall, none over another.
			var touch := _touchables(screen)
			assert_gt(touch.size(), 20, here)
			for i in touch.size():
				var r := touch[i].get_global_rect()
				assert_gte(r.size.y, SetupScreen.UPRIGHT_BOX - 0.5, "%s: %s is a finger tall (%s)" % [here, touch[i].name, r.size])
				assert_gte(r.size.y * scale / _px_per_mm(size), 4.5, "%s: %s at least 4.5 mm" % [here, touch[i].name])
				for j in range(i + 1, touch.size()):
					if touch[j].is_ancestor_of(touch[i]) or touch[i].is_ancestor_of(touch[j]):
						continue
					# The settings scroll under the pinned `Back` / `Go!`.
					if screen._action_row.is_ancestor_of(touch[i]) != screen._action_row.is_ancestor_of(touch[j]):
						continue
					assert_false(_overlap(r, touch[j].get_global_rect()),
						"%s: %s and %s apart" % [here, touch[i].name, touch[j].name])
		screen.free()
		await get_tree().process_frame


func test_every_control_can_be_scrolled_to() -> void:
	var screen := await _battle(PHONES[1])
	screen._apply_mode(SetupScreen.BattleMode.HOTSEAT)
	await get_tree().process_frame
	var scroll := _scroll(screen)
	var window := scroll.get_global_rect()
	for control in _touchables(screen):
		if screen._action_row.is_ancestor_of(control):
			assert_true(window.end.y <= control.get_global_rect().position.y + 0.5, "%s pinned under the scroller" % control.name)
			continue
		scroll.ensure_control_visible(control)
		await get_tree().process_frame
		var r := control.get_global_rect()
		assert_true(window.grow(0.5).encloses(r), "%s scrolled into view: %s in %s" % [control.name, r, window])


func test_the_lists_open_on_the_canvas_with_finger_rows() -> void:
	var screen := await _battle(PHONES[1])
	var canvas := _canvas()
	for option in [screen._deck_options[0], screen._deck_options[1], screen._format_option,
			screen._territory_colors[0]]:
		var popup := (option as OptionButton).get_popup()
		assert_gte(popup.get_theme_font_size("font_size"), SetupScreen.UPRIGHT_LIST_FONT)
		assert_gte(popup.get_theme_constant("v_separation"), SetupScreen.UPRIGHT_LIST_GAP)
		(option as OptionButton).show_popup()
		await get_tree().process_frame
		await get_tree().process_frame
		var r := Rect2(popup.position, popup.size)
		assert_true(canvas.grow(0.5).encloses(r), "%s's list on the canvas: %s" % [option.name, r])
		popup.hide()
		await get_tree().process_frame


func test_the_explanations_fit_upright() -> void:
	var screen := await _battle(PHONES[1])
	screen._explain_formats()
	await get_tree().process_frame
	await get_tree().process_frame
	var veil: Control = screen._open_popup
	assert_not_null(veil)
	var panel: Control = veil.find_children("*", "PanelContainer", false, false)[0]
	assert_true(_canvas().encloses(panel.get_global_rect()), "Deck format on the canvas: %s" % panel.get_global_rect())
	for button in panel.find_children("*", "Button", true, false):
		assert_gte((button as Control).size.y, SetupScreen.UPRIGHT_POPUP_BUTTON - 0.5, "OK a finger tall")
	# Turned sideways with it open: as it was made.
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(screen._upright)
	assert_eq(panel.custom_minimum_size.x, 560.0, "the width it was made at")


# ------------------------------------------- into a duel, and sideways --

func test_title_to_magic_battle_to_a_duel_upright() -> void:
	assert_null(get_tree().current_scene, "the runner has no current scene to replace")
	await _window(PHONES[0], true)
	var title: MainScreen = load("res://game/main.tscn").instantiate()
	get_tree().root.add_child(title)
	get_tree().current_scene = title
	await get_tree().process_frame
	for child in title.find_child("MenuColumn", true, false).get_children():
		if child is Button and child.text == "Magic Battle":
			child.pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	var screen := get_tree().current_scene as SetupScreen
	assert_not_null(screen, "Magic Battle opened")
	if screen == null:
		return
	assert_true(screen._upright, "Magic Battle upright")
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.05).timeout
	assert_true(UprightMode.is_upright_canvas(get_window()), "the canvas handed over, not let go")
	(screen._action_row.get_child(1) as Button).pressed.emit()
	await get_tree().process_frame
	var duel := get_tree().current_scene
	assert_true(duel is DuelScreen, "Go! started the duel")
	if duel != null:
		duel.free()
		get_tree().current_scene = null
	await get_tree().process_frame


func test_test_hands_opens_sideways_and_back_is_upright() -> void:
	assert_null(get_tree().current_scene, "the runner has no current scene to replace")
	await _window(PHONES[0], true)
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	get_tree().root.add_child(screen)
	get_tree().current_scene = screen
	await get_tree().process_frame
	assert_true(screen._upright)
	screen._deck_options[0].select(SetupScreen._row_of_deck(screen._deck_options[0], 0))
	screen._deck_options[1].select(SetupScreen._row_of_deck(screen._deck_options[1], 1))
	screen._test_hands_button.pressed.emit()
	await get_tree().process_frame
	var bench := get_tree().current_scene
	assert_eq(bench.scene_file_path, "res://game/test_hands_screen.tscn", "Test hands opened")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "drawn sideways from its first frame")
	bench._go_back()
	await get_tree().process_frame
	await get_tree().process_frame
	var again := get_tree().current_scene as SetupScreen
	assert_not_null(again, "Back to Magic Battle")
	if again != null:
		assert_true(again._upright, "upright again")


# ------------------------------------------- turning, and the switch off --

func _snapshot(root: Node) -> Dictionary:
	var out := {}
	for node in root.find_children("*", "Control", true, false):
		var control := node as Control
		if control.is_visible_in_tree():
			out[String(root.get_path_to(control))] = control.get_global_rect()
	return out


func test_turning_magic_battle_both_ways_puts_everything_back() -> void:
	var screen := await _battle(SIDEWAYS)
	screen._apply_mode(SetupScreen.BattleMode.HOTSEAT)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(screen._upright)
	var before := _snapshot(screen)
	var focus_before := screen._deck_options[1]
	focus_before.grab_focus()
	get_window().size = PHONES[2]
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(screen._upright, "turned upright")
	assert_not_null(screen.find_child("UprightSeats", true, false))
	assert_eq(get_viewport().gui_get_focus_owner(), focus_before, "the ring kept through the turn")
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(screen._upright, "turned back")
	assert_null(screen.find_child("UprightSeats", true, false), "the upright containers gone")
	assert_null(screen.find_child("UprightLines", true, false))
	var after := _snapshot(screen)
	assert_eq(after.keys(), before.keys(), "the same nodes in the same order")
	for path in before:
		assert_eq(after.get(path), before[path], "%s back in its place" % path)
	assert_eq(screen._deck_options[0].get_popup().has_theme_font_size_override("font_size"), false,
		"the lists' rows as they were")


func test_switch_off_or_sideways_magic_battle_is_as_it_was() -> void:
	for case in [[SIDEWAYS, false], [SIDEWAYS, true], [Vector2i(720, 1280), false]]:
		var size: Vector2i = case[0]
		var screen := await _battle(size, case[1])
		var label := "%dx%d switch %s" % [size.x, size.y, "on" if case[1] else "off"]
		assert_false(screen._upright, label)
		assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, label)
		var pins: Dictionary = PINNED[size]
		var panel := screen._panel.get_global_rect()
		var back := (screen._action_row.get_child(0) as Control).get_global_rect()
		var go := (screen._action_row.get_child(1) as Control).get_global_rect()
		if pins.has("panel"):
			assert_eq(panel, pins["panel"], label + ": the panel")
			assert_eq(back, pins["Back"], label + ": Back")
			assert_eq(go, pins["Go!"], label + ": Go!")
		else:
			assert_eq(Vector2(panel.position.x, panel.size.x), pins["panel_x"], label + ": the panel")
			assert_eq(Vector2(back.position.x, back.size.x), pins["Back_x"], label + ": Back")
			assert_eq(Vector2(go.position.x, go.size.x), pins["Go!_x"], label + ": Go!")
		for i in 3:
			var r := screen._mode_buttons[i].get_global_rect()
			assert_eq(Vector2(r.position.x, r.size.x), Vector2(MODE_X[size][i], 150), label + ": mode %d" % i)
		for i in 2:
			var r := screen._deck_options[i].get_global_rect()
			assert_eq(Vector2(r.position.x, r.size.x), Vector2(DECK_X[size][i], 300), label + ": deck %d" % i)
		assert_null(screen.find_child("UprightSeats", true, false), label + ": nothing made for upright")
		screen.free()
		await get_tree().process_frame


# ----------------------------- a button beside a seat's name comes along --

func test_a_button_beside_a_name_comes_along_a_finger_tall() -> void:
	var screen := await _battle(SIDEWAYS)
	# A stand-in for a small button another part of the game puts beside
	# each seat's name, in one row with it.
	var extras: Array[Button] = []
	for pid in 2:
		var name_edit: LineEdit = screen._name_edits[pid]
		var box := name_edit.get_parent()
		var row := HBoxContainer.new()
		box.add_child(row)
		box.move_child(row, name_edit.get_index())
		box.remove_child(name_edit)
		row.add_child(name_edit)
		name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var extra := Button.new()
		extra.text = "P"
		extra.custom_minimum_size = Vector2(26, 26)
		row.add_child(extra)
		extras.append(extra)
	await get_tree().process_frame
	get_window().size = PHONES[1]
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(screen._upright)
	var canvas := _canvas()
	for pid in 2:
		var extra := extras[pid]
		var name_edit: LineEdit = screen._name_edits[pid]
		assert_eq(extra.get_parent(), name_edit.get_parent(), "still in the name's row")
		var r := extra.get_global_rect()
		assert_gte(r.size.y, SetupScreen.UPRIGHT_BOX - 0.5, "a finger tall")
		assert_gte(r.size.x, SetupScreen.UPRIGHT_BOX - 0.5, "a finger wide")
		assert_almost_eq(r.get_center().y, name_edit.get_global_rect().get_center().y, 1.0, "beside the name")
		assert_false(_overlap(r, name_edit.get_global_rect()), "not over the name")
		var scroll := _scroll(screen)
		assert_lte(r.end.x, scroll.get_global_rect().end.x + 0.5, "inside the panel")
		assert_true(canvas.encloses(r) or not scroll.get_global_rect().intersects(r), "on the canvas")
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	for extra in extras:
		assert_eq(extra.custom_minimum_size, Vector2(26, 26), "sideways as it was")
