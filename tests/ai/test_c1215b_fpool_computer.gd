extends GameTest
## THE COMPUTER AND "SPEND ONLY BLACK AND/OR RED MANA ON X" (campaign
## 2026-12-15b, fpool).
##
## The computer counts its X through the planner's rows
## ([method ManaPlanner.max_affordable_x]), which have long read a North Star
## charge, Sunglasses of Urza and Celestial Dawn into what a source may pay
## as. The pool did not pay Soul Burn's X that way, so the computer counted
## an X, tapped for it, and the engine refused the cast with the mana left
## to burn. The pool pays it now; these hold the computer's count and its
## payment to the engine's answer, and the search journal to undoing all of
## it.


func before_each() -> void:
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, true)
	CardRegistry.ensure_loaded()
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null
	for n in [3, 5, 8]:
		CardPacks.set_enabled("pack-%d" % n, false)


func _ai() -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(card_name: String, count: int) -> void:
	for _n in count:
		put_battlefield(0, card_name)


## The computer's own X count for [param card], as its casts ask it.
func _count(card: CardInstance) -> int:
	return ManaPlanner.max_affordable_x(g, 0, card.data.cost, g.spell_surcharge(0, card.data),
		[], card.data.x_color, g.mana_usage_keys(card.data, card))


## Seat 0 acts until it passes (12 lines at most), the stack resolved
## between its actions. Every line it said.
func _play(ai: AiPlayer) -> Array:
	var lines: Array = []
	for _n in 12:
		if g.game_over or g.priority_player != 0:
			break
		var line := ai.act(g)
		lines.append(line)
		if line == "pass" or line == "":
			break
		resolve_stack()
	return lines


## The computer holds Soul Burn against an opponent on [param life]: it
## casts it, the cast is taken, and nothing is left floating.
func _burns_them_out(life: int) -> void:
	g.players[1].life = life
	var burn := give_hand(0, "Soul Burn")
	g.recalculate()
	assert_eq(_count(burn), life, "the computer's count is the X the engine takes")
	assert_eq(g.max_x(0, burn), life, "and a person's window says the same")
	var lines := _play(_ai())
	assert_ne(burn.zone, Mtg.Zone.HAND, "the computer cast Soul Burn (it said %s)" % str(lines))
	assert_true(g.game_over or g.players[1].life <= 0, "for all of it: %d life left" % g.players[1].life)
	assert_eq(g.players[0].mana_pool.total(), 0, "no mana tapped for a refused cast")


func test_the_computer_casts_soul_burn_through_a_north_star_charge() -> void:
	_lands("Island", 7)
	g.players[0].any_color_spells = 1
	_burns_them_out(4)


func test_the_computer_casts_soul_burn_under_celestial_dawn() -> void:
	_lands("Island", 7)
	put_battlefield(0, "Celestial Dawn")
	_burns_them_out(4)


func test_the_computer_casts_soul_burn_with_the_sunglasses() -> void:
	_lands("Swamp", 1)
	_lands("Plains", 5)
	put_battlefield(0, "Sunglasses of Urza")
	_burns_them_out(3)


func test_the_computers_count_is_the_engines_on_every_board() -> void:
	# Whatever X the computer counts, tapping its own plan for it pays the
	# cast; and the engine's bound is never below it.
	var boards: Array = [
		[["Island", 7], [], true], [["Swamp", 2, "Island", 5], [], true],
		[["Island", 7], ["Celestial Dawn"], false], [["Swamp", 3, "Forest", 3], ["Celestial Dawn"], true],
		[["Swamp", 1, "Plains", 5], ["Sunglasses of Urza"], false],
		[["Swamp", 2, "Plains", 2, "Forest", 2], ["Sunglasses of Urza"], true],
		[["Swamp", 3, "Mountain", 2, "Forest", 3], [], false], [["Island", 7], [], false],
	]
	for board in boards:
		before_each()
		var lands: Array = board[0]
		for i in range(0, lands.size(), 2):
			_lands(String(lands[i]), int(lands[i + 1]))
		for permanent in board[1]:
			put_battlefield(0, String(permanent))
		if bool(board[2]):
			g.players[0].any_color_spells = 1
		var burn := give_hand(0, "Soul Burn")
		g.recalculate()
		var x := _count(burn)
		assert_eq(x, g.max_x(0, burn), "%s: the computer's count and the engine's bound" % str(board))
		var bill := g.spell_payment(0, burn.data, x, 1, burn)
		var paid := ManaPlanner.plan_and_pay(g, 0, bill["cost"], int(bill["extra"]), bill["usage"])
		var answer := g.cast_spell(0, burn, [TargetRef.player(1)], x)
		if paid:
			assert_eq(answer, "", "%s: X = %d, planned and paid, is taken" % [str(board), x])
		else:
			assert_eq(x, 0, "%s: only a card it cannot cast at all is left unpaid" % str(board))


func test_the_computer_is_not_offered_a_second_artifact_a_charge_cannot_pay() -> void:
	# Primitive Justice: the second artifact's red or green is an additional
	# cost, which a North Star charge does not pay. Four Islands and a
	# charge: one artifact, and the cast is taken.
	_lands("Island", 4)
	g.players[0].any_color_spells = 1
	var ring := put_battlefield(1, "Sol Ring")
	var tome := put_battlefield(1, "Jayemdae Tome")
	var justice := give_hand(0, "Primitive Justice")
	g.recalculate()
	var two := g.spell_payment(0, justice.data, 0, 2, justice, 0)
	assert_true(ManaPlanner.plan(g, 0, two["cost"], int(two["extra"]), two["usage"]).is_empty(),
		"no plan for two artifacts")
	var lines := _play(_ai())
	assert_ne(justice.zone, Mtg.Zone.HAND, "the computer cast it (it said %s)" % str(lines))
	assert_eq(int(ring.zone == Mtg.Zone.GRAVEYARD) + int(tome.zone == Mtg.Zone.GRAVEYARD), 1,
		"at one artifact")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_the_computer_buys_the_second_artifact_with_white_under_the_sunglasses() -> void:
	_lands("Mountain", 1)
	_lands("Plains", 3)
	put_battlefield(0, "Sunglasses of Urza")
	var ring := put_battlefield(1, "Sol Ring")
	var tome := put_battlefield(1, "Jayemdae Tome")
	var justice := give_hand(0, "Primitive Justice")
	g.recalculate()
	var lines := _play(_ai())
	assert_ne(justice.zone, Mtg.Zone.HAND, "the computer cast it (it said %s)" % str(lines))
	assert_eq(ring.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(tome.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[0].mana_pool.total(), 0)


# ------------------------------------------------------ the search journal --

## The journal undoes a Soul Burn paid at the window's X, resolved, to the
## last unit: the pool, the lands, the charge ([param charge]: the board
## had one), the card and the life.
func _undone(charge: bool) -> void:
	var burn := give_hand(0, "Soul Burn")
	g.recalculate()
	var lands: Array = g.players[0].battlefield.filter(func(i: CardInstance) -> bool: return i.is_land())
	add_mana(0, Mtg.ManaColor.C, 1)
	var before := str(g.players[0].mana_pool)
	var mark := g.make_mark()
	var x := g.max_x(0, burn)
	assert_gt(x, 0)
	var bill := g.spell_payment(0, burn.data, x, 1, burn)
	assert_true(ManaPlanner.plan_and_pay(g, 0, bill["cost"], int(bill["extra"]), bill["usage"]))
	assert_ok(g.cast_spell(0, burn, [TargetRef.player(1)], x))
	assert_eq(g.players[0].any_color_spells, 0)
	resolve_stack()
	assert_eq(g.players[1].life, 20 - x)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(burn.zone, Mtg.Zone.HAND, "the card is back in hand")
	assert_true(g.stack.is_empty())
	assert_eq(str(g.players[0].mana_pool), before, "the pool is as it floated")
	assert_eq(g.players[0].any_color_spells, 1 if charge else 0, "the charge is back")
	assert_eq(g.players[0].life, 20)
	assert_eq(g.players[1].life, 20)
	for land: CardInstance in lands:
		assert_false(land.tapped, "%s is untapped again" % land.data.card_name)
	# And the real cast after the look-ahead is the same cast.
	assert_eq(g.max_x(0, burn), x)
	assert_true(ManaPlanner.plan_and_pay(g, 0, bill["cost"], int(bill["extra"]), bill["usage"]))
	assert_ok(g.cast_spell(0, burn, [TargetRef.player(1)], x))


func test_the_journal_undoes_a_soul_burn_paid_through_a_charge() -> void:
	_lands("Swamp", 2)
	_lands("Island", 5)
	g.players[0].any_color_spells = 1
	_undone(true)


func test_the_journal_undoes_a_soul_burn_paid_under_celestial_dawn() -> void:
	_lands("Island", 7)
	put_battlefield(0, "Celestial Dawn")
	_undone(false)


func test_the_journal_undoes_a_soul_burn_paid_with_the_sunglasses() -> void:
	_lands("Swamp", 1)
	_lands("Plains", 5)
	put_battlefield(0, "Sunglasses of Urza")
	_undone(false)
