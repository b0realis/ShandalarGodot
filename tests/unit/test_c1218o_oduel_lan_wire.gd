extends GameTest
## TWO LAN PIECES OF CHOOSING MANA BY HAND (campaign 2026-12-18, oduel D2;
## SGManalink protocol 41).
##
## 1. A seat's `Choose mana by hand` reaches its table's referee: the
##    `payments_by_hand` op (`on`) sets the referee's agent for that seat,
##    so a payment a card asks for as it resolves holds that seat's pool and
##    asks it, as at a local table. A seat's preference, taken at any
##    moment like a mana mark; a person's seat only.
## 2. The mana a cast paid by hand holds aside names Mishra's Workshop's
##    artifact mana: `presentation.draft.aside` carries seven counts — W U B
##    R G C and, of the colorless, how much may be spent only on artifacts
##    — so a seat's `Spend 1 mana: artifact` is live as at a local table.
##    A six-count aside (protocol 40) is refused.

const B := Mtg.ManaColor.B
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


func _wire(action: Dictionary) -> Dictionary:
	return {"v": SgProtocol.VERSION, "type": "command", "seq": 1, "room": "r1", "revision": 3,
		"action": action}


# ------------------------------------------------- the seat's preference --

func test_the_op_is_a_wire_command_and_garbage_is_not() -> void:
	assert_eq(SgProtocol.FIELDS.get("payments_by_hand"), ["on"])
	assert_true(SgProtocol.valid(_wire({"op": "payments_by_hand", "on": true})))
	assert_true(SgProtocol.valid(_wire({"op": "payments_by_hand", "on": false})))
	for bad in [{"op": "payments_by_hand"}, {"op": "payments_by_hand", "on": 1},
			{"op": "payments_by_hand", "on": "yes"},
			{"op": "payments_by_hand", "on": true, "seat": 1}]:
		assert_false(SgProtocol.valid(_wire(bad)), str(bad))


func test_a_persons_seat_sets_its_referee_agent_at_any_moment() -> void:
	var duel := _referee()
	advance_to_step(Mtg.Step.MAIN1)
	assert_ne(duel.decision_state().actor, 1, "seat 1 is not the one deciding")
	assert_ok(duel.act(1, {"op": "payments_by_hand", "on": true}))
	assert_true((g.agents[1] as HumanAgent).payments_by_hand, "taken while the other seat decides")
	assert_false((g.agents[0] as HumanAgent).payments_by_hand, "the other seat's is its own")
	assert_ok(duel.act(1, {"op": "payments_by_hand", "on": false}))
	assert_false((g.agents[1] as HumanAgent).payments_by_hand)


func test_any_other_seat_kind_is_refused() -> void:
	var duel := _referee()
	g.set_agent(1, DecisionAgent.new())
	assert_eq(duel.act(1, {"op": "payments_by_hand", "on": true}), SgPracticeMatch.MANA_MARK_COMPUTER,
		"the computer pays for this seat")
	assert_refused(duel.act(2, {"op": "payments_by_hand", "on": true}))
	assert_refused(duel.act(0, {"op": "payments_by_hand", "on": "yes"}))


func test_the_seat_is_then_asked_for_its_pool_in_a_resolution() -> void:
	var vault := put_battlefield(1, "Mana Vault")
	for card_name in ["Island", "Swamp"]:
		put_battlefield(1, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	# The seat's switch arrives as it sits down, before any question.
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	assert_ok(duel.act(1, {"op": "payments_by_hand", "on": true}))
	assert_true((g.agents[1] as HumanAgent).payments_by_hand)
	g.interactive_choices = true
	add_mana(1, B, 2)
	duel.view(0)
	duel.view(1)
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))   # Yes, pay {4}
	assert_eq(duel.view(1).choice.get("options", []),
		["Spend 1 mana: black", "Tap a card for mana", "Tap the rest for me"])


# ------------------------------------------ the artifact mana set aside --

## Seat 0's main phase, a Sol Ring announced and submitted by hand with two
## of Mishra's Workshop's mana and one black floating: all set aside.
func _ring_waiting(duel: SgPracticeMatch) -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	var ring := give_hand(0, "Sol Ring")
	g.players[0].mana_pool.add_restricted(C, 2, "artifact")
	add_mana(0, B, 1)
	duel.view(0)
	assert_ok(duel.act(0, {"op": "prepare", "card": duel._handle(0, ring),
		"kind": "spell", "index": 0, "x": 0, "mode": 0}))
	assert_true(MtgGame.is_unpaid_refusal(duel.act(0, {"op": "submit", "targets": [], "hand": true})))
	return ring


func test_the_view_names_the_artifact_mana_aside() -> void:
	var duel := _referee()
	_ring_waiting(duel)
	assert_eq(SgDuelActions.aside_counts(g.players[0].mana_pool), [0, 0, 1, 0, 0, 2, 2],
		"W U B R G C, and of the colorless the artifact mana")
	var view: Dictionary = duel.view(0)
	assert_true(SgViewProtocol.game(view), "a valid 41 view")
	assert_eq(view.presentation.draft.get("aside"), [0, 0, 1, 0, 0, 2, 2])
	for bad: Variant in [[0, 0, 1, 0, 0, 2], [0, 0, 1, 0, 0, 2, 3], [0, 0, 1, 0, 0, 2, -1],
			[0, 0, 1, 0, 0, 2, 2, 0]]:
		var forged: Dictionary = view.duplicate(true)
		forged.presentation.draft.aside = bad
		assert_false(SgViewProtocol.game(forged), "refused: %s" % str(bad))


func test_a_seat_reads_its_artifact_mana_aside_as_a_local_table_holds_it() -> void:
	var duel := _referee()
	_ring_waiting(duel)
	var projection := SgDuelProjection.new()
	projection.ingest({"id": "r1", "seat": 0, "names": ["A", "B"], "game": duel.view(0), "deck": {},
		"revision": 1, "connected": [true, true]})
	var pool := projection.players[0].mana_pool
	assert_eq(pool.total_of(C), 2, "the readout")
	assert_eq(int(pool.aside_buckets().get("artifact", {}).get(C, 0)), 2,
		"waiting aside as artifact mana")
	assert_eq(pool.aside_of(B), 1)
	assert_true(pool.take_back(C, ["artifact"]), "given to an artifact")
	assert_false(pool.take_back(C, []), "and to nothing else")
