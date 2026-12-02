extends GameTest
## Bug campaign 2026-12-02 (cards fixer): six card scripts against their
## printed Oracle text.
##  C2 The Abyss — the victim is a TARGET, named by the upkeep player as the
##     trigger goes on the stack (CR 603.3d); gone on resolution, nothing
##     dies (CR 608.2b).
##  C3 The Tabernacle at Pendrell Vale — the upkeep charge is an ability the
##     creatures HAVE (layer 6): a newer Humility takes it away (CR 613.7),
##     and a creature that was none at the upkeep's start has no charge.
##  C4 Purgatory — "a card exiled with this enchantment" is read as the
##     upkeep trigger resolves, not as it went on the stack.
##  C5 Goblin War Cry — "other creatures they control can't block" reaches
##     a creature that becomes one later in the turn; only the chosen
##     OBJECT is spared (CR 611.2c covers characteristic/control effects).
##  C6 War Barge — "destroy THAT creature": a passenger that left and came
##     back is a new object (CR 400.7).
##  C8 Giant Slug — each activation is its own delayed trigger (CR 603.7):
##     two activations, two chosen landwalks.


## Answers cards by name (else the ranked first), yes to every question,
## and options from a script (else the hint). Records who was asked what.
class Seat extends DecisionAgent:
	var want := ""
	var options: Array[String] = []
	var card_asks: Array = []
	var option_asks := 0

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		card_asks.append(prompt)
		for c in candidates:
			if c.data.card_name == want:
				return c
		return super(game, pid, candidates, prompt)

	func answer_yes_no(_game: MtgGame, _pid: int, _prompt: String, _hint: bool) -> bool:
		return true

	func answer_option(_game: MtgGame, _pid: int, _prompt: String,
			labels: Array[String], hint: int) -> int:
		option_asks += 1
		if options.is_empty():
			return hint
		var i := labels.find(options.pop_front())
		return i if i >= 0 else hint


var seats: Array[Seat] = []


func before_all() -> void:
	# One registry rebuild for the whole file (Purgatory, Goblin War Cry and
	# Humility live in the numbered packs).
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func before_each() -> void:
	super()
	seats = [Seat.new(), Seat.new()]
	g.set_agent(0, seats[0])
	g.set_agent(1, seats[1])


func after_each() -> void:
	g = null


## Pass until [param pid]'s upkeep holds something on the stack.
func _to_upkeep_stack(pid: int) -> void:
	var guard := 0
	while not (g.active_player == pid and g.current_step() == Mtg.Step.UPKEEP
			and not g.stack.is_empty()) and not g.game_over and guard < 300:
		_advance_once()
		guard += 1
	assert_lt(guard, 300, "never reached player %d's upkeep with a trigger waiting" % pid)


# ---------------------------------------------------------------- The Abyss --

func test_abyss_names_its_target_on_the_stack_and_fizzles_when_it_is_gone() -> void:
	put_battlefield(0, "The Abyss")
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	_to_upkeep_stack(1)
	var item: StackItem = g.stack.back()
	assert_eq(item.targets.size(), 1, "the trigger went on the stack with its target")
	assert_eq(item.targets[0].instance_id, bears.id,
		"ranked for the upkeep player: their least valuable creature first")
	assert_eq(seats[1].card_asks.size(), 1, "the upkeep player chose")
	assert_eq(seats[0].card_asks.size(), 0, "not the Abyss's controller")
	# P1 answers: the Bears leave in response — the target is gone.
	g.return_to_hand(bears)
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, "the trigger fizzled (CR 608.2b)")
	assert_eq(bears.zone, Mtg.Zone.HAND)


func test_abyss_victim_is_the_upkeep_players_choice() -> void:
	put_battlefield(0, "The Abyss")
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	seats[1].want = "Serra Angel"
	_to_upkeep_stack(1)
	resolve_stack()
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "their choice dies")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(seats[0].card_asks.size(), 0)


func test_abyss_victim_cannot_regenerate() -> void:
	put_battlefield(0, "The Abyss")
	var ape := put_battlefield(1, "Uthden Troll")
	_to_upkeep_stack(1)
	ape.regeneration_shields = 1
	resolve_stack()
	assert_eq(ape.zone, Mtg.Zone.GRAVEYARD, "it can't be regenerated")


# ----------------------------------------------------------- The Tabernacle --

func test_tabernacle_charge_is_lost_to_a_newer_humility() -> void:
	put_battlefield(0, "The Tabernacle at Pendrell Vale")
	put_battlefield(0, "Humility")
	var bears := put_battlefield(1, "Grizzly Bears")
	g.recalculate()
	advance_to_next_turn()   # P1's upkeep, no mana
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "a newer Humility removed the granted ability")


func test_tabernacle_charge_survives_an_older_humility() -> void:
	put_battlefield(0, "Humility")
	put_battlefield(0, "The Tabernacle at Pendrell Vale")
	var bears := put_battlefield(1, "Grizzly Bears")
	g.recalculate()
	advance_to_next_turn()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the newer grant applies after the strip")


func test_tabernacle_does_not_charge_a_creature_made_after_the_upkeep_began() -> void:
	put_battlefield(0, "The Tabernacle at Pendrell Vale")
	put_battlefield(1, "Grizzly Bears")
	var factory := put_battlefield(1, "Mishra's Factory")
	_to_upkeep_stack(1)
	assert_eq(g.stack.size(), 1, "one charge: the Bears'")
	add_mana(1, Mtg.ManaColor.C, 1)
	assert_ok(g.activate_ability(1, factory, 0, []))   # it becomes a creature
	resolve_stack()
	# (The Bears' {1} may come from the Factory's own mana ability.)
	assert_eq(factory.zone, Mtg.Zone.BATTLEFIELD, "the Factory had no charge to pay")


func test_tabernacle_one_mana_keeps_one_of_two() -> void:
	put_battlefield(0, "The Tabernacle at Pendrell Vale")
	var a := put_battlefield(1, "Grizzly Bears")
	var b := put_battlefield(1, "Grizzly Bears")
	_to_upkeep_stack(1)
	assert_eq(g.stack.size(), 2, "each creature's own trigger")
	add_mana(1, Mtg.ManaColor.C, 1)
	resolve_stack()
	var kept := int(a.zone == Mtg.Zone.BATTLEFIELD) + int(b.zone == Mtg.Zone.BATTLEFIELD)
	assert_eq(kept, 1, "one paid, one destroyed")


# ---------------------------------------------------------------- Purgatory --

func test_purgatory_offers_a_card_exiled_after_the_trigger_went_on() -> void:
	put_battlefield(0, "Purgatory")
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_next_turn()
	_to_upkeep_stack(0)
	add_mana(0, Mtg.ManaColor.C, 4)
	g.destroy(bears)   # exiled by Purgatory before its upkeep trigger resolves
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "returned")
	assert_eq(g.players[0].life, 18, "{4} and 2 life paid")


func test_purgatory_that_left_still_returns_what_it_had_exiled() -> void:
	var purgatory := put_battlefield(0, "Purgatory")
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	g.destroy(bears)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.EXILE)
	advance_to_next_turn()
	_to_upkeep_stack(0)
	add_mana(0, Mtg.ManaColor.C, 4)
	g.return_to_hand(purgatory)   # the ability resolves without its source
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the linked card still returns")
	assert_eq(g.players[0].life, 18)


# ----------------------------------------------------------- Goblin War Cry --

func _war_cry_then_factory() -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	var elves := put_battlefield(1, "Llanowar Elves")
	var factory := put_battlefield(1, "Mishra's Factory")
	var cry := give_hand(0, "Goblin War Cry")
	add_mana(0, Mtg.ManaColor.R, 3)
	assert_ok(g.cast_spell(0, cry, [TargetRef.player(1)]))
	resolve_stack()   # P1's only creature now: the Elves
	add_mana(1, Mtg.ManaColor.C, 1)
	g.priority_player = 1
	assert_ok(g.activate_ability(1, factory, 0, []))
	resolve_stack()
	assert_true(factory.is_creature())
	var bear := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bear.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	return [elves, factory, bear]


func test_goblin_war_cry_stops_a_creature_made_later_in_the_turn() -> void:
	var cast := _war_cry_then_factory()
	var factory: CardInstance = cast[1]
	var bear: CardInstance = cast[2]
	assert_refused(g.declare_blockers(1, {factory.id: bear.id}))


func test_goblin_war_cry_chosen_creature_still_blocks() -> void:
	var cast := _war_cry_then_factory()
	var elves: CardInstance = cast[0]
	var bear: CardInstance = cast[2]
	assert_ok(g.declare_blockers(1, {elves.id: bear.id}))


func test_goblin_war_cry_chosen_creature_back_as_a_new_object_cannot_block() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var elves := put_battlefield(1, "Llanowar Elves")
	var cry := give_hand(0, "Goblin War Cry")
	add_mana(0, Mtg.ManaColor.R, 3)
	assert_ok(g.cast_spell(0, cry, [TargetRef.player(1)]))
	resolve_stack()
	g.return_to_hand(elves)
	g._put_on_battlefield(elves, 1)   # setup: back as a new object (CR 400.7)
	elves.summoning_sick = false
	g.recalculate()
	var bear := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [bear.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_refused(g.declare_blockers(1, {elves.id: bear.id}))


# ---------------------------------------------------------------- War Barge --

func test_war_barge_spares_a_passenger_that_came_back_as_a_new_object() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var barge := put_battlefield(0, "War Barge")
	var bears := put_battlefield(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.C, 3)
	assert_ok(g.activate_ability(0, barge, 0, [TargetRef.card(bears)]))
	resolve_stack()
	g.return_to_hand(bears)
	resolve_stack()
	add_mana(0, Mtg.ManaColor.G, 2)
	assert_ok(g.cast_spell(0, bears, []))
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	g.destroy(barge)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the recast Bears are a new object")


func test_war_barge_old_manifest_of_bare_ids_still_sinks() -> void:
	# A manifest written before passengers carried their timestamp.
	advance_to_step(Mtg.Step.MAIN1)
	var barge := put_battlefield(0, "War Barge")
	var bears := put_battlefield(0, "Grizzly Bears")
	barge.memory["passengers"] = [bears.id]
	barge.memory["passenger_turn"] = g.turn_number
	g.destroy(barge)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# --------------------------------------------------------------- Giant Slug --

func test_giant_slug_two_activations_two_landwalks() -> void:
	var slug := put_battlefield(0, "Giant Slug")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.C, 10)
	assert_ok(g.activate_ability(0, slug, 0, []))
	resolve_stack()
	assert_ok(g.activate_ability(0, slug, 0, []))
	resolve_stack()
	seats[0].options = ["Plains", "Island"]
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(seats[0].option_asks, 2, "two types chosen")
	assert_true(slug.cur_landwalk.has("plains"))
	assert_true(slug.cur_landwalk.has("island"))
	advance_to_next_turn()
	assert_eq(slug.cur_landwalk.size(), 0, "both until the end of that turn")


func test_giant_slug_one_activation_one_landwalk() -> void:
	var slug := put_battlefield(0, "Giant Slug")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(0, Mtg.ManaColor.C, 5)
	assert_ok(g.activate_ability(0, slug, 0, []))
	resolve_stack()
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(seats[0].option_asks, 1)
	assert_eq(slug.cur_landwalk.size(), 1)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(seats[0].option_asks, 1, "the arming is spent")
