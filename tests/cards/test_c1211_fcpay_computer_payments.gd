extends GameTest
## THE COMPUTER PAYS WITH EVERY SOURCE (campaign 2026-12-11, fcpay C1). CR
## 605.3a: a player may activate mana abilities whenever a rule or effect
## asks for a mana payment, even while something resolves — and nothing in
## that rule cares whether the payer is a person or the computer.
##
## The two sources whose tap ASKS — a colour choice (Fellwar Stone with two
## colours on offer) and "remove any number of counters" (a charged mana
## battery) — joined a PERSON's resolution payment on 2026-12-10 (fpay P1),
## the plan answering their questions. A computer seat's payment still left
## them out, so a computer's upkeep, echo or "unless" cost never tapped
## them and `can_afford_cost` said no where the board said yes. Now every
## seat's payment plans with them through the same rows
## (`MtgGame._payment_rows`) and the same answers: the Stone makes the colour
## the bill needs, a battery spends the fewest counters that still let the
## rest pay. Nothing is asked of the computer; nothing is held.
##
## The computer KNOWS it, too: every engine gate and hint reads
## `can_afford_cost`, and the AI's own forecast of an upkeep payment's burn
## (`AiPlayer._upkeep_burn`) plans over the payment's rows.
##
## Seat 0 is a computer seat throughout (the engine's own DecisionAgent
## unless a test seats an AiPlayer).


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


func _tapped(pid := 0) -> Array:
	var out: Array = []
	for inst in g.players[pid].battlefield:
		if inst.is_land() and inst.tapped:
			out.append(inst.data.card_name)
	out.sort()
	return out


## Seat 0 casts a toll of [param cost_text] in its main phase and it resolves.
func _toll(cost_text: String) -> TollEffect:
	advance_to_step(Mtg.Step.MAIN1)
	var effect := TollEffect.new()
	effect.cost_text = cost_text
	var data := CardData.new("Toll Test", "{0}", Mtg.CardType.INSTANT).spell(effect)
	var spell := give_synthetic(0, data)
	assert_ok(g.cast_spell(0, spell, []))
	resolve_stack()
	return effect


## Two colours for a Fellwar Stone of seat 0's to offer: seat 1's lands.
func _opponent_lands(names: Array) -> void:
	for card_name in names:
		put_battlefield(1, card_name)


## How many questions about [param words] seat 0 was put this game.
func _asked(words: String) -> int:
	var n := 0
	for choice in g.choice_log:
		if choice.pid == 0 and choice.prompt.contains(words):
			n += 1
	return n


# ------------------------------------------------------------ Fellwar Stone --

func test_a_computers_toll_reaches_a_fellwar_stone() -> void:
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	for card_name in ["Island", "Swamp", "Mountain"]:
		put_battlefield(0, card_name)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")),
		"three lands and the Stone pay {4}")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{5}")))
	var toll := _toll("{4}")
	assert_true(bool(toll.results.back()), "paid")
	assert_true(stone.tapped)
	assert_eq(_tapped().size(), 3)
	assert_eq(g.players[0].mana_pool.total(), 0)
	assert_eq(_asked("Fellwar Stone"), 0, "the plan names the colour: nothing asked")


func test_the_stone_makes_the_colour_the_computers_bill_needs() -> void:
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	put_battlefield(0, "Island")
	var toll := _toll("{1}{W}")
	assert_true(bool(toll.results.back()))
	assert_true(stone.tapped, "the Stone made the white")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_stone_with_no_colour_the_bill_needs_still_cannot_pay_a_pip() -> void:
	# Never over-reported: the Stone offers green and white only.
	_opponent_lands(["Forest", "Plains"])
	put_battlefield(0, "Fellwar Stone")
	put_battlefield(0, "Island")
	assert_false(g.can_afford_cost(0, ManaCost.parse("{1}{R}")))
	var toll := _toll("{1}{R}")
	assert_false(bool(toll.results.back()))
	assert_eq(_tapped(), [], "nothing tapped for a payment that cannot be made")


# ---------------------------------------------------------- a mana battery --

func test_a_computers_battery_pays_with_the_fewest_counters() -> void:
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	for card_name in ["Island", "Swamp"]:
		put_battlefield(0, card_name)
	assert_true(g.can_afford_cost(0, ManaCost.parse("{4}")), "1 + 3 counters + 2 lands")
	assert_true(g.can_afford_cost(0, ManaCost.parse("{6}")))
	assert_false(g.can_afford_cost(0, ManaCost.parse("{7}")))
	var toll := _toll("{4}")
	assert_true(bool(toll.results.back()))
	assert_true(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 2, "one counter was enough")
	assert_eq(g.players[0].mana_pool.total(), 0, "nothing floats to burn")
	assert_eq(_asked("counters"), 0, "the plan answers the count: nothing asked")


func test_a_computers_battery_alone_spends_what_the_bill_needs() -> void:
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	var toll := _toll("{3}")
	assert_true(bool(toll.results.back()))
	assert_eq(int(battery.counters.get("charge", 0)), 1, "two counters for {3}")
	assert_eq(g.players[0].mana_pool.total(), 0)


func test_a_battery_with_no_counters_is_the_one_mana_it_always_made() -> void:
	put_battlefield(0, "Red Mana Battery")
	assert_true(g.can_afford_cost(0, ManaCost.parse("{R}")))
	assert_false(g.can_afford_cost(0, ManaCost.parse("{2}")))


func test_nothing_is_held_for_the_computer() -> void:
	# Interactive questions on, as at a table with a person across it: the
	# computer's payment still holds nothing open.
	g.interactive_choices = true
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	var toll := _toll("{G}{2}")
	assert_null(g.awaiting_choice)
	assert_true(bool(toll.results.back()))
	assert_true(stone.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 1)
	assert_eq(g.players[0].mana_pool.total(), 0)


# ----------------------------------------------- a real upkeep, the AI's yes --

func test_the_computer_keeps_its_junun_efreet_with_a_fellwar_stone() -> void:
	# {B}{B} at upkeep from one Swamp and a Stone facing black and red: the
	# Stone used to be left out and the Efreet went to the graveyard.
	_opponent_lands(["Swamp", "Mountain"])
	var stone := put_battlefield(0, "Fellwar Stone")
	put_battlefield(0, "Swamp")
	var efreet := put_battlefield(0, "Junún Efreet")
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_eq(efreet.zone, Mtg.Zone.BATTLEFIELD, "the upkeep was paid")
	assert_true(stone.tapped, "with the Stone's black")


func test_the_computer_keeps_its_junun_efreet_with_a_charged_battery() -> void:
	var battery := put_battlefield(0, "Black Mana Battery")
	battery.counters["charge"] = 2
	var efreet := put_battlefield(0, "Junún Efreet")
	g.set_agent(0, AiPlayer.new(0, AiProfile.wizard()))
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_eq(efreet.zone, Mtg.Zone.BATTLEFIELD, "the upkeep was paid")
	assert_eq(int(battery.counters.get("charge", 0)), 1, "one counter for the second {B}")


# --------------------------------------------- the AI's forecast knows it --

func test_the_upkeep_burn_forecast_reads_the_payments_rows() -> void:
	# Under a mana-burn rule the computer prices what an upkeep payment
	# leaves floating. A charged battery spends only the counters the bill
	# needs, so it burns nothing; a Sol Ring for {1} still floats one.
	g.rules.set_edition("fifth")
	var pilot := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, pilot)
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 3
	assert_eq(pilot._upkeep_burn(g, ManaCost.parse("{2}")), 0,
		"the battery pays {2} with one counter, nothing left over")
	assert_eq(pilot._upkeep_burn(g, ManaCost.parse("{4}")), 0, "every counter, nothing left over")
	battery.counters.clear()
	var ring := put_battlefield(0, "Sol Ring")
	g.tap_permanent(battery)
	assert_eq(pilot._upkeep_burn(g, ManaCost.parse("{1}")), 1, "the Ring's second mana burns")
	assert_true(ring.zone == Mtg.Zone.BATTLEFIELD)


# ----------------------------------------------------- the journal rewinds --

func test_the_journal_rewinds_a_computers_payment() -> void:
	# The AI searches on the live game: whatever its payment writes — a
	# battery's counters, the taps, the pool, the Stone's colour (no state of
	# its own) — must come back when the node is unmade.
	advance_to_step(Mtg.Step.MAIN1)
	_opponent_lands(["Forest", "Plains"])
	var stone := put_battlefield(0, "Fellwar Stone")
	var battery := put_battlefield(0, "Red Mana Battery")
	battery.counters["charge"] = 2
	put_battlefield(0, "Sunglasses of Urza")
	add_mana(0, Mtg.ManaColor.W, 1)
	var mark := g.make_mark()
	assert_true(g.try_pay(0, ManaCost.parse("{R}{G}{2}")),
		"the white as red, the Stone's green, the battery's two")
	assert_true(stone.tapped)
	assert_true(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 1)
	assert_eq(g.players[0].mana_pool.total(), 0)
	g.unmake_to(mark)
	g.end_search()
	assert_false(stone.tapped)
	assert_false(battery.tapped)
	assert_eq(int(battery.counters.get("charge", 0)), 2)
	assert_eq(g.players[0].mana_pool.amount_of(Mtg.ManaColor.W), 1)
	assert_eq(g.players[0].mana_pool.total(), 1)
	assert_null(g.undo_log)
