extends GameTest
## THE X SWEEPER'S SHARE OF THE WORK (smoothness campaign 2026-12-16, sai-4;
## engine/ai/turn_search.gd `_call_work`, `_sweep_work`). The turn search's
## work cap counted a pilot call by our hand's size and the creatures on the
## table, and an Earthquake or a Hurricane in hand cost the ranking 20 to 80
## times what that said: the ranking sizes the sweeper at every X the mana
## pays and studies their next attack for each kill it could make. So the
## 5 s emergency fuse decided again on those boards — the desk finished
## some searches the Deck or the Quest would have blown, and the same seed
## played differently by machine. Pinned: such a search is cut by the count
## (never by the clock), the same twice; the share reads our hand and the
## table only; an activation is not charged it; a sweeper board the shipped
## decks reach is still searched whole.

const TS := preload("res://engine/ai/turn_search.gd")
const GREEN := ["Llanowar Elves", "Grizzly Bears", "Giant Spider", "War Mammoth", "Ironroot Treefolk", "Craw Wurm", "Elvish Archers"]
const WHITE := ["White Knight", "Serra Angel", "Savannah Lions", "Mesa Pegasus", "Pearled Unicorn", "Benalish Hero", "Northern Paladin"]
const BOARD := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Wall of Stone", "Goblin King"]
const SEVEN := ["Earthquake", "Hurricane", "Lightning Bolt", "Hill Giant", "Giant Growth", "Terror", "Serra Angel"]


func _pilot() -> AiPlayer:
	var ai := AiPlayer.new(g.active_player, AiProfile.wizard())
	g.set_agent(g.active_player, ai)
	g.set_agent(1 - g.active_player, AiPlayer.new(1 - g.active_player, AiProfile.wizard()))
	return ai


func _walk(ai: AiPlayer) -> TS.Walk:
	var walk := TS.Walk.new()
	walk.ai = ai
	walk.pid = ai.pid
	return walk


func _quake(hand: Array, board: int, lands: int, theirs: Array = ["Lightning Bolt", "Fog"]) -> void:
	before_each()
	g.rules.set_preset("fifth")
	advance_to_step(Mtg.Step.MAIN1)
	for pid in 2:
		for i in lands:
			put_battlefield(pid, ["Plains", "Island", "Swamp", "Mountain", "Forest"][i % 5])
		for i in board:
			put_battlefield(pid, BOARD[i % BOARD.size()])
	for c in hand:
		give_hand(g.active_player, c)
	for c in theirs:
		give_hand(1 - g.active_player, c)


func _green(hand: Array, width: int, lands: int) -> void:
	before_each()
	g.rules.set_preset("fifth")
	advance_to_step(Mtg.Step.MAIN1)
	var me := g.active_player
	for i in lands:
		put_battlefield(me, "Forest")
		put_battlefield(1 - me, "Plains")
	for i in width:
		put_battlefield(me, GREEN[i % GREEN.size()])
		put_battlefield(1 - me, WHITE[i % WHITE.size()])
	for c in hand:
		give_hand(me, c)


func _same(a: Dictionary, b: Dictionary) -> Array:
	return [[a["nodes"], a["branches"], a["work"], a["cut"], a["values"],
		(a["move"] as Dictionary).get("card", "")],
		[b["nodes"], b["branches"], b["work"], b["cut"], b["values"],
		(b["move"] as Dictionary).get("card", "")]]


func test_a_two_sweepers_are_cut_by_the_count_not_the_clock() -> void:
	# The hunter's board (sai-4): eight a side, eight lands, Earthquake,
	# Hurricane and a Giant Growth among seven cards. The shipped search ran
	# past the 5 s fuse on the owner's desk and was thrown away.
	_quake(SEVEN, 8, 8)
	var ai := _pilot()
	var first := TS.choose(g, ai)
	gut.p("two sweepers, eight a side: %.0f ms, work %.0f, nodes %d, cut %s, blown %s" % [
		int(first["usec"]) / 1000.0, float(first["work"]), int(first["nodes"]), first["cut"], first["blown"]])
	assert_false(bool(first["blown"]), "the clock decides nothing")
	assert_true(bool(first["cut"]), "the count does")
	assert_lte(float(first["work"]), TS.WORK_CAP)
	assert_true((first["move"] as Dictionary).is_empty(), "the heuristic plays, as with no search")
	var second := TS.choose(g, ai)
	var pair := _same(first, second)
	assert_eq(pair[0], pair[1], "the same search, step for step")
	assert_null(g.undo_log, "the game handed back")


func test_b_the_share_reads_our_hand_and_the_table() -> void:
	_quake(["Hill Giant", "Terror"], 6, 6)
	var ai := _pilot()
	var walk := _walk(ai)
	var plain := TS._call_work(g, walk)
	assert_eq(TS._sweep_work(g, walk), 0.0, "no X sweeper in hand: no share")
	give_hand(g.active_player, "Hurricane")
	var one := TS._call_work(g, walk)
	gut.p("six a side: %.1f units without the sweeper, %.1f with a Hurricane" % [plain, one])
	assert_gt(one, plain + 1.0, "a Hurricane in hand is charged its share")
	give_hand(g.active_player, "Earthquake")
	var two := TS._call_work(g, walk)
	assert_gt(two, one, "a second sweeper more")
	give_hand(g.active_player, "Giant Growth")
	var pumped := TS._call_work(g, walk)
	assert_gt(pumped - two, 2.0 * (two - one), "a pump instant multiplies the exchanges")
	assert_almost_eq(TS._call_work(g, walk, false), TS._call_work(g, walk) - TS._sweep_work(g, walk), 0.001,
		"an activation does not size the sweepers")
	# Their hand weighs nothing (docs/fair-play.md): another hand, the same work.
	var seen: Array = []
	for theirs in [["Lightning Bolt", "Fog"], ["Earthquake", "Giant Growth", "Hurricane"]]:
		_quake(["Hurricane", "Giant Growth", "Hill Giant"], 6, 6, theirs)
		var pilot := _pilot()
		seen.append([TS._call_work(g, _walk(pilot)), TS._sweep_work(g, _walk(pilot))])
	assert_eq(seen[0], seen[1], "their hidden cards weigh nothing")
	# The table does: a creature the X can now reach is one more exchange.
	_quake(["Hurricane"], 6, 6)
	var base := TS._sweep_work(g, _walk(_pilot()))
	put_battlefield(1 - g.active_player, "Craw Wurm")
	assert_gt(TS._sweep_work(g, _walk(g.agents[g.active_player])), base, "a new toughness in reach")


func test_c_a_sweeper_board_the_decks_reach_is_searched_whole() -> void:
	# Big Green's own hand on a board its games reach: five a side.
	_green(["Hurricane", "Giant Growth", "Craw Wurm"], 5, 6)
	var ai := _pilot()
	var found := TS.choose(g, ai)
	gut.p("Big Green, five a side: %.0f ms, work %.0f, nodes %d, cut %s" % [
		int(found["usec"]) / 1000.0, float(found["work"]), int(found["nodes"]), found["cut"]])
	assert_false(bool(found["cut"]), "never cut")
	assert_false(bool(found["blown"]))
	assert_gte((found["values"] as Array).size(), 2, "every candidate tried")
