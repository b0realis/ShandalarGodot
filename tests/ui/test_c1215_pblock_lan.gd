extends GameTest
## Campaign 2026-12-15 (pblock B1) — THE BLOCK CHECK AT AN SGMANALINK TABLE,
## through the referee (`SgPracticeMatch`) and the real networked screen
## (`SgDuelView`).
##
## Measured before the fix: a seat's copy of an attacker under Goblin War
## Drums said it needed ONE blocker (the count was not sent), and a block
## declaration the referee refused left the seat with an EMPTY lineup — the
## screen cleared it when the declaration was "sent", before the refusal
## was read. Now:
##  * `cur_min_blockers` rides `presentation.cards[].flags`, so the seat
##    wears the same plates, frame and Situation Bar count as a local one,
##    and its Done answers a short block (and Okk's companion rule) before
##    anything is sent;
##  * the referee asks the engine about the WHOLE lineup before it declares
##    and answers in the local screen's words (`Illegal block. ….`);
##  * a refused lineup stays pencilled, whatever refused it.

const PACKS: Array[String] = ["pack-2", "pack-6", "pack-9", "pack-10"]

var referee: SgPracticeMatch
var revision := 1
var commands: Array = []
var refusals: Array = []


func before_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)
	CardPacks.set_enabled_many(PACKS, true)


func after_all() -> void:
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func before_each() -> void:
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	revision = 1
	commands.clear()
	refusals.clear()
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	referee = null
	g = null


# ---------------------------------------------------------------- fixture --

func _room(seat := 0) -> Dictionary:
	return {"id": "r1", "name": "Blocks", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


func _screen(seat := 0) -> SgDuelView:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var screen := SgDuelView.new()
	screen.stops.from_masks(PackedInt32Array([255, 255, 255, 255]))
	viewport.add_child(screen)
	screen.action_requested.connect(_act.bind(screen, seat))
	screen.present(_room(seat), true, false)
	return screen


func _act(action: Dictionary, screen: SgDuelView, seat: int) -> void:
	commands.append(action.duplicate(true))
	var error := referee.act(seat, action)
	if not error.is_empty():
		refusals.append(error)
		screen.show_notice(error)
	else: revision += 1
	screen.present.call_deferred(_room(seat), true, false)


func _pump() -> void:
	for i in 8: await get_tree().process_frame


func _local(screen: SgDuelView, card: CardInstance) -> CardInstance:
	return screen.game.find_instance(screen.projection.local_id(referee._handle(int(screen._room.seat), card)))


## Seat 1 attacks with [param attackers]; seat 0 is asked for its blocks.
func _attack(attackers: Array) -> void:
	g._probing = true
	g.active_player = 1
	g._enter_step(Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS))
	g.awaiting_attackers = true
	g._probing = false
	var ids: Array = []
	for card: CardInstance in attackers: ids.append(card.id)
	assert_ok(g.declare_attackers(1, ids))
	for _i in 10:
		if g.awaiting_blockers: break
		g.pass_priority(g.priority_player)
	assert_true(g.awaiting_blockers, "control: seat 0 declares blockers")


func _block(screen: SgDuelView, blocker: CardInstance, attacker: CardInstance) -> void:
	screen._pick_block(_local(screen, blocker))
	screen._pick_block(_local(screen, attacker))


func _prompt(screen: SgDuelView) -> String:
	return screen._prompt_label.text


## The seat pencils [param pairs] and presses Done: the declaration goes to
## the referee, which answers [param why], and the seat still holds its
## lineup and may go on.
func _assert_referee_refuses(screen: SgDuelView, pairs: Array, why: String) -> void:
	for pair: Array in pairs: _block(screen, pair[0], pair[1])
	var before := screen._block_map.duplicate(true)
	screen._on_done()
	assert_eq(commands.size(), 1, "the declaration was sent")
	assert_eq(commands[0].op, "block")
	assert_eq(refusals, ["Illegal block. %s." % why], "the referee's answer, in the local screen's words")
	await _pump()
	assert_true(g.awaiting_blockers, "the referee still waits")
	assert_true(g.combat.blocks.is_empty())
	assert_eq(screen._block_map, before, "the seat's lineup stays")
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS)
	assert_eq(_prompt(screen), "Illegal block. %s." % why)
	assert_false(screen.projection.locked, "and the seat may go on")


# ====================================================== the count is sent ==

func test_the_count_rides_the_cards_flags() -> void:
	put_battlefield(1, "Goblin War Drums")
	var bear := put_battlefield(1, "Grizzly Bears")
	var mine := put_battlefield(0, "Hill Giant")
	_attack([bear])
	var view := referee.view(0)
	assert_true(SgViewProtocol.game(view), "the view passes the wire check")
	var counts := {}
	for row: Dictionary in view.presentation.cards:
		counts[row.id] = row.flags.cur_min_blockers
	assert_eq(counts[referee._handle(0, bear)], 2, "the attacker under the Drums")
	assert_eq(counts[referee._handle(0, mine)], 1, "an ordinary creature")
	var screen := _screen()
	await _pump()
	assert_eq(_local(screen, bear).cur_min_blockers, 2, "the seat's card wears it")


func test_a_garbled_count_fails_the_wire_check() -> void:
	put_battlefield(1, "Goblin War Drums")
	var bear := put_battlefield(1, "Grizzly Bears")
	_attack([bear])
	for bad: Variant in ["2", true, 2.5, -2, SgProtocol.MAX_CARDS + 1, null]:
		var view := referee.view(0)
		view.presentation.cards[0].flags.cur_min_blockers = bad
		assert_false(SgViewProtocol.game(view), "refused: %s" % str(bad))
	var missing := referee.view(0)
	missing.presentation.cards[0].flags.erase("cur_min_blockers")
	assert_false(SgViewProtocol.game(missing), "refused: no count at all")


# ============================================= the seat's marks and answer ==

func test_a_seat_wears_the_plates_the_frame_and_the_count() -> void:
	put_battlefield(1, "Goblin War Drums")
	var bear := put_battlefield(1, "Grizzly Bears")
	var ogre := put_battlefield(1, "Gray Ogre")
	var giant := put_battlefield(0, "Hill Giant")
	_attack([bear, ogre])
	var screen := _screen()
	await _pump()
	assert_eq(screen.mode, DuelScreen.Mode.BLOCKERS, "control: the seat is asked for its blocks")
	var local_bear := _local(screen, bear)
	var local_ogre := _local(screen, ogre)
	assert_eq(screen._block_need_marks.rows(), [[local_bear.id, 0, 2], [local_ogre.id, 0, 2]])
	_block(screen, giant, bear)
	assert_eq(screen._block_need_marks.rows(), [[local_bear.id, 1, 2], [local_ogre.id, 0, 2]])
	assert_eq(screen._highlight_for(local_bear), MiniCard.Highlight.MANDATORY)
	assert_eq(screen._highlight_for(local_ogre), MiniCard.Highlight.TARGET_LEGAL)
	assert_eq(_prompt(screen), "Combat phase: Choose blockers. Grizzly Bears needs 2 blockers (1 so far).")


func test_a_seats_done_answers_a_short_block_and_sends_nothing() -> void:
	put_battlefield(1, "Goblin War Drums")
	var bear := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(0, "Craw Wurm")
	_attack([bear])
	var screen := _screen()
	await _pump()
	_block(screen, giant, bear)
	screen._on_done()
	assert_eq(commands, [], "nothing went to the referee")
	assert_eq(_prompt(screen), "Illegal block. Grizzly Bears must be blocked by at least 2 creatures.")
	assert_true(screen._block_map.has(_local(screen, giant).id), "the lineup stays")
	assert_false(screen.projection.locked)
	# The second blocker makes it legal: sent, taken, and the lineup is spent.
	_block(screen, wurm, bear)
	screen._on_done()
	assert_eq(commands.size(), 1)
	assert_eq(refusals, [])
	assert_false(g.awaiting_blockers, "the referee declared it")
	assert_true(g.combat.is_blocking(giant.id, bear.id))
	assert_true(g.combat.is_blocking(wurm.id, bear.id))
	await _pump()
	assert_eq(screen._block_map, {}, "the pencilled lineup went with the declaration")
	assert_ne(screen.mode, DuelScreen.Mode.BLOCKERS)


func test_a_seats_done_answers_okk_alone_in_the_same_words() -> void:
	var raider := put_battlefield(1, "Hill Giant")
	var okk := put_battlefield(0, "Okk")
	put_battlefield(0, "Craw Wurm")
	_attack([raider])
	var screen := _screen()
	await _pump()
	_block(screen, okk, raider)
	screen._on_done()
	assert_eq(commands, [], "nothing went to the referee")
	assert_eq(_prompt(screen), "Illegal block. Okk can't block unless a creature with greater power also blocks.")
	assert_true(screen._block_map.has(_local(screen, okk).id))


# ================================= a refusal from the referee keeps the lineup ==

func test_the_referee_answers_mogg_flunkies_alone_and_the_lineup_stays() -> void:
	var raider := put_battlefield(1, "Hill Giant")
	var flunkies := put_battlefield(0, "Mogg Flunkies")
	var bears := put_battlefield(0, "Grizzly Bears")
	_attack([raider])
	var screen := _screen()
	await _pump()
	await _assert_referee_refuses(screen, [[flunkies, raider]],
		"Mogg Flunkies needs at least 2 blocking creatures")
	# The lineup is mended from where it stood, not made again.
	_block(screen, bears, raider)
	screen._on_done()
	assert_eq(commands.size(), 2)
	assert_false(g.awaiting_blockers, "the mended lineup is declared")
	assert_true(g.combat.is_blocking(flunkies.id, raider.id))
	await _pump()
	assert_eq(screen._block_map, {})


func test_the_referee_answers_two_blockers_on_an_attacker_that_takes_one() -> void:
	var tiger := put_battlefield(1, "Stalking Tiger")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(0, "Craw Wurm")
	_attack([tiger])
	var screen := _screen()
	await _pump()
	await _assert_referee_refuses(screen, [[giant, tiger], [wurm, tiger]],
		"Stalking Tiger can't be blocked by more than 1 creature(s)")


func test_the_referee_answers_caverns_of_despair() -> void:
	put_battlefield(1, "Caverns of Despair")
	var a := put_battlefield(1, "Hill Giant")
	var b := put_battlefield(1, "Gray Ogre")
	var one := put_battlefield(0, "Craw Wurm")
	var two := put_battlefield(0, "Grizzly Bears")
	var three := put_battlefield(0, "Scryb Sprites")
	_attack([a, b])
	var screen := _screen()
	await _pump()
	await _assert_referee_refuses(screen, [[one, a], [two, a], [three, b]],
		"no more than 2 creatures can block each combat")


func test_the_referee_answers_a_lure_left_unblocked() -> void:
	var bear := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	g.attach_aura_from_anywhere(give_hand(1, "Lure"), bear, 1)
	var wurm := put_battlefield(0, "Craw Wurm")
	_attack([bear, giant])
	var screen := _screen()
	await _pump()
	await _assert_referee_refuses(screen, [[wurm, giant]], "Craw Wurm must block Grizzly Bears if able")


func test_the_referee_answers_a_blocker_under_orders_left_home() -> void:
	var bear := put_battlefield(1, "Grizzly Bears")
	var dog := put_battlefield(0, "Watchdog")
	var giant := put_battlefield(0, "Hill Giant")
	_attack([bear])
	var screen := _screen()
	await _pump()
	await _assert_referee_refuses(screen, [[giant, bear]], "Watchdog blocks each combat if able")
	assert_true(screen._block_map.has(_local(screen, giant).id))
	assert_not_null(dog)
