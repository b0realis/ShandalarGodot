extends GameTest
## A RESOLUTION'S MANA PAYMENT, TAPPED BY THE PLAYER (a player's report,
## 2026-11-30: "Mana Vault on upkeep — does not let you choose the mana used
## to untap it"; the owner: "the player should be able to right-click on the
## card and select automatic/manual payment"). Unmarked — the default —
## MtgGame.try_pay taps from its plan exactly as before. A card the seat has
## marked "Choose the mana for its payments" (HumanAgent.mana_marks) has its
## payments walked source by source through Word of Command's land-by-land
## questions (engine/player_command.gd, `pay_by_hand`, `_choose_step`), each
## held open by the pre-flight like any other question of the resolution.
## Seat 0 is the human seat throughout.

const LANDS := ["Island", "Swamp", "Mountain", "Forest", "Plains"]


## Records the card questions it is put and answers with the default.
class Recorder extends DecisionAgent:
	var cards: Array = []

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		cards.append(prompt)
		return super.answer_card(game, pid, candidates, prompt)


func after_each() -> void:
	g = null


func _land(card_name: String, pid := 0) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.card_name == card_name:
			return inst
	return null


func _tapped(pid := 0) -> Array:
	var out: Array = []
	for inst in g.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			out.append(inst.data.card_name)
	out.sort()
	return out


## Seat 0's Mana Vault, tapped, at the upkeep of seat 0's turn 3 with the
## {4} offer on the stack; [param lands] untapped beside it.
func _vault_upkeep(lands: Array) -> CardInstance:
	var vault := put_battlefield(0, "Mana Vault")
	for card_name in lands:
		put_battlefield(0, card_name)
	advance_to_step(Mtg.Step.MAIN1)
	g.tap_permanent(vault)
	advance_to_next_turn()
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 0)
	assert_eq(g.stack.size(), 1, "the Vault's {4} offer")
	return vault


## The human seat at [param pid], with [param marked] marked "Choose the
## mana for its payments".
func _human(pid := 0, marked: Array = []) -> HumanAgent:
	var human := HumanAgent.new()
	g.set_agent(pid, human)
	g.interactive_choices = true
	var marks := {}
	for inst: CardInstance in marked:
		marks[inst.id] = true
	human.set_mana_marks(marks)
	return human


## Pass until a question holds the duel or the stack is empty.
func _pass_until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and not g.game_over \
			and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _questions_from(source: String) -> Array:
	var out: Array = []
	for choice: PlayerChoice in g.choice_log:
		if choice.source == source:
			out.append(choice)
	return out


## The Vault paid with [param answers] after its offer — the human seat,
## the Vault marked when [param marked]; or, with no answers at all, by a
## seat that answers for itself. What was tapped and what is left.
func _paid(answers: Array, lands: Array, marked := false) -> Dictionary:
	before_each()
	var vault := _vault_upkeep(lands)
	if answers.is_empty():
		resolve_stack()
	else:
		_human(0, [vault] if marked else [])
		_pass_until_held()
		for answer in answers:
			if g.awaiting_choice == null:
				break
			var value: Variant = answer
			if answer is String and String(answer) != "":
				value = _land(String(answer)).id
			assert_ok(g.answer_choice(value))
	return {"tapped": _tapped(), "vault": vault.tapped, "pool": g.players[0].mana_pool.total(),
		"held": g.awaiting_choice != null, "log": g.log_lines.slice(g.log_lines.size() - 6)}


# --------------------------------------------------- the default: automatic --

func test_an_unmarked_vault_pays_automatically_as_before() -> void:
	var plain := _paid([], LANDS)
	assert_false(bool(plain["vault"]), "the planner's payment untaps it")
	assert_eq((plain["tapped"] as Array).size(), 4)
	var human := _paid([true], LANDS)
	assert_false(bool(human["held"]), "no question after the offer")
	for key in ["tapped", "vault", "pool"]:
		assert_eq(human[key], plain[key], "%s: the player's Vault pays as the planner always did" % key)
	assert_eq(_questions_from("Mana Vault").size(), 1, "the offer, and nothing more")
	assert_eq(g.unanswered_choices.size(), 0)


func test_a_computer_seat_is_never_asked_which_card() -> void:
	var plain := _paid([], LANDS)
	before_each()
	var vault := _vault_upkeep(LANDS)
	var computer := Recorder.new()
	g.set_agent(0, computer)
	_human(1, [vault])   # even a mark on the table is not the computer's
	_pass_until_held()
	assert_null(g.awaiting_choice, "nothing holds a seat that answers for itself")
	resolve_stack()
	assert_eq(computer.cards, [], "no \"choose a card to tap\" question")
	assert_false(vault.tapped)
	assert_eq(_tapped(), plain["tapped"], "the planner's lands, as before")


# ------------------------------------------------------- a marked Mana Vault --

func test_a_marked_vault_asks_and_keeps_the_chosen_lands() -> void:
	var vault := _vault_upkeep(LANDS)
	_human(0, [vault])
	_pass_until_held()
	var held: Array = []
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the offer is held")
	if asked == null:
		return
	held.append(asked.prompt)
	assert_eq(asked.kind, PlayerChoice.Kind.YES_NO)
	assert_ok(g.answer_choice(true))
	var left := ["{4}", "{3}", "{2}", "{1}"]
	var picks := ["Swamp", "Mountain", "Forest", "Plains"]
	for i in picks.size():
		asked = g.awaiting_choice
		assert_not_null(asked, "a card for %s" % left[i])
		if asked == null:
			return
		held.append(asked.prompt)
		assert_eq(asked.kind, PlayerChoice.Kind.CARD)
		assert_eq(asked.pid, 0)
		assert_eq(asked.source, "Mana Vault")
		assert_false(asked.is_cost, "a question of the resolution")
		assert_eq(asked.prompt, "Mana Vault: choose a card to tap for mana (%s left to pay)." % left[i])
		assert_eq(asked.candidates.size(), 5 - i, "every land that still helps")
		assert_true(asked.optional)
		assert_eq(asked.decline_label, "Tap the rest for me")
		assert_true(asked.candidates.has(_land("Island")), "the Island could pay too")
		assert_eq(_tapped(), [], "the taps wait for the last answer")
		assert_true(vault.tapped)
		assert_ok(g.answer_choice(_land(picks[i]).id))
	assert_null(g.awaiting_choice, "paid")
	assert_false(vault.tapped, "the Vault untaps")
	assert_false(_land("Island").tapped, "the blue source the player kept")
	assert_eq(_tapped(), ["Forest", "Mountain", "Plains", "Swamp"])
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g._engine_paying, 0)
	assert_eq(g.unanswered_choices.size(), 0, "nothing was decided for the player")
	# THE PRE-FLIGHT ASKS NOTHING TWICE: one hold per question, each
	# question filed once by the real run, every one the player's.
	assert_eq(held.size(), 5)
	for i in held.size():
		for j in range(i + 1, held.size()):
			assert_ne(held[i], held[j], "held once: %s" % held[i])
	var filed := _questions_from("Mana Vault")
	assert_eq(filed.size(), 5)
	for choice: PlayerChoice in filed:
		assert_true(choice.answered_by_player, choice.prompt)
	var pays := 0
	for line in g.log_lines:
		if line.contains("pays {4}"):
			pays += 1
	assert_eq(pays, 1, "paid once, not once per probe")


func test_taking_the_first_card_each_time_taps_the_plan() -> void:
	var plain := _paid([], LANDS)
	before_each()
	var vault := _vault_upkeep(LANDS)
	_human(0, [vault])
	_pass_until_held()
	assert_ok(g.answer_choice(true))
	var guard := 0
	while g.awaiting_choice != null and guard < 8:
		var asked: PlayerChoice = g.awaiting_choice
		assert_ok(g.answer_choice(asked.candidates[0].id))   # the hint
		guard += 1
	assert_gt(guard, 0, "the marked Vault asked")
	assert_false(vault.tapped)
	assert_eq(_tapped(), plain["tapped"], "the planner's pick is offered first")


func test_unmarking_returns_to_automatic() -> void:
	var vault := _vault_upkeep(LANDS)
	var human := _human(0, [vault])
	human.set_mana_marks({})
	_pass_until_held()
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice, "no card question once the mark is off")
	assert_false(vault.tapped)
	assert_eq(_tapped().size(), 4)


func test_tap_the_rest_for_me_hands_the_rest_to_the_planner() -> void:
	var vault := _vault_upkeep(LANDS)
	_human(0, [vault])
	_pass_until_held()
	assert_ok(g.answer_choice(true))
	assert_ok(g.answer_choice(_land("Island").id))
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the next card")
	if asked == null:
		return
	assert_eq(asked.candidates.size(), 4)
	assert_ok(g.answer_choice(""))   # "Tap the rest for me"
	assert_null(g.awaiting_choice)
	assert_false(vault.tapped)
	assert_true(_land("Island").tapped, "the card the player named")
	assert_eq(_tapped().size(), 4, "and three more of the planner's")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.unanswered_choices.size(), 0)


func test_floating_mana_pays_first() -> void:
	var vault := _vault_upkeep(LANDS)
	add_mana(0, Mtg.ManaColor.C, 2)
	_human(0, [vault])
	_pass_until_held()
	assert_ok(g.answer_choice(true))
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked)
	if asked == null:
		return
	assert_eq(asked.prompt, "Mana Vault: choose a card to tap for mana ({2} left to pay).",
		"the floating {C}{C} already counted")
	assert_ok(g.answer_choice(_land("Swamp").id))
	assert_ok(g.answer_choice(_land("Plains").id))
	assert_null(g.awaiting_choice, "two taps were all the floating mana left owed")
	assert_false(vault.tapped)
	assert_eq(_tapped(), ["Plains", "Swamp"])
	assert_eq(g.players[0].mana_pool.total(), 0, "the floating {C}{C} was spent")


func test_nothing_to_choose_asks_nothing_more() -> void:
	# Four lands for {4}: every one of them pays, so the offer is the only
	# question even on a marked Vault.
	var exact := _paid([true], ["Island", "Swamp", "Mountain", "Forest"], true)
	assert_false(bool(exact["held"]), "nothing to choose when every source is needed")
	assert_false(bool(exact["vault"]))
	assert_eq((exact["tapped"] as Array).size(), 4)
	# Namesakes a click cannot tell apart are no choice either.
	var namesakes := _paid([true], ["Swamp", "Swamp", "Swamp", "Swamp", "Swamp"], true)
	assert_false(bool(namesakes["held"]), "five Swamps: nothing to ask")
	assert_false(bool(namesakes["vault"]))
	assert_eq((namesakes["tapped"] as Array).size(), 4)


# --------------------------------------------- a tax from an opponent's card --

func _void_toll(marked: bool) -> Dictionary:
	before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var void_card := put_battlefield(1, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(0, card_name)
	var bears := give_hand(0, "Grizzly Bears")
	_human(0, [void_card] if marked else [])
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bears, []))
	_pass_until_held()
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the toll is offered")
	if asked == null:
		return {}
	assert_eq(asked.pid, 0, "the caster pays")
	assert_ok(g.answer_choice(true))
	return {"bears": bears}


func test_a_marked_nether_void_takes_its_toll_by_hand() -> void:
	var toll := _void_toll(true)
	if toll.is_empty():
		return
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the mark is on the card that asks: the Void")
	if asked == null:
		return
	assert_eq(asked.prompt, "Nether Void: choose a card to tap for mana ({3} left to pay).")
	for card_name in ["Swamp", "Mountain", "Plains"]:
		assert_not_null(g.awaiting_choice, card_name)
		assert_ok(g.answer_choice(_land(card_name).id))
	assert_null(g.awaiting_choice)
	var bears: CardInstance = toll["bears"]
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_false(_land("Island").tapped)
	assert_eq(_tapped(), ["Mountain", "Plains", "Swamp"])
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


func test_an_unmarked_nether_void_takes_its_toll_automatically() -> void:
	var toll := _void_toll(false)
	if toll.is_empty():
		return
	assert_null(g.awaiting_choice, "no card question")
	assert_eq((toll["bears"] as CardInstance).zone, Mtg.Zone.STACK)
	assert_eq(_tapped().size(), 3)


# ----------------------------------------------------------------- replays --

func test_the_same_answers_pay_the_same_way() -> void:
	var answers := [true, "Plains", "Island", ""]
	var first := _paid(answers, LANDS, true)
	var again := _paid(answers, LANDS, true)
	assert_false(bool(first["held"]))
	assert_eq((first["tapped"] as Array).size(), 4)
	assert_true((first["tapped"] as Array).has("Island"))
	assert_eq(again, first, "same answers, same taps in the same order")
	assert_eq(g._engine_paying, 0)
