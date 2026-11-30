extends GameTest
## A RESOLUTION'S MANA PAYMENT AT A NETWORK TABLE (SGManalink, protocol 32
## unchanged). The referee ([SgPracticeMatch]) is the one engine of a LAN
## duel. A card its seat's agent has marked "Choose the mana for its
## payments" (HumanAgent.mana_marks — the seat's own `mana_mark` op sets it since
## protocol 33, tests/unit/test_c1127k_lanmark_*.gd; here the test sets it
## on the referee's agent) has each "choose a card to tap for mana"
## held for the PAYING seat (the referee routes by the question's pid), the
## other seat shown nothing but who decides, and the same ops replay the
## same duel. Unmarked, the referee pays as it always did. Seat 1's Vault,
## at seat 1's upkeep, so the asked seat is not the one that started.

const LANDS := ["Island", "Swamp", "Mountain", "Forest", "Plains"]


func after_each() -> void:
	g = null


func _land(card_name: String, pid := 1) -> CardInstance:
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


## Seat 1's tapped Mana Vault and five lands at seat 1's upkeep, the
## referee seated over the game with both seats its players', the Vault
## marked for seat 1 when [param marked].
func _table(marked: bool) -> SgPracticeMatch:
	var vault := put_battlefield(1, "Mana Vault")
	for card_name in LANDS:
		put_battlefield(1, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	assert_eq(g.stack.size(), 1)
	var duel := SgPracticeMatch.new(42)
	duel.game = g
	g.set_agent(0, HumanAgent.new())
	var payer := HumanAgent.new()
	g.set_agent(1, payer)
	if marked:
		payer.set_mana_marks({vault.id: true})
	g.interactive_choices = true
	duel.view(0)
	duel.view(1)
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 6:
		assert_ok(duel.act(g.priority_player, {"op": "pass"}))
		guard += 1
	return duel


## The lands named in order, by their lines; the duel's log after the Vault.
func _paid(names: Array) -> Dictionary:
	before_each()
	var duel := _table(true)
	var vault := _land("Mana Vault")
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))   # Yes, pay {4}
	for card_name in names:
		assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1}, card_name)
		var view: Dictionary = duel.view(1).choice
		assert_true(String(view.get("prompt", "")).begins_with(
			"Mana Vault: choose a card to tap for mana ("), String(view.get("prompt", "")))
		assert_false(bool(view.get("cancel", false)), "a resolution's question must be answered")
		var lines: Array = view.get("options", [])
		if lines.is_empty():
			return {}
		assert_eq(String(lines[-1]), "Tap the rest for me", "the way back is the last line")
		assert_eq(duel.view(0).choice, {}, "the other seat is shown no question")
		assert_eq(int(duel.view(0).actor), 1, "only who decides")
		var line := _line(view, card_name)
		assert_gt(line, -1, "%s among %s" % [card_name, str(lines)])
		if line < 0:
			return {}
		assert_eq(String(view.cards[line]), duel._handle(1, _land(card_name)),
			"the line names the board card")
		assert_refused(duel.act(0, {"op": "choice", "picks": [line]}))
		assert_ok(duel.act(1, {"op": "choice", "picks": [line]}))
	assert_null(g.awaiting_choice)
	assert_false(vault.tapped)
	var tapped: Array = []
	for inst in g.players[1].battlefield:
		if inst.is_land() and inst.tapped:
			tapped.append(inst.data.card_name)
	tapped.sort()
	return {"tapped": tapped, "log": g.log_lines.duplicate(), "rng": g.rng.state,
		"unanswered": g.unanswered_choices.size()}


func test_the_paying_seat_chooses_its_lands_at_the_table() -> void:
	var paid := _paid(["Swamp", "Mountain", "Forest", "Plains"])
	if paid.is_empty():
		return
	assert_eq(paid.tapped, ["Forest", "Mountain", "Plains", "Swamp"], "the Island kept")
	assert_eq(paid.unanswered, 0)
	var again := _paid(["Swamp", "Mountain", "Forest", "Plains"])
	if again.is_empty():
		return
	assert_eq(again.log, paid.log, "the same ops replay the same duel")
	assert_eq(again.rng, paid.rng)


func test_an_unmarked_vault_pays_automatically_at_the_table() -> void:
	var duel := _table(false)
	var vault := _land("Mana Vault")
	assert_eq(duel.decision_state(), {"mode": "choice", "actor": 1})
	assert_ok(duel.act(1, {"op": "choice", "picks": [0]}))
	assert_null(g.awaiting_choice, "no card question")
	assert_false(vault.tapped)
	assert_eq(g.players[1].mana_pool.total(), 0)
	assert_eq(duel.decision_state().mode, "priority")
