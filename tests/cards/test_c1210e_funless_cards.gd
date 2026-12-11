extends GameTest
## The "unless they pay" cards that asked their own way (rules-engine
## campaign 2026-12-10, builder funless). Every payment of the pool's
## "unless [a player] pays" / "may pay … if you do" shape now goes through
## the helpers beside [method EffectBase.unless_paid]; most cards moved with
## no change at all (their own tests and a seeded Deck Lab are the proof).
## These pin the four that behaved differently from the helper's contract
## — a seat that cannot pay is never asked, a payment offered is one the
## payment can make, life is paid only from a total at least that big
## (CR 119.4):
##
##  * ERRANT MINION ("may pay any amount of mana", Power Leak's twin) took
##    its ceiling from the spell planner, which priced a charge battery at
##    one mana where a triggered payment spends its counters (2026-12-11),
##    and knows nothing of the 1997 mana sources (issue #29); and it asked a
##    list of "Pay {n}" lines where Power Leak and Liege of the Hollows ask
##    the number itself.
##  * EROSION kept the original's three lines, and still does; but it paid
##    "1 life" from a total below 1 (reachable under the 1997 "negative life
##    is survivable" rule) and asked when nothing at all could be paid.
##  * EMBERWILDE DJINN and WINTER'S CHILL asked a one-line question ("Don't
##    pay") when no payment was possible.


## Answers OPTION questions by label (or by index), yes/no by [member say],
## and records every question.
class Seat extends DecisionAgent:
	var label := ""
	var index := -1
	var say := true
	var asked: Array = []      # [prompt, options-or-null]
	func answer_option(_g: MtgGame, _pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append([prompt, options.duplicate()])
		if label != "" and options.has(label):
			return options.find(label)
		return index if index >= 0 else hint
	func answer_yes_no(_g: MtgGame, _pid: int, prompt: String, _hint: bool) -> bool:
		asked.append([prompt, null])
		return say


func before_each() -> void:
	CardPacks.set_enabled(IceAgePack.ID, true)
	CardPacks.set_enabled("pack-8", true)
	CardRegistry.ensure_loaded()
	super()


func after_each() -> void:
	g = null
	CardPacks.set_enabled(IceAgePack.ID, false)
	CardPacks.set_enabled("pack-8", false)


func _seat(pid: int) -> Seat:
	var seat := Seat.new()
	g.set_agent(pid, seat)
	return seat


## Seat 0 casts [param aura_name] on [param body].
func _enchant(aura_name: String, body: CardInstance) -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	var aura := give_hand(0, aura_name)
	for color in Mtg.WUBRG:
		add_mana(0, color, 5)
	assert_ok(g.cast_spell(0, aura, [TargetRef.card(body)]))
	resolve_stack()
	g.players[0].mana_pool.clear()
	return aura


## Walk to [param pid]'s upkeep of a later turn with a trigger waiting.
func _to_upkeep_with_trigger(pid: int) -> void:
	var start := g.turn_number
	var guard := 0
	while not g.game_over and guard < 600 and not (g.turn_number > start
			and g.active_player == pid and g.current_step() == Mtg.Step.UPKEEP
			and not g.stack.is_empty()):
		_advance_once()
		guard += 1
	assert_lt(guard, 600, "did not reach the upkeep with its trigger waiting")


# ------------------------------------------------------------- Errant Minion --

func test_errant_minion_asks_the_number_power_leak_asks() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_enchant("Errant Minion", bears)
	var seat := _seat(1)
	seat.label = "1"
	add_mana(1, Mtg.ManaColor.C, 3)
	g.dispatch_event(Mtg.EventType.UPKEEP_START, {"player": 1})
	resolve_stack()
	assert_eq(seat.asked.size(), 1)
	if seat.asked.is_empty():
		return
	assert_eq(seat.asked[0][1], ["0", "1", "2", "3"], "the amounts themselves, 0 to the ceiling")
	assert_eq(g.players[1].life, 19, "paid 1, prevented 1")
	assert_eq(g.players[1].mana_pool.total(), 2)


func test_errant_minion_with_nothing_payable_is_not_asked() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_enchant("Errant Minion", bears)
	var seat := _seat(1)
	g.dispatch_event(Mtg.EventType.UPKEEP_START, {"player": 1})
	resolve_stack()
	assert_eq(seat.asked, [], "no mana: no question")
	assert_eq(g.players[1].life, 18)


## The ceiling is what the payment can make, a charged battery's counters
## included (they join every seat's triggered payment since 2026-12-11,
## MtgGame._payment_rows): one mana and two counters offer 0 to 3, and the
## payment spends the fewest counters the amount needs, asking nothing more.
func test_errant_minion_offers_what_a_charged_battery_pays() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_enchant("Errant Minion", bears)
	var battery := put_battlefield(1, "Black Mana Battery")
	g.add_counters(battery, "charge", 2)
	var seat := _seat(1)
	g.dispatch_event(Mtg.EventType.UPKEEP_START, {"player": 1})
	resolve_stack()
	assert_eq(seat.asked.size(), 1, "the amount, and no count question")
	if seat.asked.is_empty():
		return
	assert_eq(seat.asked[0][1], ["0", "1", "2", "3"])
	assert_eq(g.players[1].life, 20, "paid the hint's 2, prevented 2")
	assert_true(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 1, "one counter for the second mana")


## Issue #29's 1997 mana sources, as Power Leak and every yes/no toll
## already had them: under the Fifth Edition rules a person's Dark Ritual
## counts toward the amount, and is played as part of the payment.
func test_errant_minion_counts_a_dark_ritual_under_the_1997_rules() -> void:
	g.rules.set_edition("fifth")
	var bears := put_battlefield(1, "Grizzly Bears")
	_enchant("Errant Minion", bears)
	put_battlefield(1, "Swamp")
	var dark := give_hand(1, "Dark Ritual")
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_to_upkeep_with_trigger(1)
	assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.pass_priority(g.priority_player))
	assert_not_null(g.awaiting_choice, "asked how much")
	if g.awaiting_choice == null:
		return
	assert_eq(g.awaiting_choice.pid, 1)
	assert_eq(g.awaiting_choice.options, ["0", "1", "2", "3"],
		"a Swamp and a Dark Ritual reach {3}")
	assert_eq(dark.zone, Mtg.Zone.HAND, "nothing is spent before the answer")
	assert_ok(g.answer_choice(2))
	assert_eq(dark.zone, Mtg.Zone.GRAVEYARD, "the Ritual was played as a mana source")
	assert_eq(g.players[1].life, 20, "2 paid, 2 prevented")


# ------------------------------------------------------------------- Erosion --

const EROSION_WAYS := ["Destroy enchanted land.", "Pay 1 mana to counter.", "Pay 1 life."]


## Seat 1's Forest under seat 0's Erosion, seat 1's upkeep with the toll
## waiting, seat 1 at 0 life — survivable until the phase ends under the
## 1997 rule (RulesOptions.life_checked_at_phase_end).
func _erosion_at_zero_life() -> CardInstance:
	g.rules.set_fork("life_checked_at_phase_end", true)
	var forest := put_battlefield(1, "Forest")
	_enchant("Erosion", forest)
	_to_upkeep_with_trigger(1)
	g.players[1].life = 0
	return forest


func test_erosion_takes_no_life_from_a_total_of_zero() -> void:
	var forest := _erosion_at_zero_life()
	var seat := _seat(1)
	seat.label = "Pay 1 life."
	resolve_stack()
	assert_eq(seat.asked.size(), 1, "asked: the Forest can pay the {1}")
	if seat.asked.size() == 1:
		assert_eq(seat.asked[0][1], EROSION_WAYS, "the original's three lines")
	assert_eq(g.players[1].life, 0, "CR 119.4: no life to pay")
	assert_eq(forest.zone, Mtg.Zone.GRAVEYARD, "an answer that pays nothing gives the land up")


func test_erosion_with_nothing_payable_is_not_asked() -> void:
	var forest := _erosion_at_zero_life()
	var seat := _seat(1)
	seat.label = "Pay 1 life."
	g.tap_permanent(forest)   # in response: it cannot make the {1}
	resolve_stack()
	assert_eq(seat.asked, [], "no mana and no life: nothing to answer")
	assert_eq(forest.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].life, 0)


func test_erosion_still_pays_a_life_from_one() -> void:
	var forest := put_battlefield(1, "Forest")
	_enchant("Erosion", forest)
	_to_upkeep_with_trigger(1)
	g.players[1].life = 1
	var seat := _seat(1)
	seat.label = "Pay 1 life."
	resolve_stack()
	assert_eq(g.players[1].life, 0, "a total of 1 pays 1 (CR 119.4)")
	assert_eq(forest.zone, Mtg.Zone.BATTLEFIELD)


# ---------------------------------------------------------- Emberwilde Djinn --

func test_emberwilde_djinn_does_not_ask_who_cannot_pay() -> void:
	var djinn := put_battlefield(0, "Emberwilde Djinn")
	var seat := _seat(1)
	_to_upkeep_with_trigger(1)
	g.players[1].life = 1   # neither {R}{R} nor 2 life
	resolve_stack()
	assert_eq(seat.asked, [], "a question whose only line is \"Don't pay\" is not asked")
	assert_eq(djinn.controller_id, 0)
	assert_eq(g.players[1].life, 1)


func test_emberwilde_djinn_still_asks_who_can() -> void:
	var djinn := put_battlefield(0, "Emberwilde Djinn")
	var seat := _seat(1)
	seat.label = "Pay 2 life"
	_to_upkeep_with_trigger(1)
	resolve_stack()
	assert_eq(seat.asked.size(), 1)
	assert_eq(djinn.controller_id, 1)
	assert_eq(g.players[1].life, 18)


# ------------------------------------------------------------ Winter's Chill --

func _chill(enemy: CardInstance, victim_mana := 0) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	if victim_mana > 0:
		add_mana(1, Mtg.ManaColor.C, victim_mana)
	put_battlefield(0, "Snow-Covered Island")
	g._step_index = Mtg.STEP_ORDER.find(Mtg.Step.DECLARE_ATTACKERS)
	g.combat.attackers[enemy.id] = true
	var spell := give_hand(0, "Winter's Chill")
	add_mana(0, Mtg.ManaColor.U, 3)
	assert_ok(g.cast_spell(0, spell, [TargetRef.card(enemy)], 1))
	resolve_stack()


func test_winters_chill_does_not_ask_who_cannot_pay() -> void:
	var enemy := put_battlefield(1, "Grizzly Bears")
	var seat := _seat(1)
	_chill(enemy)
	assert_eq(seat.asked, [], "no {1}: nothing to choose")
	g.dispatch_event(Mtg.EventType.END_OF_COMBAT, {"player": 1})
	resolve_stack()
	assert_eq(enemy.zone, Mtg.Zone.GRAVEYARD, "unpaid: destroyed at end of combat")


func test_winters_chill_paid_one_prevents_and_keeps_it() -> void:
	var enemy := put_battlefield(1, "Grizzly Bears")
	var seat := _seat(1)
	seat.index = 1
	_chill(enemy, 2)
	assert_eq(seat.asked.size(), 1)
	if seat.asked.size() == 1:
		assert_eq((seat.asked[0][1] as Array).size(), 3, "don't pay, {1}, {2}")
	assert_eq(g.players[1].mana_pool.total(), 1, "{1} paid")
	g.dispatch_event(Mtg.EventType.END_OF_COMBAT, {"player": 1})
	resolve_stack()
	assert_eq(enemy.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------- the life part, on the helper --

func test_mundungu_takes_the_mana_and_the_life_together() -> void:
	var mundungu := put_battlefield(1, "Mundungu")
	var seat := _seat(0)
	advance_to_step(Mtg.Step.MAIN1)
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 2)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.activate_ability(1, mundungu, 0, [TargetRef.card(bolt)]))
	resolve_stack()
	assert_eq(seat.asked.size(), 1)
	if seat.asked.size() == 1:
		assert_eq(seat.asked[0][0], "Pay {1} and 1 life to prevent the counter?",
			"the card's own question, unchanged")
	assert_eq(g.players[0].life, 19, "{1} and 1 life paid")
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(g.players[1].life, 17, "the Bolt resolved")


func test_mundungu_short_of_the_life_counters_without_asking() -> void:
	g.rules.set_fork("life_checked_at_phase_end", true)
	var mundungu := put_battlefield(1, "Mundungu")
	var seat := _seat(0)
	advance_to_step(Mtg.Step.MAIN1)
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R, 2)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	g.players[0].life = 0
	assert_ok(g.activate_ability(1, mundungu, 0, [TargetRef.card(bolt)]))
	resolve_stack()
	assert_eq(seat.asked, [], "no life to pay: not asked")
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD, "countered")
	assert_eq(g.players[0].mana_pool.total(), 1, "and the {1} was not taken")
