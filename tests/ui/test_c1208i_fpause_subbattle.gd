extends GameTest
## THE PAUSE WINDOW OVER A SUB-BATTLE'S TABLE: three entries, the main
## table's one leave (the owner, 2026-12-08; [method SubgameTable.open]
## copies [member DuelScreen.pause_leave] with the main table's questions)
## and no `Exit game`, and its Concede says what it concedes, as before.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	Subgame.started = 0


func after_each() -> void:
	g = null
	await get_tree().process_frame


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


## A duel whose Pause window's leave is [param leave], at a sub-battle's
## table: the table.
func _sub_table(leave: int) -> DuelScreen:
	var config := DuelConfig.vs_ai_default(AiProfile.wizard())
	config.pace = 1000.0     # no AI dwell fires inside a test
	config.rng_seed = 4242
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	screen.pause_leave = leave
	add_child_autofree(screen)
	await get_tree().process_frame
	g = screen.game
	var guard := 0
	while not (g.active_player == 0 and g.current_step() == Mtg.Step.MAIN1 \
			and g.stack.is_empty() and g.priority_player == 0) and guard < 600:
		_advance_once()
		guard += 1
	var spell := give_hand(0, "Shahrazad")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.cast_spell(0, spell))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	await _frames()
	return SubgameTable.table_of(screen)


func _labels(table: DuelScreen) -> Array[String]:
	table._open_pause()
	var out: Array[String] = []
	for entry in table._pause_menu.button_labels():
		out.append(entry)
	table._close_pause()
	return out


func test_a_magic_battle_sub_battle_quits_to_battle_menu() -> void:
	if CardRegistry.get_card("Shahrazad") == null:
		pass_test("Shahrazad not in the pool")
		return
	var table := await _sub_table(DuelPause.Action.EXIT_DUEL)
	assert_not_null(table, "control: the sub-battle's table is up")
	if table == null:
		return
	assert_eq(table.pause_leave, DuelPause.Action.EXIT_DUEL)
	var labels := _labels(table)
	assert_eq(labels, ["Return to game", SubgameTable.CONCEDE_LABEL, "Quit to battle menu"] as Array[String],
		"three entries")
	assert_false(labels.has("Exit game"), "no Exit game (2026-12-08)")


func test_a_held_sub_battle_quits_to_main_menu_as_its_main_table() -> void:
	if CardRegistry.get_card("Shahrazad") == null:
		pass_test("Shahrazad not in the pool")
		return
	var table := await _sub_table(DuelPause.Action.MAIN_MENU)
	assert_not_null(table, "control: the sub-battle's table is up")
	if table == null:
		return
	assert_eq(table.pause_leave, DuelPause.Action.MAIN_MENU, "the main table's leave, copied")
	var labels := _labels(table)
	assert_eq(labels, ["Return to game", SubgameTable.CONCEDE_LABEL, "Quit to main menu"] as Array[String],
		"three entries")
	assert_false(labels.has("Exit game"), "no Exit game (2026-12-08)")
	table._open_pause()
	var widths_fit := true
	var at := 0
	for child in table._pause_menu._board.get_children():
		if child is Button:
			widths_fit = widths_fit and (child as Button).get_combined_minimum_size().x <= DuelPause.BUTTON_RECTS[at].size.x
			at += 1
	assert_true(widths_fit, "Concede sub-battle and the leave fit their places")
	table._close_pause()
