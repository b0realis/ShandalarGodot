extends GutTest
## RING OF MA'RÛF AT THE DUEL SCREEN, THE 1997 WAY (2026-12-09, a player's
## report: "Ring of Ma'ruf doesn't do anything"). The player's draw step
## holds on the Ring's question, Yes opens the pick of any card of the 1997
## game, and that list — some nine hundred lines — takes a search line
## (DuelScreen.choice_searchable). The overlay is not built headless
## (DuelScreen._open_choice_overlay), so the questions are answered the
## way its lines answer them, through `DuelScreen._on_choice_option`.

const RING := preload("res://cards/sets/arn/ring_of_ma_ruf.gd")

var screen: DuelScreen
var _saved_stops: Variant = null


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 0.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	screen.game.players[0].hand.clear()
	screen.game.players[1].hand.clear()


func after_each() -> void:
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)


## The player's own upkeep, a turn with a draw, with the Ring and five
## Mountains on the table.
func _ring_table() -> CardInstance:
	var g: MtgGame = screen.game
	g._probing = true
	g.turn_number = 3   # turn 1's first draw is skipped
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.UPKEEP))
	g.priority_player = 0
	g._passes = 0
	var ring := _put(CardRegistry.get_card("Ring of Ma'rûf"))
	for i in 5:
		_put(CardRegistry.get_card("Mountain"))
	g.recalculate()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	return ring


func _put(data: CardData) -> CardInstance:
	var g: MtgGame = screen.game
	var inst := CardInstance.new(data, g._next_instance_id, 0)
	g._next_instance_id += 1
	g._instances[inst.id] = inst
	g._put_on_battlefield(inst, 0)
	inst.summoning_sick = false
	return inst


## Done for the player, and the computer's own passes, until the duel holds
## a question (or gives up).
func _to_question() -> PlayerChoice:
	for _i in 30:
		if screen.game.awaiting_choice != null or screen.game.game_over:
			break
		var acting := screen._ai_seat_to_act()
		if acting != -1:
			screen._ais[acting].act(screen.game)
		elif screen.game.priority_player == 0 and screen.mode == DuelScreen.Mode.NORMAL:
			screen._on_pass()
		else:
			screen._refresh()
	return screen.game.awaiting_choice


func test_the_draw_step_asks_and_the_pick_fetches_the_card() -> void:
	var ring := _ring_table()
	var library_before := screen.game.players[0].library.size()
	var asked := _to_question()
	assert_not_null(asked, "the draw step holds on the Ring's question")
	if asked == null:
		return
	assert_eq(asked.kind, PlayerChoice.Kind.YES_NO)
	assert_eq(asked.prompt, RING.USE_PROMPT)
	assert_eq(screen.game.current_step(), Mtg.Step.DRAW)
	screen._on_choice_option(0)   # Yes
	var pick := screen.game.awaiting_choice
	assert_not_null(pick, "the pick is held next")
	if pick == null:
		return
	assert_eq(pick.kind, PlayerChoice.Kind.OPTION)
	assert_eq(pick.prompt, RING.PICK_PROMPT)
	assert_eq(Array(pick.options), Array(CardRegistry.original_names()))
	assert_true(DuelScreen.choice_searchable(pick), "a list this long takes the search line")
	screen._on_choice_option(pick.options.find("Black Lotus"))
	assert_null(screen.game.awaiting_choice)
	var names: Array = []
	for inst in screen.game.players[0].hand:
		names.append(inst.data.card_name)
	assert_eq(names, ["Black Lotus"], "the card picked, instead of the draw")
	assert_eq(screen.game.players[0].library.size(), library_before, "nothing was drawn")
	assert_eq(ring.zone, Mtg.Zone.EXILE)


func test_no_keeps_the_draw() -> void:
	var ring := _ring_table()
	var library_before := screen.game.players[0].library.size()
	var asked := _to_question()
	assert_not_null(asked)
	if asked == null:
		return
	screen._on_choice_option(1)   # No
	assert_null(screen.game.awaiting_choice)
	assert_eq(screen.game.players[0].library.size(), library_before - 1, "a plain draw")
	assert_eq(ring.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(ring.tapped)


func test_a_short_list_takes_no_search_line() -> void:
	var choice := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Choose", 0)
	for i in DuelScreen.CHOICE_SEARCH_FROM:
		choice.options.append("Line %d" % i)
	assert_false(DuelScreen.choice_searchable(choice), "forty lines are walked")
	choice.options.append("One more")
	assert_true(DuelScreen.choice_searchable(choice))
	choice.count = 2
	assert_false(DuelScreen.choice_searchable(choice),
		"never a question that ticks several lines: its redraw would lose the typing")


func test_the_search_reads_names_as_the_registry_does() -> void:
	var key := CardRegistry.name_key("Ring of Ma'rûf")
	assert_true(DuelScreen.choice_line_matches(key, "ring"))
	assert_true(DuelScreen.choice_line_matches(key, "MARUF"), "case and accents aside")
	assert_true(DuelScreen.choice_line_matches(key, "of ma"), "spaces and signs aside")
	assert_true(DuelScreen.choice_line_matches(key, ""), "everything answers to nothing typed")
	assert_true(DuelScreen.choice_line_matches(key, "  "))
	assert_false(DuelScreen.choice_line_matches(key, "lotus"))
