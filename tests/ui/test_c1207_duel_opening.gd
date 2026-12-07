extends GutTest
## THE OPENING SHUFFLE AND THE WAYS OUT (bug campaign 2026-12-07, duel
## fixer).
##
##  * F1 — a Pause window opened while the row of card backs was out let
##    the row run to its end under it, and the coin toss then played behind
##    the window (the c12 h4-8 bug again). Now the window holds the row as
##    it holds the toss, and the coin waits for the window to close.
##  * F2 — a LAN table with Shuffle animation on opened silent: the sound
##    was left to the row, and only the local duel ran the row. Now the LAN
##    table runs the row and its sound as the local duel does.
##  * F3 — Test hands with Shuffle animation on began silent (a test has no
##    opening, so no row). Now a test begins with the sound either way.
##  * ironman 2 — under Ironman, Pause → Quit while a held duel was still
##    being played asked nothing: one click lost the duel. Now it asks the
##    holder's question first; anything else quits at once, as before.
##
## Nothing here quits: the screens' quit is counted instead.

var _had := false
var _saved: Variant = null


## A duel screen that shows the shuffle (headless never does), counts its
## sounds and its quits.
class OpeningScreen:
	extends DuelScreen
	var wanted := true
	var sounds: Array[String] = []
	var quits := 0

	func shuffle_fan_wanted() -> bool:
		return wanted

	func _play_sfx(key: String) -> void:
		sounds.append(key)

	func _quit_game() -> void:
		quits += 1


## A LAN table that shows the shuffle and counts its sounds.
class LanView:
	extends SgDuelView
	var wanted := true
	var sounds: Array[String] = []

	func shuffle_fan_wanted() -> bool:
		return wanted

	func _play_sfx(key: String) -> void:
		sounds.append(key)


func before_each() -> void:
	_had = Settings.has_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	_saved = Settings.get_value(DuelOptions.SHUFFLE_ANIMATION_KEY, null)


func after_each() -> void:
	Ironman.duel_held = false
	if _had:
		Settings.set_value(DuelOptions.SHUFFLE_ANIMATION_KEY, _saved, false)
	else:
		Settings.clear_value(DuelOptions.SHUFFLE_ANIMATION_KEY)
	await get_tree().process_frame


## A duel against the computer, the whole window, its own timer never
## firing in a test.
func _screen(wanted := true) -> OpeningScreen:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
	config.rng_seed = 93100
	var screen := OpeningScreen.new()
	screen.wanted = wanted
	screen.config = config
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(screen)
	await get_tree().process_frame
	await get_tree().process_frame
	return screen


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _text_of(node: Node) -> String:
	var out := ""
	for child in node.find_children("*", "Label", true, false):
		out += (child as Label).text + "\n"
	return out


# ===================================== F1: the Pause window holds the row ==

func test_pause_over_the_row_holds_it_and_the_coin_waits() -> void:
	var screen := await _screen()
	var state := {"done": false}
	var runner := func() -> void:
		await screen._shuffle_before_toss()
		state["done"] = true
	runner.call()
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan, "control: a row is out (both libraries hold cards)")
	if fan == null:
		return
	assert_true("sfx_shuffle" in screen.sounds, "with its sound")
	await _seconds(0.2)
	screen._open_pause()   # Esc / Q / a pad's Start, 0.2 s into the row
	assert_eq(fan.process_mode, Node.PROCESS_MODE_DISABLED, "the row stands still under the Pause window")
	var clock := fan._clock
	await _seconds(ShuffleFan.length() + 0.2)
	assert_true(is_instance_valid(fan) and not fan.is_done(), "the row is still out")
	assert_eq(fan._clock, clock, "not a step further")
	assert_false(state["done"], "and the coin does not come")
	screen._close_pause()
	assert_eq(fan.process_mode, Node.PROCESS_MODE_INHERIT, "closing the window lets it run again")
	var waited := 0.0
	while not state["done"] and waited < 3.0:
		await _seconds(0.05)
		waited += 0.05
	assert_true(state["done"], "the row ends, then the coin")
	assert_false(is_instance_valid(fan), "the row is gone")


func test_a_row_ended_under_the_window_keeps_the_coin_waiting() -> void:
	# The hunter's case: the row reached its end with the window still up
	# (opened on its last frame) — the coin came next, unwaited.
	var screen := await _screen()
	var state := {"done": false}
	var runner := func() -> void:
		await screen._shuffle_before_toss()
		state["done"] = true
	runner.call()
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan)
	if fan == null:
		return
	screen._open_pause()
	fan.advance(ShuffleFan.length() + 0.01)   # its last frame
	for _i in 4:
		await get_tree().process_frame
	assert_false(is_instance_valid(fan), "control: the row is over")
	assert_false(state["done"], "the coin waits for the Pause window")
	screen._close_pause()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_true(state["done"], "and comes once it is closed")


func test_a_row_begun_under_the_window_is_held_from_its_first_frame() -> void:
	var screen := await _screen()
	screen._open_pause()
	screen._run_shuffle_fan()
	var fan := screen.get_node_or_null("ShuffleFan") as ShuffleFan
	assert_not_null(fan)
	if fan == null:
		return
	assert_eq(fan.process_mode, Node.PROCESS_MODE_DISABLED)
	screen._close_pause()
	assert_eq(fan.process_mode, Node.PROCESS_MODE_INHERIT)
	fan.advance(ShuffleFan.length() + 0.01)
	await get_tree().process_frame
	assert_null(screen._fan_overlay, "forgotten once it is done")


func test_without_the_row_the_opening_goes_straight_on() -> void:
	var screen := await _screen(false)
	screen._open_pause()
	var state := {"done": false}
	var runner := func() -> void:
		await screen._shuffle_before_toss()
		state["done"] = true
	runner.call()
	assert_true(state["done"], "no row: nothing to wait for here, as before")
	assert_null(screen.get_node_or_null("ShuffleFan"))
	screen._close_pause()


# ============================== F2: a LAN table shows the shuffle as well ==

func _lan(wanted: bool) -> LanView:
	var referee := SgPracticeMatch.new(42)
	assert_true(referee.game.mulligan_open, "control: the opening is open")
	var room := {"id": "r1", "name": "Table", "seat": 0, "names": ["Azure Fox", "Amber Owl"],
		"revision": 1, "ready": [true, true], "connected": [true, true], "game": referee.view(0),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	add_child_autofree(viewport)
	var view := LanView.new()
	view.wanted = wanted
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.present(room, true, false)
	await get_tree().process_frame
	return view


func test_a_lan_table_shows_the_row_with_its_sound() -> void:
	var view: LanView = await _lan(true)
	assert_eq(view.sounds.count("sfx_shuffle"), 0, "the sound waits for the row, after Go!")
	view._intro_overlay.go_pressed.emit()   # the player's Go!
	await get_tree().process_frame
	var fan := view.find_child("ShuffleFan", true, false) as ShuffleFan
	assert_not_null(fan, "the row is out")
	assert_eq(view.sounds.count("sfx_shuffle"), 1, "with its sound, once")
	assert_false(is_instance_valid(view._network_opening), "the opening window waits for the row")
	var waited := 0.0
	while is_instance_valid(fan) and waited < 3.0:
		await _seconds(0.05)
		waited += 0.05
	await get_tree().process_frame
	assert_false(is_instance_valid(fan), "the row is gathered")
	assert_true(is_instance_valid(view._network_opening), "then the opening window")
	assert_eq(view.sounds.count("sfx_shuffle"), 1, "and no second sound")


func test_a_lan_table_without_the_row_keeps_its_sound() -> void:
	var view: LanView = await _lan(false)
	assert_eq(view.sounds.count("sfx_shuffle"), 1, "the sound as the table opens, as before")
	view._intro_overlay.go_pressed.emit()
	for _i in 3:
		await get_tree().process_frame
	assert_null(view.find_child("ShuffleFan", true, false), "no row")
	assert_true(is_instance_valid(view._network_opening), "the opening window at once")
	assert_eq(view.sounds.count("sfx_shuffle"), 1)


# ============================================ F3: a test has its sound ==

func test_test_hands_begin_with_the_sound_either_way() -> void:
	for wanted in [false, true]:
		var base := DuelConfig.vs_ai_default(AiProfile.wizard())
		base.pace = 1000.0
		var config := base.for_test(DuelPosition.new(), 99)
		var screen := OpeningScreen.new()
		screen.wanted = wanted
		screen.config = config
		add_child_autofree(screen)
		await get_tree().process_frame
		assert_true(config.is_test(), "control: a test")
		assert_eq(screen.sounds.count("sfx_shuffle"), 1,
			"Shuffle animation %s: the test begins with the sound" % ("on" if wanted else "off"))
		screen.queue_free()
		await get_tree().process_frame


func test_a_duel_with_the_row_still_waits_for_it() -> void:
	var screen := await _screen(true)
	assert_eq(screen.sounds.count("sfx_shuffle"), 0, "the sound comes with the row, after the splash")
	var plain := await _screen(false)
	assert_eq(plain.sounds.count("sfx_shuffle"), 1, "without the row, as the duel opens")


# ============================ ironman 2: Quit asks over an Ironman duel ==

const IRONMAN_WORDS := "Return to the main menu? This is Ironman: the duel left unfinished is lost."


func _held(ironman: bool) -> OpeningScreen:
	var screen := await _screen(false)
	screen.leave_title = "Duel"
	screen.leave_question = "Flee from the duel?"
	screen.menu_question = IRONMAN_WORDS
	Ironman.duel_held = ironman
	return screen


func test_quit_asks_first_under_ironman_and_a_yes_quits() -> void:
	var screen := await _held(true)
	watch_signals(screen)
	screen._open_pause()
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_eq(screen.quits, 0, "one click no longer quits")
	assert_false(screen.is_paused(), "the Pause window gives way to the question")
	assert_true(screen.leave_question_open(), "the question is up")
	assert_string_contains(_text_of(screen._leave_dialog), IRONMAN_WORDS, "the holder's own words")
	screen._confirm_leave()
	assert_eq(screen.quits, 1, "a yes quits, as Quit did")
	assert_signal_not_emitted(screen, "menu_confirmed", "it quits; it does not go to the title")
	assert_signal_not_emitted(screen, "leave_confirmed")


func test_quit_cancelled_under_ironman_plays_on() -> void:
	var screen := await _held(true)
	watch_signals(screen)
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	screen._cancel_leave()
	assert_eq(screen.quits, 0)
	assert_false(screen.leave_question_open())
	assert_false(screen.game.game_over, "the duel goes on")
	# The menu's own door afterwards is the menu's, not a quit.
	screen._on_pause_chosen(DuelPause.Action.MAIN_MENU)
	screen._confirm_leave()
	assert_signal_emitted(screen, "menu_confirmed")
	assert_eq(screen.quits, 0)


func test_the_menu_question_up_gives_way_to_quits() -> void:
	var screen := await _held(true)
	watch_signals(screen)
	screen._on_pause_chosen(DuelPause.Action.MAIN_MENU)
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_true(screen.leave_question_open())
	screen._confirm_leave()
	assert_eq(screen.quits, 1, "the question up is Quit's")
	assert_signal_not_emitted(screen, "menu_confirmed")


func test_quit_is_unchanged_without_ironman() -> void:
	var screen := await _held(false)
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_eq(screen.quits, 1, "no Ironman duel: quits at once, as before")
	assert_false(screen.leave_question_open())


func test_quit_is_unchanged_once_the_duel_is_over() -> void:
	var screen := await _held(true)
	screen.game.concede(1)
	assert_true(screen.game.game_over, "control: decided")
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_eq(screen.quits, 1, "a decided duel is finished and saved by the close, as before")
	assert_false(screen.leave_question_open())


func test_quit_is_unchanged_for_a_duel_nobody_holds() -> void:
	var screen := await _screen(false)
	Ironman.duel_held = true
	screen._on_pause_chosen(DuelPause.Action.QUIT)
	assert_eq(screen.quits, 1, "no holder's question: quits at once")
