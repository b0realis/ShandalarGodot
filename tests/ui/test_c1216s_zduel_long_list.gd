extends GutTest
## A LONG LIST COMES IN OVER FRAMES (the smoothness campaign of 2026-12-16,
## sduel-1). Ring of Ma'rûf's pick lists every card of the 1997 game, some
## nine hundred lines, and the window built them all in the frame it opened:
## a 105 ms freeze, then a 30 ms frame to lay them out, and 20 ms more to
## close it. Now the window opens with its first lines
## ([constant DuelScreen.CHOICE_LINES_AT_ONCE]) and the rest follow over the
## next frames, a few milliseconds' worth a frame; a long window closes over
## frames too. Pinned: once in, the lines are the ones the window always
## had — the same words, in the same order, each answering its own index —
## and the arrows walk them as they always did; what is typed before the
## list is in filters the lines still to come; Enter answers the first line
## that matches whether or not it is made yet; a short list is built at once,
## as before.

const RING := preload("res://cards/sets/arn/ring_of_ma_ruf.gd")

var screen: DuelScreen
var _saved_stops: Variant = null


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]
	config.pace = 1000.0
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
	ThinkGate.join()
	ThinkGate.drop()


## A question of every 1997 card, as the Ring asks it, held open for the
## player (the redraws keep its window; no engine answers it).
func _long_question() -> PlayerChoice:
	var choice := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Choose a card")
	var names: Array[String] = []
	for n in CardRegistry.original_names():
		names.append(String(n))
	choice.options = names
	screen.game.awaiting_choice = choice
	return choice


## The question's lines in the window, in the order they stand.
func _lines() -> Array:
	var out: Array = []
	if screen._choice_overlay == null:
		return out
	for line in screen._choice_overlay.find_children("*", "Button", true, false):
		if (line as Control).has_meta(DuelScreen.CHOICE_INDEX_META):
			out.append(line)
	return out


func _texts(lines: Array, only_shown := false) -> Array:
	var out: Array = []
	for line in lines:
		if not only_shown or (line as Control).visible:
			out.append((line as Button).text)
	return out


## The words the window has always given the lines of [param choice].
func _words(choice: PlayerChoice) -> Array:
	var out: Array = []
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		out.append("%d. %s" % [i + 1, labels[i]] if i < 9 else String(labels[i]))
	return out


func _settle() -> void:
	for _i in 200:
		if not screen.choice_lines_coming():
			return
		await get_tree().process_frame


func _dialog() -> Control:
	for child in screen._choice_overlay.get_children():
		if child.has_meta(OriginalDialog.WALK_META):
			return child
	return null


func test_the_window_opens_with_its_first_lines_and_the_rest_follow() -> void:
	var choice := _long_question()
	screen._build_choice_overlay(choice)
	var first := _lines()
	assert_eq(first.size(), DuelScreen.CHOICE_LINES_AT_ONCE, "the first lines at once")
	assert_eq(_texts(first), _words(choice).slice(0, first.size()), "the same words as ever")
	assert_true(screen.choice_lines_coming(), "the rest are on their way")
	await _settle()
	assert_false(screen.choice_lines_coming(), "and in, a few frames later")
	var lines := _lines()
	assert_eq(_texts(lines), _words(choice), "every line, in order, in its own words")
	for i in lines.size():
		if int((lines[i] as Control).get_meta(DuelScreen.CHOICE_INDEX_META)) != i:
			fail_test("line %d answers %d" % [i, (lines[i] as Control).get_meta(DuelScreen.CHOICE_INDEX_META)])
			return
	# The arrows walk the whole list as walk_lines would have linked it.
	var dialog := _dialog()
	var walk: Array = dialog.get_meta(OriginalDialog.WALK_META)
	var search := screen._choice_overlay.find_child("ChoiceSearch", true, false)
	assert_eq(walk.size(), lines.size() + 1, "the search line and every line")
	assert_eq(walk[0], search)
	var n := walk.size()
	for i in n:
		var line: Control = walk[i]
		var up := line.get_path_to(walk[(i - 1 + n) % n])
		var down := line.get_path_to(walk[(i + 1) % n])
		if line.focus_neighbor_top != up or line.focus_neighbor_bottom != down \
				or line.focus_previous != up or line.focus_next != down \
				or line.focus_mode != Control.FOCUS_ALL:
			fail_test("walk %d is not linked to its neighbours" % i)
			return
	assert_true((walk[1] as Button).has_theme_stylebox_override("focus"), "a line wears the focus ring")
	screen.game.awaiting_choice = null
	screen._close_choice_overlay()


func test_what_is_typed_early_filters_the_lines_to_come() -> void:
	var choice := _long_question()
	screen._build_choice_overlay(choice)
	var search: LineEdit = screen._choice_overlay.find_child("ChoiceSearch", true, false)
	search.text = "ser"
	search.text_changed.emit("ser")
	await _settle()
	var want: Array = []
	var labels := DuelScreen.choice_options(choice)
	for i in labels.size():
		if DuelScreen.choice_line_matches(CardRegistry.name_key(String(labels[i])), "ser"):
			want.append(_words(choice)[i])
	assert_eq(_texts(_lines(), true), want, "the lines kept are the ones that match")
	var walk: Array = _dialog().get_meta(OriginalDialog.WALK_META)
	assert_eq(walk.size(), want.size() + 1, "the arrows walk only those")
	search.text = ""
	search.text_changed.emit("")
	assert_eq(_texts(_lines(), true), _words(choice), "cleared, every line is back")
	walk = _dialog().get_meta(OriginalDialog.WALK_META)
	var n := walk.size()
	for i in n:
		var line: Control = walk[i]
		if line.focus_neighbor_bottom != line.get_path_to(walk[(i + 1) % n]):
			fail_test("cleared walk %d is not linked to its neighbour" % i)
			return
	screen.game.awaiting_choice = null
	screen._close_choice_overlay()


func test_a_long_window_closes_over_frames_and_a_new_one_opens_at_once() -> void:
	var choice := _long_question()
	screen._build_choice_overlay(choice)
	await _settle()
	var scrim := screen._choice_overlay
	screen._close_choice_overlay()
	assert_null(screen._choice_overlay, "closed at once for the screen")
	assert_false(scrim.visible, "and out of sight at once")
	screen._build_choice_overlay(choice)
	assert_ne(screen._choice_overlay, scrim, "a new question opens its own window")
	for _i in 120:
		if not is_instance_valid(scrim):
			break
		await get_tree().process_frame
	assert_false(is_instance_valid(scrim), "the old window is gone a few frames later")
	screen.game.awaiting_choice = null
	screen._close_choice_overlay()


func test_a_short_list_is_built_at_once() -> void:
	var choice := PlayerChoice.new(PlayerChoice.Kind.OPTION, 0, "Choose")
	var names: Array[String] = []
	for i in DuelScreen.CHOICE_SEARCH_FROM:
		names.append("Option %d" % i)
	choice.options = names
	screen.game.awaiting_choice = choice
	screen._build_choice_overlay(choice)
	assert_eq(_texts(_lines()), _words(choice), "every line in the frame it opens")
	assert_false(screen.choice_lines_coming())
	var scrim := screen._choice_overlay
	screen.game.awaiting_choice = null
	screen._close_choice_overlay()
	assert_true(scrim.is_queued_for_deletion(), "and freed as before")


## The Ring's own pick, answered by typing and Enter the moment it opens:
## the card asked for lies far past the first lines.
func _ring_table() -> void:
	var g: MtgGame = screen.game
	g._probing = true
	g.turn_number = 3
	g.active_player = 0
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.UPKEEP))
	g.priority_player = 0
	g._passes = 0
	for card_name in ["Ring of Ma'rûf", "Mountain", "Mountain", "Mountain", "Mountain", "Mountain"]:
		var inst := CardInstance.new(CardRegistry.get_card(card_name), g._next_instance_id, 0)
		g._next_instance_id += 1
		g._instances[inst.id] = inst
		g._put_on_battlefield(inst, 0)
		inst.summoning_sick = false
	g.recalculate()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL


func test_enter_at_once_answers_the_first_match_even_one_not_made_yet() -> void:
	_ring_table()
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
	var asked := screen.game.awaiting_choice
	assert_not_null(asked, "control: the Ring asks")
	if asked == null:
		return
	screen._on_choice_option(0)   # Yes
	var pick := screen.game.awaiting_choice
	assert_not_null(pick, "control: the pick is held")
	if pick == null or pick.prompt != RING.PICK_PROMPT:
		fail_test("no pick")
		return
	screen._build_choice_overlay(pick)
	var index := Array(pick.options).find("Serra Angel")
	assert_gt(index, DuelScreen.CHOICE_LINES_AT_ONCE, "control: not among the first lines")
	assert_true(screen.choice_lines_coming(), "control: the list is still coming")
	var search: LineEdit = screen._choice_overlay.find_child("ChoiceSearch", true, false)
	search.text = "serra an"
	search.text_changed.emit("serra an")
	search.text_submitted.emit("serra an")
	assert_null(screen.game.awaiting_choice, "Enter answered")
	var names: Array = []
	for inst in screen.game.players[0].hand:
		names.append(inst.data.card_name)
	assert_eq(names, ["Serra Angel"], "with the first line that matches")
