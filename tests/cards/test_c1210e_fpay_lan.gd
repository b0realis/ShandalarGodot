extends GameTest
## A PERSON'S ASKING SOURCES AT A NETWORK TABLE (campaign 2026-12-10, fpay
## P1(b); SGManalink protocol unchanged). The referee ([SgPracticeMatch]) is
## the one engine of a LAN duel, and its guest seat is a person: a charged
## Red Mana Battery joins that seat's payment. Paid by hand (the seat marked
## its Mana Vault — the `mana_mark` op since protocol 33), the guest names
## the battery on the "choose a card to tap" line and is then asked how many
## counters, on the same `choice` op, held for the paying seat alone; the
## same ops replay the same duel. Seat 1's Vault, at seat 1's upkeep.


func after_each() -> void:
	g = null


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


## Seat 1's tapped, marked Mana Vault, a Red Mana Battery with three
## counters and two lands, at seat 1's upkeep with the {4} offer held.
func _table() -> SgPracticeMatch:
	var vault := put_battlefield(1, "Mana Vault")
	var battery := put_battlefield(1, "Red Mana Battery")
	battery.counters["charge"] = 3
	for card_name in ["Island", "Swamp"]:
		put_battlefield(1, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	var payer := HumanAgent.new()
	g.set_agent(1, payer)
	payer.set_mana_marks({vault.id: true})
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	return duel


## The guest pays with the battery, spending [param counters] more than the
## fewest, then the Island; what is left.
func _paid(extra_counters: int) -> Dictionary:
	before_each()
	var duel := _table()
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))   # Yes, pay {4}
	var view: Dictionary = duel.view(1).choice
	var line := _line(view, "Red Mana Battery")
	assert_gt(line, -1, "the battery is a line: %s" % str(view.get("options", [])))
	if line < 0:
		return {}
	assert_ok(duel.act(1, {"op": "choice", "picks": [line]}))
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1}, "how many counters")
	var count: Dictionary = duel.view(1).choice
	assert_eq(String(count.get("prompt", "")),
		"Red Mana Battery: How many counters do you wish to spend for additional mana? (max: 3)")
	assert_eq(count.get("options", []), ["1", "2", "3"], "one is the fewest that pays")
	assert_eq(duel.view(0).choice, {}, "the other seat is shown no question")
	assert_refused(duel.act(0, {"op": "choice", "picks": [0]}))
	assert_ok(duel.act(1, {"op": "choice", "picks": [extra_counters]}))
	var guard := 0
	while g.awaiting_choice != null and guard < 4:
		var lines: Array = duel.view(1).choice.get("options", [])
		assert_ok(duel.act(1, {"op": "choice", "picks": [lines.size() - 1]}))   # the rest for me
		guard += 1
	assert_null(g.awaiting_choice)
	var battery := _card("Red Mana Battery")
	return {"vault": _card("Mana Vault").tapped, "charge": int(battery.counters.get("charge", 0)),
		"pool": g.players[1].mana_pool.total(), "log": g.log_lines.duplicate(),
		"unanswered": g.unanswered_choices.size()}


func test_the_guest_names_its_battery_and_its_counters() -> void:
	var paid := _paid(0)
	if paid.is_empty():
		return
	assert_false(bool(paid.vault), "paid: the Vault untaps")
	assert_eq(int(paid.charge), 2, "the one counter the guest spent")
	assert_eq(int(paid.pool), 0)
	assert_eq(int(paid.unanswered), 0)
	var again := _paid(0)
	if again.is_empty():
		return
	assert_eq(again.log, paid.log, "the same ops replay the same duel")


func test_the_guest_may_spend_more() -> void:
	var paid := _paid(2)   # three counters: the battery pays the whole {4}
	if paid.is_empty():
		return
	assert_false(bool(paid.vault))
	assert_eq(int(paid.charge), 0)
	assert_eq(int(paid.pool), 0, "nothing floats")
