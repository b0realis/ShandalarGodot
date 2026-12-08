extends GutTest
## THE PAUSE WINDOW — `Q` / `Esc` during a duel ([DuelPause], and the block
## comment in `game/duel/duel_screen.gd`).
##
## The owner's playtest, 2026-09-03: *"When a player types Q or ESC keys
## during a duel, a menu should pop up with buttons: concede the duel (you
## lost), exit duel (return to duel config), return to main menu, exit
## game"*; then *"And another button: return to game. Pressing Q or ESC
## again would close the menu. The menu should be named Pause on top!"*;
## and *"This Q or ESC button menu should reuse the brown portraits window
## with buttons on the bottom."*
##
## THE TWO THINGS MOST LIKELY TO ROT are pinned hardest here: the Esc
## PRECEDENCE (Esc was given a job on 2026-09-02 and must keep it — see
## `tests/ui/test_cancel_contract.gd`), and the promise the word "Pause"
## makes about time. A player who opens this, walks away, and comes back to
## find the AI has taken three turns would have been given the opposite of
## what the word means.

var screen: DuelScreen


func before_each() -> void:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]   # seat 1 is the opponent
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	# OUR OWN MAIN PHASE — where a player stands when they cast a sorcery,
	# and since 2026-09-09 where the hand insists on standing: it asks the
	# engine whether the step allows the cast before it opens a chain at
	# all (`DuelScreen._click_hand_card`). A duel begins in turn one's
	# UPKEEP, so the sorceries below used to open their windows from a
	# moment that could never have cast them.
	var g: MtgGame = screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))


func after_each() -> void:
	Controls.reset()   # the rebinding tests below leave the map as they found it


func _send_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	screen._unhandled_key_input(ev)


## A controller button — these arrive through `_unhandled_input`, not
## the key handler (the engine's split, and [Controls]'s reason for the
## second override in `duel_screen.gd`).
func _send_pad(button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	screen._unhandled_input(ev)


func _give(card_name: String) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(CardRegistry.get_card(card_name),
		g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	inst.zone = Mtg.Zone.HAND
	g.players[0].hand.append(inst)
	return inst


# ================================================== the window itself --

func test_it_is_titled_pause_and_carries_the_owners_three_entries() -> void:
	# The owner, 2026-12-08: pick B (one leave named for where it goes),
	# then *"3 is enough"* (no Exit game). [constant DuelPause.ENTRIES] is
	# each action's label; `Exit game` stays there as the quit question's
	# title, with no button. A test's leave reads `Quit and edit` (the
	# owner, the same day).
	assert_eq(DuelPause.TITLE, "Pause", "the owner's own word, on top")
	assert_eq(DuelPause.ENTRIES, [
		"Return to game",
		"Concede duel",
		"Quit to battle menu",
		"Quit to main menu",
		"Exit game",
	] as Array[String])
	assert_eq(DuelPause.entries_for(DuelPause.Action.EXIT_DUEL), ["Return to game",
		"Concede duel", "Quit to battle menu"] as Array[String], "Magic Battle's three")
	assert_eq(DuelPause.entries_for(DuelPause.Action.MAIN_MENU), ["Return to game",
		"Concede duel", "Quit to main menu"] as Array[String], "a holder's from the title")
	assert_eq(DuelPause.TEST_ENTRIES, ["Return to game", "Restart test", "Quit and edit"] as Array[String],
		"a test's three")
	for leave in [DuelPause.Action.EXIT_DUEL, DuelPause.Action.MAIN_MENU]:
		assert_false(DuelPause.actions_for(leave).has(DuelPause.Action.QUIT), "no button quits the game")
	assert_false(DuelPause.TEST_ACTIONS.has(DuelPause.Action.QUIT), "nor over a test")
	assert_eq(DuelPause.BUTTON_RECTS.size(), 3, "three places")
	assert_eq(DuelPause.entries_for(DuelPause.Action.EXIT_DUEL).size(), DuelPause.BUTTON_RECTS.size(),
		"one rect per entry")
	assert_eq(DuelPause.TEST_ENTRIES.size(), DuelPause.BUTTON_RECTS.size(), "a test's too")
	assert_eq(DuelPause.FOCUS_UP.size(), 3, "a neighbour table for three")
	assert_eq(int(DuelPause.Action.RESUME), 0,
		"the safe one is first, so the reflex press is the harmless one")


func test_every_button_fits_inside_the_marble() -> void:
	# The board is the ART's 500x400 and the buttons are laid out in its
	# own coordinates — a rect that runs off it would be a button the
	# player cannot press.
	for rect in DuelPause.BUTTON_RECTS:
		assert_true(rect.position.x >= 0 and rect.end.x <= VersusPanel.SPLASH.x,
			"%s is inside the board horizontally" % str(rect))
		assert_true(rect.end.y <= VersusPanel.SPLASH.y,
			"%s ends above the bottom edge" % str(rect))
		# ...and below the seat names, which run to the wells' end + 34.
		assert_true(rect.position.y >= VersusPanel.WELLS[0].end.y + 34,
			"%s clears the seat lettering" % str(rect))


func test_it_wears_the_intro_marble_and_not_a_second_copy() -> void:
	# The owner asked for "the brown portraits window" — the same one, not
	# a clone of its layout. One base class, one set of measurements.
	var pause := DuelPause.new()
	var intro := DuelIntro.new()
	assert_true(pause is VersusPanel)
	assert_true(intro is VersusPanel)
	pause.free()
	intro.free()
	assert_eq(VersusPanel.SPLASH, Vector2(500, 400))
	assert_eq(VersusPanel.WELLS.size(), 2)


func test_it_carries_no_timer_of_its_own() -> void:
	# [DuelIntro] auto-advances after five seconds. A window called Pause
	# must not: one that dismisses itself while you are reading it is worse
	# than no window.
	var menu := DuelPause.new()
	add_child_autofree(menu)
	menu.build(screen.config)
	assert_false(menu.is_processing(),
		"nothing is counting down behind the Pause window")
	assert_false(menu.has_method("seconds_left"),
		"and it has no clock to read")


func test_the_buttons_are_really_built() -> void:
	var menu := DuelPause.new()
	add_child_autofree(menu)
	menu.build(screen.config)
	var seen: Array[String] = []
	for node in menu.find_children("*", "Button", true, false):
		seen.append((node as Button).text)
	assert_eq(seen, DuelPause.entries_for(DuelPause.Action.EXIT_DUEL),
		"the window really shows its three, in order")
	assert_eq(seen.size(), 3)
	assert_false(seen.has("Exit game"), "no Exit game (2026-12-08)")


# ========================================================== the two keys --

func test_q_opens_it() -> void:
	assert_false(screen.is_paused())
	_send_key(KEY_Q)
	assert_true(screen.is_paused(), "Q opens the Pause window")
	assert_not_null(screen._pause_menu)


func test_q_closes_it_again() -> void:
	_send_key(KEY_Q)
	assert_true(screen.is_paused())
	_send_key(KEY_Q)
	assert_false(screen.is_paused(), "the same key toggles it shut")


func test_start_on_the_pad_opens_it_and_b_closes_it() -> void:
	# 2026-09-18: the keys became actions (`project.godot [input]`) and a
	# controller got the same duties — Start is Q, B is Esc.
	assert_false(screen.is_paused())
	_send_pad(JOY_BUTTON_START)
	assert_true(screen.is_paused(), "Start opens the Pause window")
	_send_pad(JOY_BUTTON_B)
	assert_false(screen.is_paused(), "B closes it, as Esc does")
	var release := InputEventJoypadButton.new()
	release.button_index = JOY_BUTTON_START
	release.pressed = false
	screen._unhandled_input(release)
	assert_false(screen.is_paused(), "a release is not a press")
	var key := InputEventKey.new()
	key.keycode = KEY_Q
	key.pressed = true
	screen._unhandled_input(key)
	assert_false(screen.is_paused(),
		"the pad handler leaves keys to the key handler — one press, one road")


func test_a_b_doubled_by_an_escape_is_one_press_and_the_window_stays() -> void:
	# The 2026-09-28 Deck report: *"the menu sometimes flashes quickly
	# on and off upon B button press."* A Steam Input button with two
	# outputs — the pad's B and an Escape key — reaches the table twice
	# a frame apart; the second within DOUBLED_MS is the same press.
	assert_false(screen.is_paused())
	_send_pad(JOY_BUTTON_B)
	assert_true(screen.is_paused(), "B with nothing to cancel opens the Pause window")
	_send_key(KEY_ESCAPE)
	assert_true(screen.is_paused(), "the Escape riding on the same button, the same instant: dropped")
	# The player's own next press comes later than DOUBLED_MS.
	screen._last_stroke["ms"] -= DuelScreen.DOUBLED_MS + 1
	_send_key(KEY_ESCAPE)
	assert_false(screen.is_paused(), "an Escape on its own closes it, as before")
	# The same key twice in one instant is the player's double tap.
	_send_key(KEY_Q)
	assert_true(screen.is_paused())
	_send_key(KEY_Q)
	assert_false(screen.is_paused(), "Q then Q: the second stands")
	# And two actions in one instant are two presses, whatever sent them.
	screen._last_stroke["ms"] -= DuelScreen.DOUBLED_MS + 1
	_send_pad(JOY_BUTTON_START)
	assert_true(screen.is_paused())
	_send_key(KEY_ESCAPE)
	assert_false(screen.is_paused(), "Start then Escape: Pause, then Cancel")


func test_a_rebound_key_is_the_one_the_duel_listens_for() -> void:
	# The handler reads the map, not the letter: move Pause to P and Q
	# is nothing, P is the window.
	var p := InputEventKey.new()
	p.keycode = KEY_P
	p.pressed = true
	assert_true(Controls.bind("duel_pause", p))
	_send_key(KEY_Q)
	assert_false(screen.is_paused(), "Q left the duel")
	_send_key(KEY_P)
	assert_true(screen.is_paused(), "P opens it")
	_send_key(KEY_P)
	assert_false(screen.is_paused())


func test_escape_opens_it_when_there_is_nothing_to_cancel() -> void:
	assert_false(screen._can_cancel(), "nothing pending")
	_send_key(KEY_ESCAPE)
	assert_true(screen.is_paused())


func test_escape_closes_the_open_window() -> void:
	_send_key(KEY_Q)
	assert_true(screen.is_paused())
	_send_key(KEY_ESCAPE)
	assert_false(screen.is_paused(), "Esc closes what Q opened")


func test_escape_cancels_first_and_never_opens_the_window() -> void:
	# THE PRECEDENCE, and the reason it matters: a player mid-cast pressing
	# Esc wants their cast back, not a quit dialog. The 2026-09-02 cancel
	# ladder (`tests/ui/test_cancel_contract.gd`) is unchanged by the Pause
	# window existing.
	if CardRegistry.get_card("Fireball") == null:
		pass_test("Fireball not in the pool")
		return
	screen._click_hand_card(_give("Fireball"))
	assert_not_null(screen._x_dialog, "the X question is up")
	assert_true(screen._can_cancel(), "so there is something to cancel")
	_send_key(KEY_ESCAPE)
	assert_false(screen.is_paused(),
		"Esc spent itself on the cast, not on the menu")
	assert_null(screen._x_dialog, "and the question came down")
	# ...and only NOW does the same key reach the window.
	_send_key(KEY_ESCAPE)
	assert_true(screen.is_paused())


func test_q_opens_it_even_mid_cast_because_q_has_no_1997_duty() -> void:
	if CardRegistry.get_card("Fireball") == null:
		pass_test("Fireball not in the pool")
		return
	screen._click_hand_card(_give("Fireball"))
	_send_key(KEY_Q)
	assert_true(screen.is_paused(), "Q is unconditional")


func test_no_key_reaches_the_table_while_it_is_up() -> void:
	_send_key(KEY_Q)
	var g: MtgGame = screen.game
	var turn := g.turn_number
	var step := g.current_step()
	for code in [KEY_ENTER, KEY_SPACE, KEY_H, KEY_M]:
		_send_key(code)
	assert_true(screen.is_paused(), "still open")
	assert_eq(g.turn_number, turn, "Return did not arm a Done order")
	assert_eq(g.current_step(), step, "and Space passed nothing")


# ============================================ pause means the duel STOPS --

func test_the_table_is_deaf_and_the_auto_pass_is_off() -> void:
	var g: MtgGame = screen.game
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.UPKEEP))
	g.priority_player = 0
	screen.mode = DuelScreen.Mode.NORMAL
	screen.stops.clear_all()
	assert_true(screen._auto_pass_applies(),
		"unstopped and quiet: it would go by itself")
	_send_key(KEY_Q)
	assert_true(screen._modal_open(),
		"the window is modal against the table")
	assert_false(screen._auto_pass_applies(),
		"...so an unstopped phase does NOT sail past while you read it")


func test_the_ai_clock_stops_and_starts_again() -> void:
	var g: MtgGame = screen.game
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 1
	screen.mode = DuelScreen.Mode.NORMAL
	_send_key(KEY_Q)
	screen._ai_pending = false     # forget whatever the setup armed
	screen._maybe_schedule_ai()
	assert_false(screen._ai_pending, "no dwell is armed while paused")
	# ...and a dwell armed BEFORE the window opened is dropped rather than
	# played out: this is the timer callback firing under the window.
	var turn := g.turn_number
	var step := g.current_step()
	var life: Array[int] = [g.players[0].life, g.players[1].life]
	for _i in 30:
		screen._ai_step()
		screen._refresh()
	assert_eq(g.turn_number, turn, "the opponent took no turn")
	assert_eq(g.current_step(), step, "the duel did not move one step")
	assert_eq([g.players[0].life, g.players[1].life], life, "nor one point")
	# Closing it starts the clock again.
	_send_key(KEY_Q)
	assert_false(screen.is_paused())
	screen._ai_pending = false
	screen._maybe_schedule_ai()
	assert_true(screen._ai_pending, "the AI's dwell is armed again")


# ================================================== what the entries do --

func test_return_to_game_just_closes_it() -> void:
	_send_key(KEY_Q)
	screen._pause_menu.press("Return to game")
	assert_false(screen.is_paused())


func test_concede_asks_before_it_takes_the_duel() -> void:
	# Losing a duel to a mis-key is the worst thing this window can do, so
	# it opens the ORIGINAL's own confirmation — `@MENU_TERRITORY` entry 25
	# — rather than conceding outright, and rather than a second copy of
	# the question the territory menu already asks.
	var g: MtgGame = screen.game
	_send_key(KEY_Q)
	screen._pause_menu.press("Concede duel")
	assert_false(g.game_over, "nothing has been given up yet")
	assert_not_null(screen._concede_dialog, "the confirmation is up")
	assert_eq(TerritoryMenu.CONCEDE_CONFIRM, "Yes, I'm sure")
	screen._confirm_concede()
	assert_true(g.game_over, "and now it is a loss")
	assert_eq(g.winner, 1, "recorded as the HUMAN's loss")


func test_the_leaving_entries_are_the_screens_to_act_on() -> void:
	# The window itself only reports the choice — which is what lets a test
	# read a leave without changing the scene.
	var menu := DuelPause.new()
	add_child_autofree(menu)
	menu.build(screen.config)
	var seen: Array[int] = []
	menu.chosen.connect(func(action: int) -> void: seen.append(action))
	assert_true(menu.press("Quit to battle menu"))
	assert_true(menu.press("Concede duel"))
	var held := DuelPause.new()
	add_child_autofree(held)
	held.build(screen.config, DuelPause.Action.MAIN_MENU)
	held.chosen.connect(func(action: int) -> void: seen.append(action))
	assert_true(held.press("Quit to main menu"))
	assert_eq(seen, [
		int(DuelPause.Action.EXIT_DUEL),
		int(DuelPause.Action.CONCEDE),
		int(DuelPause.Action.MAIN_MENU),
	] as Array[int])
	assert_false(menu.press("Nothing of the sort"),
		"a label the window does not have is a miss, not a silent no-op")
	assert_false(menu.press("Quit to main menu"),
		"Magic Battle's one leave is Quit to battle menu (pick B, 2026-12-08)")
	assert_false(menu.press("Exit game"), "no button quits the game (2026-12-08)")
	assert_false(held.press("Exit game"), "nor under a holder")
	assert_eq(seen.size(), 3, "the misses answered nothing")
