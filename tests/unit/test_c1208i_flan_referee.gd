extends GameTest
## GITHUB ISSUE #24 AT A LAN TABLE: THE REFEREE AND THE WIRE (SGManalink
## protocol 34, 2026-12-08). A seat's `submit` may say `hand` (it chooses
## this cast's mana); the referee ([SgPracticeMatch], [SgDuelActions]) then
## sets that seat's floating mana aside and gives it back to the cast one
## colour at a time on the seat's `spend` op (`color`, `count`). The peer
## is never trusted: a spend is refused — and moves nothing — unless the
## seat's own announcement paid by hand is open and that much of that
## colour waits aside for it; garbage never passes the wire at all. What
## waits aside always comes back: the cast made, withdrawn, replaced,
## passed, paid automatically, or its cost question answered. The view
## names it for the seat alone (`presentation.draft.aside`).

const B := Mtg.ManaColor.B
const U := Mtg.ManaColor.U
const C := Mtg.ManaColor.C


func after_each() -> void:
	g = null


func _referee() -> SgPracticeMatch:
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	return duel


func _wire(action: Dictionary, version := SgProtocol.VERSION) -> Dictionary:
	return {"v": version, "type": "command", "seq": 1, "room": "r1", "revision": 3, "action": action}


## Seat 0's main phase: a Specter in hand, {B}{B}{B} floating, an Island.
func _board(duel: SgPracticeMatch) -> Dictionary:
	advance_to_step(Mtg.Step.MAIN1)
	var specter := give_hand(0, "Hypnotic Specter")
	var island := put_battlefield(0, "Island")
	add_mana(0, B, 3)
	duel.view(0)
	return {"specter": specter, "island": island}


## The Specter announced and submitted by hand: everything set aside.
func _waiting(duel: SgPracticeMatch, board: Dictionary) -> void:
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, board["specter"]),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})),
		"nothing given yet: refused unpaid")
	assert_eq(g.players[0].mana_pool.aside_of(B), 3, "the three black wait aside")
	assert_eq(g.players[0].mana_pool.amount_of(B), 0)


func _pool() -> ManaPool:
	return g.players[0].mana_pool


# ============================================================== the wire ==

func test_protocol_34_carries_the_hand_and_the_spend() -> void:
	assert_gte(SgProtocol.VERSION, 34, "a new key and op an older 33 build would drop the guest over")
	assert_eq(SgProtocol.SUBPROTOCOL, "sgmanalink-local-v%d" % SgProtocol.VERSION)
	assert_true(SgProtocol.subprotocols().has("sgmanalink-local-v33"), "a 33 build is told, not hung up on")
	assert_eq(SgProtocol.FIELDS.get("spend"), ["color", "count"])
	assert_eq(SgProtocol.FIELDS.get("submit"), ["targets"], "hand is optional")
	assert_true(SgProtocol.valid(_wire({"op": "submit", "targets": []})), "a submit as 33 sent it")
	assert_true(SgProtocol.valid(_wire({"op": "submit", "targets": [["t1", 0]], "hand": true})))
	for color in [Mtg.ManaColor.W, U, B, Mtg.ManaColor.R, Mtg.ManaColor.G, C]:
		assert_true(SgProtocol.valid(_wire({"op": "spend", "color": color, "count": 1})))
	assert_true(SgProtocol.valid(_wire({"op": "spend", "color": B, "count": 40})))
	# What JSON brings back: numbers as floats.
	var read := SgProtocol.decode(SgProtocol.encode(_wire({"op": "spend", "color": B, "count": 2})).to_ascii_buffer())
	assert_false(read.is_empty(), "the host reads a spend")
	assert_false(SgProtocol.valid(_wire({"op": "spend", "color": B, "count": 1}, 33)),
		"a 33 message is another version's")


func test_garbage_hands_and_spends_are_not_wire_commands() -> void:
	for action: Dictionary in [
			{"op": "submit", "targets": [], "hand": 1},
			{"op": "submit", "targets": [], "hand": "yes"},
			{"op": "submit", "targets": [], "hand": null},
			{"op": "submit", "targets": [], "hand": [true]},
			{"op": "submit", "targets": [], "spend": {"4": 1}},
			{"op": "spend", "color": B},
			{"op": "spend", "count": 1},
			{"op": "spend", "color": 0, "count": 1},
			{"op": "spend", "color": 3, "count": 1},
			{"op": "spend", "color": 63, "count": 1},
			{"op": "spend", "color": 64, "count": 1},
			{"op": "spend", "color": -4, "count": 1},
			{"op": "spend", "color": 4.5, "count": 1},
			{"op": "spend", "color": "B", "count": 1},
			{"op": "spend", "color": [4], "count": 1},
			{"op": "spend", "color": null, "count": 1},
			{"op": "spend", "color": B, "count": 0},
			{"op": "spend", "color": B, "count": -1},
			{"op": "spend", "color": B, "count": 1.5},
			{"op": "spend", "color": B, "count": 1000001},
			{"op": "spend", "color": B, "count": "1"},
			{"op": "spend", "color": B, "count": 1, "seat": 0},
			{"op": "spend", "color": B, "count": 1, "card": "c1"}]:
		assert_false(SgProtocol.valid(_wire(action)), str(action))
		var bytes := SgProtocol.encode(_wire(action)).to_ascii_buffer()
		assert_eq(SgProtocol.decode(bytes), {}, "the host reads nothing of it: " + str(action))
	# Not a number JSON can carry: refused before it could be sent.
	assert_false(SgProtocol.valid(_wire({"op": "spend", "color": B, "count": INF})))


# ====================================================== the referee's truth ==

func test_a_cast_paid_by_hand_spends_only_what_was_given() -> void:
	var duel := _referee()
	var board := _board(duel)
	_waiting(duel, board)
	var view: Dictionary = duel.view(0)
	assert_true(SgViewProtocol.game(view), "a valid 34 view")
	# Seven counts since protocol 41 (campaign 2026-12-18): the last, of the
	# colorless, the artifact mana.
	assert_eq(view.presentation.draft.get("aside"), [0, 0, 3, 0, 0, 0, 0], "the seat is told what waits aside")
	assert_false(duel.view(1).presentation.draft.has("aside"), "the other seat is told nothing of it")
	assert_eq(view.players[0].mana_colors[2], 3, "the readout still counts it")
	assert_ok(duel.act(0, {"op": "spend", "color": B, "count": 2}))
	assert_eq(_pool().aside_of(B), 1)
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})))
	assert_ok(duel.act(0, {"op": "mana", "card": duel._handle(0, board["island"]), "index": 0}))
	assert_ok(duel.act(0, {"op": "submit", "targets": [], "hand": true}))
	assert_eq((board["specter"] as CardInstance).zone, Mtg.Zone.STACK, "B, B and the Island")
	assert_false(_pool().has_aside(), "the rest is back")
	assert_eq(_pool().amount_of(B), 1, "the third black floats, spendable")
	assert_false(duel.view(0).presentation.draft.has("aside"))


## Issue #77: a land that makes more of its color than the pips need leaves the
## rest to the seat, as at a local table.
func test_a_taps_mana_beyond_its_pips_waits_for_the_seat() -> void:
	var duel := _referee()
	var board := _board(duel)
	_pool().clear()
	add_mana(0, U, 2)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, board["specter"]),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})))
	add_mana(0, B, 3)      # what a storage land's tap makes
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})),
		"the third black is not taken for the {1}")
	assert_true(SgViewProtocol.game(duel.view(0)))
	assert_eq(duel.view(0).presentation.draft.get("aside"), [0, 2, 1, 0, 0, 0, 0])
	assert_ok(duel.act(0, {"op": "spend", "color": U, "count": 1}))
	assert_ok(duel.act(0, {"op": "submit", "targets": [], "hand": true}))
	assert_eq((board["specter"] as CardInstance).zone, Mtg.Zone.STACK)
	assert_eq([_pool().amount_of(B), _pool().amount_of(U), _pool().has_aside()], [1, 1, false])


func test_a_forged_or_impossible_spend_moves_nothing() -> void:
	var duel := _referee()
	var board := _board(duel)
	# No announcement at all, then one not paid by hand.
	assert_eq(duel.act(0, {"op": "spend", "color": B, "count": 1}), SgDuelActions.SPEND_NO_CAST)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, board["specter"]),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_eq(duel.act(0, {"op": "spend", "color": B, "count": 1}), SgDuelActions.SPEND_NO_CAST)
	assert_eq(_pool().amount_of(B), 3)
	assert_ok(duel.act(0, {"op": "cancel"}))
	_waiting(duel, board)
	var before := [_pool()._mana.duplicate(), _pool()._restricted.duplicate(true)]
	# More than waits aside; a colour that does not; the other seat; garbage
	# typed past the wire (the referee checks again).
	assert_eq(duel.act(0, {"op": "spend", "color": B, "count": 4}), SgDuelActions.SPEND_TOO_MUCH)
	assert_eq(duel.act(0, {"op": "spend", "color": U, "count": 1}), SgDuelActions.SPEND_TOO_MUCH)
	assert_eq(duel.act(1, {"op": "spend", "color": B, "count": 1}), "Wait for your decision.")
	for bad: Array in [[3, 1], ["B", 1], [null, 1], [B, 0], [B, -2], [B, 1.5], [B, "2"], [[B], 1]]:
		assert_eq(duel.act(0, {"op": "spend", "color": bad[0], "count": bad[1]}),
			SgDuelActions.SPEND_MALFORMED, str(bad))
	assert_eq([_pool()._mana, _pool()._restricted], before, "nothing moved")
	assert_eq((board["specter"] as CardInstance).zone, Mtg.Zone.HAND)


func test_the_other_seat_cannot_spend_a_cast_it_does_not_own() -> void:
	var duel := _referee()
	var board := _board(duel)
	_waiting(duel, board)
	# The draft is seat 0's: seat 1's holds_aside is false, its pool untouched.
	assert_false(duel.actions.holds_aside(1))
	assert_eq(duel.actions.spend(1, B, 1), SgDuelActions.SPEND_NO_CAST)
	assert_eq(_pool().aside_of(B), 3)


func test_restricted_mana_the_cast_cannot_spend_is_refused() -> void:
	var duel := _referee()
	var board := _board(duel)
	g.players[0].mana_pool.add_restricted(C, 1, "artifact")
	_waiting(duel, board)
	assert_eq(_pool().aside_of(C), 1)
	assert_eq(duel.act(0, {"op": "spend", "color": C, "count": 1}), SgDuelActions.SPEND_UNUSABLE,
		"artifact mana pays no creature")
	assert_eq(_pool().aside_of(C), 1, "and stays aside")


func test_everything_aside_comes_back() -> void:
	var duel := _referee()
	var board := _board(duel)
	# Withdrawn.
	_waiting(duel, board)
	assert_ok(duel.act(0, {"op": "cancel"}))
	assert_false(_pool().has_aside(), "cancel")
	assert_eq(_pool().amount_of(B), 3)
	# Passed: the mana floats back first.
	_waiting(duel, board)
	assert_ok(duel.act(0, {"op": "pass"}))
	assert_false(_pool().has_aside(), "pass")
	assert_eq(_pool().total_of(B), 3)
	# Paid automatically.
	advance_to_step(Mtg.Step.MAIN2)
	add_mana(0, B, 3)
	_waiting(duel, board)
	assert_ok(duel.act(0, {"op": "autopay", "excluded": [], "count": 1}))
	assert_false(_pool().has_aside(), "autopay")
	assert_ok(duel.act(0, {"op": "submit", "targets": []}))
	assert_eq((board["specter"] as CardInstance).zone, Mtg.Zone.STACK, "paid from the pool")
	assert_false((board["island"] as CardInstance).tapped, "the pool first, as ever")


func test_a_new_announcement_gives_back_the_old_ones_mana() -> void:
	var duel := _referee()
	var board := _board(duel)
	var ritual := give_hand(0, "Dark Ritual")
	duel.view(0)
	_waiting(duel, board)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, ritual),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_false(_pool().has_aside(), "the Specter's aside went back")
	assert_ok(duel.act(0, {"op": "submit", "targets": []}))
	assert_eq(ritual.zone, Mtg.Zone.STACK, "the Ritual paid from the pool")


func test_a_cost_question_keeps_the_picks_until_answered() -> void:
	var duel := _referee()
	advance_to_step(Mtg.Step.MAIN1)
	var swamp := put_battlefield(0, "Swamp")
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Grizzly Bears")
	add_mana(0, B, 1)
	var sacrifice := give_hand(0, "Sacrifice")
	duel.view(0)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, sacrifice),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})))
	assert_ok(duel.act(0, {"op": "mana", "card": duel._handle(0, swamp), "index": 0}))
	var asked := duel.act(0, {"op": "submit", "targets": [], "hand": true})
	assert_not_null(g.awaiting_choice, "which creature: the cast waits on the answer (%s)" % asked)
	if g.awaiting_choice == null:
		return
	assert_eq(_pool().aside_of(B), 1, "the black that floated before still waits aside")
	var picks: Array = []
	var view: Dictionary = duel.view(0)
	for i in view.choice.options.size():
		if String(view.choice.options[i]).contains("Grizzly Bears"):
			picks = [i]
			break
	assert_ok(duel.act(0, {"op": "choice", "picks": picks}))
	assert_eq(sacrifice.zone, Mtg.Zone.STACK)
	assert_true(swamp.tapped, "the Swamp gave its black")
	assert_false(_pool().has_aside(), "answered: given back")
	assert_eq(_pool().amount_of(B), 1, "the Swamp paid; the black that floated before is back")


func test_a_hand_submit_that_moves_mana_moves_the_room_on() -> void:
	# The views are sent again even though the cast was refused: the seat
	# must see its pool aside (SgLocalServer._command reads state_generation).
	var duel := _referee()
	var board := _board(duel)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, board["specter"]),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	var generation := duel.state_generation
	duel.act(0, {"op": "submit", "targets": [], "hand": true})
	assert_gt(duel.state_generation, generation, "set aside: the state moved")


func test_a_hostile_aside_in_a_view_is_refused_or_held_to_the_pool() -> void:
	var duel := _referee()
	var board := _board(duel)
	_waiting(duel, board)
	var view: Dictionary = duel.view(0)
	# Seven counts since protocol 41: a six-count (protocol 40) aside is refused.
	for bad: Variant in [[1, 2, 3], [0, 0, -1, 0, 0, 0, 0], [0, 0, "3", 0, 0, 0, 0], "3", {"B": 3},
			[0, 0, 3, 0, 0, 0], [0, 0, 3, 0, 0, 0, 0, 0], [0, 0, 1.5, 0, 0, 0, 0]]:
		var forged: Dictionary = view.duplicate(true)
		forged.presentation.draft.aside = bad
		assert_false(SgViewProtocol.game(forged), str(bad))
	# Well formed, but more than the pool holds: the projection holds it to
	# what floats, never makes mana.
	var forged: Dictionary = view.duplicate(true)
	forged.presentation.draft.aside = [9, 0, 99, 0, 0, 0, 0]
	assert_true(SgViewProtocol.game(forged))
	var projection := SgDuelProjection.new()
	projection.ingest({"id": "r1", "seat": 0, "names": ["A", "B"], "game": forged, "deck": {},
		"revision": 1, "connected": [true, true]})
	var pool := projection.players[0].mana_pool
	assert_eq(pool.total_of(B), 3, "three black, as the readout says")
	assert_eq(pool.aside_of(B), 3)
	assert_eq(pool.aside_of(Mtg.ManaColor.W), 0, "no white made from nothing")
	assert_eq(projection.players[1].mana_pool.has_aside(), false)
