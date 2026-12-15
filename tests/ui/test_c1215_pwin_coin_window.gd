extends GutTest
## A CARD'S COIN FLIP ON THE TABLE (the duel-screen campaign of
## 2026-12-15; [CoinFlipShow], [DuelTableNotices]).
##
## The switch `Coin flips from cards` is `Log only` unless chosen. `Window
## (1997)`: a window in the flipping seat's territory with the card's
## name, whose flip it is, the coin, `@DIALOG_COINFLIP`'s caption and the
## verdict; a run stays in one window and keeps a tally; one press ends
## the turning and a second closes it. Until a coin has landed the table
## keeps its picture and the screen keeps what it was told after the flip
## — the sounds, the duel's end — and gives it back as the coin lands.
## `Show coin flip animations` off shows the window with the coin already
## down. `Short notice`: a strip that holds nothing. The show's clock is
## its own, so every step here is the test's.

## Hears what the screen plays: the events it acted on and the sounds.
class SpyAudio:
	extends DuelAudio
	var heard: Array = []
	var played: Array = []
	func on_event(event: GameEvent) -> void:
		heard.append(event.type)
	func play(key: String) -> void:
		played.append(key)
	func stop(_key: String) -> void:
		pass
	func play_music(_key: String) -> void:
		pass
	func stop_music() -> void:
		pass

var screen: DuelScreen
var g: MtgGame
var spy: SpyAudio
var finished: Array = []
const KEYS := [CoinFlipShow.STYLE_KEY, DuelOptions.COIN_FLIP_KEY, DuelScreenOptions.UI_SCALE_KEY]
var _saved := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null)
		Settings.clear_value(key)
	Settings.set_value(DuelOptions.COIN_FLIP_KEY, DuelOptions.COIN_RECREATION)
	finished.clear()


func after_each() -> void:
	for key in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	get_viewport().gui_release_focus()
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

func _open(hotseat := false, lives: Array = [20, 20]) -> void:
	var position := DuelPosition.new()
	for n in ["Mountain", "Mountain", "Bottle of Suleiman"]:
		position.add(0, DuelPosition.TABLE, n)
	position.add(0, DuelPosition.HAND, "Mana Clash")
	for n in ["Swamp", "Bottle of Suleiman"]:
		position.add(1, DuelPosition.TABLE, n)
	position.lives.assign(lives)
	position.active_player = 0
	position.step = Mtg.Step.MAIN1
	var base: DuelConfig = DuelConfig.hotseat_default() if hotseat \
		else DuelConfig.vs_ai_default(AiProfile.wizard())
	base.player_names[0] = "Fox"
	base.player_names[1] = "Wizard"
	base.panel_colors = ["red", "black"]
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = base.for_test(position, 6060)
	screen.config.pace = 1000.0
	add_child_autofree(screen)
	screen.set_anchors_preset(Control.PRESET_TOP_LEFT)
	screen.size = Vector2(1280, 800)
	await get_tree().process_frame
	g = screen.game
	spy = SpyAudio.new()
	autofree(spy)
	screen._audio = spy
	screen.duel_finished.connect(func(winner: int) -> void: finished.append(winner))
	await get_tree().process_frame


## The show the last flip raised, its clock in the test's hands.
func _show() -> CoinFlipShow:
	var show: CoinFlipShow = screen._table_notices.coin_show
	if show != null and is_instance_valid(show):
		show.set_process(false)
		return show
	return null


func _text(show: CoinFlipShow, node_name: String) -> String:
	return (show.find_child(node_name, true, false) as Label).text


## A source for damage in these tests.
func _bears() -> CardInstance:
	return g.players[1].battlefield.filter(func(c: CardInstance) -> bool:
		return c.data.card_name == "Bottle of Suleiman")[0]


func _press_key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		get_viewport().push_input(key)


# ================================================================ default --

func test_log_only_by_default() -> void:
	assert_eq(CoinFlipShow.stored_style(), CoinFlipShow.STYLE_OFF)
	Settings.set_value(CoinFlipShow.STYLE_KEY, "movie")
	assert_eq(CoinFlipShow.stored_style(), CoinFlipShow.STYLE_OFF, "a value nobody offers is off")
	Settings.clear_value(CoinFlipShow.STYLE_KEY)
	await _open()
	var redraws := screen.refresh_count
	g.flip_coin(0)
	g.deal_damage(_bears(), TargetRef.player(0), 2)
	g._emit_state()   # the engine announces its state as a resolution ends
	await get_tree().process_frame
	assert_null(_show(), "no window, no strip")
	assert_false(screen._question_holds_duel())
	assert_true(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "the damage is heard at once, as before")
	assert_gt(screen.refresh_count, redraws, "and the table drawn at once")


# ============================================================= the window --

func test_the_window_stands_in_the_flippers_territory_with_the_cards_name() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	var bottle: CardInstance = g.players[0].battlefield.filter(func(c: CardInstance) -> bool:
		return c.data.card_name == "Bottle of Suleiman")[0]
	g.players[0].mana_pool.add(Mtg.ManaColor.R, 1)
	assert_eq(g.activate_ability(0, bottle, 0, []), "")
	g.pass_priority(0)
	g.pass_priority(1)
	var show := _show()
	assert_not_null(show, "the window is up as the flip is told")
	if show == null:
		return
	assert_eq(show.style, CoinFlipShow.STYLE_WINDOW)
	assert_eq(_text(show, "Card"), "Bottle of Suleiman", "1997: the card's name is the window's title")
	assert_eq(_text(show, "Who"), "Your flip")
	assert_eq(_text(show, "Result"), "", "nothing of the result while the coin turns")
	assert_eq(_text(show, "Verdict"), "")
	assert_eq(show.phase, CoinFlipShow.Phase.TURNING)
	var board: Rect2 = screen._board_area()
	var panel := (show.find_child("CoinFlipWindow", true, false) as Control).get_global_rect()
	assert_true(Rect2(board.position + Vector2(0, board.size.y * 0.5), board.size * Vector2(1, 0.5)) \
		.encloses(panel), "in the lower territory: %s" % str(panel))
	assert_false(panel.intersects(screen._situation_bar.get_global_rect()), "clear of the Situation Bar")
	show.advance(CoinFlipShow.FIRST_SPIN)
	var won: bool = show.flips[0].won
	assert_eq(_text(show, "Result"), "Coin flip results: Heads" if won else "Coin flip results: Tails")
	assert_eq(_text(show, "Verdict"), "You win the flip" if won else "You lose the flip")
	assert_eq(_text(show, "Tally"), "", "one flip needs no tally")


func test_the_computers_flip_stands_in_its_territory_by_name() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	screen._table_notices.note_flip(1, false, "Bottle of Suleiman")
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	assert_eq(_text(show, "Who"), "Wizard's flip")
	var board: Rect2 = screen._board_area()
	var panel := (show.find_child("CoinFlipWindow", true, false) as Control).get_global_rect()
	assert_true(Rect2(board.position, board.size * Vector2(1, 0.5)).encloses(panel), "in the upper territory")
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(_text(show, "Result"), "Coin flip results: Tails")
	assert_eq(_text(show, "Verdict"), "Wizard loses the flip")


func test_at_a_hotseat_table_both_seats_are_named() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open(true)
	screen._table_notices.note_flip(0, true, "Mana Clash")
	screen._table_notices.note_flip(1, false, "Mana Clash")
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	assert_eq(_text(show, "Who"), "Fox's flip")
	show.press()
	assert_eq(_text(show, "Verdict"), "Wizard loses the flip")
	assert_eq(_text(show, "Tally"), "Fox: H    Wizard: T")


# ================================================= what the window holds --

func test_the_table_and_the_sounds_wait_for_the_coin() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	await get_tree().process_frame
	var redraws := screen.refresh_count
	spy.heard.clear()
	# A resolution: the flip, then what it decided.
	g.flip_coin(0)
	g.deal_damage(_bears(), TargetRef.player(0), 5)
	g._emit_state()   # the engine announces its state as a resolution ends
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	assert_eq(g.players[0].life, 15, "control: the engine has done the damage")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(screen._table_notices.holds_table())
	assert_true(screen._question_holds_duel(), "the duel waits under the window")
	assert_eq(screen.refresh_count, redraws, "the table keeps the moment before the flip")
	assert_false(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "the damage is not heard while the coin turns")
	show.advance(CoinFlipShow.FIRST_SPIN - 0.05)
	assert_false(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "nor a moment before it lands")
	assert_eq(screen.refresh_count, redraws)
	show.advance(0.1)
	assert_eq(show.landed, 1)
	assert_true(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "the coin is down: the damage is heard")
	await get_tree().process_frame
	assert_gt(screen.refresh_count, redraws, "and the table is drawn")
	assert_false(screen._table_notices.holds_table())
	assert_true(screen._question_holds_duel(), "the window still holds the duel for its last second")
	show.advance(CoinFlipShow.LAST_HOLD + 0.01)
	assert_false(screen._question_holds_duel(), "closed: the duel goes on")


func test_what_was_told_before_the_flip_is_not_kept() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	spy.heard.clear()
	g.deal_damage(_bears(), TargetRef.player(0), 1)
	assert_true(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "damage before any flip is heard at once")
	g.flip_coin(0)
	assert_not_null(_show())


func test_in_a_run_each_result_is_heard_as_its_own_coin_lands() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	spy.heard.clear()
	var notices: DuelTableNotices = screen._table_notices
	# Two flips, a damage after each (as Mana Clash's rounds go).
	g.flip_coin(0)
	g.deal_damage(_bears(), TargetRef.player(0), 1)
	g.flip_coin(1)
	g.deal_damage(_bears(), TargetRef.player(1), 1)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	assert_eq(show.flips.size(), 2, "one window for the run")
	var damage := func() -> int: return spy.heard.count(Mtg.EventType.DAMAGE_DEALT)
	assert_eq(damage.call(), 0)
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(show.landed, 1)
	assert_eq(damage.call(), 1, "the first coin is down: its damage, not the second's")
	assert_true(notices.holds_table(), "the table waits for the last coin")
	show.advance(CoinFlipShow.FIRST_HOLD)
	assert_eq(show.phase, CoinFlipShow.Phase.TURNING, "the second coin turns")
	assert_eq(_text(show, "Who"), "Wizard's flip")
	show.advance(CoinFlipShow.NEXT_SPIN)
	assert_eq(show.landed, 2)
	assert_eq(damage.call(), 2)
	assert_false(notices.holds_table())
	assert_eq(_text(show, "Tally"), "You: %s    Wizard: %s" % [
		"H" if show.flips[0].won else "T", "H" if show.flips[1].won else "T"])


func test_the_duels_end_waits_for_the_coin() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open(false, [3, 20])
	g.flip_coin(0)
	g.deal_damage(_bears(), TargetRef.player(0), 5)
	g.check_state_based_actions()
	var show := _show()
	assert_true(g.game_over, "control: the damage was lethal")
	assert_not_null(show)
	if show == null:
		return
	await get_tree().process_frame
	assert_eq(finished, [], "no verdict while the coin turns")
	assert_false(screen._pass_button.disabled)
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(finished, [1], "the coin is down: the duel's end is told")


# ============================================================= the press --

func test_one_press_ends_the_turning_and_a_second_closes() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	spy.heard.clear()
	for i in 6:
		g.flip_coin(i % 2)
		g.deal_damage(_bears(), TargetRef.player(i % 2), 1)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	var landed: Array = []
	show.flip_landed.connect(func(index: int) -> void: landed.append(index))
	show.advance(0.3)
	assert_eq(show.landed, 0, "the first coin is still turning")
	show.press()
	assert_eq(show.landed, 6, "one press: every flip of the run stands")
	assert_eq(landed, [0, 1, 2, 3, 4, 5], "each landed in its order")
	assert_eq(spy.heard.count(Mtg.EventType.DAMAGE_DEALT), 6, "and everything kept is given back")
	assert_eq(show.phase, CoinFlipShow.Phase.LAST)
	assert_true(screen._question_holds_duel(), "the window stays to be read")
	var faces: Array = show.flips.map(func(flip: Dictionary) -> String: return "H" if flip.won else "T")
	assert_eq(_text(show, "Tally"), "You: %s %s %s    Wizard: %s %s %s" % [
		faces[0], faces[2], faces[4], faces[1], faces[3], faces[5]])
	assert_eq(_text(show, "Who"), "Wizard's flip", "the last flip is the one on the coin")
	show.press()
	assert_eq(show.phase, CoinFlipShow.Phase.FADING, "a second press closes it")
	assert_false(screen._question_holds_duel())


func test_a_key_is_the_windows_alone() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	g.flip_coin(0)
	g.flip_coin(1)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	var holder := g.priority_player
	var step := g.current_step()
	_press_key(KEY_SPACE)
	await get_tree().process_frame
	assert_eq(show.landed, 2, "the key ended the turning")
	assert_eq(g.priority_player, holder, "and passed nothing")
	assert_eq(g.current_step(), step)
	assert_false(screen.is_paused())


func test_a_pad_button_and_a_click_are_presses_too() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	for kind in ["pad", "click"]:
		await _open()
		g.flip_coin(0)
		var show := _show()
		assert_not_null(show, kind)
		if show == null:
			return
		var event: InputEvent
		if kind == "pad":
			var button := InputEventJoypadButton.new()
			button.button_index = JOY_BUTTON_A
			button.pressed = true
			event = button
		else:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			click.position = Vector2(100, 100)
			click.global_position = click.position
			event = click
		get_viewport().push_input(event)
		await get_tree().process_frame
		assert_eq(show.landed, 1, "%s: the turning ended" % kind)
		assert_eq(show.phase, CoinFlipShow.Phase.LAST, "%s: one press does not close it" % kind)
		screen.queue_free()
		await get_tree().process_frame


func test_left_alone_it_closes_a_second_after_the_last_coin() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	g.flip_coin(0)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	show.advance(CoinFlipShow.FIRST_SPIN + CoinFlipShow.LAST_HOLD - 0.05)
	assert_eq(show.phase, CoinFlipShow.Phase.LAST)
	show.advance(0.1)
	assert_eq(show.phase, CoinFlipShow.Phase.FADING)
	show.advance(CoinFlipShow.FADE)
	assert_eq(show.phase, CoinFlipShow.Phase.GONE)
	await get_tree().process_frame
	assert_false(is_instance_valid(show))


func test_a_flip_under_the_last_hold_joins_the_run() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	g.flip_coin(0)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	show.advance(CoinFlipShow.FIRST_SPIN + 0.2)
	assert_eq(show.phase, CoinFlipShow.Phase.LAST)
	g.flip_coin(1)
	assert_eq(screen._table_notices.coin_show, show, "the same window")
	assert_eq(show.flips.size(), 2)
	assert_eq(show.phase, CoinFlipShow.Phase.TURNING)
	assert_true(screen._table_notices.holds_table(), "and the table waits again")


func test_a_flip_after_the_window_closed_opens_a_new_one() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	g.flip_coin(0)
	var first := _show()
	first.press()
	first.press()
	assert_eq(first.phase, CoinFlipShow.Phase.FADING)
	g.flip_coin(0)
	var second := _show()
	assert_ne(second, first)
	assert_eq(second.flips.size(), 1)


func test_under_the_pause_window_the_coin_stands_and_takes_no_key() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	await _open()
	screen._open_pause()
	await get_tree().process_frame
	screen._table_notices.note_flip(1, true, "Mana Clash")
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	show._process(10.0)
	assert_eq(show.landed, 0, "the coin stands under the Pause window")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_false(screen.is_paused(), "Esc was the Pause window's")
	assert_eq(show.landed, 0, "and ended no turning")
	show._process(CoinFlipShow.FIRST_SPIN)
	assert_eq(show.landed, 1, "the coin turns on once the Pause window is gone")


# ===================================================== animations off --

func test_with_animations_off_the_coin_is_already_down() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	Settings.set_value(DuelOptions.COIN_FLIP_KEY, DuelOptions.COIN_INSTANT)
	await _open()
	spy.heard.clear()
	g.flip_coin(0)
	g.deal_damage(_bears(), TargetRef.player(0), 1)
	var show := _show()
	assert_not_null(show, "1997: the switch takes away the motion, not the window")
	if show == null:
		return
	assert_true(show.still)
	assert_eq(show.landed, 1, "down as the window opens")
	assert_ne(show.phase, CoinFlipShow.Phase.TURNING)
	assert_ne(_text(show, "Result"), "")
	assert_true(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "so nothing waits")
	assert_true(screen._question_holds_duel(), "it is still read under a held duel")
	g.flip_coin(1)
	assert_eq(show.landed, 1, "a second flip waits its turn in the window")
	show.advance(CoinFlipShow.LAST_HOLD)   # more than a still flip's share
	assert_eq(show.landed, 2)


# ============================================================= the notice --

func test_the_short_notice_holds_nothing() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_NOTICE)
	await _open()
	spy.heard.clear()
	var redraws := screen.refresh_count
	screen._table_notices.note_flip(0, false, "Bottle of Suleiman")
	g.deal_damage(_bears(), TargetRef.player(0), 5)
	g._emit_state()
	await get_tree().process_frame
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	assert_false(screen._question_holds_duel())
	assert_false(screen._table_notices.holds_table())
	assert_true(spy.heard.has(Mtg.EventType.DAMAGE_DEALT), "heard at once")
	assert_gt(screen.refresh_count, redraws, "drawn at once")
	assert_eq(show.mouse_filter, Control.MOUSE_FILTER_IGNORE)
	assert_eq(_text(show, "Card"), "Bottle of Suleiman")
	assert_eq(_text(show, "Verdict"), "Tails — You lose the flip")
	var strip := (show.find_child("CoinFlipNotice", true, false) as Control).get_global_rect()
	var bar := screen._situation_bar.get_global_rect()
	assert_almost_eq(strip.position.x, bar.position.x, 1.0)
	assert_lt(strip.end.y, bar.position.y + 0.5, "over the bar")
	_press_key(KEY_ESCAPE)
	await get_tree().process_frame
	assert_true(screen.is_paused(), "a key goes to the duel")
	screen._close_pause()
	show.advance(CoinFlipShow.LAST_HOLD + CoinFlipShow.FADE + 0.05)
	assert_eq(show.phase, CoinFlipShow.Phase.GONE)


# ================================================================== scale --

func test_the_ui_scale_grows_the_window_inside_its_territory() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	Settings.set_value(DuelScreenOptions.UI_SCALE_KEY, 1.5)
	await _open()
	g.flip_coin(0)
	var show := _show()
	assert_not_null(show)
	if show == null:
		return
	var board: Rect2 = screen._board_area()
	var window := show.find_child("CoinFlipWindow", true, false) as Control
	var across := window.get_global_transform()
	var panel := Rect2(across.origin, window.size * across.get_scale())
	assert_gt(panel.size.y, CoinFlipShow.PANEL.y * 1.1, "larger at 150%")
	assert_true(Rect2(board.position + Vector2(0, board.size.y * 0.5), board.size * Vector2(1, 0.5)) \
		.grow(0.5).encloses(panel), "and inside the territory: %s" % str(panel))
	var bar: Control = screen._situation_bar
	assert_false(panel.intersects(Rect2(bar.global_position, bar.size * bar.scale)),
		"and clear of the Situation Bar, itself larger")


# ====================================================== the show by itself --

func _bare(style := CoinFlipShow.STYLE_WINDOW) -> CoinFlipShow:
	var show := CoinFlipShow.new()
	show.style = style
	show.config = DuelConfig.vs_ai_default(AiProfile.wizard())
	show.config.player_names[1] = "Wizard"
	add_child_autofree(show)
	show.set_process(false)
	show.open(Vector2(600, 400))
	return show


func test_the_turning_coin_is_a_function_of_its_clock() -> void:
	for won in [true, false]:
		assert_eq(CoinFlipShow.face_at(1.0, won), 0 if won else 1, "it lands on its answer")
		var swaps := 0
		var last := CoinFlipShow.face_at(0.0, won)
		for i in range(1, 1001):
			var now := CoinFlipShow.face_at(i / 1000.0, won)
			if now != last:
				swaps += 1
			last = now
		assert_eq(swaps, CoinFlipShow.HALF_TURNS, "a swap a half-turn")
	assert_almost_eq(CoinFlipShow.squash_at(0.0), 1.0, 0.001)
	assert_almost_eq(CoinFlipShow.squash_at(1.0), 1.0, 0.001)
	assert_almost_eq(CoinFlipShow.squash_at(0.5 / CoinFlipShow.HALF_TURNS), CoinFlipShow.EDGE_ON, 0.001,
		"edge-on where it swaps")
	assert_almost_eq(CoinFlipShow.rise_at(0.5), CoinFlipShow.RISE, 0.001)
	assert_almost_eq(CoinFlipShow.rise_at(1.0), 0.0, 0.001)


func test_the_coin_lands_on_the_winners_color() -> void:
	var show := _bare()
	show.add_flip({"player": 0, "won": true, "source": "X"})
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_true(show._faces[0].visible, "won: the flipper's own face")
	assert_false(show._faces[1].visible)
	show.add_flip({"player": 0, "won": false, "source": "X"})
	show.advance(CoinFlipShow.NEXT_SPIN + 0.01)
	assert_true(show._faces[1].visible, "lost: the other seat's")
	assert_eq((show.find_child("Coin", true, false) as Control).scale, Vector2.ONE)
	assert_eq((show.find_child("Coin", true, false) as Control).position.y, CoinFlipShow.REST_Y)


func test_a_long_step_crosses_a_whole_run() -> void:
	var show := _bare()
	var landed: Array = []
	var runs: Array = []
	show.flip_landed.connect(func(index: int) -> void: landed.append(index))
	show.run_landed.connect(func() -> void: runs.append(landed.size()))
	for i in 4:
		show.add_flip({"player": i % 2, "won": i == 3, "source": "Mana Clash"})
	show.advance(60.0)
	assert_eq(landed, [0, 1, 2, 3])
	assert_eq(runs, [4], "the run lands once, after its last coin")
	assert_eq(show.phase, CoinFlipShow.Phase.GONE)


func test_the_later_flips_of_a_run_turn_faster() -> void:
	var show := _bare()
	for i in 3:
		show.add_flip({"player": 0, "won": true, "source": "X"})
	show.advance(CoinFlipShow.FIRST_SPIN - 0.01)
	assert_eq(show.landed, 0)
	show.advance(0.02)
	assert_eq(show.landed, 1)
	show.advance(CoinFlipShow.FIRST_HOLD + CoinFlipShow.NEXT_SPIN)
	assert_eq(show.landed, 2, "0.4 seconds for the second")
	show.advance(CoinFlipShow.NEXT_HOLD + CoinFlipShow.NEXT_SPIN)
	assert_eq(show.landed, 3)


func test_a_long_tally_keeps_its_last_faces() -> void:
	var show := _bare()
	for i in 40:
		show.add_flip({"player": i % 2, "won": i % 4 < 2, "source": "Mana Clash"})
	show.press()
	var tally := _text(show, "Tally")
	assert_true(tally.begins_with("You: … "), tally)
	assert_eq(tally.count("H") + tally.count("T"), 2 * CoinFlipShow.TALLY_FACES)


func test_a_garbled_flip_cannot_break_the_window() -> void:
	var show := _bare()
	assert_true(show.add_flip({"player": 7, "won": "yes", "source": "N".repeat(900)}))
	assert_eq(int(show.flips[0].player), 1, "a seat past the last is the last")
	assert_false(show.flips[0].won, "an answer that is no yes is a no")
	assert_eq(str(show.flips[0].source).length(), CoinFlipShow.NAME_LIMIT)
	assert_true(show.add_flip({}))
	assert_true(show.add_flip({"player": [1], "won": null, "source": 5}))
	assert_eq(int(show.flips[2].player), 0)
	assert_eq(str(show.flips[2].source), "5")
	show.press()
	assert_eq(show.landed, 3)
	show.press()
	assert_false(show.add_flip({"player": 0, "won": true}), "a closing window takes no flip")
