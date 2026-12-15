extends GutTest
## THE MANA BURN! WINDOW (the duel-screen campaign of 2026-12-15;
## [ManaBurnWindow], [DuelTableNotices]).
##
## The switch `Mana Burn! window` is `Off` unless chosen, and off is the
## game as it was. `Window (1997)`: a window with `@DIALOG_MANABURN`'s own
## words in the burned seat's territory — the lower half for the seat the
## screen serves, the upper for the other, one in each when both burn —
## that holds the duel, takes the next key, click or pad button for
## itself, and goes after three seconds of its own clock. `Short notice`:
## one strip over the Situation Bar that holds nothing. A burn that ends
## the duel is told on the strip whatever the switch says. With and
## without the 1997 picture, at any UI scale, with a picture of any size.

var screen: DuelScreen
var g: MtgGame
const KEYS := [ManaBurnWindow.STYLE_KEY, DuelScreenOptions.UI_SCALE_KEY]
var _saved := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null)
		Settings.clear_value(key)


func after_each() -> void:
	for key in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	GameSkin._texture_cache.erase(ManaBurnWindow.SKIN_KEY)
	get_viewport().gui_release_focus()
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

func _open(hotseat := false, lives: Array = [20, 20]) -> void:
	var position := DuelPosition.new()
	for n in ["Mountain", "Mountain", "Mountain"]:
		position.add(0, DuelPosition.TABLE, n)
	position.add(1, DuelPosition.TABLE, "Grizzly Bears")
	position.lives.assign(lives)
	position.active_player = 0
	position.step = Mtg.Step.MAIN2
	var base: DuelConfig = DuelConfig.hotseat_default() if hotseat \
		else DuelConfig.vs_ai_default(AiProfile.wizard())
	base.player_names[0] = "Fox"
	base.player_names[1] = "Wizard"
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = base.for_test(position, 6060)
	screen.config.pace = 1000.0   # the computer never moves by itself here
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await get_tree().process_frame
	g = screen.game
	g.rules.mana_burn = true


## Mana left in the pools as the phase ends: [param mine] for the seat
## below, [param theirs] for the other. Returns the window (its clock in
## the test's hands), or null when none came.
func _burn(mine: int, theirs := 0) -> ManaBurnWindow:
	if mine > 0:
		g.players[0].mana_pool.add(Mtg.ManaColor.R, mine)
	if theirs > 0:
		g.players[1].mana_pool.add(Mtg.ManaColor.U, theirs)
	g.pass_priority(0)
	g.pass_priority(1)
	await get_tree().process_frame
	await get_tree().process_frame
	var window: ManaBurnWindow = screen._table_notices.burn_window
	if window != null and is_instance_valid(window):
		window.set_process(false)
		return window
	return null


func _lines(window: ManaBurnWindow) -> Array:
	var out: Array = []
	for box in window.boxes:
		out.append((box.find_child("Line", true, false) as Label).text)
	return out


func _press_key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		get_viewport().push_input(key)


# ================================================================ default --

func test_off_by_default_nothing_is_shown() -> void:
	assert_eq(ManaBurnWindow.style(), ManaBurnWindow.STYLE_OFF, "a fresh profile: off")
	await _open()
	var window := await _burn(3)
	assert_eq(g.players[0].life, 17, "control: three mana burned")
	assert_null(window, "off: no window, no strip")
	assert_false(screen._question_holds_duel(), "and nothing holds the duel")


func test_a_stored_value_nobody_offers_is_off() -> void:
	Settings.set_value(ManaBurnWindow.STYLE_KEY, "fireworks")
	assert_eq(ManaBurnWindow.style(), ManaBurnWindow.STYLE_OFF)
	Settings.set_value(ManaBurnWindow.STYLE_KEY, 3)
	assert_eq(ManaBurnWindow.style(), ManaBurnWindow.STYLE_OFF)


# ============================================================= the window --

func test_your_burn_stands_in_your_territory_in_1997s_words() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window, "the window is up")
	if window == null:
		return
	assert_eq(_lines(window), ["You lose 3 life"])
	assert_eq((window.boxes[0].find_child("Title", true, false) as Label).text, "Mana Burn!")
	var board: Rect2 = screen._board_area()
	var box := window.boxes[0].get_global_rect()
	assert_true(Rect2(board.position + Vector2(0, board.size.y * 0.5), board.size * Vector2(1, 0.5)) \
		.encloses(box), "inside the lower territory: %s" % str(box))
	assert_almost_eq(box.get_center().x, board.get_center().x, 1.0, "in its middle")
	assert_eq(box.size, (ManaBurnWindow.PICTURE * ManaBurnWindow.WINDOW_SCALE).round() + Vector2(2, 2),
		"the picture at one and a half times its 1997 size, and the border")
	assert_false(box.intersects(screen._situation_bar.get_global_rect()), "clear of the Situation Bar")


func test_the_computers_burn_stands_in_its_territory_by_name() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(0, 2)
	assert_not_null(window)
	if window == null:
		return
	assert_eq(_lines(window), ["Wizard loses 2 life"])
	var board: Rect2 = screen._board_area()
	assert_true(Rect2(board.position, board.size * Vector2(1, 0.5)).encloses(
		window.boxes[0].get_global_rect()), "inside the upper territory")


func test_both_seats_burned_get_a_window_each() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3, 2)
	assert_not_null(window)
	if window == null:
		return
	assert_eq(_lines(window), ["You lose 3 life", "Wizard loses 2 life"])
	assert_gt(window.boxes[0].get_global_rect().position.y, window.boxes[1].get_global_rect().end.y,
		"yours below, the other's above")


func test_at_a_hotseat_table_both_seats_are_named() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open(true)
	var window := await _burn(3, 2)
	assert_not_null(window)
	if window == null:
		return
	assert_eq(_lines(window), ["Fox loses 3 life", "Wizard loses 2 life"],
		"two people at one screen: nobody is \"you\"")
	assert_eq(window.boxes.size(), 2, "a window in each territory")


func test_the_window_holds_the_duel_and_goes_after_three_seconds() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	assert_true(window.is_holding())
	assert_true(screen._question_holds_duel(), "the duel stands still under it")
	# The computer's move is not armed under the window.
	g.pass_priority(0)
	assert_eq(screen._ai_seat_to_act(), 1, "control: the computer is to act")
	screen._ai_pending = false
	screen._maybe_schedule_ai()
	assert_false(screen._ai_pending, "no dwell is armed under the window")
	window.advance(2.9)
	assert_true(screen._question_holds_duel(), "2.9 seconds: still up")
	window.advance(0.2)
	assert_false(screen._question_holds_duel(), "three seconds: the duel goes on")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(screen._ai_pending, "and the computer's dwell is armed again")
	assert_true(is_instance_valid(window), "it fades for a moment yet")
	window.advance(ManaBurnWindow.FADE)
	await get_tree().process_frame
	assert_false(is_instance_valid(window), "faded and gone")


func test_any_key_sends_it_away_and_is_used_up() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	var step := g.current_step()
	var holder := g.priority_player
	_press_key(KEY_SPACE)   # the one button's key: it would pass priority
	await get_tree().process_frame
	assert_false(window.is_holding(), "the press sent the window away")
	assert_eq(g.current_step(), step, "and did nothing else")
	assert_eq(g.priority_player, holder)
	assert_false(screen.is_paused())


func test_escape_sends_it_away_and_opens_no_pause_window() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_false(window.is_holding())
	assert_false(screen.is_paused(), "Esc was the window's")


func test_a_mouse_button_and_a_pad_button_send_it_away() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	for kind in ["left", "right", "pad"]:
		await _open()
		var window := await _burn(3)
		assert_not_null(window, kind)
		if window == null:
			return
		var event: InputEvent
		if kind == "pad":
			var button := InputEventJoypadButton.new()
			button.button_index = JOY_BUTTON_B
			button.pressed = true
			event = button
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT if kind == "left" else MOUSE_BUTTON_RIGHT
			click.pressed = true
			click.position = Vector2(700, 200)
			click.global_position = click.position
			event = click
		get_viewport().push_input(event)
		await get_tree().process_frame
		assert_false(window.is_holding(), "%s: gone" % kind)
		assert_false(screen.is_paused(), "%s: nothing else answered" % kind)
		screen.queue_free()
		await get_tree().process_frame


func test_what_is_no_press_leaves_it() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(500, 500)
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_X
	stick.axis_value = 1.0
	var release := InputEventKey.new()
	release.keycode = KEY_SPACE
	release.pressed = false
	var repeat := InputEventKey.new()
	repeat.keycode = KEY_SPACE
	repeat.pressed = true
	repeat.echo = true
	for event: InputEvent in [wheel, motion, stick, release, repeat]:
		assert_false(ManaBurnWindow.is_press(event), event.as_text())
		get_viewport().push_input(event)
	await get_tree().process_frame
	assert_true(window.is_holding(), "the wheel, a motion, a release and a key's repeat are no press")


func test_one_press_told_twice_is_one_press() -> void:
	# A controller button that also types a key: both reach the window.
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	var holder := g.priority_player
	_press_key(KEY_ESCAPE)
	_press_key(KEY_ENTER)
	await get_tree().process_frame
	assert_false(window.is_holding())
	assert_eq(g.priority_player, holder, "the second copy did not reach the duel")


func test_under_the_pause_window_it_waits_and_takes_no_key() -> void:
	# At a LAN table a burn can arrive while this seat's Pause window is up.
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	screen._open_pause()
	await get_tree().process_frame
	assert_true(screen.is_paused(), "control")
	screen._table_notices.note_burn(0, 3)
	await get_tree().process_frame
	await get_tree().process_frame
	var window: ManaBurnWindow = screen._table_notices.burn_window
	assert_not_null(window)
	if window == null:
		return
	window.set_process(false)
	window._process(10.0)
	assert_true(window.is_holding(), "its clock stands under the Pause window")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_false(screen.is_paused(), "Esc was the Pause window's")
	assert_true(window.is_holding(), "and the Mana Burn! window is still to be read")
	window._process(ManaBurnWindow.WINDOW_HOLD + 0.01)
	assert_false(window.is_holding(), "its three seconds run once the Pause window is gone")


# ============================================================= the notice --

func test_the_short_notice_holds_nothing_and_goes_by_itself() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_NOTICE)
	await _open()
	var window := await _burn(3, 2)
	assert_not_null(window)
	if window == null:
		return
	assert_eq(window.boxes.size(), 1, "one strip for both lines")
	assert_eq(_lines(window), ["Mana Burn!  You lose 3 life  ·  Wizard loses 2 life"])
	assert_false(window.is_holding())
	assert_false(screen._question_holds_duel(), "the duel goes on under it")
	assert_eq(window.mouse_filter, Control.MOUSE_FILTER_IGNORE, "it takes no click")
	var strip := window.boxes[0].get_global_rect()
	var bar := screen._situation_bar.get_global_rect()
	assert_almost_eq(strip.position.x, bar.position.x, 1.0, "over the bar's left end")
	assert_lt(strip.end.y, bar.position.y + 0.5, "above it")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_true(screen.is_paused(), "a key goes to the duel, as without the strip: Esc opens the Pause window")
	screen._close_pause()
	window.advance(ManaBurnWindow.NOTICE_HOLD + ManaBurnWindow.FADE + 0.05)
	await get_tree().process_frame
	assert_false(is_instance_valid(window), "gone after its own time")


func test_a_burn_that_ends_the_duel_is_told_on_the_strip() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open(false, [2, 20])
	var window := await _burn(3)
	assert_true(g.game_over, "control: the burn was lethal")
	assert_not_null(window)
	if window == null:
		return
	assert_false(window.is_holding(), "the End of Duel window is what is answered next")
	assert_false(screen._question_holds_duel())
	assert_eq(_lines(window), ["Mana Burn!  You lose 3 life"])
	assert_lt(window.z_index, 200, "under the End of Duel window")


# ====================================================== picture and scale --

func test_the_picture_or_the_plain_ground() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	var box := window.boxes[0]
	var want := ManaBurnWindow.PICTURE * ManaBurnWindow.WINDOW_SCALE
	if GameSkin.skin_texture(ManaBurnWindow.SKIN_KEY) != null:
		var picture := box.find_child("Picture", true, false) as TextureRect
		assert_not_null(picture, "the skin's picture is drawn")
		assert_eq(picture.size, want.round(), "over the whole window")
		assert_null(box.find_child("Plain", true, false))
	else:
		var plain := box.find_child("Plain", true, false) as ColorRect
		assert_not_null(plain, "no picture in the skin: the plain ground")
		assert_eq(plain.size, want.round())
		assert_eq(plain.color, ManaBurnWindow.PLAIN)
	assert_eq(_lines(window), ["You lose 3 life"], "the same words either way")


func test_a_picture_twice_the_size_is_drawn_in_the_same_window() -> void:
	# The 2x skin's picture is 520 x 340: the window keeps its size.
	var image := Image.create_empty(520, 340, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.8, 0.2, 0.1))
	GameSkin._texture_cache[ManaBurnWindow.SKIN_KEY] = ImageTexture.create_from_image(image)
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	var picture := window.boxes[0].find_child("Picture", true, false) as TextureRect
	assert_not_null(picture)
	assert_eq(picture.size, (ManaBurnWindow.PICTURE * ManaBurnWindow.WINDOW_SCALE).round())
	assert_eq(picture.stretch_mode, TextureRect.STRETCH_SCALE)


func test_without_the_picture_the_window_is_plain() -> void:
	GameSkin._texture_cache[ManaBurnWindow.SKIN_KEY] = null   # a skin without it
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	await _open()
	var window := await _burn(3)
	assert_not_null(window)
	if window == null:
		return
	assert_not_null(window.boxes[0].find_child("Plain", true, false))
	assert_eq(window.boxes[0].size, (ManaBurnWindow.PICTURE * ManaBurnWindow.WINDOW_SCALE).round() + Vector2(2, 2))
	assert_true(window.is_holding(), "and it is the same window")


func test_the_ui_scale_grows_it_inside_its_territory() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open()
	var window := await _burn(3, 2)
	assert_not_null(window)
	if window == null:
		return
	var board: Rect2 = screen._board_area()
	var plain := (ManaBurnWindow.PICTURE * ManaBurnWindow.WINDOW_SCALE).round() + Vector2(2, 2)
	for i in 2:
		var box := window.boxes[i].get_global_rect()
		assert_gt(box.size.y, plain.y * 1.2, "larger at 150%")
		var half := Rect2(board.position + Vector2(0, board.size.y * 0.5 * (1 - i)), board.size * Vector2(1, 0.5))
		assert_true(half.grow(0.5).encloses(box), "and still inside its territory: %s in %s" % [str(box), str(half)])
		var bar: Control = screen._situation_bar
		assert_false(box.intersects(Rect2(bar.global_position, bar.size * bar.scale)),
			"and clear of the Situation Bar, itself larger")
	assert_eq(window.boxes[0].size, window.boxes[1].size, "both the same size")


func test_the_words_are_1997s() -> void:
	assert_eq(ManaBurnWindow.TITLE, "Mana Burn!")
	assert_eq(ManaBurnWindow.line_for(true, "Fox", 1), "You lose 1 life")
	assert_eq(ManaBurnWindow.line_for(false, "Wizard", 12), "Wizard loses 12 life")
	assert_eq(ManaBurnWindow.INK, Color8(249, 239, 144), "palette entry 154")
	assert_eq(ManaBurnWindow.WINDOW_HOLD, 3.0, "the dialog's own timer")
	var lab := ManaBurnWindow.ink("x", 17)
	assert_false(lab.has_theme_color_override("font_shadow_color"),
		"no second copy of the letters beside them")
	assert_gt(lab.get_theme_constant("outline_size"), 0, "an edge all round instead")
	lab.free()
