extends GameTest
## GitHub issue #47 (2026-12-31): Spirit Link on the creature whose blow ends
## the duel. By the game's own rules the duel is over the moment the loser
## stands at 0, and Spirit Link's trigger — which waits for the stack — never
## resolves (CR 704.5a, 104.2a): in a dungeon, where the life goes on to the
## next room, those points are not gained. Under the 1997 rule that a player's
## life is checked at the end of a phase (Campaign Settings, Negative life is
## survivable) the trigger resolves first, and they are.


func _swing(phase_end: bool) -> void:
	g.rules.life_checked_at_phase_end = phase_end
	g.players[0].life = 7
	g.players[1].life = 3
	var bears := put_battlefield(0, "Hill Giant")
	var link := put_battlefield(0, "Spirit Link")
	link.attached_to = bears.id
	bears.attachments.append(link.id)
	g.recalculate()
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bears.id]))
	for _i in 30:
		if g.game_over: break
		if g.awaiting_blockers: g.declare_blockers(1, {})
		else: g.pass_priority(g.priority_player)
	assert_true(g.game_over)
	assert_eq(g.winner, 0)


func test_the_modern_check_ends_the_duel_before_the_link_drinks() -> void:
	_swing(false)
	assert_eq(g.players[0].life, 7)


func test_the_1997_check_lets_the_link_drink_first() -> void:
	_swing(true)
	assert_eq(g.players[0].life, 10)
