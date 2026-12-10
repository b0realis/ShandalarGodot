extends GameTest
## Rules campaign 2026-12-09 (fcards, R2 h) — OKK AT AN SGMANALINK TABLE.
## "Okk can't attack unless a creature with greater power also attacks. Okk
## can't block unless a creature with greater power also blocks." (CR 508.1c,
## 509.1b). The referee judged it alone: a networked seat could declare Okk
## by itself and was refused only after sending. The seat's view now carries
## its own companion requirements while it declares (`companions`: the kind,
## the creature, the requirement's words and the seat's creatures that meet
## it now), and the seat's game refuses such a declaration before sending it,
## in the words the local game uses.

var referee: SgPracticeMatch
var _revision := 1


func before_each() -> void:
	CardPacks.set_enabled("pack-10", true)
	CardRegistry.ensure_loaded()
	super.before_each()
	referee = SgPracticeMatch.new(42)
	referee.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	referee = null
	g = null
	for id in CardPacks.available_ids(): CardPacks.set_enabled(id, false)


func _room(seat := 0) -> Dictionary:
	_revision += 1
	return {"id": "r1", "name": "Okk", "seat": seat,
		"names": ["Azure Fox", "Amber Owl"], "revision": _revision,
		"ready": [true, true], "connected": [true, true], "game": referee.view(seat),
		"deck_names": referee.deck_names.duplicate(), "deck": {}}


## The seat's own game: the projection of the referee's view.
func _projection(seat := 0) -> SgDuelProjection:
	var view := referee.view(seat)
	assert_true(SgViewProtocol.game(view), "the view passes the wire check")
	var projection := SgDuelProjection.new()
	projection.ingest(_room(seat))
	return projection


func _local(projection: SgDuelProjection, card: CardInstance, seat := 0) -> int:
	return projection.local_id(referee._handle(seat, card))


func _sent(projection: SgDuelProjection) -> Array:
	var sent: Array = []
	projection.action_requested.connect(func(action: Dictionary) -> void: sent.append(action))
	return sent


func _attack_into_blocks(attackers: Array) -> void:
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


func test_okk_blocking_alone_is_refused_before_it_is_sent() -> void:
	var okk := put_battlefield(0, "Okk")
	var bear := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(0, "Craw Wurm")
	var raider := put_battlefield(1, "Hill Giant")
	var other := put_battlefield(1, "Gray Ogre")
	_attack_into_blocks([raider, other])
	var projection := _projection()
	var sent := _sent(projection)
	var why := projection.declare_blockers(0, {_local(projection, okk): [_local(projection, raider)]})
	assert_eq(why, "Okk can't block unless a creature with greater power also blocks",
		"the local game's own words")
	assert_true(sent.is_empty(), "nothing went to the referee")
	assert_false(projection.locked)
	why = projection.declare_blockers(0, {_local(projection, okk): [_local(projection, raider)],
		_local(projection, bear): [_local(projection, other)]})
	assert_eq(why, "Okk can't block unless a creature with greater power also blocks",
		"a smaller companion is no companion")
	assert_true(sent.is_empty())
	why = projection.declare_blockers(0, {_local(projection, okk): [_local(projection, raider)],
		_local(projection, wurm): [_local(projection, other)]})
	assert_eq(why, "", "a greater creature blocks beside it")
	assert_eq(sent.size(), 1, "sent")
	# The local engine's words are the same ones.
	assert_eq(g.declare_blockers(0, {okk.id: [raider.id]}),
		"Okk can't block unless a creature with greater power also blocks")


func test_okk_attacking_alone_is_refused_before_it_is_sent() -> void:
	var okk := put_battlefield(0, "Okk")
	var wurm := put_battlefield(0, "Craw Wurm")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_true(g.awaiting_attackers)
	var projection := _projection()
	var sent := _sent(projection)
	var why := projection.declare_attackers(0, [_local(projection, okk)])
	assert_eq(why, "Okk can't attack unless a creature with greater power also attacks")
	assert_true(sent.is_empty())
	assert_eq(projection.declare_attackers(0, [_local(projection, okk), _local(projection, wurm)]), "")
	assert_eq(sent.size(), 1)
	assert_eq(g.declare_attackers(0, [okk.id]),
		"Okk can't attack unless a creature with greater power also attacks")


func test_the_rows_name_the_seats_own_companions_only_while_it_declares() -> void:
	var okk := put_battlefield(0, "Okk")
	var bear := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(0, "Craw Wurm")
	put_battlefield(1, "Okk")
	assert_eq(referee.view(0).presentation.companions, [], "nobody is declaring")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var rows: Array = referee.view(0).presentation.companions
	assert_eq(rows.size(), 1, str(rows))
	assert_eq(rows[0], ["attack", referee._handle(0, okk), "a creature with greater power",
		[referee._handle(0, wurm)]])
	assert_false((rows[0][3] as Array).has(referee._handle(0, bear)))
	assert_eq(referee.view(1).presentation.companions, [], "the other seat is sent none")


func test_a_humbled_okk_has_no_row() -> void:
	CardPacks.set_enabled("pack-9", true)
	CardRegistry.ensure_loaded()
	put_battlefield(0, "Okk")
	put_battlefield(1, "Humility")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_eq(referee.view(0).presentation.companions, [], "no ability, no requirement")


func test_a_forged_companion_row_fails_the_wire_check() -> void:
	var okk := put_battlefield(0, "Okk")
	put_battlefield(0, "Craw Wurm")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	var view := referee.view(0)
	assert_true(SgViewProtocol.game(view), "control: the honest view")
	var forged := view.duplicate(true)
	forged.presentation.companions = [["attack", referee._handle(0, okk), "x", ["c999"]]]
	assert_false(SgViewProtocol.game(forged), "a companion this view never carried")
	forged = view.duplicate(true)
	forged.presentation.companions = [["steal", referee._handle(0, okk), "x", []]]
	assert_false(SgViewProtocol.game(forged), "an unknown kind")
	forged = view.duplicate(true)
	forged.presentation.companions = [["block", referee._handle(0, okk), 7, []]]
	assert_false(SgViewProtocol.game(forged), "words that are no text")
	forged = view.duplicate(true)
	forged.presentation.erase("companions")
	assert_false(SgViewProtocol.game(forged), "the key is part of the view")
