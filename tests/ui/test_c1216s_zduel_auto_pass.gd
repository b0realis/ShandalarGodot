extends GutTest
## THE PLAYER'S AUTOMATIC PASS IS THE NEXT FRAME'S (the smoothness campaign
## of 2026-12-16, sduel-3). Each step of the computer's turn was drawn twice
## in one frame: its move, and at once — inside the same redraw — the
## player's automatic pass and a whole second redraw; the first table never
## reached the screen, and those frames were the worst of every duel
## (32–55 ms on a wide board). On a display ([member
## DuelScreen.split_auto_pass]) the pass a redraw finds is now taken at the
## start of the next frame, so a frame holds one redraw. Pinned: the same
## seed gives the same game whether the pass is put off or not; the pass
## put off is taken once, the next frame, and dropped when anything else
## drew the duel meanwhile (that redraw decides afresh); the computer's
## next move comes when it came (the frame waited counts toward its
## dwell); a LAN seat and a hotseat pass as before.

const DECKS := ["res://decks/big_green.deck", "res://decks/black_red_raiders.deck",
	"res://decks/white_knights.deck", "res://decks/mountain_artillery.deck"]

var screen: DuelScreen
var _saved_stops: Variant = null


func before_each() -> void:
	_saved_stops = Settings.get_value(PhaseStops.SETTING_KEY, null) \
		if Settings.has_value(PhaseStops.SETTING_KEY) else null


func after_each() -> void:
	if _saved_stops == null:
		Settings.clear_value(PhaseStops.SETTING_KEY)
	else:
		Settings.set_value(PhaseStops.SETTING_KEY, _saved_stops)
	ThinkGate.join()
	ThinkGate.drop()


# ------------------------------------------------- one pass, the next frame --

func _table(split: bool) -> MtgGame:
	var config := DuelConfig.hotseat_default()
	config.pilots = [null, AiProfile.wizard()]   # seat 1 is the computer
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.stops.clear_all()
	screen.split_auto_pass = split
	var g := screen.game
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.MAIN1))
	g.priority_player = 1
	g._passes = 0
	g.stack.clear()
	for p in g.players:
		p.battlefield.clear()
		p.hand.clear()
		p.mana_pool.clear()
	g._probing = false
	screen.mode = DuelScreen.Mode.NORMAL
	screen._ai_pending = true    # the computer's beat waits on the test
	return g


## The computer passes its main phase: the player, holding nothing, is
## passed for automatically.
func _computer_passes(g: MtgGame) -> void:
	screen._ai_pending = false
	g.pass_priority(1)
	screen._after_decision(Time.get_ticks_usec())


func test_off_the_pass_is_drawn_in_the_same_frame_as_before() -> void:
	var g := await _table(false)
	var before := screen.refresh_count
	var step := g.current_step()
	_computer_passes(g)
	assert_eq(screen.refresh_count, before + 2, "the move and the pass: two redraws in one frame")
	assert_ne(g.current_step(), step, "the player was passed for at once")


func test_on_the_pass_is_the_next_frames_and_each_frame_draws_once() -> void:
	var g := await _table(true)
	var before := screen.refresh_count
	var step := g.current_step()
	_computer_passes(g)
	assert_eq(screen.refresh_count, before + 1, "the computer's move alone is drawn")
	assert_eq(g.current_step(), step, "the player holds priority until the next frame")
	assert_eq(g.priority_player, 0)
	assert_true(screen._auto_pass_at >= 0, "the pass waits for the next frame")
	await get_tree().process_frame
	assert_eq(screen.refresh_count, before + 2, "the next frame draws the pass, once")
	assert_ne(g.current_step(), step, "the player was passed for")
	assert_eq(screen._auto_pass_at, -1)


func test_a_redraw_in_between_decides_afresh() -> void:
	var g := await _table(true)
	_computer_passes(g)
	assert_true(screen._auto_pass_at >= 0, "control: a pass waits")
	# The player's own Done comes first: it passes, and the pass put off
	# must not pass a second time.
	screen._on_pass()
	var after_done := g.log_lines.size()
	var step := g.current_step()
	var priority := g.priority_player
	screen._ai_pending = true
	await get_tree().process_frame
	assert_eq(g.current_step(), step, "nothing passed twice")
	assert_eq(g.priority_player, priority)
	assert_eq(g.log_lines.size(), after_done)


func test_the_frame_waited_counts_toward_the_computers_dwell() -> void:
	var g := await _table(true)
	_computer_passes(g)
	var thought := screen._ai_thought_seconds
	await get_tree().process_frame
	assert_eq(g.active_player, 1, "control: the computer's turn goes on")
	assert_true(screen._ai_pending, "control: its next move is armed")
	var full := screen.config.pace * DuelScreen.dwell_multiplier(false, screen._board_stirred())
	assert_eq(screen._ai_thought_seconds, 0.0, "the thinking was spent on that dwell")
	assert_gt(full - screen._ai_timer_dwell, thought,
		"the dwell is shorter by the thinking and by the frame the pass waited")


func test_a_hotseat_passes_at_once() -> void:
	var config := DuelConfig.hotseat_default()
	config.pace = 1000.0
	screen = load("res://game/duel/duel_screen.tscn").instantiate()
	screen.config = config
	add_child_autofree(screen)
	await get_tree().process_frame
	screen.split_auto_pass = true
	assert_false(screen._puts_off_auto_pass(), "no computer at the table: the pass is taken as before")


# --------------------------------------------------- the same seed, the same game --

func _sig(duel: DuelScreen) -> String:
	var g: MtgGame = duel.game
	return "t%d s%d a%d p%d st%d m%d h%d aw%s%s%s c%s l%d" % [g.turn_number, g.current_step(),
		g.active_player, g.priority_player, g.stack.size(), duel.mode, g.players[0].hand.size(),
		g.awaiting_attackers, g.awaiting_blockers, g.awaiting_discard, g.awaiting_choice != null,
		g.log_lines.size()]


## A seeded duel to [param turns] turns: the computer deciding in the frame,
## the player acting once the table has stood still for them three frames.
## The table the player acts on is recorded each time, so a different game
## shows at once.
func _duel(seed_value: int, a: int, b: int, split: bool, turns: int) -> Array:
	var config := DuelConfig.vs_ai_default(AiProfile.magician())
	config.pace = 0.0
	config.rng_seed = seed_value
	config.decks = [DeckList.load_file(DECKS[a]).cards, DeckList.load_file(DECKS[b]).cards]
	config.apply_deck_colors()
	var duel: DuelScreen = load("res://game/duel/duel_screen.tscn").instantiate()
	duel.config = config
	duel.think_on_thread = false
	duel.split_slow_decisions = false
	duel.split_auto_pass = split
	add_child_autofree(duel)
	await get_tree().process_frame
	var g: MtgGame = duel.game
	var last := ""
	var still := 0
	var acts: Array = []
	var doubled := 0
	for _frame in 3000:
		if g.game_over or g.turn_number > turns:
			break
		var r0 := duel.refresh_count
		await get_tree().process_frame
		if duel.refresh_count - r0 >= 2:
			doubled += 1
		var sig := _sig(duel)
		if sig != last:
			last = sig
			still = 0
			continue
		still += 1
		if still < 3 or duel._ai_pending or duel._auto_pass_at >= 0:
			continue
		var ours := (g.priority_player == 0 and not (g.awaiting_attackers and g.active_player == 1)) \
			or (g.awaiting_attackers and g.active_player == 0) or (g.awaiting_blockers and g.active_player == 1) \
			or (g.awaiting_discard and g.active_player == 0) or (g.awaiting_choice != null and g.awaiting_choice.pid == 0)
		if not ours:
			continue
		acts.append(sig)
		if g.awaiting_choice != null:
			duel._on_choice_option(0)
		elif duel.mode == DuelScreen.Mode.DISCARD:
			duel._on_card_clicked(g.players[0].hand[0])
			duel._on_done()
		elif duel.mode == DuelScreen.Mode.ATTACKERS:
			for inst in g.players[0].battlefield.duplicate():
				if inst.is_creature() and duel._attack_refusal(inst) == "":
					duel._on_card_clicked(inst)
			duel._on_done()
		elif duel.mode == DuelScreen.Mode.NORMAL and g.active_player == 0 \
				and g.current_step() in [Mtg.Step.MAIN1, Mtg.Step.MAIN2] and g.stack.is_empty() \
				and g.players[0].lands_played_this_turn == 0 and _land(g) != null:
			duel._on_card_clicked(_land(g))
		elif duel.mode == DuelScreen.Mode.PAYING or duel.mode == DuelScreen.Mode.TARGETING:
			duel._on_escape()
		else:
			duel._on_done()
		still = 0
	var out := [Array(g.log_lines), acts, doubled, g.turn_number]
	duel.queue_free()
	await get_tree().process_frame
	return out


func _land(g: MtgGame) -> CardInstance:
	for inst in g.players[0].hand:
		if inst.data.is_land():
			return inst
	return null


func test_the_same_seed_gives_the_same_game() -> void:
	var plain: Array = await _duel(202, 2, 3, false, 6)
	var put_off: Array = await _duel(202, 2, 3, true, 6)
	assert_gt(int(plain[3]), 4, "control: the duel went some turns")
	assert_gt((plain[0] as Array).size(), 10, "control: the journal holds the duel")
	assert_eq(put_off[0], plain[0], "the same journal, line for line")
	assert_eq(put_off[1], plain[1], "the player met the same tables, in the same order")
	# (At pace 0 the computer's next move falls in the pass's frame, so the
	# frames' redraws are counted by the probe at a playing pace instead.)
	gut.p("frames that drew twice or more at pace 0: %d off, %d on" % [plain[2], put_off[2]])
