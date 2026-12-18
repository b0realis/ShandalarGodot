extends GutTest
## A MATCH HELD UPRIGHT (campaign 2026-12-18, oshell; the owner's layout
## "B, the thumb table"; [UprightMode]). A Magic Battle match, new or taken
## up again, keeps the upright canvas between its duels: the between-duels
## window at the foot with its buttons stacked a finger tall, the Sideboard
## window filling the canvas with finger-tall lines and Done across its
## foot. Turning the device builds an open window again in the other shape;
## an owner's match (a Gauntlet round) claims nothing and follows the canvas
## its duel claims and its owner lets go; with the switch off, or a window
## held sideways, the windows are as they were.

const PHONES: Array[Vector2i] = [Vector2i(720, 1280), Vector2i(720, 1560)]
const TABLET := Vector2i(1200, 1920)
const SIDEWAYS := Vector2i(1280, 800)

## The windows as built before the upright layout (the campaign's base
## commit): the between-duels window's x and width differ with the 1997
## skin's button lettering; the Sideboard window does not.
const WINDOW_Y := {Vector2i(1280, 800): 300, Vector2i(720, 1280): 1038}
const SIDEBOARD_Y := {Vector2i(1280, 800): 165, Vector2i(720, 1280): 903}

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
	get_viewport().gui_release_focus()
	await get_tree().process_frame


func _config() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.best_of = 3
	config.rng_seed = 31337
	config.sideboard_between_duels = true
	var deck := DeckList.load_file("res://decks/white_knights.deck", true)
	for pid in 2:
		config.decks[pid] = deck.cards.duplicate()
		config.sideboards[pid] = deck.sideboard.duplicate()
	return config


func _window(size: Vector2i, on: bool) -> void:
	UprightMode.set_mode(UprightMode.WHEN_UPRIGHT if on else UprightMode.OFF)
	get_window().size = size
	get_window().content_scale_size = UprightMode.LANDSCAPE
	await get_tree().process_frame


## A match at [param size] after its first duel, its window up.
func _match_at(size: Vector2i, on := true, owner := false) -> MatchScreen:
	await _window(size, on)
	var run: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	run.config = _config()
	run.reports_to_owner = owner
	add_child_autofree(run)
	await get_tree().process_frame
	run.state.record(0)
	run._show_window()
	await get_tree().process_frame
	await get_tree().process_frame
	return run


func _canvas() -> Rect2:
	return get_viewport().get_visible_rect()


static func _px_per_mm(size: Vector2i) -> float:
	var inches := 10.0 if size == TABLET else 6.0
	return Vector2(size).length() / (inches * 25.4)


func _buttons(run: MatchScreen) -> Array[Button]:
	var out: Array[Button] = []
	for node in run._window.find_children("*", "Button", true, false):
		if (node as Button).is_visible_in_tree():
			out.append(node)
	return out


func _check_upright(run: MatchScreen, size: Vector2i, label: String) -> void:
	var canvas := _canvas()
	var scale := float(size.x) / canvas.size.x
	var window := run._window.get_global_rect()
	assert_true(canvas.encloses(window), "%s: the window on the canvas %s" % [label, window])
	assert_lt(canvas.end.y - window.end.y, MatchScreen.UPRIGHT_FOOT + 1.0, label + ": at the foot")
	var buttons := _buttons(run)
	assert_gt(buttons.size(), 0, label)
	for i in buttons.size():
		var r := buttons[i].get_global_rect()
		assert_true(window.encloses(r), "%s: %s in the window" % [label, buttons[i].text])
		assert_gte(r.size.y * scale / _px_per_mm(size), 6.0, "%s: %s at least 6 mm tall" % [label, buttons[i].text])
		assert_gte(r.size.x, 200.0, label + ": a wide target")
		if i > 0:
			var above := buttons[i - 1].get_global_rect()
			assert_gte(r.position.y, above.end.y - 0.5, "%s: %s under %s" % [label, buttons[i].text, buttons[i - 1].text])


# ----------------------------------------------------------- upright --

func test_the_match_windows_fit_every_size_upright() -> void:
	for size in PHONES + [TABLET]:
		var label := "%dx%d" % [size.x, size.y]
		var run := await _match_at(size)
		assert_true(run._upright, label + ": the match upright")
		assert_eq(get_window().content_scale_size, UprightMode.canvas_for(size), label)
		assert_not_null(run._window.find_child("UprightButtons", true, false), label + ": stacked")
		_check_upright(run, size, label)
		assert_eq(_buttons(run).size(), 5, label + ": two Sideboard..., Edit deck..., Continue match, Quit match")
		# THE SIDEBOARD WINDOW fills the canvas.
		run._open_sideboard(0)
		await get_tree().process_frame
		await get_tree().process_frame
		var canvas := _canvas()
		var board := run._sb_dialog.get_global_rect()
		assert_true(canvas.encloses(board), "%s: the Sideboard window on the canvas %s" % [label, board])
		assert_gt(board.size.x, canvas.size.x * 0.85, label + ": the canvas's width")
		var done := run._sb_done.get_global_rect()
		assert_true(board.encloses(done), label + ": Done in the window")
		assert_gte(done.size.y, MatchScreen.UPRIGHT_BUTTON - 0.5, label + ": Done a finger tall")
		assert_gt(done.size.x, board.size.x * 0.6, label + ": Done across the foot")
		var piles := run._sb_columns.get_children()
		assert_eq(piles.size(), 2)
		var left := (piles[0] as Control).get_global_rect()
		var right := (piles[1] as Control).get_global_rect()
		assert_false(left.grow(-0.5).intersects(right.grow(-0.5)), label + ": the piles side by side")
		assert_true(board.encloses(left) and board.encloses(right), label + ": the piles in the window")
		var holder := run._sb_preview.get_parent() as Control
		assert_lte(holder.get_global_rect().end.y, left.position.y + 0.5, label + ": the card over the piles")
		for line in run._sb_columns.find_children("*", "Button", true, false):
			assert_gte((line as Control).size.y, MatchScreen.UPRIGHT_LINE - 0.5, label + ": a line a finger tall")
		run._close_sideboard()
		await get_tree().process_frame
		run.free()
		await get_tree().process_frame


func test_the_last_window_stands_at_the_foot_too() -> void:
	var run := await _match_at(PHONES[1])
	run.state.record(0)
	run._show_window()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(run.state.is_over())
	_check_upright(run, PHONES[1], "the match decided")
	assert_eq(_buttons(run).size(), 1, "OK alone")


func test_a_resumed_match_claims_the_upright_canvas() -> void:
	var first := await _match_at(SIDEWAYS, true)
	var taken := MatchSaves.match_from_json(first.snapshot())
	first.free()
	await _window(PHONES[0], true)
	var again: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	again.resume_from = taken
	add_child_autofree(again)
	await get_tree().process_frame
	assert_true(again._upright, "taken up upright")
	assert_true(UprightMode.is_upright_canvas(get_window()))
	again._show_window()
	await get_tree().process_frame
	await get_tree().process_frame
	_check_upright(again, PHONES[0], "resumed")


func test_an_owners_match_follows_its_duel_and_claims_nothing() -> void:
	# A Gauntlet round's match: its duel claims the canvas (the duel is
	# upright wherever it is played), and the match's window follows it.
	var run := await _match_at(PHONES[0], true, true)
	assert_true(UprightMode.is_upright_canvas(get_window()), "the round's duel claims the canvas")
	assert_true(run._upright, "the match follows it")
	_check_upright(run, PHONES[0], "an owner's match")
	# Its owner lets the duel go, as the Gauntlet's windows do: the match
	# follows the canvas back, and claims nothing of its own on a turn.
	run.duel_on_table().let_go_upright()
	UprightMode.release(get_window(), true)
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(run._upright, "sideways with its owner")
	assert_null(run._window.find_child("UprightButtons", true, false), "its window built sideways")
	get_window().size = PHONES[1]
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "nothing claims on a turn")


# ------------------------------------------- turning, and the switch off --

## [param got] is [param want] to the half pixel the base was measured to.
func _same(got: Rect2, want: Rect2, label: String) -> void:
	assert_true(absf(got.position.x - want.position.x) <= 0.5 and absf(got.position.y - want.position.y) <= 0.5
		and absf(got.size.x - want.size.x) <= 0.5 and absf(got.size.y - want.size.y) <= 0.5,
		"%s: %s, was %s" % [label, got, want])


func _check_sideways(run: MatchScreen, size: Vector2i, label: String) -> void:
	var window := run._window.get_global_rect()
	var skin := GameSkin.is_worn()
	_same(window, Rect2(330 if skin else 300, WINDOW_Y[size], 620 if skin else 680, 200),
		label + ": the between-duels window as it was")
	var buttons := _buttons(run)
	for button in buttons:
		assert_almost_eq(button.get_global_rect().position.y, buttons[0].get_global_rect().position.y,
			0.5, label + ": the buttons in one row")
	assert_null(run._window.find_child("UprightButtons", true, false), label)


func test_switch_off_or_sideways_the_match_windows_are_as_they_were() -> void:
	for case in [[SIDEWAYS, false], [SIDEWAYS, true], [Vector2i(720, 1280), false]]:
		var size: Vector2i = case[0]
		var label := "%dx%d switch %s" % [size.x, size.y, "on" if case[1] else "off"]
		var run := await _match_at(size, case[1])
		assert_false(run._upright, label)
		assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, label)
		_check_sideways(run, size, label)
		run._open_sideboard(0)
		await get_tree().process_frame
		await get_tree().process_frame
		_same(run._sb_dialog.get_global_rect(), Rect2(220, SIDEBOARD_Y[size], 841, 470), label + ": Sideboard as it was")
		run.free()
		await get_tree().process_frame


func test_turning_with_the_windows_open_builds_them_again() -> void:
	var run := await _match_at(SIDEWAYS, true)
	run._open_sideboard(1)
	await get_tree().process_frame
	run.move_one(1, String(run.config.decks[1][0]), true)
	get_window().size = PHONES[1]
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(run._upright, "turned upright")
	assert_not_null(run._window.find_child("UprightButtons", true, false), "the window built upright")
	assert_true(run._sideboard_open(), "the Sideboard window still open")
	assert_eq(run._sb_pid, 1, "for the same seat")
	assert_true(_canvas().encloses(run._sb_dialog.get_global_rect()), "and on the canvas")
	assert_true(run._sb_done.disabled, "the deck still one short")
	assert_eq(get_viewport().gui_get_focus_owner(), run._sb_done, "the keys on Done")
	get_window().size = SIDEWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(run._upright, "turned back")
	_check_sideways(run, SIDEWAYS, "turned back")
	_same(run._sb_dialog.get_global_rect(), Rect2(220, 165, 841, 470), "Sideboard as it was")
	assert_true(run._sb_done.disabled, "still one short sideways")
