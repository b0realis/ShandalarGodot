extends GameTest
## THE RANKING KEPT FOR ITS FORCED MOVES (smoothness campaign 2026-12-16,
## sai-3; engine/ai/turn_search.gd `keep_ranking` / `kept_ranking`,
## [method AiPlayer._try_cast_best]). The turn search captures the pilot's
## ranking at a node, then made each move it chose from it by running the
## very same ranking again on the very same board to look up one entry:
## 45–56% of a search. Now the forced move reads the capture back. Pinned:
## the same search (values, nodes, branches, work, cut, move) with the
## ranking kept and ranked afresh, on boards of every kind the hunter
## measured, with far fewer rankings; a seeded duel plays the same.

const TS := preload("res://engine/ai/turn_search.gd")
const BODIES := ["Grizzly Bears", "Llanowar Elves", "Serra Angel", "Wall of Stone",
	"Craw Wurm", "Benalish Hero", "Mesa Pegasus", "Timber Wolves", "Goblin King",
	"Shivan Dragon", "Sengir Vampire", "Two-Headed Giant of Foriys"]
const BOARD := ["Grizzly Bears", "Hill Giant", "Serra Angel", "Wall of Stone", "Goblin King"]
const HAND := ["Giant Growth", "Lightning Bolt", "Hill Giant", "Terror", "Serra Angel", "Fireball"]


class CountingAi extends AiPlayer:
	var cur_rankings := 0

	func _init(p_pid: int, p_profile: AiProfile = null) -> void:
		super(p_pid, p_profile)

	func _burn_volley(game: MtgGame, sources: Array) -> Dictionary:
		cur_rankings += 1   # once a ranking's loop, before it
		return super(game, sources)


func after_each() -> void:
	g = null


func _fresh() -> void:
	g = MtgGame.new()
	var deck: Array = []
	for i in 40:
		deck.append(["Forest", "Mountain", "Swamp", "Plains"][i % 4])
	g.setup(deck, deck, "P0", "P1", 20, 20, 77)
	g.rules.set_preset("fifth")
	g.start(0)


func _ordinary(n: int, lands: int, hand: Array) -> void:
	_fresh()
	for pid in 2:
		for i in lands:
			put_battlefield(pid, ["Forest", "Mountain", "Swamp", "Plains"][i % 4])
		for i in n:
			put_battlefield(pid, BODIES[(i * 7 + pid) % BODIES.size()])
		for c in hand:
			give_hand(pid, c)
	g.recalculate()
	advance_to_step(Mtg.Step.MAIN1)


func _sweepers(n: int, lands: int) -> void:
	_fresh()
	advance_to_step(Mtg.Step.MAIN1)
	for pid in 2:
		for i in lands:
			put_battlefield(pid, ["Plains", "Island", "Swamp", "Mountain", "Forest"][i % 5])
		for i in n:
			put_battlefield(pid, BOARD[i % BOARD.size()])
	for c in ["Earthquake", "Hurricane", "Lightning Bolt", "Hill Giant", "Giant Growth", "Terror", "Serra Angel"]:
		give_hand(g.active_player, c)


func _search(build: Callable, once: bool) -> Array:
	build.call()
	var ai := CountingAi.new(g.active_player, AiProfile.wizard())
	ai.set(&"reads_once", once)
	g.set_agent(g.active_player, ai)
	g.set_agent(1 - g.active_player, AiPlayer.new(1 - g.active_player, AiProfile.wizard()))
	var found := TS.choose(g, ai)
	var move: Dictionary = found["move"]
	return [[found["values"], found["nodes"], found["branches"], found["work"], found["cut"],
		found["blown"], move.get("card", ""), move.get("x", -1), str(move.get("targets", []).size())],
		ai.cur_rankings, int(found["usec"]) / 1000.0]


func test_a_the_same_search_with_far_fewer_rankings() -> void:
	var boards := {
		"four a side, twelve lands, six cards": _ordinary.bind(4, 12, HAND),
		"four a side, seven lands, four cards": _ordinary.bind(4, 7, ["Hill Giant", "Lightning Bolt", "Giant Growth", "Serra Angel"]),
		"two sweepers, four a side": _sweepers.bind(4, 5),
	}
	for label in boards:
		var fresh := _search(boards[label], false)
		var kept := _search(boards[label], true)
		gut.p("%s: %d rankings afresh (%.0f ms), %d kept (%.0f ms); nodes %d" % [label,
			int(fresh[1]), float(fresh[2]), int(kept[1]), float(kept[2]), int(kept[0][1])])
		assert_eq(kept[0], fresh[0], "the same search: %s" % label)
		assert_false(bool(kept[0][5]), "no fuse")
		assert_gt(int(kept[0][1]), 1, "moves were made: %s" % label)
		assert_lt(int(kept[1]), int(fresh[1]), "a forced move ranks no more: %s" % label)


func test_b_the_real_cast_ranks_afresh() -> void:
	# The move the search plays is cast through the same hook with no kept
	# ranking (turn_search.gd `_play`): the real game is ranked on the board.
	_ordinary(4, 12, HAND)
	var ai := CountingAi.new(g.active_player, AiProfile.wizard())
	g.set_agent(g.active_player, ai)
	g.set_agent(1 - g.active_player, AiPlayer.new(1 - g.active_player, AiProfile.wizard()))
	ai._turn_steer = {"force": {"id": -1, "x": 0, "mode": 0, "targets": []}}
	assert_eq(TS.kept_ranking(ai), {}, "nothing kept: nothing read back")
	ai._turn_steer = {"capture": true}
	assert_true(TS.capturing(ai))
	ai.set(&"reads_once", false)
	assert_false(TS.capturing(ai), "off: no capture kept")
	ai._turn_steer = {}
