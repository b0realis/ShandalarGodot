extends GameTest
## "CHOOSE THE MANA FOR ITS PAYMENTS" FOR A NETWORK SEAT (SGManalink
## protocol 33, 2026-11-30 — the owner: "should the mana mark work for a
## LAN guest? — yes, do it"). A seat sets or clears its own mark with the
## `mana_mark` op (`{"op": "mana_mark", "card": <its handle>, "on":
## <bool>}`); the referee ([SgPracticeMatch]) keeps each seat's marks,
## hands that seat's agent a copy (HumanAgent.set_mana_marks, as the local
## screen does) and names them in that seat's view only
## (`presentation.mana_marks`). Pinned here, through the ops alone:
##  * a guest marks its Mana Vault and is asked land by land at its upkeep;
##  * cleared, the Vault pays automatically again;
##  * a seat marks only for itself — the op names no seat, and a seat's
##    marks decide only the questions put to that seat (an opponent's
##    Nether Void, yes; the opponent's own Vault, no);
##  * a mark lives as long as its card is on the battlefield (CR 400.7);
##  * garbage is refused, at the wire and at the referee, without a crash;
##  * the same ops replay the same duel.
## Seat 1's Vault at seat 1's upkeep, so the asked seat is not the one
## that started.

const LANDS := ["Island", "Swamp", "Mountain", "Forest", "Plains"]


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


func _card(card_name: String, pid := 1) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _line(view: Dictionary, part: String) -> int:
	var lines: Array = view.get("options", [])
	for i in lines.size():
		if String(lines[i]).contains(part):
			return i
	return -1


func _mark(duel: SgPracticeMatch, pid: int, card: CardInstance, on := true) -> String:
	return duel.act(pid, {"op": "mana_mark", "card": duel._handle(pid, card), "on": on})


func _wire(action: Dictionary, version := SgProtocol.VERSION) -> Dictionary:
	return {"v": version, "type": "command", "seq": 1, "room": "r1", "revision": 3, "action": action}


## Seat 1's Mana Vault and five lands, the Vault tapped, at seat 0's first
## main phase (seat 0 has priority: the mark is no decision of the game's).
func _board() -> CardInstance:
	var vault := put_battlefield(1, "Mana Vault")
	for card_name in LANDS:
		put_battlefield(1, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	return vault


## On to seat 1's upkeep, its Vault's trigger resolved through the ops up
## to its first question ("pay {4}?"), answered yes.
func _to_the_upkeep_payment(duel: SgPracticeMatch) -> void:
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	assert_eq(g.stack.size(), 1, "the Vault's upkeep trigger")
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))   # Yes, pay {4}


func _tapped_lands(pid := 1) -> Array:
	var tapped: Array = []
	for inst in g.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			tapped.append(inst.data.card_name)
	tapped.sort()
	return tapped


# =============================================================== the wire ==

func test_protocol_33_carries_the_op() -> void:
	# 34 (issue #24, test_c1208i_flan_referee) keeps the op as 33 sent it.
	assert_gte(SgProtocol.VERSION, 33, "a new op an older 32 build would drop the guest over")
	assert_eq(SgProtocol.SUBPROTOCOL, "sgmanalink-local-v%d" % SgProtocol.VERSION)
	assert_true(SgProtocol.subprotocols().has("sgmanalink-local-v32"),
		"a 32 build is told, not hung up on")
	assert_eq(SgProtocol.FIELDS.get("mana_mark"), ["card", "on"])
	assert_true(SgProtocol.valid(_wire({"op": "mana_mark", "card": "c12", "on": true})))
	assert_true(SgProtocol.valid(_wire({"op": "mana_mark", "card": "c12", "on": false})))
	assert_false(SgProtocol.valid(_wire({"op": "mana_mark", "card": "c12", "on": true}, 32)),
		"a 32 message is another version's")


func test_garbage_marks_are_not_wire_commands() -> void:
	for action: Dictionary in [
			{"op": "mana_mark", "card": "c12"},
			{"op": "mana_mark", "on": true},
			{"op": "mana_mark", "card": "c12", "on": 1},
			{"op": "mana_mark", "card": "c12", "on": "yes"},
			{"op": "mana_mark", "card": "c12", "on": null},
			{"op": "mana_mark", "card": 12, "on": true},
			{"op": "mana_mark", "card": "", "on": true},
			{"op": "mana_mark", "card": "c".repeat(17), "on": true},
			{"op": "mana_mark", "card": "c1;drop", "on": true},
			{"op": "mana_mark", "card": ["c12"], "on": true},
			{"op": "mana_mark", "card": {"id": "c12"}, "on": true},
			{"op": "mana_mark", "card": "c12", "on": true, "seat": 1},
			{"op": "mana_mark", "card": "c12", "on": true, "pid": 0}]:
		assert_false(SgProtocol.valid(_wire(action)), str(action))
		var bytes := SgProtocol.encode(_wire(action)).to_ascii_buffer()
		assert_eq(SgProtocol.decode(bytes), {}, "the host reads nothing of it: " + str(action))


# ========================================================= the guest's mark ==

func test_a_guest_marks_its_vault_and_is_asked_land_by_land() -> void:
	var duel := _referee()
	var vault := _board()
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0})
	assert_ok(_mark(duel, 1, vault))
	var mine: Dictionary = duel.view(1)
	var theirs: Dictionary = duel.view(0)
	assert_true(SgViewProtocol.game(mine), "the marking seat's view is a valid 33 view")
	assert_true(SgViewProtocol.game(theirs))
	assert_eq(mine.presentation.mana_marks, [duel._handle(1, vault)], "the seat's view names its mark")
	assert_eq(theirs.presentation.mana_marks, [], "the other seat is shown none of it")
	var payer: HumanAgent = g.agents[1]
	assert_true(payer.wants_to_choose_mana(g, 1, vault), "the seat's agent is handed the mark")
	assert_false((g.agents[0] as HumanAgent).wants_to_choose_mana(g, 0, vault))
	assert_eq(payer.mana_marks, {vault.id: true}, "a copy in the agent's own shape")
	assert_false(is_same(payer.mana_marks, duel.mana_marks[1]), "never the referee's own dictionary")
	_to_the_upkeep_payment(duel)
	for card_name in ["Swamp", "Mountain", "Forest", "Plains"]:
		assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1}, card_name)
		var view: Dictionary = duel.view(1).choice
		assert_true(String(view.get("prompt", "")).begins_with(
			"Mana Vault: choose a card to tap for mana ("), String(view.get("prompt", "")))
		var lines: Array = view.get("options", [])
		if lines.is_empty():
			return
		assert_eq(String(lines[-1]), "Tap the rest for me")
		assert_eq(duel.view(0).choice, {}, "the other seat is asked nothing")
		var line := _line(view, card_name)
		assert_gt(line, -1, "%s among %s" % [card_name, str(lines)])
		if line < 0:
			return
		assert_ok(duel.act(1, {"op": "choice", "picks": [line]}))
	assert_null(g.awaiting_choice)
	assert_false(vault.tapped, "untapped: paid")
	assert_eq(_tapped_lands(), ["Forest", "Mountain", "Plains", "Swamp"], "the Island kept")
	assert_eq(g.unanswered_choices.size(), 0)


func test_cleared_the_vault_pays_automatically() -> void:
	var duel := _referee()
	var vault := _board()
	assert_ok(_mark(duel, 1, vault))
	assert_ok(_mark(duel, 1, vault, false))
	assert_eq(duel.view(1).presentation.mana_marks, [], "the tick is gone from the view")
	assert_false((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))
	assert_ok(_mark(duel, 1, vault, false))   # clearing twice is no error
	_to_the_upkeep_payment(duel)
	assert_null(g.awaiting_choice, "no card question")
	assert_false(vault.tapped)
	assert_eq(_tapped_lands().size(), 4, "the planner tapped four lands")
	assert_eq(g.players[1].mana_pool.total(), 0)
	assert_eq(duel.decision_state().mode, "priority")


func test_marking_twice_keeps_one_mark() -> void:
	var duel := _referee()
	var vault := _board()
	assert_ok(_mark(duel, 1, vault))
	assert_ok(_mark(duel, 1, vault))
	assert_eq(duel.view(1).presentation.mana_marks, [duel._handle(1, vault)])
	assert_eq(duel.mana_marks[1].size(), 1)


# ================================================== a seat marks for itself ==

func test_a_seat_marks_only_for_itself() -> void:
	var duel := _referee()
	var vault := _board()
	# Seat 0 marks the OPPONENT's Vault: its own mark, kept and shown to it
	# alone (a local player may mark an opponent's Nether Void, whose toll
	# is asked of that player) — but the Vault's "you may pay {4}" is put
	# to seat 1, whose agent holds no mark.
	assert_ok(_mark(duel, 0, vault))
	assert_eq(duel.view(0).presentation.mana_marks, [duel._handle(0, vault)])
	assert_eq(duel.view(1).presentation.mana_marks, [], "nothing reaches the other seat")
	assert_true(duel.mana_marks[1].is_empty())
	assert_false((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))
	_to_the_upkeep_payment(duel)
	assert_null(g.awaiting_choice, "the Vault's controller pays automatically")
	assert_false(vault.tapped)
	# The op names no seat: a command that tries is no command at all.
	assert_false(SgProtocol.valid(_wire({"op": "mana_mark", "card": "c1", "on": true, "seat": 1})))


func test_a_mark_on_an_opponents_nether_void_asks_its_marker() -> void:
	var duel := _referee()
	var nether := put_battlefield(1, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	assert_ok(_mark(duel, 0, nether))
	assert_true(duel.mana_marks[1].is_empty())
	var bears := give_hand(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(duel.act(0, {"op": "play", "card": duel._handle(0, bears)}))
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 4:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 0}, "the toll is the caster's")
	assert_ok(duel.act(0, {"op": "choice", "picks": [0]}))   # pay {3}
	var view: Dictionary = duel.view(0).choice
	assert_eq(String(view.get("prompt", "")), "Nether Void: choose a card to tap for mana ({3} left to pay).")
	assert_eq(String((view.get("options", [""]) as Array)[-1]), "Tap the rest for me")
	assert_eq(duel.view(1).choice, {})
	var line := _line(view, "Swamp")
	assert_gt(line, -1)
	if line < 0:
		return
	assert_ok(duel.act(0, {"op": "choice", "picks": [line]}))
	var rest: Array = duel.view(0).choice.get("options", [])
	assert_false(rest.is_empty(), "the next card")
	if rest.is_empty():
		return
	assert_ok(duel.act(0, {"op": "choice", "picks": [rest.size() - 1]}))   # the rest for me
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_true(_card("Swamp", 0).tapped, "the land the seat named")
	assert_eq(_tapped_lands(0).size(), 3)


# =========================================== a mark lives as long as its card ==

func test_a_mark_on_a_card_that_leaves_play_is_dropped() -> void:
	var duel := _referee()
	var vault := _board()
	assert_ok(_mark(duel, 1, vault))
	g.return_to_hand(vault)
	assert_eq(vault.zone, Mtg.Zone.HAND)
	assert_eq(duel.view(1).presentation.mana_marks, [], "a hand card wears no mark")
	assert_ok(duel.act(0, {"op": "pass"}))   # the next op settles the marks
	assert_true(duel.mana_marks[1].is_empty(), "dropped")
	assert_false((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))
	g.put_from_hand_into_play(vault, 1)
	assert_eq(vault.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(duel.view(1).presentation.mana_marks, [], "back, a new object, unmarked")
	assert_true(duel.mana_marks[1].is_empty())


func test_a_card_that_left_and_came_back_between_two_ops_is_unmarked() -> void:
	var duel := _referee()
	var vault := _board()
	assert_ok(_mark(duel, 1, vault))
	g.return_to_hand(vault)
	g.put_from_hand_into_play(vault, 1)   # the same instance, stamped afresh (CR 400.7)
	assert_eq(vault.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(duel.view(1).presentation.mana_marks, [], "the view already knows")
	assert_ok(duel.act(0, {"op": "pass"}))
	assert_true(duel.mana_marks[1].is_empty())
	assert_false((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))


# ================================================================ garbage ==

func test_garbage_at_the_referee_is_refused_without_a_crash() -> void:
	var duel := _referee()
	var vault := _board()
	var forest := _card("Forest")
	var held := give_hand(1, "Mana Vault")
	for action: Dictionary in [
			{"op": "mana_mark", "card": "c999", "on": true},
			{"op": "mana_mark", "card": 42, "on": true},
			{"op": "mana_mark", "card": duel._handle(1, vault), "on": 1},
			{"op": "mana_mark", "card": duel._handle(1, vault)},
			{"op": "mana_mark"},
			{"op": "mana_mark", "card": duel._handle(1, forest), "on": true},
			{"op": "mana_mark", "card": duel._handle(1, held), "on": true}]:
		assert_refused(duel.act(1, action), "")
	assert_refused(duel.act(1, {"op": "mana_mark", "card": duel._handle(1, forest), "on": true}),
		"asks for no mana payment")
	assert_refused(duel.act(1, {"op": "mana_mark", "card": "c999", "on": true}), "Card unavailable")
	assert_refused(duel.set_mana_mark(5, duel._handle(1, vault), true))
	assert_eq(duel.mana_marks, [{}, {}], "nothing was marked")
	# A seat its computer plays marks nothing (a bot is never a connection).
	g.set_agent(1, AiPlayer.new(1))
	assert_refused(_mark(duel, 1, vault))
	assert_eq(duel.mana_marks, [{}, {}])
	assert_eq(duel.decision_state(), {"mode": "priority", "actor": 0}, "the duel is where it was")


# ================================================================ replay ==

func _marked_upkeep() -> Dictionary:
	before_each()
	var duel := _referee()
	var vault := _board()
	assert_ok(_mark(duel, 1, vault))
	_to_the_upkeep_payment(duel)
	for card_name in ["Island", "Swamp", "Mountain", "Forest"]:
		var view: Dictionary = duel.view(1).choice
		var line := _line(view, card_name)
		if line < 0:
			return {}
		assert_ok(duel.act(1, {"op": "choice", "picks": [line]}))
	return {"tapped": _tapped_lands(), "log": g.log_lines.duplicate(), "rng": g.rng.state}


func test_the_same_ops_replay_the_same_duel() -> void:
	var one := _marked_upkeep()
	var two := _marked_upkeep()
	assert_false(one.is_empty())
	if one.is_empty():
		return
	assert_eq(one.tapped, ["Forest", "Island", "Mountain", "Swamp"], "the Plains kept")
	assert_eq(two.tapped, one.tapped)
	assert_eq(two.log, one.log)
	assert_eq(two.rng, one.rng)
