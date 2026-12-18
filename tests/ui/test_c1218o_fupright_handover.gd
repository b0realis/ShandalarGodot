extends GutTest
## THE UPRIGHT CANVAS ACROSS A HAND-OVER (the bug campaign of 2026-12-18,
## hupright-2 and hupright-8; [UprightMode]). Where the next screen is
## added before the old one leaves — Magic Battle's `Go!` and `Resume
## match`, a match's next duel, `Restart test` — the old screen's release
## comes after the new screen's claim: it must not turn the canvas
## sideways, nor tell a phone to hold itself sideways, under the upright
## screen. Where a duel leaves for a screen with no upright layout — `Quit
## and edit`'s Test hands, a holder such as the adventure's world screen —
## the canvas goes sideways at once, not 0.15 s later; and a duel the tree
## swaps for the title still waits for the title's claim (no flicker).

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")

const PHONE := Vector2i(720, 1280)

var fx: Fixture
## Every canvas the window was given while watched.
var _seen: Array[Vector2i] = []
var _watching := false


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	fx = Fixture.new(self)
	fx.save()
	_seen.clear()


func after_each() -> void:
	_unwatch()
	var shown := get_tree().current_scene
	if shown != null:
		shown.free()
		get_tree().current_scene = null
	SetupScreen.forget_choices()
	await fx.restore()
	ShellMusic.stop()
	await get_tree().process_frame


func _phone() -> void:
	fx.switch(true)
	await fx.turn(PHONE)
	get_window().content_scale_size = UprightMode.LANDSCAPE


func _watch() -> void:
	_seen.clear()
	_watching = true
	get_window().size_changed.connect(_on_size_changed)


func _unwatch() -> void:
	_watching = false
	if get_window().size_changed.is_connected(_on_size_changed):
		get_window().size_changed.disconnect(_on_size_changed)


func _on_size_changed() -> void:
	if _watching:
		_seen.append(get_window().content_scale_size)


## Past the release's wait, and a little more.
func _past_the_wait() -> void:
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.15).timeout
	await get_tree().process_frame


func _sideways_seen() -> int:
	return _seen.count(UprightMode.LANDSCAPE)


func _never_sideways(label: String) -> void:
	assert_eq(_sideways_seen(), 0, "%s: the canvas never went sideways (seen %s)" % [label, _seen])
	assert_true(UprightMode.is_upright_canvas(get_window()), label + ": the canvas is upright")
	assert_true(UprightMode.sensor_follows, label + ": a phone is still told to follow the sensor")


## A test duel on the pictures' board, the scene of the tree.
func _scene_duel() -> DuelScreen:
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	duel.config = DuelConfig.vs_ai_default(AiProfile.wizard()).for_test(Fixture.board(), 6060)
	duel.config.pace = 1000.0
	get_tree().root.add_child(duel)
	get_tree().current_scene = duel
	await wait_process_frames(3)
	return duel


func _battle() -> SetupScreen:
	var battle: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	get_tree().root.add_child(battle)
	get_tree().current_scene = battle
	await wait_process_frames(2)
	return battle


func _match_config() -> DuelConfig:
	var config := DuelConfig.hotseat_default()
	config.best_of = 3
	config.rng_seed = 31337
	var deck := DeckList.load_file("res://decks/white_knights.deck", true)
	for pid in 2:
		config.decks[pid] = deck.cards.duplicate()
	return config


# ------------------------------------- a claim before the release (hupright-2) --

func test_go_from_magic_battle_keeps_the_canvas_upright() -> void:
	await _phone()
	var battle := await _battle()
	assert_true(battle._upright, "control: Magic Battle upright")
	_watch()
	(battle._action_row.get_child(1) as Button).pressed.emit()
	await _past_the_wait()
	var duel := get_tree().current_scene as DuelScreen
	assert_not_null(duel, "Go! started the duel")
	_never_sideways("Go!")
	if duel != null:
		assert_true(duel.upright_on(), "the duel stands upright")


func test_resume_match_keeps_the_canvas_upright() -> void:
	var first: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	first.config = _match_config()
	add_child(first)
	await get_tree().process_frame
	first.state.record(0)
	var taken := MatchSaves.match_from_json(first.snapshot())
	first.free()
	await _phone()
	var battle := await _battle()
	assert_true(battle._upright, "control: Magic Battle upright")
	_watch()
	battle._resume_match(taken)
	await _past_the_wait()
	var run := get_tree().current_scene as MatchScreen
	assert_not_null(run, "the match taken up")
	_never_sideways("Resume match")
	if run != null:
		run.keeps_save = false
		assert_true(run._upright, "the match stands upright")


func test_a_matchs_next_duel_keeps_the_canvas_upright() -> void:
	await _phone()
	var run: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	run.config = _match_config()
	add_child_autofree(run)
	await wait_process_frames(3)
	var first := run.duel_on_table()
	assert_not_null(first, "control: the first duel")
	assert_true(first != null and first.upright_on(), "control: upright")
	_watch()
	run._next_duel()
	await _past_the_wait()
	var second := run.duel_on_table()
	assert_true(second != null and second != first, "the next duel is on the table")
	_never_sideways("the next duel")
	if second != null:
		assert_true(second.upright_on(), "the next duel stands upright")


func test_restart_test_keeps_the_canvas_upright() -> void:
	await _phone()
	var duel := await _scene_duel()
	assert_true(duel.upright_on(), "control: the test duel upright")
	_watch()
	duel.restart_test()
	await _past_the_wait()
	var again := get_tree().current_scene as DuelScreen
	assert_true(again != null and again != duel, "the same test again")
	_never_sideways("Restart test")
	if again != null:
		assert_true(again.upright_on(), "the test again stands upright")


# ------------------------------------- leaving for a sideways screen (hupright-8) --

func test_quit_and_edit_turns_the_canvas_sideways_at_once() -> void:
	await _phone()
	var duel := await _scene_duel()
	assert_true(duel.upright_on(), "control: the test duel upright")
	duel.edit_test()
	await get_tree().process_frame
	var bench := get_tree().current_scene
	assert_eq(bench.scene_file_path, "res://game/test_hands_screen.tscn", "control: Test hands")
	assert_false(is_instance_valid(duel), "control: the duel has gone")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE,
		"Test hands is drawn sideways from its first frame")
	assert_false(UprightMode.sensor_follows, "a phone is told to hold itself sideways")


func test_a_duel_its_sideways_holder_drops_lets_the_canvas_go_at_once() -> void:
	# The adventure's world screen, the lobby: a holder with no upright
	# layout drops the duel it held.
	await _phone()
	await fx.open()
	assert_true(fx.screen.upright_on(), "control: upright")
	fx.screen.queue_free()
	await get_tree().process_frame
	assert_false(is_instance_valid(fx.screen), "control: the duel has gone")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "sideways at once")
	assert_false(UprightMode.sensor_follows, "a phone is told to hold itself sideways")


func test_end_of_duel_to_the_title_still_waits_for_the_title() -> void:
	await _phone()
	var duel := await _scene_duel()
	assert_true(duel.upright_on(), "control: upright")
	_watch()
	get_tree().change_scene_to_file("res://game/main.tscn")
	await _past_the_wait()
	var title := get_tree().current_scene
	assert_true(title is MainScreen, "control: the title")
	_never_sideways("the duel to the title")


func test_switch_off_a_duel_leaving_changes_nothing() -> void:
	fx.switch(false)
	await fx.turn(PHONE)
	await fx.open()
	assert_false(fx.screen.upright_on(), "control: off, sideways")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE)
	_watch()
	fx.screen.queue_free()
	await _past_the_wait()
	assert_eq(_seen.count(UprightMode.LANDSCAPE), _seen.size(), "never anything but sideways: %s" % [_seen])
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE)
	assert_false(UprightMode.sensor_follows, "sideways, as ever")
