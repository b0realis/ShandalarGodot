extends GameTest
## WHOSE LOOP THE LOOP LIMIT NAMES (robustness campaign 2026-12-16,
## rengine-3; [constant MtgGame.LOOP_LIMIT]).
##
## Every cast, activation (mana abilities too) and trigger put on the stack is
## a step of the count, whoever's it is. The limit named the seat of the
## THOUSANDTH step, so a player's own loop was blamed on the other seat
## whenever that seat's trigger happened to be the thousandth: seat 0 runs
## tests/unit/test_loop_limit.gd's Sliver Queen + Heartstone + Ashnod's
## Altar loop by hand, seat 1 owns a Soul Warden (a trigger of seat 1's each
## round), and only the number of lands seat 0 tapped first decided whose
## step was the thousandth — "P1 created an infinite loop" after two. The
## limit names the seat with the most steps in the loop's last stretch now
## ([constant MtgGame.LOOP_TAIL]); a tie goes to the thousandth step's seat.

const PACKS := ["pack-9"]


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


class Seat extends DecisionAgent:
	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance], prompt: String) -> CardInstance:
		for c in candidates:
			if c.data.card_name == "Sliver":
				return c
		return super(game, pid, candidates, prompt)


func _loop_line() -> Dictionary:
	for i in g.log_lines.size():
		if String(g.log_meta[i].get("kind", "")) == "loop_limit":
			return {"line": g.log_lines[i], "pid": int(g.log_meta[i].get("pid", -1))}
	return {}


## Seat 0 taps [param lands] Forests, then runs the Queen loop until refused.
func _queen_loop(lands: int) -> void:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Heartstone")
	var queen := put_battlefield(0, "Sliver Queen")
	var altar := put_battlefield(0, "Ashnod's Altar")
	put_battlefield(1, "Soul Warden")
	g.set_agent(0, Seat.new())
	for i in lands:
		assert_ok(g.tap_for_mana(0, put_battlefield(0, "Forest")))
	add_mana(0, Mtg.ManaColor.C, 1)
	var rounds := 0
	while rounds < 2 * MtgGame.LOOP_LIMIT:
		if g.activate_ability(0, queen, 0) != "": break
		resolve_stack()
		if g.tap_for_mana(0, altar) != "": break
		rounds += 1
	assert_lt(rounds, 2 * MtgGame.LOOP_LIMIT, "the loop was stopped")


func test_a_players_loop_is_theirs_whoever_took_the_thousandth_step() -> void:
	for lands in [0, 1, 2, 3]:
		_queen_loop(lands)
		var said := _loop_line()
		assert_false(said.is_empty(), "%d lands: the limit spoke" % lands)
		assert_eq(g.loop_stopped_by, 0, "%d lands: seat 0's loop" % lands)
		assert_eq(String(said.get("line", "")),
			"P0 created an infinite loop — stopping at %d steps." % MtgGame.LOOP_LIMIT, "%d lands" % lands)
		assert_eq(int(said.get("pid", -1)), 0, "%d lands: the line is seat 0's" % lands)


func test_the_count_starts_clean_each_step() -> void:
	_queen_loop(2)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.loop_stopped_by, -1)
	assert_eq(str(g.get("loop_tail_steps")), "[0, 0]", "the next step counts afresh")


## Close to the limit, the seat with more steps in the stretch is named even
## when the thousandth step is the other's; a tie names the thousandth's.
func test_the_seat_with_more_steps_is_named() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	g.loop_steps = MtgGame.LOOP_LIMIT - 5
	for seat in [1, 1, 0, 1]:
		g._count_loop_step(seat)
	g._count_loop_step(0)   # the thousandth
	assert_eq(g.loop_stopped_by, 1, "three of seat 1's against two")
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	g.loop_steps = MtgGame.LOOP_LIMIT - 2
	g._count_loop_step(0)
	g._count_loop_step(1)   # the thousandth, a tie
	assert_eq(g.loop_stopped_by, 1, "a tie: the thousandth step's seat")


## The search journal takes the stretch's count back with the rest.
func test_a_search_leaves_the_count_as_it_found_it() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	g.loop_steps = MtgGame.LOOP_LIMIT - 3
	g._count_loop_step(1)
	var before := str(g.get("loop_tail_steps"))
	assert_eq(before, "[0, 1]", "control: the stretch counted seat 1's step")
	var mark := g.make_mark()
	g._count_loop_step(0)
	g._count_loop_step(0)
	assert_eq(g.loop_stopped_by, 0, "inside the search the limit holds")
	g.unmake_to(mark)
	g.end_search()
	assert_eq(str(g.get("loop_tail_steps")), before, "unwound")
	assert_eq(g.loop_stopped_by, -1)
