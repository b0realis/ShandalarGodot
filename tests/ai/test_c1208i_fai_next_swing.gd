extends GameTest
## THE NEXT SWING (campaign 2026-12-08; the owner: "if computer is
## approaching life that is sum of potential attackers, ai should try to
## block!"; [member AiProfile.minds_the_next_swing], every rung).
##
## The photo's board WITHOUT the Queen: the player's 4/4 Air Elemental
## attacks, an untapped Sengir Vampire beside it; the computer's only
## possible blocker is the 3/4 Air Elemental its Animate Dead raised (the
## Nettling Imp cannot block a flier, its Sengir Vampire is tapped). Their
## next swing is 4 + 4 = 8. Before the fix every rung took the hit at 5
## life and up (5 → 1). Now the life after this combat at or under 8 is
## desperate and the 3/4 chumps; at 20 (16 after) nothing changes.


func after_each() -> void:
	g = null


func _pilot(profile: AiProfile) -> AiPlayer:
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## The photo without the Queen, [param second] beside the attacker (the
## Sengir Vampire); returns [their attacker, our raised Air Elemental,
## their second creature].
func _photo(life: int, second := "Sengir Vampire") -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Nettling Imp")
	put_battlefield(0, "Sengir Vampire").tapped = true
	var raised := put_battlefield(1, "Air Elemental")
	g.destroy(raised, false)
	var animate := give_hand(0, "Animate Dead")
	add_mana(0, Mtg.ManaColor.B)
	add_mana(0, Mtg.ManaColor.C)
	assert_ok(g.cast_spell(0, animate, [TargetRef.card(raised)]))
	resolve_stack()
	var attacker := put_battlefield(1, "Air Elemental")
	var other := put_battlefield(1, second)
	for _i in 4:
		put_battlefield(1, "Island")
	g.players[0].life = life
	return [attacker, raised, other]


## Seat 1 attacks with [param attacker]; the blocks [param ai] declares.
func _blocks(ai: AiPlayer, attacker: CardInstance) -> Dictionary:
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, [attacker.id]))
	guard = 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	ai.act(g)
	assert_false(g.awaiting_blockers)
	return g.combat.blocks.duplicate()


func _rungs() -> Array:
	return [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]


func test_at_five_the_raised_elemental_blocks() -> void:
	for profile in _rungs():
		before_each()
		var board := _photo(5)
		var blocks := _blocks(_pilot(profile), board[0])
		assert_eq(blocks.get(board[1].id), board[0].id, (profile as AiProfile).profile_name)


func test_at_twelve_the_line_is_reached_and_it_blocks() -> void:
	for profile in _rungs():
		before_each()
		var board := _photo(12)
		var blocks := _blocks(_pilot(profile), board[0])
		assert_eq(blocks.get(board[1].id), board[0].id,
			"%s: 12 - 4 = 8 is the next swing" % (profile as AiProfile).profile_name)


func test_at_twenty_no_chump() -> void:
	for profile in _rungs():
		before_each()
		var board := _photo(20)
		assert_true(_blocks(_pilot(profile), board[0]).is_empty(),
			(profile as AiProfile).profile_name)


## A WALL CANNOT SWING: with a Wall of Swords (3/5, defender) beside the
## attacker instead of the Sengir, their next swing is the attacker's 4 —
## 12 - 4 = 8 is above it, and above every panic line, so no rung chumps.
func test_a_wall_is_not_in_the_swing() -> void:
	for profile in _rungs():
		before_each()
		var board := _photo(12, "Wall of Swords")
		assert_true(_blocks(_pilot(profile), board[0]).is_empty(),
			(profile as AiProfile).profile_name)


## NOT FOOLED BY THE TURN: their Sengir shrunk to 1/4 until end of turn
## still swings for 4 next turn (12 → 8: blocks); their Sengir pumped to
## 14/4 until end of turn swings for 4 too (20 → 16: no chump).
func test_this_turns_shrink_or_pump_is_gone_by_their_next_swing() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.wizard()]:
		before_each()
		var board := _photo(12)
		g.continuous.add_until_eot_pump(board[2].id, -3, 0)
		g.recalculate()
		assert_eq(board[2].cur_power, 1)
		var blocks := _blocks(_pilot(profile), board[0])
		assert_eq(blocks.get(board[1].id), board[0].id, (profile as AiProfile).profile_name)
		before_each()
		board = _photo(20)
		g.continuous.add_until_eot_pump(board[2].id, 10, 0)
		g.recalculate()
		assert_true(_blocks(_pilot(profile), board[0]).is_empty(), (profile as AiProfile).profile_name)


## The reading itself: every creature of theirs that could attack, with
## the power it swings with next turn.
func test_the_next_swing_reads_next_turns_power() -> void:
	var board := _photo(12)
	g.continuous.add_until_eot_pump(board[2].id, 5, 0)
	g.continuous.add_until_eot_base_pt(board[0].id, 0, 2)
	g.recalculate()
	var wall := put_battlefield(1, "Wall of Swords")
	var ai := _pilot(AiProfile.wizard())
	var swing := ai._next_swing(g)
	assert_eq(swing.get(board[0].id), 4)
	assert_eq(swing.get(board[2].id), 4)
	assert_false(swing.has(wall.id), "a wall does not attack")
	assert_eq(board[2].cur_power, 9, "and the board is given back")
	assert_eq(board[0].cur_power, 0)


## THE NULL: the knob off is the old declaration — the hit taken at 12.
func test_the_knob_off_is_the_old_declaration() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.wizard()]:
		before_each()
		(profile as AiProfile).minds_the_next_swing = false
		var board := _photo(12)
		assert_true(_blocks(_pilot(profile), board[0]).is_empty(),
			(profile as AiProfile).profile_name)
