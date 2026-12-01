extends GameTest
## SHAHRAZAD'S SUB-BATTLE AND THE MAIN TABLE UNDER IT (campaign 2026-12-01,
## fixer "duel"; findings duelui F1-F3 and shell F3). The sub-battle's table
## is a second [DuelScreen] laid over the main one ([SubgameTable]); these
## pin what the main table does around it:
## - a mini-menu open on the main table goes when the sub-battle's table
##   comes up (a PopupMenu is drawn over every canvas item, and its Concede
##   conceded the MAIN duel from under the sub-battle), and so does a
##   question the main table had up;
## - at a private hotseat the main table comes back with both hands
##   folded (whoever ended the sub-battle may be at the screen);
## - the UI scale and the territory look chosen on the sub-battle's table
##   reach the main table when it comes back;
## - the tester's debug key wins only the table it is pressed on.

var viewport: SubViewport
var finished: Array = []
var _saved := {}

const _KEYS := [DuelScreenOptions.UI_SCALE_KEY, "PlayerTerritoryColor"]


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func before_each() -> void:
	DuelScreen.debug_win = false
	finished = []
	_saved = {}
	for key in _KEYS:
		if Settings.has_value(key):
			_saved[key] = Settings.get_value(key, null)
	DuelScreenOptions.set_ui_scale(1.0)
	viewport = null


func after_each() -> void:
	DuelScreen.debug_win = false
	for key in _KEYS:
		if _saved.has(key):
			Settings.set_value(key, _saved[key])
		else:
			Settings.clear_value(key)
	g = null
	await get_tree().process_frame


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


## A duel screen on [param config]; in a viewport of its own when
## [param keys] (the debug key is pushed through it).
func _table(config: DuelConfig, keys := false) -> DuelScreen:
	config.pace = 1000.0     # no AI dwell fires inside a test
	config.rng_seed = 4242
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	screen.duel_finished.connect(func(winner: int) -> void: finished.append(winner))
	if keys:
		viewport = SubViewport.new()
		viewport.size = Vector2i(1280, 800)
		viewport.gui_disable_input = false
		add_child_autofree(viewport)
		viewport.add_child(screen)
	else:
		add_child_autofree(screen)
	await _frames(2)
	return screen


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


func _to_main_of(game: MtgGame, pid: int) -> void:
	g = game
	var guard := 0
	while not (g.active_player == pid and g.current_step() == Mtg.Step.MAIN1 \
			and g.stack.is_empty() and g.priority_player == pid) and guard < 600:
		_advance_once()
		guard += 1
	assert_lt(guard, 600, "seat %d's main phase was reached" % pid)


## Seat [param pid] casts a Shahrazad in [param game] and both seats pass.
func _shahrazad(game: MtgGame, pid: int) -> void:
	_to_main_of(game, pid)
	var spell := give_hand(pid, "Shahrazad")
	add_mana(pid, Mtg.ManaColor.W, 2)
	assert_ok(game.cast_spell(pid, spell))
	assert_ok(game.pass_priority(pid))
	assert_ok(game.pass_priority(1 - pid))


func _press_ok(screen: DuelScreen) -> void:
	var notice := SubgameTable.notice_of(screen)
	assert_not_null(notice, "the message is up")
	if notice == null:
		return
	(notice.find_child("OK", true, false) as Button).pressed.emit()
	await _frames()


func _question_up(screen: DuelScreen) -> bool:
	return screen._concede_dialog != null and is_instance_valid(screen._concede_dialog) \
		and not screen._concede_dialog.is_queued_for_deletion()


## The tester's key, down and up, through the viewport.
func _debug_key() -> void:
	var down := InputEventKey.new()
	down.keycode = KEY_W
	down.physical_keycode = KEY_W
	down.ctrl_pressed = true
	down.shift_pressed = true
	down.pressed = true
	viewport.push_input(down, true)
	var up := down.duplicate() as InputEventKey
	up.pressed = false
	viewport.push_input(up, true)
	await _frames(2)


func _ground_key(screen: DuelScreen, pid: int) -> String:
	var holder: Node = screen._half_rows[pid].get_parent()
	for child in holder.get_children():
		if child.has_meta(TerritoryGround.GROUND_META) and not child.is_queued_for_deletion():
			return String(child.get_meta(TerritoryGround.GROUND_META))
	return ""


# ------------------------------------------------------------- duelui F1 --

func test_a_territory_menu_open_on_the_main_table_goes_and_its_concede_is_not_the_duels() -> void:
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	_to_main_of(main, 0)
	# The player reads their territory's menu while the Shahrazad resolves.
	screen._open_territory_menu(0, Vector2(300, 500))
	await _frames(1)
	assert_true(screen._territory_menu.visible, "the menu is up")
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "the sub-battle's table is up")
	if table == null:
		return
	assert_false(screen._territory_menu.visible, "the main table's menu gave way to the sub-battle")
	for child in screen.get_children():
		if child is PopupMenu:
			assert_false((child as PopupMenu).visible, "no main-table menu over the sub-battle: %s" % child.name)
	# Even a pick that still reached the main table asks nothing there.
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	assert_false(_question_up(screen), "no Concede question on the covered main table")
	assert_false(main.game_over, "the main duel goes on")
	assert_eq(finished, [], "no verdict for the main duel")
	# The sub-battle's own Concede is still the sub-battle's.
	table._ask_to_concede()
	assert_true(_question_up(table), "the sub-battle's table asks")
	table._confirm_concede()
	assert_true(table.game.game_over)
	assert_false(main.game_over)
	await _frames()
	await _press_ok(screen)
	assert_false(main.game_over)
	assert_eq(main.players[0].life, 10, "the sub-battle cost its loser half")
	assert_eq(finished, [])
	# Back at the main table its Concede is the duel's again.
	screen._open_territory_menu(0, Vector2(300, 500))
	screen._on_territory_menu_chosen(DuelScreen.REST_BASE + 8)
	assert_true(_question_up(screen), "the main table asks again once uncovered")
	screen._cancel_concede()


func test_a_card_menu_and_a_concede_question_on_the_main_table_give_way() -> void:
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	_to_main_of(main, 0)
	var vault := put_battlefield(0, "Mana Vault")
	screen._refresh()
	screen._ask_to_concede()
	assert_true(_question_up(screen), "the question is up")
	screen._open_card_menu(vault, Vector2(300, 300))
	await _frames(1)
	assert_true(screen._card_menu.visible, "the card menu is up")
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table)
	if table == null:
		return
	assert_false(screen._card_menu.visible, "the card menu gave way")
	assert_false(_question_up(screen), "the main table's question went with it")
	assert_false(screen._question_holds_duel())
	assert_false(main.game_over)
	assert_eq(table.get_index(), screen.get_child_count() - 1, "the table is the last child")


# ------------------------------------------------------------- duelui F2 --

func test_private_hotseat_main_hands_come_back_folded_after_a_sub_battle() -> void:
	var config := DuelConfig.hotseat_default()
	config.hotseat_privacy = true
	var screen := await _table(config)
	var main := screen.game
	_to_main_of(main, 0)
	screen._refresh()
	# Player 1 looks at their hand, casts Shahrazad and passes.
	screen._toggle_hotseat_hand(0)
	assert_true(screen._may_see_hand(0), "Player 1 sees their hand")
	var spell := give_hand(0, "Shahrazad")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(main.cast_spell(0, spell))
	screen._refresh()
	assert_ok(main.pass_priority(0))
	screen._refresh()   # the routine opponent pass is the screen's
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "the sub-battle's table")
	if table == null:
		return
	var child := table.game
	# The sub-battle ends on Player 2's turn, Player 2 at the screen.
	g = child
	var guard := 0
	while not (child.active_player == 1 and child.current_step() == Mtg.Step.MAIN1) and guard < 200:
		_advance_once()
		guard += 1
	table._refresh()
	table._toggle_hotseat_hand(1)
	assert_true(table._may_see_hand(1), "Player 2 looks at their sub-battle hand")
	child.concede(0)
	await _frames(4)
	await _press_ok(screen)
	assert_null(Subgame.holding(main), "the duel goes on")
	assert_false(screen._may_see_hand(0), "Player 1's main hand is folded")
	assert_false(screen._may_see_hand(1), "and Player 2's")
	assert_eq(screen.hidden_hands, [0, 1])
	# Player 1 takes the screen and opens their hand again.
	screen._toggle_hotseat_hand(0)
	assert_true(screen._may_see_hand(0), "the player deciding may open theirs again")


# ------------------------------------------------------------- duelui F3 --

func test_ui_scale_and_territory_chosen_in_a_sub_battle_reach_the_main_table() -> void:
	DuelOptions.set_territory_color(DuelOptions.DECK_COLOR)
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	var ground_before := _ground_key(screen, 0)
	assert_ne(ground_before, "", "the main table wears a ground")
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table)
	if table == null:
		return
	# On the sub-battle's table: the strip's screen options at 150%...
	table._open_screen_options()
	DuelScreenOptions.set_ui_scale(1.5)
	table._screen_options_dialog.dismiss()
	# ...and Duel Options with another territory color.
	var other := "red" if not ground_before.ends_with("_red") else "blue"
	table._open_duel_options()
	DuelOptions.set_territory_color(other.capitalize())
	table._options_dialog.dismiss()
	await _frames()
	assert_eq(table._situation_bar.scale, Vector2(1.5, 1.5), "the sub-battle's table wears it")
	table.game.concede(1)
	await _frames(4)
	assert_not_null(SubgameTable.notice_of(screen))
	assert_eq(screen._situation_bar.scale, Vector2(1.5, 1.5), "the main bar under the message")
	assert_true(_ground_key(screen, 0).ends_with("_" + other),
		"the main territory in the new color: %s" % _ground_key(screen, 0))
	await _press_ok(screen)
	assert_eq(screen._situation_bar.scale, Vector2(1.5, 1.5), "back at the main table")
	assert_true(_ground_key(screen, 0).ends_with("_" + other))


# --------------------------------------------------------------- shell F3 --

func test_debug_win_on_the_sub_battle_wins_only_the_sub_battle() -> void:
	MainScreen.read_debug_win(PackedStringArray([MainScreen.DEBUG_WIN_FLAG]))
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()), true)
	var main := screen.game
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table)
	if table == null:
		return
	var child := table.game
	assert_eq(screen._debug_win_seat(), -1, "the held main table does not take the key")
	assert_eq(table._debug_win_seat(), 0, "the sub-battle's table does")
	await _debug_key()
	assert_true(child.game_over, "the sub-battle is won")
	assert_eq(child.winner, 0)
	assert_false(main.game_over, "the main duel is not")
	assert_eq(finished, [])
	assert_not_null(Subgame.holding(main), "still held for the message")
	await _frames()
	assert_not_null(SubgameTable.notice_of(screen), "the message is up")
	# The key under the message does nothing either.
	await _debug_key()
	assert_false(main.game_over)
	assert_not_null(SubgameTable.notice_of(screen))
	await _press_ok(screen)
	assert_null(Subgame.holding(main))
	assert_eq([main.players[0].life, main.players[1].life], [20, 10])
	assert_true(main.players[0].library.size() > 0 and main.players[1].library.size() > 0,
		"the libraries are back")
	assert_false(main.game_over)
	# On the main table again the key wins the duel, once.
	await _debug_key()
	assert_true(main.game_over)
	assert_eq(main.winner, 0)
	assert_eq(finished, [0])
