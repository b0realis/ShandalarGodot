extends GameTest
## A SUB-BATTLE'S TABLE IS GIVEN THE QUIT DOOR'S WORDS (robustness campaign
## 2026-12-07, fixer fduel: RD-4).
##
## Shahrazad's sub-battle is a second duel screen over the main one
## ([SubgameTable]); the main duel's doors are copied onto it. The Quit
## door's own words (Ironman's "Quit the game? …") were not, so on the
## sub-battle's table Pause → `Exit game`, and the window's close handed to
## it, asked under the title `Exit game` with the `Return to the main
## menu?` words; and once the sub-battle was decided its table stood
## 1.2 s with ITS game over, where `Exit game` quit at once — the Ironman
## duel under it left unfinished, settled as lost on the next load. Now
## the words are copied, and the question asks while the MAIN duel is
## still being played.

const LEAVE_WORDS := "Concede the duel to the Test Beast? It counts as a loss: your ante is lost."

var _policy := true


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func before_each() -> void:
	Subgame.started = 0
	_policy = get_tree().auto_accept_quit
	get_tree().auto_accept_quit = true


func after_each() -> void:
	Ironman.duel_held = false
	g = null
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().auto_accept_quit = _policy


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


func _shahrazad(game: MtgGame, pid: int) -> void:
	_to_main_of(game, pid)
	var spell := give_hand(pid, "Shahrazad")
	add_mana(pid, Mtg.ManaColor.W, 2)
	assert_ok(game.cast_spell(pid, spell))
	assert_ok(game.pass_priority(pid))
	assert_ok(game.pass_priority(1 - pid))


func _texts(node: Node) -> String:
	var out := ""
	for child in node.find_children("*", "Label", true, false):
		out += (child as Label).text + "\n"
	return out


## An Ironman duel held as the adventure holds it, its sub-battle's table up.
func _sub_battle() -> Array:
	var held := DuelScreen.held(DuelConfig.vs_ai_default(AiProfile.wizard()),
		WorldDuels.LEAVE_TITLE, LEAVE_WORDS, WorldDuels.MENU_IRONMAN, WorldDuels.LEAVE_LABEL)
	held.quit_question = WorldDuels.quit_words(WorldDuels.MENU_IRONMAN)
	held.config.pace = 1000.0
	held.config.rng_seed = 4242
	Ironman.duel_held = true
	add_child_autofree(held)
	await _frames(2)
	_shahrazad(held.game, 0)
	await _frames()
	var table := SubgameTable.table_of(held)
	assert_not_null(table, "control: the sub-battle's table is up")
	return [held, table]


func test_the_sub_battle_s_exit_game_asks_the_quit_door_s_question() -> void:
	var pair := await _sub_battle()
	var table: DuelScreen = pair[1]
	if table == null:
		return
	assert_eq(table.quit_question, WorldDuels.quit_words(WorldDuels.MENU_IRONMAN),
		"the Quit door's words reach the sub-battle's table")
	assert_true(table._quit_asks_first(), "control: Exit game asks there")
	table._open_pause()
	table._on_pause_chosen(DuelPause.Action.QUIT)
	assert_true(table.leave_question_open(), "control: it asks")
	var texts := _texts(table._leave_dialog)
	assert_string_contains(texts, DuelPause.ENTRIES[DuelPause.Action.QUIT], "under its title")
	assert_string_contains(texts, WorldDuels.quit_words(WorldDuels.MENU_IRONMAN), "in the Quit door's words")
	assert_false(texts.contains(WorldDuels.MENU_ASKS), "not the main menu's")
	table._cancel_leave()


func test_the_window_s_close_over_a_sub_battle_asks_in_the_quit_door_s_words() -> void:
	var pair := await _sub_battle()
	var held: DuelScreen = pair[0]
	var table: DuelScreen = pair[1]
	if table == null:
		return
	assert_true(held._holds_window_close, "control: the main table holds the window's close")
	held.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	assert_true(table.leave_question_open(), "the sub-battle's table asks")
	assert_string_contains(_texts(table._leave_dialog), WorldDuels.quit_words(WorldDuels.MENU_IRONMAN),
		"in the Quit door's words")
	table._cancel_leave()


func test_a_decided_sub_battle_still_asks_while_the_duel_is_played() -> void:
	var pair := await _sub_battle()
	var held: DuelScreen = pair[0]
	var table: DuelScreen = pair[1]
	if table == null:
		return
	# The sub-battle decided: its table stands a moment with its game over.
	table.game.concede(1)
	assert_true(table.game.game_over, "control: the sub-battle is over")
	assert_false(held.game.game_over, "control: the duel under it is not")
	assert_true(table._quit_asks_first(), "Exit game still asks: the Ironman duel is being played")
	if not table._quit_asks_first():
		return   # never the real quit in a test
	table._on_pause_chosen(DuelPause.Action.QUIT)
	assert_true(table.leave_question_open(), "it asks")
	table._cancel_leave()
	# Without Ironman nothing asks, sub-battle or not.
	Ironman.duel_held = false
	assert_false(table._quit_asks_first(), "outside Ironman Exit game quits at once, as before")
	assert_false(held._quit_asks_first())
