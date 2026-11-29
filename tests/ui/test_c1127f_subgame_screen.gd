extends GameTest
## SHAHRAZAD'S SUB-BATTLE ON THE DUEL SCREEN (round 6, fixer "subgame").
## The owner, 2026-11-29: the table is kept as it stands, a new duel is
## shown under the title "Shahrazad magical sub-battle", and when it is
## over the main duel comes back with a message naming who lost it — "and
## normal match continues". These pin that the person plays their own
## seat on a second table over the first ([SubgameTable]), that the
## sub-battle's end is no duel's end (no End of Duel window, no
## duel_finished, no report), that conceding it concedes only it, that a
## second Shahrazad is refused inside it (no nesting — the owner,
## 2026-11-29), and that two computer seats play one through on the screen.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	Subgame.started = 0


func after_each() -> void:
	g = null
	await get_tree().process_frame


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _table(config: DuelConfig) -> DuelScreen:
	config.pace = 1000.0     # no AI dwell fires inside a test
	config.rng_seed = 4242
	var screen: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	return screen


func _frames(count := 3) -> void:
	for i in count:
		await get_tree().process_frame


## Bring [param game] to seat [param pid]'s own first main phase with an
## empty stack, by passing for both seats.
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


func _library_ids(game: MtgGame) -> Array:
	var ids: Array = []
	for pid in 2:
		for inst in game.players[pid].library:
			ids.append(inst.id)
	ids.sort()
	return ids


func _notice_lines(screen: DuelScreen) -> PackedStringArray:
	var out := PackedStringArray()
	var notice := SubgameTable.notice_of(screen)
	if notice == null:
		return out
	for label in notice.find_children("*", "Label", true, false):
		out.append((label as Label).text)
	return out


func _press_ok(screen: DuelScreen) -> void:
	var notice := SubgameTable.notice_of(screen)
	assert_not_null(notice, "the message is up")
	if notice == null:
		return
	(notice.find_child("OK", true, false) as Button).pressed.emit()
	await _frames()


func test_a_person_plays_the_sub_battle_on_a_second_table_and_concedes_only_it() -> void:
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	watch_signals(screen)
	_to_main_of(main, 0)
	var before := _library_ids(main)
	_shahrazad(main, 0)
	await _frames()
	var sub := Subgame.holding(main)
	assert_not_null(sub, "the main game is held")
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "a second table is up")
	if table == null:
		return
	# The sub-battle's table: over the whole main table, titled, a new duel.
	assert_eq(SubgameTable.title_on(table), "Shahrazad magical sub-battle")
	assert_eq(SubgameTable.title_on(screen), "", "the main table wears no title")
	assert_eq(table.get_parent(), screen)
	assert_eq(table.get_index(), screen.get_child_count() - 1, "last in the tree: it takes the clicks")
	assert_eq(table.z_index, SubgameTable.Z, "and is drawn over everything of the main table")
	assert_eq(table.get_global_rect(), screen.get_global_rect(), "covering all of it")
	assert_eq(table.game, sub.child)
	assert_ne(table.game, main)
	var child := table.game
	assert_eq([child.players[0].life, child.players[1].life], [20, 20])
	assert_eq(child.turn_number, 1)
	assert_true(child.players[0].hand.size() >= 7, "a new hand of seven")
	assert_eq(child.all_battlefield().size(), 0)
	assert_eq(main.players[0].library.size() + main.players[1].library.size(), 0)
	# The person's seat is the person's; the computer's a new pilot of the
	# same profile; the main duel's pilot is not at this table.
	assert_true(child.agents[0] is HumanAgent)
	assert_true(child.agents[1] is AiPlayer)
	assert_ne(child.agents[1], main.agents[1])
	assert_eq((child.agents[1] as AiPlayer).profile.profile_name, (main.agents[1] as AiPlayer).profile.profile_name)
	assert_true(child.interactive_choices)
	# The main game stands still under it, whatever is pressed.
	assert_refused(main.pass_priority(0))
	assert_null(screen._choice_overlay, "no question window for the hold")
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.physical_keycode = KEY_ENTER
	key.pressed = true
	screen._on_control(key)
	assert_not_null(Subgame.holding(main), "a key reaching the main table does nothing")
	# Conceding says what it concedes, and concedes only that.
	table._open_pause()
	assert_true(table._pause_menu.button_labels().has(SubgameTable.CONCEDE_LABEL))
	assert_false(table._pause_menu.button_labels().has("Concede duel"))
	assert_true(table._pause_menu.press(SubgameTable.CONCEDE_LABEL))
	assert_not_null(table._concede_dialog)
	var asked := ""
	for label in table._concede_dialog.body().get_children():
		if label is Label:
			asked = (label as Label).text
	assert_eq(asked, SubgameTable.CONCEDE_QUESTION)
	table._confirm_concede()
	assert_true(child.game_over)
	assert_eq(child.winner, 1)
	assert_false(table.result_dialog_open(), "no End of Duel window for a sub-battle")
	assert_false(main.game_over, "conceding the sub-battle is not conceding the duel")
	await _frames()
	# Back at the main table, with the message; the game still held under it.
	assert_null(SubgameTable.table_of(screen))
	var said := "%s lost the sub-battle and their life is halved, rounded up." % main.players[0].player_name
	assert_true(_notice_lines(screen).has(said), "the message names the loser: %s" % str(_notice_lines(screen)))
	assert_false(_notice_lines(screen).has(Subgame.loss_line(main.players[1].player_name)))
	assert_eq(main.players[0].life, 20, "the life is taken when the message is answered")
	assert_not_null(Subgame.holding(main))
	await _press_ok(screen)
	assert_null(SubgameTable.notice_of(screen))
	assert_eq([main.players[0].life, main.players[1].life], [10, 20])
	assert_eq(_library_ids(main), before, "the libraries are back, card for card")
	assert_true(main.stack.is_empty())
	assert_null(main.awaiting_choice)
	assert_false(main.game_over)
	assert_eq(main.priority_player, 0, "the duel goes on from the same point")
	assert_eq(main.current_step(), Mtg.Step.MAIN1)
	# Nothing of a duel's end fired, on either screen.
	assert_signal_not_emitted(screen, "duel_finished")
	assert_signal_not_emitted(screen, "duel_closed")
	assert_signal_not_emitted(screen, "result_closed")
	assert_false(screen.result_dialog_open())
	assert_false(screen._pass_button.disabled)
	# And the main duel plays on: a spell is cast and resolves.
	g = main
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(main.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(main.players[1].life, 17)


func test_a_won_sub_battle_halves_the_other_seat_and_the_duels_end_still_works() -> void:
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	watch_signals(screen)
	main.players[1].life = 1       # half of 1, rounded up, is 1: the duel itself ends
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table)
	if table == null:
		return
	var child := table.game
	# A scripted win inside the sub-battle: a Bolt at a seat on 3 life.
	_to_main_of(child, 0)
	child.players[1].life = 3
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(child.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_true(child.game_over)
	assert_eq(child.winner, 0)
	assert_string_contains(table._prompt_label.text, "You won the sub-battle")
	# A bar refresh after the deciding action keeps the verdict (the
	# windowed playtest of 2026-11-29 saw the plain "%s won" replace it).
	assert_eq(table._phase_status_message(), "You won the sub-battle!")
	table._refresh()
	assert_string_contains(table._prompt_label.text, "You won the sub-battle")
	assert_signal_not_emitted(screen, "duel_finished")
	await _frames()
	assert_true(_notice_lines(screen).has(Subgame.loss_line(main.players[1].player_name)))
	await _press_ok(screen)
	assert_eq(main.players[1].life, 0)
	assert_true(main.game_over, "the halving ended the MAIN duel, the ordinary way")
	assert_eq(main.winner, 0)
	assert_signal_emitted(screen, "duel_finished")


func test_a_second_shahrazad_is_refused_inside_the_sub_battle() -> void:
	# The owner, 2026-11-29: "no Shahrazad battle nesting".
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table)
	if table == null:
		return
	var child := table.game
	_to_main_of(child, 0)
	var spell := give_hand(0, "Shahrazad")
	add_mana(0, Mtg.ManaColor.W, 2)
	table._refresh()
	assert_eq(table._highlight_for(spell), MiniCard.Highlight.NONE, "never marked playable in a sub-battle")
	table._click_hand_card(spell)
	await _frames()
	assert_eq(table._prompt_label.text, "Shahrazad magical sub-battle will not be nested. Finish this sub-duel first!",
		"the warning, where a refused cast is said")
	assert_eq(spell.zone, Mtg.Zone.HAND, "the card stays in hand")
	assert_true(child.stack.is_empty())
	assert_eq(child.players[0].mana_pool.total(), 2, "nothing was paid")
	assert_null(SubgameTable.table_of(table), "no table over the sub-battle's")
	assert_eq(Subgame.started, 1)
	assert_false(child.game_over, "the sub-battle goes on")
	assert_ok(child.pass_priority(0))
	child.concede(1)
	await _frames()
	await _press_ok(screen)
	assert_eq([main.players[0].life, main.players[1].life], [20, 10])
	assert_false(main.game_over)


func test_two_computer_seats_play_one_through_on_the_screen() -> void:
	var config := DuelConfig.demo_default()
	var screen := await _table(config)
	var main := screen.game
	watch_signals(screen)
	# Short libraries: the sub-battle is over in a few turns.
	for pid in 2:
		while main.players[pid].library.size() > 11:
			main.players[pid].library.pop_back()
	_to_main_of(main, 0)
	var before := _library_ids(main)
	# The main table's own pilots stand still (their dwell is armed at the
	# test's long pace); the sub-battle's play at once.
	config.pace = 0.0
	_shahrazad(main, 0)
	await _frames()
	var table := SubgameTable.table_of(screen)
	assert_not_null(table, "the demo's sub-battle has a table too")
	if table == null:
		return
	var child := table.game
	assert_true(child.agents[0] is AiPlayer and child.agents[1] is AiPlayer)
	assert_false(child.interactive_choices)
	var frames := 0
	while Subgame.held(main) != null and frames < 6000:
		await get_tree().process_frame
		frames += 1
	assert_null(Subgame.held(main), "played to its end and resolved (%d frames)" % frames)
	assert_true(child.game_over)
	assert_gt(child.turn_number, 2, "a real duel was played on the table")
	assert_null(SubgameTable.table_of(screen))
	assert_null(SubgameTable.notice_of(screen), "nobody to dismiss a message: it stood on the bar")
	var lives := [main.players[0].life, main.players[1].life]
	lives.sort()
	assert_true(lives == [10, 20] or lives == [10, 10], "half for whoever did not win: %s" % str(lives))
	assert_eq(_library_ids(main), before)
	assert_false(main.game_over)
	assert_signal_not_emitted(screen, "duel_finished")


func test_a_sub_battle_lost_in_the_deal_still_says_who_lost() -> void:
	var screen := await _table(DuelConfig.vs_ai_default(AiProfile.wizard()))
	var main := screen.game
	_to_main_of(main, 0)
	while main.players[1].library.size() > 3:
		main.players[1].library.pop_back()
	_shahrazad(main, 0)
	await _frames()
	assert_null(SubgameTable.table_of(screen), "nothing to play: no table")
	assert_true(_notice_lines(screen).has(Subgame.loss_line(main.players[1].player_name)),
		"the message all the same: %s" % str(_notice_lines(screen)))
	await _press_ok(screen)
	assert_eq([main.players[0].life, main.players[1].life], [20, 10])
	assert_eq(main.players[1].library.size(), 3)
	assert_false(main.game_over)


func test_the_glossary_says_no_sub_battle_is_played_inside_one() -> void:
	var said := ""
	for page in load("res://game/help/ability_glossary.gd").pages():
		var blocks: Array = page.get("blocks", [])
		for i in blocks.size() - 1:
			if String(blocks[i].get("text", "")) == "Sub-battle":
				said = String(blocks[i + 1].get("text", ""))
	assert_string_contains(said, "Shahrazad magical sub-battle")
	assert_string_contains(said, "A Shahrazad cannot be cast inside a sub-battle.")
	assert_string_contains(said, "Shahrazad cannot be cast in LAN play.")


func test_leaving_from_a_sub_battle_is_the_main_duels_door() -> void:
	var held := DuelScreen.held(DuelConfig.vs_ai_default(AiProfile.wizard()),
		"Leave", "Quit this duel?", "Back to the menu?")
	held.config.pace = 1000.0
	add_child_autofree(held)
	await get_tree().process_frame
	watch_signals(held)
	_shahrazad(held.game, 0)
	await _frames()
	var table := SubgameTable.table_of(held)
	assert_not_null(table)
	if table == null:
		return
	table._on_pause_chosen(DuelPause.Action.EXIT_DUEL)
	assert_true(table.leave_question_open(), "the holder's question, on the table in front")
	table._confirm_leave()
	assert_signal_emitted(held, "leave_confirmed")
	# A screen freed mid sub-battle lets go of its games.
	var main := held.game
	held.get_parent().remove_child(held)
	assert_null(Subgame.held(main))
	held.queue_free()
