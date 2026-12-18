extends GutTest
## THE GAUNTLET HELD UPRIGHT (campaign 2026-12-18, oshell; the lead's ruling
## on the owner's scope: the duel is upright wherever it is played, the
## Gauntlet's own screen stays sideways). A round's duel claims the upright
## canvas; the round window goes up sideways, the finished duel under it
## laid out sideways and claiming nothing more, so turning the device then
## keeps the Gauntlet sideways; the next round's duel claims again. With the
## switch off nothing of this happens.

const DECK_A := "res://decks/big_green.deck"
const DECK_B := "res://decks/blue_skies.deck"
const DECK_C := "res://decks/mountain_artillery.deck"
const PHONE := Vector2i(720, 1280)
const TALL := Vector2i(720, 1560)

var _window_was: Vector2i
var _canvas_was: Vector2i
var _mode_was: Variant


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_mode_was = Settings.get_value(UprightMode.KEY, null) if Settings.has_value(UprightMode.KEY) else null


func after_each() -> void:
	if _mode_was == null:
		Settings.clear_value(UprightMode.KEY)
	else:
		Settings.set_value(UprightMode.KEY, _mode_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	await get_tree().process_frame


## A Gauntlet at [param size], in its first round's duel (headless runs
## start the run at once).
func _gauntlet(size: Vector2i, on: bool) -> GauntletScreen:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if on else UprightMode.OFF)
	get_window().size = size
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await get_tree().process_frame
	var screen: GauntletScreen = load("res://game/duel/gauntlet_screen.tscn").instantiate()
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 90210
	screen.config = config
	screen.opponent_paths = [DECK_A, DECK_B, DECK_C] as Array[String]
	screen.options.best_of = 1
	screen.options.ante = false
	screen.options.your_deck = DECK_A
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _round_lines(screen: GauntletScreen) -> Array[String]:
	return screen.state.end_of_duel_lines(GauntletState.Outcome.WON, true, true)


func test_a_rounds_duel_is_upright_and_the_round_window_sideways() -> void:
	var screen := await _gauntlet(PHONE, true)
	var duel := screen._match.duel_on_table()
	assert_not_null(duel, "round 1's duel is on the table")
	assert_true(UprightMode.is_upright_canvas(get_window()), "the round's duel claims the upright canvas")
	assert_true(duel.upright_on(), "and lays its table out upright")
	screen._show_round_window(_round_lines(screen))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "the round window sideways")
	assert_false(duel.upright_on(), "the finished duel under it sideways too")
	assert_true(_canvas_encloses(screen._window), "the round window on the canvas")
	# Turned while the round window is up: nothing claims the window.
	get_window().size = TALL
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "still sideways after a turn")
	# The next round: its duel claims again.
	screen._next_round()
	await get_tree().process_frame
	await get_tree().process_frame
	var next := screen._match.duel_on_table()
	assert_not_null(next, "round 2's duel")
	assert_ne(next, duel)
	assert_eq(get_window().content_scale_size, UprightMode.canvas_for(TALL), "round 2's duel upright")


func test_switch_off_the_gauntlet_never_turns() -> void:
	var screen := await _gauntlet(PHONE, false)
	var duel := screen._match.duel_on_table()
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE)
	assert_false(duel.upright_on())
	screen._show_round_window(_round_lines(screen))
	await get_tree().process_frame
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE)
	assert_false(duel.upright_on())


func _canvas_encloses(control: Control) -> bool:
	return get_viewport().get_visible_rect().grow(0.5).encloses(control.get_global_rect())
