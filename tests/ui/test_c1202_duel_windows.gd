extends GameTest
## THE DUEL SCREEN'S WINDOWS AND THE SUB-BATTLE'S STOPS (campaign
## 2026-12-02, fixer "duel"; findings duelui F3 and F7):
## - F3 a Stop set on Shahrazad's sub-battle's Phase Bar is the main
##   table's when it comes back, and the main table's next Stop change does
##   not save it away;
## - F7 the X window, the Revealed information window and the Concede
##   question open with a button focused, so Return (and Space) answer them:
##   the X window's OK, the reveal's OK, the Concede question's Cancel.

var screen: DuelScreen
var viewport: SubViewport
var _saved_stops: Variant


func before_all() -> void:
	CardPacks.set_enabled("pack-1", true)    # Shahrazad


func after_all() -> void:
	CardPacks.set_enabled("pack-1", false)


func before_each() -> void:
	super.before_each()
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null)
	Settings.set_value(PhaseStops.SETTING_KEY, PhaseStops.default_masks())
	viewport = null


func after_each() -> void:
	if viewport != null and is_instance_valid(viewport):
		viewport.gui_release_focus()
	get_viewport().gui_release_focus()
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	g = null
	await get_tree().process_frame


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


## A table against the computer, in a viewport of its own so keys can be
## pushed through it, standing in seat 0's first main phase.
func _table() -> void:
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.pace = 1000.0
	config.rng_seed = 4242
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	viewport = SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	viewport.gui_disable_input = false
	add_child_autofree(viewport)
	viewport.add_child(screen)
	await _frames(2)
	g = screen.game
	var guard := 0
	while not (g.active_player == 0 and g.current_step() == Mtg.Step.MAIN1 \
			and g.stack.is_empty() and g.priority_player == 0) and guard < 600:
		_advance_once()
		guard += 1
	screen._ai_pending = true    # the computer waits on the test
	screen._refresh()
	await _frames(1)


func _press_key(keycode: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.pressed = pressed
		viewport.push_input(key, true)
	await _frames(2)


func _focus_in(window: Control) -> Control:
	var owner := viewport.gui_get_focus_owner()
	return owner if owner != null and window.is_ancestor_of(owner) else null


# ----------------------------------------------------------- F7: the focus --

func test_return_answers_the_x_window() -> void:
	await _table()
	var ball := give_hand(0, "Fireball")
	var target := put_battlefield(1, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.R, 4)
	screen._refresh()
	screen._click_hand_card(ball)
	await _frames(1)
	assert_not_null(screen._x_dialog, "control: the X window is up")
	if screen._x_dialog == null:
		return
	var focused := _focus_in(screen._x_dialog)
	assert_not_null(focused, "a button of the X window holds the keys")
	assert_eq((focused as Button).text if focused is Button else "", "OK")
	await _press_key(KEY_ENTER)
	assert_null(screen._x_dialog, "Return answered the X window's OK")
	assert_eq(screen._pending_card, ball, "and the cast goes on to its target")
	assert_not_null(target)


func test_return_and_space_answer_the_revealed_information_window() -> void:
	await _table()
	screen._show_reveal(-1, "Wizard reveals:", ["Island", "Counterspell"])
	await _frames(1)
	assert_true(screen.reveal_window_open(), "control: the window is up")
	assert_not_null(_focus_in(screen._reveal_window), "its OK holds the keys")
	await _press_key(KEY_ENTER)
	assert_false(screen.reveal_window_open(), "Return closed it")
	assert_eq(g.priority_player, 0, "and passed nothing")
	screen._show_reveal(-1, "Wizard reveals:", ["Swamp"])
	await _frames(1)
	await _press_key(KEY_SPACE)
	assert_false(screen.reveal_window_open(), "Space closed it too")
	assert_eq(g.priority_player, 0, "and passed nothing")


func test_return_on_the_concede_question_is_cancel() -> void:
	await _table()
	screen._ask_to_concede()
	await _frames(1)
	var focused := _focus_in(screen._concede_dialog)
	assert_not_null(focused, "a button of the question holds the keys")
	assert_eq((focused as Button).text if focused is Button else "", "Cancel",
		"the harmless answer, as on the leave question")
	await _press_key(KEY_ENTER)
	assert_false(g.game_over, "Cancel, not concede")
	assert_false(screen._question_holds_duel(), "the question went")
	assert_eq(screen._advance_mode, DuelScreen.Advance.NONE, "the same Return gave no Done order")
	assert_eq(g.priority_player, 0, "and passed nothing")


# ------------------------------------------------- F3: the sub-battle's Stops --

func test_a_stop_set_in_a_sub_battle_is_the_main_tables() -> void:
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.pace = 1000.0
	config.rng_seed = 4242
	screen.config = config
	add_child_autofree(screen)
	await _frames(3)
	var main := screen.game
	g = main
	var guard := 0
	while not (g.active_player == 0 and g.current_step() == Mtg.Step.MAIN1 \
			and g.stack.is_empty() and g.priority_player == 0) and guard < 600:
		_advance_once()
		guard += 1
	var spell := give_hand(0, "Shahrazad")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(main.cast_spell(0, spell))
	assert_ok(main.pass_priority(0))
	assert_ok(main.pass_priority(1))
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "control: the sub-battle's table")
	if table == null:
		return
	var upkeep: int = screen._phase_icon_slot(Mtg.Step.UPKEEP)
	assert_false(table.stops.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, upkeep),
		"control: no Stop on your upkeep")
	# A Stop on the player's upkeep, from the sub-battle's Phase Bar menu.
	table._phase_menu_target = [PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, upkeep]
	table._on_phase_menu_chosen(DuelScreen.PhaseMenu.MARK)
	assert_true(table.stops.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, upkeep))
	table.game.concede(1)
	await _frames(4)
	var notice := SubgameTable.notice_of(screen)
	assert_not_null(notice, "control: the sub-battle's message")
	if notice != null:
		(notice.find_child("OK", true, false) as Button).pressed.emit()
	await _frames()
	assert_null(Subgame.holding(main), "control: the duel goes on")
	assert_true(screen.stops.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, upkeep),
		"the main table knows the Stop set in the sub-battle")
	if screen._phase_bar != null:   # the 1997 bar: not built without the skin
		assert_eq(screen._phase_bar.stops, screen.stops, "the Phase Bar draws the same set")
	# ...and the main table's next Stop change keeps it in the profile.
	var draw: int = screen._phase_icon_slot(Mtg.Step.DRAW)
	screen._phase_menu_target = [PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, draw]
	screen._on_phase_menu_chosen(DuelScreen.PhaseMenu.MARK)
	var saved := PhaseStops.load_saved()
	assert_true(saved.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, upkeep),
		"the upkeep Stop is still in the profile")
	assert_true(saved.is_marked(PhaseStops.Half.YOURS, PhaseStops.Bar.PHASE, draw))
