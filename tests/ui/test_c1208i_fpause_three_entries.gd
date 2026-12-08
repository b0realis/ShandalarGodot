extends GutTest
## THE PAUSE WINDOW: THREE ENTRIES EVERYWHERE (the owner, 2026-12-08;
## [DuelPause], [member DuelScreen.pause_leave]).
##
## The owner, on a photo of the window in Magic Battle: *"we have redundant
## buttons no?"* — five entries, and in a Gauntlet `Exit duel` and `Return
## to main menu` asked the same question and went to the same place, in an
## adventure `Exit duel` was `Concede` under another name. Pick B left four;
## then, the same day: *"I still think we dont need immediate exit game
## button. 3 is enough?"* Now every duel shows `Return to game`, `Concede
## duel` and ONE leave named for where it goes: `Quit to battle menu` in
## Magic Battle (its duels and its matches), `Quit to main menu` in the
## Gauntlet and every adventure duel; over a test `Return to game`, `Restart
## test`, `Quit and edit` (*"In test hands modify edit test to Quit and
## edit"*, the same day). No `Exit game` anywhere: its quit door is still
## reached, by the game window's close and by `QUIT` sent to the screen.
## Each button keeps the road and the question it had. A LAN table's are in
## `test_c1208i_fpause_lan.gd`, a sub-battle's in `test_c1208i_fpause_subbattle.gd`.
##
## Nothing here presses a door that changes the scene: that would replace
## the test runner's own scene. Such a door is read off the window instead.

const MAGIC_BATTLE: Array[String] = ["Return to game", "Concede duel", "Quit to battle menu"]
const FROM_TITLE: Array[String] = ["Return to game", "Concede duel", "Quit to main menu"]
const TEST: Array[String] = ["Return to game", "Restart test", "Quit and edit"]
const DECK_A := "res://decks/big_green.deck"
const DECK_B := "res://decks/blue_skies.deck"
const WITCH := 1

var _policy := true
var _base: Dictionary = {}


func before_all() -> void:
	var setup := AdventureSetup.new()
	setup.player_name = "Pause Teller"
	setup.color = "green"
	setup.difficulty = 0
	setup.walker = "male"
	setup.seed_text = "1208"
	var record := setup.resolve({})
	var hero := AdventurePlayer.begin(record, AdventureSetup.make_world(record))
	_base = JSON.parse_string(JSON.stringify(hero.to_dict()))


func before_each() -> void:
	_policy = get_tree().auto_accept_quit


func after_each() -> void:
	Ironman.duel_held = false
	get_viewport().gui_release_focus()
	await _frames(2)
	get_tree().auto_accept_quit = _policy


func _frames(count := 2) -> void:
	for i in count:
		await get_tree().process_frame


# ------------------------------------------------------------- helpers --

func _duel(config: DuelConfig) -> DuelScreen:
	config.pace = 1000.0
	config.rng_seed = 120801
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	duel.config = config
	add_child_autofree(duel)
	await _frames()
	return duel


func _match() -> MatchScreen:
	var runner: MatchScreen = load("res://game/match_screen.tscn").instantiate()
	var config := DuelConfig.hotseat_default()
	config.best_of = 3
	config.rng_seed = 4242
	runner.config = config
	add_child_autofree(runner)
	await _frames()
	return runner


func _gauntlet() -> GauntletScreen:
	var screen: GauntletScreen = load("res://game/duel/gauntlet_screen.tscn").instantiate()
	var config := DuelConfig.hotseat_default()
	config.rng_seed = 90210
	screen.config = config
	screen.opponent_paths = [DECK_A, DECK_B] as Array[String]
	screen.options.best_of = 3
	screen.options.ante = false
	screen.options.your_deck = DECK_A
	add_child_autofree(screen)
	await _frames()
	return screen


func _adventure() -> WorldDuels:
	var player := AdventurePlayer.from_dict(JSON.parse_string(JSON.stringify(_base)))
	player.monsters = []
	player.monster_timer = 4   # never a special meeting
	player.cards = []
	for card_name in ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
			"Forest", "Forest", "Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Grizzly Bears",
			"Grizzly Bears", "Grizzly Bears", "Giant Growth", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	player.current_deck = 0
	var meeting := CreatureMeeting.meet(player, WITCH, 1)
	var host := Control.new()
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(host)
	var held := WorldDuels.host(host, CreatureMeeting.duel_config(player, meeting), "Witch")
	await _frames()
	return held


## The Pause window opened on [param duel], its buttons as built, in place
## order.
func _open(duel: DuelScreen) -> Array[Button]:
	duel._open_pause()
	await _frames(1)
	var out: Array[Button] = []
	if not duel.is_paused():
		return out
	for child in duel._pause_menu._board.get_children():
		if child is Button:
			out.append(child as Button)
	return out


func _texts(buttons: Array[Button]) -> Array[String]:
	var out: Array[String] = []
	for button in buttons:
		out.append(button.text)
	return out


## Exactly [param labels], three of them in place order, and no `Exit
## game` among them (the owner, 2026-12-08: *"3 is enough"*).
func _three(buttons: Array[Button], labels: Array[String], what: String) -> void:
	assert_eq(buttons.size(), 3, "%s: three buttons" % what)
	assert_eq(_texts(buttons), labels, "%s: the three, in place order" % what)
	assert_false(_texts(buttons).has("Exit game"), "%s: no Exit game" % what)


## What the window answers, read instead of acted on.
func _recorded(duel: DuelScreen) -> Array[int]:
	var seen: Array[int] = []
	duel._pause_menu.chosen.disconnect(duel._on_pause_chosen)
	duel._pause_menu.chosen.connect(func(action: int) -> void: seen.append(action))
	return seen


func _press(buttons: Array[Button], label: String) -> void:
	for button in buttons:
		if button.text == label:
			button.pressed.emit()
			return
	fail_test("no '%s' button" % label)


func _question(duel: DuelScreen) -> String:
	if not duel.leave_question_open():
		return ""
	var out := ""
	for label in duel._leave_dialog.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func _cancel(duel: DuelScreen) -> void:
	duel._cancel_leave()
	await _frames(1)


## Every label fits its place, with the skin and without (CI has none), and
## no two buttons overlap or leave the board.
func _laid_out(buttons: Array[Button]) -> void:
	assert_eq(buttons.size(), DuelPause.BUTTON_RECTS.size(), "one place per entry")
	for i in buttons.size():
		var button := buttons[i]
		var rect: Rect2 = DuelPause.BUTTON_RECTS[i]
		assert_true(button.get_combined_minimum_size().x <= rect.size.x,
			"'%s' needs %.0f px, its place is %.0f" % [button.text, button.get_combined_minimum_size().x, rect.size.x])
		var drawn := button.get_rect()
		assert_true(drawn.position.x >= 0 and drawn.end.x <= VersusPanel.SPLASH.x and drawn.end.y <= VersusPanel.SPLASH.y,
			"'%s' stays on the board (%s)" % [button.text, str(drawn)])
		for j in range(i + 1, buttons.size()):
			assert_false(drawn.intersects(buttons[j].get_rect()),
				"'%s' and '%s' do not overlap" % [button.text, buttons[j].text])


func _key(keycode: Key, shift := false) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.shift_pressed = shift
		key.pressed = pressed
		get_viewport().push_input(key)
	await _frames(2)


func _focused() -> String:
	var owner := get_viewport().gui_get_focus_owner()
	return (owner as Button).text if owner is Button else str(owner)


## THE FOCUS WALK over [param labels] (in place order): `Return to game`
## first; Up and Down cross between the two rows and wrap (the top leads to
## the middle row's left); Right and Left across the middle row only, the
## lone top entry staying put; Tab and Shift+Tab round the three — and
## never off the window.
func _walk(duel: DuelScreen, labels: Array[String]) -> void:
	var menu: Control = duel._pause_menu
	assert_eq(_focused(), labels[0], "the harmless entry holds the keys")
	var steps := [
		[KEY_DOWN, false, 1], [KEY_DOWN, false, 0], [KEY_RIGHT, false, 0], [KEY_LEFT, false, 0],
		[KEY_UP, false, 1], [KEY_UP, false, 0], [KEY_DOWN, false, 1], [KEY_RIGHT, false, 2],
		[KEY_RIGHT, false, 1], [KEY_LEFT, false, 2], [KEY_DOWN, false, 0], [KEY_DOWN, false, 1],
		[KEY_RIGHT, false, 2], [KEY_UP, false, 0], [KEY_TAB, false, 1], [KEY_TAB, false, 2],
		[KEY_TAB, false, 0], [KEY_TAB, true, 2], [KEY_TAB, true, 1], [KEY_TAB, true, 0],
	]
	var at := 0
	for step in steps:
		await _key(step[0], step[1])
		var owner := get_viewport().gui_get_focus_owner()
		assert_true(owner != null and menu.is_ancestor_of(owner),
			"%s%s from '%s' stays in the window" % ["Shift+" if step[1] else "",
				OS.get_keycode_string(step[0]), labels[at]])
		assert_eq(_focused(), labels[step[2]], "%s%s from '%s'" % ["Shift+" if step[1] else "",
			OS.get_keycode_string(step[0]), labels[at]])
		at = step[2]


# ======================================== Magic Battle: a single duel ==

func test_magic_battle_shows_quit_to_battle_menu_and_no_main_menu_or_exit_game() -> void:
	var duel := await _duel(DuelConfig.vs_ai_default(AiProfile.wizard()))
	assert_eq(duel.pause_leave, DuelPause.Action.EXIT_DUEL, "the default is Magic Battle's")
	var buttons := await _open(duel)
	_three(buttons, MAGIC_BATTLE, "Magic Battle")
	assert_eq(duel._pause_menu.button_labels(), PackedStringArray(MAGIC_BATTLE))
	_laid_out(buttons)
	await _walk(duel, MAGIC_BATTLE)
	# Its leave is the EXIT_DUEL road — the battle-setup screen at once, as
	# `Exit duel` went (a free duel asks nothing).
	var seen := _recorded(duel)
	_press(buttons, "Quit to battle menu")
	assert_eq(seen, [int(DuelPause.Action.EXIT_DUEL)] as Array[int])
	assert_eq(duel.leave_question, "", "control: a free duel's leave asks nothing, as before")
	assert_false(duel._pause_menu.press("Quit to main menu"), "the main menu is one click from Magic Battle")
	assert_false(duel._pause_menu.press("Return to main menu"))
	assert_false(duel._pause_menu.press("Exit game"), "no button quits the game (2026-12-08)")
	assert_false(duel._pause_menu.press("Exit duel"))
	assert_eq(seen.size(), 1, "and none of those answered anything")


func test_magic_battle_concede_and_return_to_game_are_as_they_were() -> void:
	var duel := await _duel(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var g := duel.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	var buttons := await _open(duel)
	_press(buttons, "Return to game")
	assert_false(duel.is_paused(), "Return to game closes it")
	buttons = await _open(duel)
	_press(buttons, "Concede duel")
	assert_false(duel.is_paused())
	assert_not_null(duel._concede_dialog, "Concede asks first")
	assert_false(g.game_over, "nothing given up yet")
	duel._cancel_concede()
	await _frames(1)


# ============================================== Magic Battle: a match ==

func test_a_magic_battle_match_quits_to_battle_menu_after_its_question() -> void:
	var runner := await _match()
	var duel := runner._duel
	assert_eq(runner.pause_leave, DuelPause.Action.EXIT_DUEL, "a match from Magic Battle")
	assert_eq(duel.pause_leave, DuelPause.Action.EXIT_DUEL, "handed to its duel")
	var buttons := await _open(duel)
	_three(buttons, MAGIC_BATTLE, "a match")
	_laid_out(buttons)
	await _walk(duel, MAGIC_BATTLE)
	_press(buttons, "Quit to battle menu")
	assert_false(duel.is_paused(), "the window closes to ask")
	assert_string_contains(_question(duel), MatchScreen.LEAVE_QUESTION,
		"the match's own question: its record is lost, back to Magic Battle")
	await _cancel(duel)
	assert_true(is_instance_valid(runner._duel) and runner._duel == duel, "Cancel: the match plays on")


# ============================================================ Gauntlet ==

func test_a_gauntlet_duel_quits_to_main_menu_after_the_runs_question() -> void:
	var screen := await _gauntlet()
	var duel := screen._match._duel
	assert_eq(screen._match.pause_leave, DuelPause.Action.MAIN_MENU, "the Gauntlet says so")
	assert_eq(duel.pause_leave, DuelPause.Action.MAIN_MENU, "and its match hands it on")
	var buttons := await _open(duel)
	# One leave: Exit duel asked the same and went the same way.
	_three(buttons, FROM_TITLE, "a Gauntlet")
	_laid_out(buttons)
	await _walk(duel, FROM_TITLE)
	_press(buttons, "Quit to main menu")
	var asked := _question(duel)
	assert_string_contains(asked, "Quit the gauntlet?", "the run's question")
	assert_string_contains(asked, "round 1")
	assert_true(duel._leave_to_menu, "the MAIN_MENU road: a yes ends the run for the title")
	await _cancel(duel)
	assert_true(is_instance_valid(screen._match), "Cancel: the run goes on")


# ======================================================= an adventure ==

func test_an_adventure_duel_quits_to_main_menu_after_its_question() -> void:
	var held := await _adventure()
	var duel := held.duel
	assert_eq(duel.pause_leave, DuelPause.Action.MAIN_MENU, "the adventure says so")
	var buttons := await _open(duel)
	# One leave: Exit duel was Concede under another name.
	_three(buttons, FROM_TITLE, "an adventure")
	_laid_out(buttons)
	await _walk(duel, FROM_TITLE)
	_press(buttons, "Concede duel")
	assert_not_null(duel._concede_dialog, "Concede asks, as before")
	duel._cancel_concede()
	await _frames(1)
	buttons = await _open(duel)
	_press(buttons, "Quit to main menu")
	assert_string_contains(_question(duel), WorldDuels.MENU % "Witch",
		"left unfinished, back to the save made as the meeting began")
	watch_signals(held)
	duel._confirm_leave()
	assert_signal_emitted(held, "abandoned", "a yes leaves the adventure, nothing saved")
	assert_false(held.conceded, "and concedes nothing")


func test_an_adventure_duel_over_and_under_ironman_keeps_its_questions() -> void:
	var held := await _adventure()
	var duel := held.duel
	# Ironman, the duel under way: Quit to main menu asks first, and so does
	# the quit door, in its own words.
	Ironman.duel_held = true
	var buttons := await _open(duel)
	_three(buttons, FROM_TITLE, "under Ironman")
	_press(buttons, "Quit to main menu")
	assert_true(duel._leave_to_menu and not duel._leave_to_quit, "Ironman: Quit to main menu asks first")
	await _cancel(duel)
	buttons = await _open(duel)
	assert_true(duel.is_paused(), "control: the window is up again")
	# No button sends QUIT since 2026-12-08: the action straight to the screen.
	duel._on_pause_chosen(DuelPause.Action.QUIT)
	assert_false(duel.is_paused(), "the window closes to ask")
	assert_true(duel._leave_to_quit, "Ironman: the quit door asks first")
	assert_string_contains(_question(duel), WorldDuels.QUIT_ASKS)
	await _cancel(duel)
	Ironman.duel_held = false
	# A duel already over: its result stands, and the question says so.
	held._questions_over(0)
	buttons = await _open(duel)
	_three(buttons, FROM_TITLE, "a duel already over")
	_press(buttons, "Quit to main menu")
	assert_string_contains(_question(duel), WorldDuels.MENU_OVER)
	await _cancel(duel)


# =========================================================== Test hands ==

func test_a_test_shows_restart_and_quit_and_edit_which_goes_back_to_the_bench() -> void:
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.player_names[0] = "Tester"
	var duel := await _duel(config.for_test(DuelPosition.new(), 99))
	# Whatever a holder said, a test leaves by Quit and edit.
	duel.pause_leave = DuelPause.Action.MAIN_MENU
	var buttons := await _open(duel)
	# Its Return to main menu went with pick B, its Exit game the same day,
	# and its Edit test reads Quit and edit.
	_three(buttons, TEST, "a test")
	assert_false(duel._pause_menu.press("Edit test"), "the old label is gone")
	_laid_out(buttons)
	await _walk(duel, TEST)
	var next: Array = []
	duel.handed_over.connect(func(screen: Control) -> void: next.append(screen))
	_press(buttons, "Quit and edit")
	assert_eq(next.size(), 1, "Quit and edit hands over")
	if next.size() == 1:
		assert_true(next[0] is TestHandsScreen, "to the Test hands bench")
		(next[0] as Node).queue_free()
	await _frames()
