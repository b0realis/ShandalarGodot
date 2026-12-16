extends GameTest
## THE TURN SEARCH'S WORK CAP (robustness campaign 2026-12-16, rthreads-1;
## engine/ai/turn_search.gd). The search used to stop at a 0.5 s wall
## clock, read only between moves: under a Deck Lab run's own threads (or
## on a slower machine) the same board blew it and played the heuristic's
## pick where an idle desk played the search's, and on a wide board it ran
## for seconds anyway (forty creatures a side: 4–5 s, input held). Now
## every step into the pilot is charged its WORK before it is made, and a
## step past [constant TurnSearch.WORK_CAP] cuts the search — the same step
## on every machine. Pinned here: the cut is a count (a wide board is cut,
## not timed out, and twice the same); the clock decides nothing on a board
## the old fuse cut; every pilot call is charged before it is made; the
## work reads only the table and our own hand; the stats count the cuts.

const TS := preload("res://engine/ai/turn_search.gd")
const MINE := ["Grizzly Bears", "Hill Giant", "Gray Ogre", "Merfolk of the Pearl Trident",
	"Goblin Balloon Brigade", "Zombie Master", "War Mammoth", "Giant Spider"]
const THEIRS := ["Grizzly Bears", "Hill Giant", "Gray Ogre", "Scathe Zombies", "Llanowar Elves"]
## The hand the hunter's probe searched (rthreads, test_rt_fuse.gd).
const SEVEN := ["War Mammoth", "Giant Spider", "Llanowar Elves", "Lightning Bolt", "Fireball",
	"Giant Growth", "Hill Giant"]


func _pilot() -> AiPlayer:
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	g.set_agent(1, AiPlayer.new(1, AiProfile.wizard()))
	return ai


func _board(width: int, hand: Array, lands: int, theirs: Array = ["Lightning Bolt", "Giant Growth"]) -> void:
	for i in lands:
		put_battlefield(0, "Forest" if i % 2 == 0 else "Mountain")
	for i in width:
		put_battlefield(0, MINE[i % MINE.size()])
		put_battlefield(1, THEIRS[i % THEIRS.size()])
	for n in hand:
		give_hand(0, n)
	for n in theirs:
		give_hand(1, n)
	advance_to_step(Mtg.Step.MAIN1)


func _same(a: Dictionary, b: Dictionary) -> Array:
	return [[a["nodes"], a["branches"], a["work"], a["cut"], a["values"],
		(a["move"] as Dictionary).get("card", "")],
		[b["nodes"], b["branches"], b["work"], b["cut"], b["values"],
		(b["move"] as Dictionary).get("card", "")]]


# ---------------------------------------------------------- the count --

func test_a_wide_board_is_cut_by_the_count_not_timed_out() -> void:
	var ai := _pilot()
	_board(40, SEVEN, 12)
	var found := TS.choose(g, ai)
	gut.p("forty a side: %.1f ms, work %.1f, nodes %d" % [int(found["usec"]) / 1000.0,
		float(found.get("work", -1.0)), int(found["nodes"])])
	assert_true(bool(found.get("cut", false)), "the work cap cut it")
	assert_false(bool(found["blown"]), "the clock did not")
	assert_true((found["move"] as Dictionary).is_empty(), "the heuristic plays, as with no search")
	assert_lte(float(found["work"]), TS.WORK_CAP, "never past the cap")
	var again := TS.choose(g, ai)
	var pair := _same(found, again)
	assert_eq(pair[0], pair[1], "the same search, step for step")
	var stats: Dictionary = ai.get_meta(TS.STATS)
	assert_eq(int(stats.get("cut", 0)), 2, "both searches counted as cut")
	assert_eq(int(stats["blown"]), 0)
	assert_null(g.undo_log, "the game handed back")


func test_the_clock_decides_nothing_on_a_board_the_old_fuse_cut() -> void:
	# Seven cards with a Fireball, twelve lands, four creatures a side: the
	# old fuse blew on every repeat on the owner's desk (513–556 ms), so
	# what the Wizard played there depended on the machine.
	var ai := _pilot()
	_board(4, SEVEN, 12)
	var first := TS.choose(g, ai)
	gut.p("seven cards, twelve lands: %.1f ms, work %.1f, nodes %d, cut %s" % [
		int(first["usec"]) / 1000.0, float(first.get("work", -1.0)), int(first["nodes"]),
		first.get("cut", "?")])
	assert_false(bool(first["blown"]), "no clock")
	var second := TS.choose(g, ai)
	var pair := _same(first, second)
	assert_eq(pair[0], pair[1], "the same search twice")


func test_an_ordinary_board_is_searched_whole() -> void:
	# The boards the shipped decks reach are never cut.
	var ai := _pilot()
	put_battlefield(0, "Grizzly Bears")
	for i in 4: put_battlefield(0, "Forest")
	put_battlefield(1, "Grizzly Bears")
	give_hand(0, "War Mammoth")
	give_hand(0, "Giant Spider")
	give_hand(0, "Llanowar Elves")
	give_hand(1, "Giant Growth")
	advance_to_step(Mtg.Step.MAIN1)
	var found := TS.choose(g, ai)
	assert_gte((found["values"] as Array).size(), 2, "every candidate tried")
	assert_false(bool(found.get("cut", true)))
	assert_gt(float(found["work"]), 0.0, "and its work counted")
	assert_lt(float(found["work"]), TS.WORK_CAP / 4.0, "far below the cap")


# ------------------------------------------------------ every step paid --

func _walk(ai: AiPlayer, cap: float) -> TS.Walk:
	var walk := TS.Walk.new()
	walk.ai = ai
	walk.pid = 0
	walk.budget = 48
	walk.deadline = Time.get_ticks_usec() + 60000000
	walk.work_cap = cap
	walk.main1 = true
	for card in g.players[0].hand:
		walk.allowed[card.id] = true
	walk.hidden = TS._hidden_at(g, 0)
	walk.metas = TS._metas(ai)
	return walk


func test_every_pilot_call_is_charged_before_it_is_made() -> void:
	var ai := _pilot()
	_board(4, SEVEN, 6)
	var call := TS._call_work(g, _walk(ai, 0.0))
	assert_gt(call, 0.0)
	# Less than one call: nothing is asked of the pilot at all.
	var walk := _walk(ai, call * 0.5)
	var root := g.make_mark()
	g.undo_log.record_object(ai)
	walk.reveals_root = g._probe_reveals
	assert_eq(TS._moves(g, walk, true), [], "no capture")
	assert_true(walk.cut)
	assert_eq(walk.work, 0.0, "nothing charged for a step not made")
	# One call's worth: the capture is made, the next step is refused.
	walk = _walk(ai, call)
	walk.reveals_root = g._probe_reveals
	TS._moves(g, walk, true)
	assert_eq(walk.work, call, "the capture, and nothing after it")
	assert_true(walk.cut, "the release or activation probe was refused")
	# A rollout stops at the cap as well: its second call is refused.
	walk = _walk(ai, call * 1.5)
	walk.reveals_root = g._probe_reveals
	TS._rollout(g, walk)
	assert_lte(walk.work, call * 1.5)
	assert_true(walk.cut)
	g.unmake_to(root)
	g.end_search()
	assert_true(ai._turn_steer.is_empty() or not ai._turn_steer.has("force"))


# ---------------------------------------------------------- fair play --

func test_the_work_reads_the_table_and_our_hand_only() -> void:
	# Their hand, card for card another: the same work, the same search.
	var seen: Array = []
	for theirs in [["Lightning Bolt", "Giant Growth"], ["Fog", "Llanowar Elves"]]:
		before_each()
		var ai := _pilot()
		_board(6, ["Hill Giant", "Giant Spider"], 6, theirs)
		var call := TS._call_work(g, _walk(ai, TS.WORK_CAP))
		var found := TS.choose(g, ai)
		seen.append([call, found["work"], found["nodes"], found["values"]])
	assert_eq(seen[0], seen[1], "their hidden cards weigh nothing")
	# A public change does change it: a creature on the table, a card in
	# our own hand; a land weighs nothing.
	var walk := _walk(g.agents[0], TS.WORK_CAP)
	var base := TS._call_work(g, walk)
	put_battlefield(1, "Grizzly Bears")
	var wider := TS._call_work(g, walk)
	assert_gt(wider, base, "a creature on the table weighs")
	give_hand(0, "Grizzly Bears")
	var bigger := TS._call_work(g, walk)
	assert_gt(bigger, wider, "a card in our own hand weighs")
	put_battlefield(1, "Forest")
	assert_eq(TS._call_work(g, walk), bigger, "a land weighs nothing")
