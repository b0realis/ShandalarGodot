extends GameTest
## "Which regeneration shield?" AT THE STATE-BASED SWEEP AS A PLAYER WOULD
## RECEIVE PRIORITY (CR 704.3) — lethal damage that no resolution and no
## combat damage step made, swept by [method MtgGame._resume_priority]
## (a COST lowered the toughness: Spike Feeder's counter), by
## [method MtgGame.tap_for_mana] (a mana ability's cost: Workhorse's
## counter) or by [method MtgGame._open_priority] (an "until end of
## combat" toughness that ended as the combat phase did). The sweep is HELD
## for a human seat whose creature it would destroy with regeneration
## shields that differ (CR 616.1), as the combat damage step is; nothing of
## it has happened while the question is open, and the rest of the moment
## (the trigger targets, the priority) follows exactly once
## ([RegenerationHold.hold_sweep]).
##
## Not held, pinned below: a cost that sweeps HALFWAY through its own
## payment — Wall of Roots' -0/-1 counter is put with
## [method MtgGame.add_counters], whose own state-based check runs inside
## the mana ability.

const C := Mtg.ManaColor.C
const PROMPT := "Which regeneration shield?"


class ShieldSeat extends DecisionAgent:
	var want := ""
	var asked := 0
	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		if prompt != "Which regeneration shield?":
			return super(game, pid, prompt, options, hint)
		asked += 1
		for i in options.size():
			if options[i].contains(want):
				return i
		return hint


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid: int) -> void:
	g.agents[pid] = HumanAgent.new()
	g.interactive_choices = true


func _priority_to(pid: int) -> void:
	if g.priority_player != pid: assert_ok(g.pass_priority(g.priority_player))


func _cast(pid: int, card_name: String, targets: Array) -> void:
	_priority_to(pid)
	var card := give_hand(pid, card_name)
	for color in Mtg.WUBRG: add_mana(pid, color, 5)
	assert_ok(g.cast_spell(pid, card, targets))
	resolve_stack()
	g.players[pid].mana_pool.clear()


func _minus(inst: CardInstance) -> int:
	return int(inst.counters.get("-1/-1", 0))


func _plus(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0))


## [param card_name] on P0's side under P0's Death Ward and P1's Debt of
## Loyalty (two shields that differ), with [param damage] marked on it.
func _indebted(card_name: String, damage: int) -> CardInstance:
	var inst := put_battlefield(0, card_name)
	_cast(0, "Death Ward", [TargetRef.card(inst)])
	_cast(1, "Debt of Loyalty", [TargetRef.card(inst)])
	assert_eq(inst.regeneration_shields, 2)
	var pinger := put_battlefield(1, "Grizzly Bears")
	g.deal_damage(pinger, TargetRef.card(inst), damage)
	assert_eq(inst.damage, damage)
	assert_eq(inst.zone, Mtg.Zone.BATTLEFIELD)
	return inst


func _warded_golem(pid := 0) -> CardInstance:
	var golem := put_battlefield(pid, "Matopi Golem")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, golem, 0, []))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(golem)])
	assert_eq(golem.regeneration_shields, 2)
	return golem


func _shield_index(question: PlayerChoice, part: String) -> int:
	for i in question.options.size():
		if String(question.options[i]).contains(part):
			return i
	return -1


# ------------------------------------------- a cost, after the activation --

func test_a_cost_that_kills_is_held_before_the_activator_has_priority() -> void:
	var spike := _indebted("Spike Feeder", 1)
	_human(0)
	_priority_to(0)
	assert_ok(g.activate_ability(0, spike, 1, []))   # "Remove a +1/+1 counter: You gain 2 life."
	assert_not_null(g.awaiting_choice, "the sweep waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Spike Feeder")
	assert_false(question.is_cost, "the cost is paid: this is no cost question")
	assert_eq(g.stack.size(), 1, "the ability is on the stack")
	assert_eq(spike.zone, Mtg.Zone.BATTLEFIELD, "nothing of the sweep has happened")
	assert_eq(spike.damage, 1)
	assert_eq(_plus(spike), 1, "the cost was paid once")
	assert_eq(spike.regeneration_shields, 2)
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_null(g.awaiting_choice)
	assert_eq(spike.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(spike.tapped, "regenerated")
	assert_eq(spike.damage, 0)
	assert_eq(spike.regeneration_shields, 1)
	assert_eq(g.priority_player, 0, "the activator keeps priority (CR 117.3c)")
	resolve_stack()
	assert_eq(g.players[0].life, 22, "the ability resolved, once")
	assert_eq(spike.controller_id, 0)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_the_debt_answer_hands_the_spike_over() -> void:
	var spike := _indebted("Spike Feeder", 1)
	_human(0)
	_priority_to(0)
	assert_ok(g.activate_ability(0, spike, 1, []))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "gains control")))
	resolve_stack()
	assert_eq(spike.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(spike.controller_id, 1, "it regenerated this way")
	assert_eq(g.players[0].life, 22)


func test_a_survivor_asks_nothing() -> void:
	var golem := _warded_golem()
	var bears := put_battlefield(0, "Grizzly Bears")
	var pinger := put_battlefield(1, "Grizzly Bears")
	g.deal_damage(pinger, TargetRef.card(golem), 1)
	assert_eq(golem.damage, 1)
	_human(0)
	_cast(0, "Giant Growth", [TargetRef.card(bears)])
	assert_null(g.awaiting_choice, "damaged but alive: no question")
	assert_eq(golem.regeneration_shields, 2)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	advance_to_step(Mtg.Step.MAIN2)
	assert_null(g.awaiting_choice)
	assert_true(g.unanswered_choices.is_empty())


## A synthetic "when this enters, it deals 2 damage to target creature" —
## a trigger whose target a human seat names as priority opens.
class Beacon:
	static func data() -> CardData:
		return CardData.new("Test Beacon", "{1}", Mtg.CardType.ARTIFACT) \
			.triggered(TriggeredAbility.new(
				Mtg.EventType.ENTERS_BATTLEFIELD, Beacon.shoot,
				"When Test Beacon enters, it deals 2 damage to target creature.",
				Beacon.is_self).targeting(TargetSpec.creature(), Callable(), "Select a creature."))

	static func is_self(_game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
		return event.data.get("instance") == source

	static func shoot(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
		var refs: Array = game.current_targets()
		if not refs.is_empty():
			game.deal_damage(source, refs[0], 2)


func test_a_damaged_survivor_leaves_a_held_trigger_target_alone() -> void:
	# The sweep sits in front of the trigger-target hold, whose replay comes
	# through the same door with its answer counted: a sweep that asks
	# nothing must not touch that count (the target would be asked again).
	var golem := _warded_golem()
	var pinger := put_battlefield(1, "Grizzly Bears")
	g.deal_damage(pinger, TargetRef.card(golem), 1)
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_human(0)
	put_synthetic(0, Beacon.data())
	g._open_priority()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, "Select a creature.")
	assert_ok(g.answer_choice("Hill Giant"))
	assert_null(g.awaiting_choice, "answered once, asked once")
	resolve_stack()
	assert_eq(giant.damage, 2)
	assert_eq(bears.damage, 0)
	assert_eq(golem.damage, 1)
	assert_eq(golem.regeneration_shields, 2)
	assert_true(g.unanswered_choices.is_empty())


# ------------------------------------------------- a mana ability's cost --

func test_a_mana_ability_that_kills_its_source_is_held() -> void:
	var horse := _indebted("Workhorse", 3)
	assert_eq(_plus(horse), 4)
	_human(0)
	_priority_to(0)
	assert_ok(g.tap_for_mana(0, horse, 0))
	assert_not_null(g.awaiting_choice, "the sweep after the mana waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.source, "Workhorse")
	assert_eq(g.players[0].mana_pool.total(), 1, "the mana is made")
	assert_eq(horse.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(horse.damage, 3)
	assert_eq(_plus(horse), 3)
	assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_null(g.awaiting_choice)
	assert_eq(horse.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(horse.damage, 0)
	assert_eq(horse.regeneration_shields, 1)
	assert_eq(g.players[0].mana_pool.total(), 1, "the mana stays")
	assert_eq(g.priority_player, 0)
	assert_true(g.unanswered_choices.is_empty())


func test_a_counter_put_by_a_mana_ability_is_swept_halfway_and_not_held() -> void:
	# The limit: Wall of Roots' -0/-1 counter goes on through add_counters,
	# whose state-based check runs inside the mana ability — no moment the
	# engine can hold. The default answers (the plain shield) and is ledgered.
	var wall := _indebted("Wall of Roots", 4)
	_human(0)
	_priority_to(0)
	assert_ok(g.tap_for_mana(0, wall, 0))
	assert_null(g.awaiting_choice)
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(wall.controller_id, 0, "the default: the Death Ward's shield")
	assert_eq(wall.regeneration_shields, 1)
	var ledgered := false
	for entry in g.unanswered_choices:
		if (entry as PlayerChoice).prompt == PROMPT: ledgered = true
	assert_true(ledgered, "decided for the player, and shown")


# ---------------------------------- a toughness that ended with combat --

func test_an_end_of_combat_toughness_is_held_as_priority_opens() -> void:
	var golem := _warded_golem()
	g.continuous.add_until_eot_pump(golem.id, 0, 2, [], true)
	g.recalculate()
	assert_eq(golem.cur_toughness, 5)
	var brute := put_synthetic(1, CardData.new("Test Brute", "{4}", Mtg.CardType.CREATURE).pt(4, 4))
	_human(0)
	_priority_to(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [golem.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {brute.id: golem.id}))
	guard = 0
	while g.awaiting_choice == null and guard < 40 and g.current_step() != Mtg.Step.END:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_not_null(g.awaiting_choice, "the sweep opening the second main phase waits")
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.MAIN2)
	assert_eq(g.awaiting_choice.source, "Matopi Golem")
	assert_eq(golem.damage, 4)
	assert_eq(golem.cur_toughness, 3)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "-1/-1")))
	assert_null(g.awaiting_choice)
	resolve_stack()
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 1)
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(brute.damage, 3)
	assert_eq(g.current_step(), Mtg.Step.MAIN2)


# --------------------------------------------------- a computer seat --

func test_a_computer_seat_is_asked_without_a_hold() -> void:
	var spike := _indebted("Spike Feeder", 1)
	var seat := ShieldSeat.new()
	seat.want = "gains control"
	g.agents[0] = seat
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_priority_to(0)
	assert_ok(g.activate_ability(0, spike, 1, []))
	assert_null(g.awaiting_choice, "only the creature's controller is ever held")
	assert_eq(seat.asked, 1, "asked once: no probe reaches a computer seat's count")
	assert_eq(spike.controller_id, 1)


# --------------------------------------------------------- determinism --

func _played(want: String, human: bool) -> Dictionary:
	before_each()
	var spike := _indebted("Spike Feeder", 1)
	if human:
		_human(0)
	else:
		var seat := ShieldSeat.new()
		seat.want = want
		g.agents[0] = seat
	_priority_to(0)
	assert_ok(g.activate_ability(0, spike, 1, []))
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, want)))
	resolve_stack()
	advance_to_step(Mtg.Step.MAIN2)
	return {"controller": spike.controller_id, "shields": spike.regeneration_shields,
		"tapped": spike.tapped, "counters": _plus(spike), "rng": g.rng.state,
		"life": [g.players[0].life, g.players[1].life], "turn": g.turn_number,
		"log": g.log_lines.duplicate()}


func test_the_held_sweep_ends_where_an_unheld_one_does() -> void:
	var held := _played("gains control", true)
	var again := _played("gains control", true)
	var unheld := _played("gains control", false)
	assert_eq(held["log"], again["log"], "the same actions replay the same duel")
	for key in ["controller", "shields", "tapped", "counters", "rng", "life", "turn"]:
		assert_eq(held[key], unheld[key], "%s: the probe left no trace" % key)
