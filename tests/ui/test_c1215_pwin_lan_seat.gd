extends GameTest
## A MANA BURN AND A CARD'S COIN FLIP AT A LAN SEAT (the duel-screen
## campaign of 2026-12-15). A seat's screen at an SGManalink table is
## drawn from the referee's view; the view carries a burn and a flip as
## events ([SgDuelPresentation]) and the screen shows them as ITS OWN
## switches say — the host's seat and the guest's alike, each in its own
## words: the seat the screen serves is "You" and sits below. Under a
## coin's window the view's table and its sounds wait for the coin, each
## sound for the flip the referee's serials put it after.

class SpyAudio:
	extends DuelAudio
	var played: Array = []
	func on_event(_event: GameEvent) -> void:
		pass
	func play(key: String) -> void:
		played.append(key)
	func stop(_key: String) -> void:
		pass
	func play_music(_key: String) -> void:
		pass
	func stop_music() -> void:
		pass

var referee: SgPracticeMatch
var revision := 1
const KEYS := [ManaBurnWindow.STYLE_KEY, CoinFlipShow.STYLE_KEY, DuelOptions.COIN_FLIP_KEY]
var _saved := {}


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	for key in KEYS:
		_saved[key] = Settings.get_value(key, null)
		Settings.clear_value(key)
	Settings.set_value(DuelOptions.COIN_FLIP_KEY, DuelOptions.COIN_RECREATION)
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.rules.mana_burn = true
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	for key in KEYS:
		if _saved[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _saved[key])
	referee = null
	g = null
	await get_tree().process_frame


# ---------------------------------------------------------------- fixture --

func _room(seat: int) -> Dictionary:
	return {"id": "r1", "name": "Coin table", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


## Seat [param seat]'s screen, shown the table as it stands (what happened
## before a seat sat down is not shown to it).
func _net_screen(seat: int) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var view := SgDuelView.new()
	view.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(view)
	view.present(_room(seat), true, false)
	var spy := SpyAudio.new()
	autofree(spy)
	view._audio = spy
	return view


func _show_table(view: SgDuelView, seat: int) -> void:
	assert_true(SgViewProtocol.game(referee.view(seat)), "seat %d's view passes the protocol check" % seat)
	view.present(_room(seat), true, false)


func _pump() -> void:
	for i in 4:
		await get_tree().process_frame


func _burn_lines(view: SgDuelView) -> Array:
	var window: ManaBurnWindow = view._table_notices.burn_window
	if window == null or not is_instance_valid(window):
		return []
	window.set_process(false)
	var out: Array = []
	for box in window.boxes:
		out.append((box.find_child("Line", true, false) as Label).text)
	return out


func _coin(view: SgDuelView) -> CoinFlipShow:
	var show: CoinFlipShow = view._table_notices.coin_show
	if show != null and is_instance_valid(show):
		show.set_process(false)
		return show
	return null


func _text(show: CoinFlipShow, node_name: String) -> String:
	return (show.find_child(node_name, true, false) as Label).text


# =============================================================== the burn --

func test_both_seats_see_the_burn_each_in_its_own_words() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	var host := _net_screen(0)
	var guest := _net_screen(1)
	await _pump()
	add_mana(1, Mtg.ManaColor.G, 3)
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	assert_eq(g.players[1].life, 17, "control: the guest's seat burned")
	revision += 1
	_show_table(host, 0)
	_show_table(guest, 1)
	await _pump()
	assert_eq(_burn_lines(guest), ["You lose 3 life"], "the guest's own burn")
	assert_eq(_burn_lines(host), ["Amber Owl loses 3 life"], "the host reads the guest's name")
	var guest_box := (guest._table_notices.burn_window as ManaBurnWindow).boxes[0].get_global_rect()
	var host_box := (host._table_notices.burn_window as ManaBurnWindow).boxes[0].get_global_rect()
	var board: Rect2 = guest._board_area()
	assert_gt(guest_box.get_center().y, board.get_center().y, "the guest's burn is in its own, lower territory")
	assert_lt(host_box.get_center().y, board.get_center().y, "the host sees it in the upper one")
	assert_true(guest._question_holds_duel(), "the window holds the seat's own screen")
	(guest._table_notices.burn_window as ManaBurnWindow).press()
	assert_false(guest._question_holds_duel())
	assert_true(host._question_holds_duel(), "each screen's window is its own")


func test_a_seat_with_the_switch_off_sees_nothing() -> void:
	var guest := _net_screen(1)
	await _pump()
	add_mana(1, Mtg.ManaColor.G, 3)
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	g.flip_coin(0)
	revision += 1
	_show_table(guest, 1)
	await _pump()
	assert_eq(_burn_lines(guest), [], "off: the game as it was")
	assert_null(_coin(guest))
	assert_false(guest._question_holds_duel())


func test_what_happened_before_a_seat_sat_down_is_not_shown() -> void:
	ManaBurnWindow.set_style(ManaBurnWindow.STYLE_WINDOW)
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	referee.view(1)   # the referee is listening
	add_mana(1, Mtg.ManaColor.G, 3)
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	g.flip_coin(0)
	var late := _net_screen(1)
	await _pump()
	assert_eq(_burn_lines(late), [])
	assert_null(_coin(late), "a seat's first table shows no old window")


# =============================================================== the coin --

func test_both_seats_see_the_flip_each_in_its_own_words() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var host := _net_screen(0)
	var guest := _net_screen(1)
	await _pump()
	var bottle := put_battlefield(0, "Bottle of Suleiman")
	add_mana(0, Mtg.ManaColor.R, 1)
	assert_ok(g.activate_ability(0, bottle, 0, []))
	resolve_stack()
	revision += 1
	_show_table(host, 0)
	_show_table(guest, 1)
	await _pump()
	var mine := _coin(host)
	var theirs := _coin(guest)
	assert_not_null(mine, "the host's window")
	assert_not_null(theirs, "the guest's window")
	if mine == null or theirs == null:
		return
	assert_eq(_text(mine, "Card"), "Bottle of Suleiman")
	assert_eq(_text(mine, "Who"), "Your flip")
	assert_eq(_text(theirs, "Card"), "Bottle of Suleiman")
	assert_eq(_text(theirs, "Who"), "Azure Fox's flip")
	var won: bool = mine.flips[0].won
	assert_eq(bool(theirs.flips[0].won), won, "the same flip")
	mine.advance(CoinFlipShow.FIRST_SPIN)
	theirs.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(_text(mine, "Verdict"), "You win the flip" if won else "You lose the flip")
	assert_eq(_text(theirs, "Verdict"), "Azure Fox wins the flip" if won else "Azure Fox loses the flip")
	var board: Rect2 = host._board_area()
	assert_gt((mine.find_child("CoinFlipWindow", true, false) as Control).get_global_rect().get_center().y,
		board.get_center().y, "the flipper sees it in its own, lower territory")
	assert_lt((theirs.find_child("CoinFlipWindow", true, false) as Control).get_global_rect().get_center().y,
		board.get_center().y, "the other seat in the upper one")


func test_the_table_and_the_sounds_wait_for_the_coin_at_a_lan_seat() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var guest := _net_screen(1)
	await _pump()
	var spy: SpyAudio = guest._audio
	var source := put_battlefield(1, "Grizzly Bears")
	revision += 1
	_show_table(guest, 1)
	await _pump()
	spy.played.clear()
	var redraws := guest.refresh_count
	# One resolution at the referee's: damage, a flip, damage again.
	g.deal_damage(source, TargetRef.player(0), 1)
	g.flip_coin(1)
	g.deal_damage(source, TargetRef.player(0), 2)
	revision += 1
	_show_table(guest, 1)
	await _pump()
	var show := _coin(guest)
	assert_not_null(show)
	if show == null:
		return
	assert_eq(spy.played.count("sfx_life_loss"), 1, "the damage before the flip sounds at once; the one after it waits")
	assert_eq(guest.refresh_count, redraws, "the table keeps the moment before the flip")
	assert_eq(guest.game.players[1].life, 17, "control: the view itself has moved on")
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(spy.played.count("sfx_life_loss"), 2, "the coin is down: the second damage sounds")
	await _pump()
	assert_gt(guest.refresh_count, redraws, "and the table is drawn")


func test_a_run_at_a_lan_seat_sounds_flip_by_flip() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var host := _net_screen(0)
	await _pump()
	var spy: SpyAudio = host._audio
	var source := put_battlefield(1, "Grizzly Bears")
	revision += 1
	_show_table(host, 0)
	await _pump()
	spy.played.clear()
	for i in 3:
		g.flip_coin(i % 2)
		g.deal_damage(source, TargetRef.player(i % 2), 1)
	revision += 1
	_show_table(host, 0)
	await _pump()
	var show := _coin(host)
	assert_not_null(show)
	if show == null:
		return
	assert_eq(show.flips.size(), 3)
	assert_eq(spy.played.count("sfx_life_loss"), 0)
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(spy.played.count("sfx_life_loss"), 1, "one coin down, one damage")
	show.press()
	assert_eq(spy.played.count("sfx_life_loss"), 3, "a press: all of it")
	assert_eq(_text(show, "Tally").count("H") + _text(show, "Tally").count("T"), 3)


func test_the_duels_end_at_a_lan_seat_waits_for_the_coin() -> void:
	CoinFlipShow.set_stored_style(CoinFlipShow.STYLE_WINDOW)
	var guest := _net_screen(1)
	await _pump()
	var ended: Array = []
	guest.duel_finished.connect(func(winner: int) -> void: ended.append(winner))
	var source := put_battlefield(0, "Grizzly Bears")
	g.flip_coin(0)
	g.deal_damage(source, TargetRef.player(1), 30)
	g.check_state_based_actions()
	assert_true(g.game_over, "control")
	revision += 1
	_show_table(guest, 1)
	await _pump()
	var show := _coin(guest)
	assert_not_null(show)
	if show == null:
		return
	assert_eq(ended, [], "no verdict while the coin turns")
	show.advance(CoinFlipShow.FIRST_SPIN)
	assert_eq(ended.size(), 1, "the coin is down: the duel's end is told")
