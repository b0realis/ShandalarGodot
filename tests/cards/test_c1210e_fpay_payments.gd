extends GameTest
## THE PAYER PICKS THE SOURCES (campaign 2026-12-10, fpay P1). CR 605.3a: a
## player may activate mana abilities whenever a rule or effect asks for a
## mana payment, even while something resolves.
##
## (a) `Choose mana by hand` (Options, GitHub issue #24) is the seat's
## standing "I pick my mana": with it on, EVERY mana payment a resolution
## asks of that person is tapped card by card ([method
## PlayerCommand.pay_by_hand], "Tap the rest for me" handing the rest back),
## as a card marked "Choose the mana for its payments" always was — Mana
## Vault's {4}, an opponent's Nether Void toll. The computer is never asked.
##
## (b) The sources whose tap would ASK — a colour choice (Fellwar Stone with
## two colours on offer) and "remove any number of counters" (the mana
## batteries) — join a PERSON's payment. Paid automatically, the engine
## answers for the seat with the plan (the colour the bill needs; the fewest
## counters that still pay). Paid by hand, the seat names the Stone and the
## colour is the bill's clear pick or a held question; it names the battery
## and is asked how many counters, held, the fewest first. A computer
## seat's payments plan with them too since 2026-12-11, with the same answers
## (tests/cards/test_c1211_fcpay_computer_payments.gd).
##
## Seat 0 is the person throughout.

const LANDS := ["Island", "Swamp", "Mountain", "Forest", "Plains"]


## A resolution that asks its controller to pay [member cost_text]
## ([method MtgGame.try_pay] — the shape every "you may pay" card reaches).
class TollEffect extends EffectBase:
	var cost_text := "{4}"
	var results: Array = []

	func resolve(game: MtgGame, _source: CardInstance, controller: int,
			_target: TargetRef, _x_value: int = 0) -> void:
		results.append(game.try_pay(controller, ManaCost.parse(cost_text)))

	func describe() -> String:
		return "asks its controller to pay"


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


## The person at [param pid]: marks on [param marked], and the Options
## switch as [param switch] hands it to the seat.
func _human(pid := 0, marked: Array = [], switch := false) -> HumanAgent:
	var human := HumanAgent.new()
	g.set_agent(pid, human)
	g.interactive_choices = true
	var marks := {}
	for inst: CardInstance in marked:
		marks[inst.id] = true
	human.set_mana_marks(marks)
	human.set("payments_by_hand", switch)
	return human


func _pass_until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and not g.game_over \
			and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


## Seat 0's tapped Mana Vault and [param lands], at seat 0's upkeep with the
## Vault's {4} offer on the stack.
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


## Seat 0 casts a toll of [param cost_text] in its main phase.
func _toll(cost_text: String) -> TollEffect:
	advance_to_step(Mtg.Step.MAIN1)
	var effect := TollEffect.new()
	effect.cost_text = cost_text
	var data := CardData.new("Toll Test", "{0}", Mtg.CardType.INSTANT).spell(effect)
	var spell := give_synthetic(0, data)
	assert_ok(g.cast_spell(0, spell, []))
	return effect


## Two colours for a Fellwar Stone of seat 0's to offer: seat 1's lands.
func _opponent_lands(names: Array) -> void:
	for card_name in names:
		put_battlefield(1, card_name)


# ------------------------------------------- (a) the Options switch --

func test_the_switch_puts_an_unmarked_vault_to_the_player() -> void:
	var vault := _vault_upkeep(LANDS)
	_human(0, [], true)
	_pass_until_held()
	assert_not_null(g.awaiting_choice, "the offer")
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(true))
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "no mark, yet the switch asks which card to tap")
	if asked == null:
		return
	assert_eq(asked.kind, PlayerChoice.Kind.CARD)
	assert_false(asked.is_cost, "a question of the resolution, held")
	assert_eq(asked.prompt, "Mana Vault: choose a card to tap for mana ({4} left to pay).")
	assert_eq(asked.decline_label, "Tap the rest for me")
	for card_name in ["Swamp", "Mountain", "Forest", "Plains"]:
		assert_not_null(g.awaiting_choice, card_name)
		if g.awaiting_choice == null:
			return
		assert_ok(g.answer_choice(_land(card_name).id))
	assert_null(g.awaiting_choice)
	assert_false(vault.tapped, "paid: the Vault untaps")
	assert_false(_land("Island").tapped, "the land the player kept")
	assert_eq(g.unanswered_choices.size(), 0)


func test_the_switch_off_pays_automatically_as_before() -> void:
	var vault := _vault_upkeep(LANDS)
	_human(0, [], false)
	_pass_until_held()
	assert_ok(g.answer_choice(true))
	assert_null(g.awaiting_choice, "no card question")
	assert_false(vault.tapped)
	assert_eq(_tapped().size(), 4)


func test_the_switch_reaches_an_opponents_nether_void() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(1, "Nether Void")
	for card_name in ["Island", "Swamp", "Mountain", "Plains"]:
		put_battlefield(0, card_name)
	var bears := give_hand(0, "Grizzly Bears")
	_human(0, [], true)
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bears, []))
	_pass_until_held()
	assert_not_null(g.awaiting_choice, "the toll is offered")
	if g.awaiting_choice == null:
		return
	assert_ok(g.answer_choice(true))
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "the caster names the cards")
	if asked == null:
		return
	assert_eq(asked.prompt, "Nether Void: choose a card to tap for mana ({3} left to pay).")
	assert_ok(g.answer_choice(""))   # "Tap the rest for me"
	assert_null(g.awaiting_choice)
	assert_eq(bears.zone, Mtg.Zone.STACK, "paid: not countered")
	assert_eq(_tapped().size(), 3)


func test_a_computer_seat_is_never_asked() -> void:
	var vault := _vault_upkeep(LANDS)
	_human(1, [], true)   # the person across the table has the switch on
	_pass_until_held()
	assert_null(g.awaiting_choice, "seat 0 answers for itself")
	resolve_stack()
	assert_false(vault.tapped)
	assert_eq(_tapped().size(), 4)


# ------------------------------- (b) a Fellwar Stone, paid automatically --

func test_a_persons_toll_reaches_a_fellwar_stone() -> void:
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	for card_name in ["Island", "Swamp", "Mountain"]:
		put_battlefield(0, card_name)
	_human(0)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")),
		"three lands and the Stone pay {4}")
	var toll := _toll("{4}")
	_pass_until_held()
	assert_null(g.awaiting_choice, "the plan names the Stone's colour: nothing to ask")
	assert_true(bool(toll.results.back()), "paid")
	assert_true(stone.tapped)
	assert_eq(_tapped().size(), 3)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.unanswered_choices.size(), 0, "nothing decided for the player")


func test_a_computer_seat_reaches_the_stone_too() -> void:
	# Campaign 2026-12-11 (fcpay C1): the same rows for every payer.
	_opponent_lands(["Forest", "Plains"])
	put_battlefield(0, "Fellwar Stone")
	for card_name in ["Island", "Swamp", "Mountain"]:
		put_battlefield(0, card_name)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")),
		"the computer's payments plan with the Stone as a person's do")


func test_the_stone_makes_the_colour_the_bill_needs() -> void:
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	put_battlefield(0, "Island")
	_human(0)
	var toll := _toll("{1}{W}")
	_pass_until_held()
	assert_null(g.awaiting_choice)
	assert_true(bool(toll.results.back()))
	assert_true(stone.tapped, "the Stone made the white")
	assert_eq(g.players[0].mana_pool.total(), 0)


# ---------------------------------- (b) a mana battery, paid automatically --

func test_a_battery_pays_with_the_fewest_counters() -> void:
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	for card_name in ["Island", "Swamp"]:
		put_battlefield(0, card_name)
	_human(0)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")), "1 + 3 counters + 2 lands")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{7}")))
	var toll := _toll("{4}")
	_pass_until_held()
	assert_null(g.awaiting_choice, "the engine answers the count for the seat")
	assert_true(bool(toll.results.back()))
	assert_true(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 2, "one counter was enough")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing floats to burn")
	assert_eq(g.unanswered_choices.size(), 0)


func test_a_battery_alone_spends_what_the_bill_needs() -> void:
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	_human(0)
	var toll := _toll("{3}")
	_pass_until_held()
	assert_true(bool(toll.results.back()))
	assert_eq(int(battery.counters.get("charge", 0)), 1, "two counters for {3}")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_computer_seat_reaches_a_charged_battery_too() -> void:
	# Campaign 2026-12-11 (fcpay C1): priced with its counters, as a person's.
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")))
	assert_false(g.can_afford_cost(0, ManaCost.parse("{5}")))


# -------------------------------------------------- (b) by hand --

func test_by_hand_the_player_names_the_battery_and_its_counters() -> void:
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	for card_name in ["Island", "Swamp", "Mountain"]:
		put_battlefield(0, card_name)
	_human(0, [], true)
	var toll := _toll("{4}")
	_pass_until_held()
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "which card")
	if asked == null:
		return
	assert_true(asked.candidates.has(battery), "the battery is offered")
	assert_ok(g.answer_choice(battery.id))
	var count: PlayerChoice = g.awaiting_choice
	assert_not_null(count, "how many counters")
	if count == null:
		return
	assert_eq(count.kind, PlayerChoice.Kind.OPTION)
	assert_false(count.is_cost, "held as a question of the resolution")
	assert_eq(count.prompt,
		"Red Mana Battery: How many counters do you wish to spend for additional mana? (max: 3)")
	assert_eq(Array(count.options), ["0", "1", "2", "3"],
		"every count leaves the rest payable here")
	assert_eq(int(count.hint), 0, "the fewest is the hint")
	assert_ok(g.answer_choice(2))
	var next: PlayerChoice = g.awaiting_choice
	assert_not_null(next, "one more mana to pay")
	if next == null:
		return
	assert_eq(next.prompt, "Toll Test: choose a card to tap for mana ({1} left to pay).")
	assert_ok(g.answer_choice(_land("Island").id))
	assert_null(g.awaiting_choice)
	assert_true(bool(toll.results.back()))
	assert_eq(int(battery.counters.get("charge", 0)), 1, "the two the player spent")
	assert_eq(_tapped(), ["Island"])
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.unanswered_choices.size(), 0)


func test_by_hand_a_count_with_no_choice_is_not_asked() -> void:
	# {4} from the battery alone: all three counters, nothing to choose.
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	_human(0, [], true)
	var toll := _toll("{4}")
	_pass_until_held()
	assert_null(g.awaiting_choice, "one source, one count: nothing to ask")
	assert_true(bool(toll.results.back()))
	assert_eq(int(battery.counters.get("charge", 0)), 0)


func test_by_hand_the_stone_asks_its_colour_when_two_are_owed() -> void:
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	put_battlefield(0, "Forest")
	put_battlefield(0, "Plains")
	put_battlefield(0, "Swamp")
	_human(0, [], true)
	var toll := _toll("{W}{G}")
	_pass_until_held()
	var asked: PlayerChoice = g.awaiting_choice
	assert_not_null(asked, "which card")
	if asked == null:
		return
	assert_true(asked.candidates.has(stone), "the Stone is offered")
	assert_ok(g.answer_choice(stone.id))
	var color: PlayerChoice = g.awaiting_choice
	assert_not_null(color, "both colours are owed: the player names one")
	if color == null:
		return
	assert_eq(color.kind, PlayerChoice.Kind.OPTION)
	assert_false(color.is_cost)
	assert_eq(color.prompt, "Toll Test: choose the mana Fellwar Stone makes.")
	assert_eq(color.options.size(), 2)
	assert_true(color.options.has("White mana") and color.options.has("Green mana"),
		str(color.options))
	assert_ok(g.answer_choice(color.options.find("Green mana")))
	assert_null(g.awaiting_choice, "the Plains is all that is left to pay {W}")
	assert_true(bool(toll.results.back()))
	assert_true(stone.tapped)
	assert_true(_land("Plains").tapped)
	assert_false(_land("Forest").tapped, "the Stone made the green")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.unanswered_choices.size(), 0)


func test_the_same_answers_pay_the_same_way() -> void:
	var runs: Array = []
	for _run in 2:
		before_each()
		var battery := put_battlefield(0, "Red Mana Battery")
		battery.counters["charge"] = 3
		for card_name in ["Island", "Swamp", "Mountain"]:
			put_battlefield(0, card_name)
		_human(0, [], true)
		_toll("{4}")
		_pass_until_held()
		for answer: Variant in [battery.id, 1, _land("Swamp").id, ""]:
			if g.awaiting_choice == null:
				break
			assert_ok(g.answer_choice(answer))
		runs.append({"log": g.log_lines.duplicate(), "tapped": _tapped(),
			"charge": int(battery.counters.get("charge", 0))})
	assert_eq(runs[1], runs[0], "same answers, same duel")
	assert_eq(g._engine_paying, 0)
