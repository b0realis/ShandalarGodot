extends GameTest
## "Which regeneration shield?" for lethal COMBAT damage (the fidelity
## ledger's Debt of Loyalty / Matopi Golem / Skeleton Scavengers / Soldevi
## Sentry row, lifted): the combat damage step is HELD for a human seat
## whose creature would be destroyed with shields that differ (CR 616.1),
## exactly as a stack resolution is. Nothing of the step has happened
## while the question is open; once every dying creature's shield is
## answered the step's damage is dealt exactly once and play goes on.
## ([method MtgGame._finish_combat_damage], [RegenerationHold].)

const C := Mtg.ManaColor.C
const PROMPT := "Which regeneration shield?"


## A computer seat that picks the shield whose label contains [member want].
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


## A Golem with its own shield and a Death Ward's, both up this turn.
func _warded_golem(pid := 0) -> CardInstance:
	var golem := put_battlefield(pid, "Matopi Golem")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, golem, 0, []))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(golem)])
	assert_eq(golem.regeneration_shields, 2)
	return golem


func _warded_skeleton(pid := 0) -> CardInstance:
	var skeleton := put_battlefield(pid, "Skeleton Scavengers")
	_priority_to(pid)
	add_mana(pid, C, 1)
	assert_ok(g.activate_ability(pid, skeleton, 0, [], 1))
	resolve_stack()
	_cast(pid, "Death Ward", [TargetRef.card(skeleton)])
	assert_eq(skeleton.regeneration_shields, 2)
	return skeleton


static func _big(first_strike := false) -> CardData:
	var data := CardData.new("Test Brute", "{4}", Mtg.CardType.CREATURE).pt(5, 5)
	if first_strike:
		data.with_keywords([Mtg.Keyword.FIRST_STRIKE])
	return data


## P0 attacks, P1 blocks, and both pass until a question is held or the
## combat is over.
func _fight(attackers: Array, blocks: Dictionary) -> void:
	_priority_to(0)
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, blocks))
	_pass_on()


func _pass_on() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.game_over and guard < 40 \
			and not g.awaiting_damage_assignment \
			and g.current_step() != Mtg.Step.COMBAT_END:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _shield_index(question: PlayerChoice, part: String) -> int:
	for i in question.options.size():
		if String(question.options[i]).contains(part):
			return i
	return -1


# ------------------------------------------------------------ the hold --

func test_combat_damage_is_held_on_the_shield_choice() -> void:
	var golem := _warded_golem()
	var brute := put_synthetic(1, _big())
	_human(0)
	_fight([golem.id], {brute.id: golem.id})
	assert_not_null(g.awaiting_choice, "the damage step waits for the shield")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, PROMPT)
	assert_eq(question.source, "Matopi Golem", "the question wears the creature's name")
	assert_eq(question.options.size(), 2)
	assert_false(question.is_cost)
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE)
	assert_eq(golem.damage, 0, "nothing of the step has happened")
	assert_eq(brute.damage, 0)
	assert_eq(golem.regeneration_shields, 2)
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(_shield_index(question, "-1/-1")))
	assert_null(g.awaiting_choice)
	resolve_stack()   # the Golem's "regenerates this way" trigger
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_minus(golem), 1, "the player's own answer: the Golem's shield")
	assert_eq(golem.regeneration_shields, 1)
	assert_true(golem.tapped)
	assert_eq(brute.damage, 3, "the Golem's damage was dealt exactly once")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_DAMAGE)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 20)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_the_other_answer_spends_the_plain_shield() -> void:
	var golem := _warded_golem()
	var brute := put_synthetic(1, _big())
	_human(0)
	_fight([golem.id], {brute.id: golem.id})
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "nothing more")))
	resolve_stack()
	assert_eq(_minus(golem), 0)
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(golem.regeneration_draws.size(), 1, "the rider stays with the shield left")
	assert_eq(brute.damage, 3)


func test_two_dying_creatures_are_asked_one_after_the_other() -> void:
	var golem := _warded_golem()
	var skeleton := _warded_skeleton()
	var bears := put_battlefield(0, "Grizzly Bears")
	var brute := put_synthetic(1, _big())
	var other := put_synthetic(1, _big())
	_human(0)
	_fight([golem.id, skeleton.id, bears.id], {brute.id: golem.id, other.id: skeleton.id})
	var seen: Array = []
	var guard := 0
	while g.awaiting_choice != null and guard < 5:
		guard += 1
		var question: PlayerChoice = g.awaiting_choice
		assert_eq(question.prompt, PROMPT)
		seen.append(question.source)
		assert_eq(g.players[1].life, 20, "the unblocked Bears have not struck yet")
		assert_eq(brute.damage + other.damage, 0)
		# The Golem keeps whole, the Scavengers keep their own shield.
		assert_ok(g.answer_choice(_shield_index(question, "nothing more")))
	assert_eq(seen.size(), 2, "one question per dying creature")
	assert_true(seen.has("Matopi Golem") and seen.has("Skeleton Scavengers"))
	resolve_stack()
	assert_eq(g.players[1].life, 18, "the Bears' damage, once")
	assert_eq(brute.damage, 3)
	assert_eq(other.damage, skeleton.cur_power)
	assert_eq(_minus(golem), 0)
	assert_eq(_plus(skeleton), 1, "no second counter: the plain shield was used")
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(skeleton.regeneration_shields, 1)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(g.players[1].life, 18)


func test_the_first_strike_step_is_held_and_the_regenerated_creature_strikes_no_more() -> void:
	var golem := _warded_golem()
	var striker := put_synthetic(1, _big(true))
	_human(0)
	_fight([golem.id], {striker.id: golem.id})
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.current_step(), Mtg.Step.FIRST_STRIKE_DAMAGE)
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "-1/-1")))
	resolve_stack()
	assert_eq(_minus(golem), 1)
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(striker.damage, 0, "regenerated: removed from combat before its own damage")
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(golem.regeneration_shields, 1, "one shield for one destruction")


func test_a_division_the_player_makes_comes_before_the_shield_question() -> void:
	# The human's Brute is double-blocked: it divides its damage first, then
	# its own blocked Golem's shield is asked, and all of it lands at once.
	var golem := _warded_golem()
	var mine := put_synthetic(0, _big())
	var wall := put_synthetic(1, _big())
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Grizzly Bears")
	_human(0)
	_fight([golem.id, mine.id], {wall.id: golem.id, bears.id: mine.id, giant.id: mine.id})
	assert_true(g.awaiting_damage_assignment, "the division first")
	assert_null(g.awaiting_choice)
	assert_ok(g.assign_combat_damage(0, {bears.id: 2, giant.id: 3}))
	assert_not_null(g.awaiting_choice, "then the shield")
	if g.awaiting_choice == null: return
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "nothing has landed")
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "nothing more")))
	resolve_stack()
	assert_false(g.awaiting_damage_assignment)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(mine.damage, 4, "2 + 2, once")
	assert_eq(wall.damage, 3)
	assert_eq(_minus(golem), 0)


# ------------------------------------------------- where nothing is held --

func test_identical_shields_hold_nothing() -> void:
	var golem := put_battlefield(0, "Matopi Golem")
	add_mana(0, C, 2)
	assert_ok(g.activate_ability(0, golem, 0, []))
	assert_ok(g.activate_ability(0, golem, 0, []))
	resolve_stack()
	var brute := put_synthetic(1, _big())
	_human(0)
	_fight([golem.id], {brute.id: golem.id})
	assert_null(g.awaiting_choice)
	resolve_stack()
	assert_eq(_minus(golem), 1)
	assert_true(g.unanswered_choices.is_empty())


func test_a_computer_seat_is_asked_without_a_hold() -> void:
	var golem := _warded_golem()
	var brute := put_synthetic(1, _big())
	var seat := ShieldSeat.new()
	seat.want = "-1/-1"
	g.agents[0] = seat
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	_fight([golem.id], {brute.id: golem.id})
	assert_null(g.awaiting_choice, "only the creature's controller is ever held")
	resolve_stack()
	assert_eq(seat.asked, 1, "asked once: no probe reaches a computer seat's count")
	assert_eq(_minus(golem), 1)


func test_a_survivor_asks_nothing() -> void:
	var golem := _warded_golem()
	var bears := put_battlefield(1, "Grizzly Bears")
	_human(0)
	_fight([golem.id], {bears.id: golem.id})
	assert_null(g.awaiting_choice)
	assert_eq(golem.regeneration_shields, 2)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# -------------------------------------------------- the other riders --

func test_soldevi_sentry_shield_is_chosen_in_combat() -> void:
	var sentry := put_battlefield(0, "Soldevi Sentry")
	add_mana(0, C, 1)
	assert_ok(g.activate_ability(0, sentry, 0, [TargetRef.player(1)]))
	resolve_stack()
	_cast(0, "Death Ward", [TargetRef.card(sentry)])
	assert_eq(sentry.regeneration_shields, 2)
	var bears := put_battlefield(1, "Grizzly Bears")
	_human(0)
	var hand := g.players[1].hand.size()
	_fight([sentry.id], {bears.id: sentry.id})
	assert_not_null(g.awaiting_choice, "the Sentry's two shields differ")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.source, "Soldevi Sentry")
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "without a draw")))
	resolve_stack()
	assert_eq(sentry.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].hand.size(), hand, "the Death Ward's shield: nobody draws")
	assert_eq(sentry.regeneration_draws.size(), 1)


func test_debt_of_loyalty_shield_is_chosen_in_combat() -> void:
	# P1's Boa carries P0's Debt and its own shield; it blocks and dies.
	var boa := put_battlefield(1, "River Boa")
	_cast(0, "Debt of Loyalty", [TargetRef.card(boa)])
	_priority_to(1)
	add_mana(1, Mtg.ManaColor.G)
	assert_ok(g.activate_ability(1, boa, 0, []))
	resolve_stack()
	g.players[1].mana_pool.clear()
	assert_eq(boa.regeneration_shields, 2)
	var mine := put_synthetic(0, _big())
	_human(1)
	_fight([mine.id], {boa.id: mine.id})
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 1, "the creature's controller chooses")
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "gains control")))
	resolve_stack()
	assert_eq(boa.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(boa.controller_id, 0, "it regenerated this way")
	assert_eq(mine.damage, 2)


# --------------------------------------------------------- determinism --

func _played(want: String, human: bool) -> Dictionary:
	before_each()
	var golem := _warded_golem()
	var brute := put_synthetic(1, _big())
	if human:
		_human(0)
	else:
		var seat := ShieldSeat.new()
		seat.want = want
		g.agents[0] = seat
	_fight([golem.id], {brute.id: golem.id})
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, want)))
	resolve_stack()
	advance_to_step(Mtg.Step.MAIN2)
	return {"minus": _minus(golem), "shields": golem.regeneration_shields,
		"tapped": golem.tapped, "brute": brute.damage, "rng": g.rng.state,
		"life": [g.players[0].life, g.players[1].life], "turn": g.turn_number,
		"log": g.log_lines.duplicate()}


func test_the_held_step_ends_where_an_unheld_one_does() -> void:
	var held := _played("-1/-1", true)
	var again := _played("-1/-1", true)
	var unheld := _played("-1/-1", false)
	assert_eq(held["log"], again["log"], "the same actions replay the same duel")
	for key in ["minus", "shields", "tapped", "brute", "rng", "life", "turn"]:
		assert_eq(held[key], unheld[key], "%s: the probe left no trace" % key)


# ------------------------------------------------ the 1997 damage steps --

func test_the_prevention_fork_holds_the_deaths_as_well() -> void:
	var golem := _warded_golem()
	var brute := put_synthetic(1, _big())
	_human(0)
	g.rules.damage_prevention_window = true
	_fight([golem.id], {brute.id: golem.id})
	var guard := 0
	while g.awaiting_choice == null and guard < 12 \
			and (g.awaiting_damage_prevention or g.awaiting_regeneration):
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_not_null(g.awaiting_choice, "the deaths wait for the shield under the fork too")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, PROMPT)
	assert_eq(golem.zone, Mtg.Zone.BATTLEFIELD)
	assert_ok(g.answer_choice(_shield_index(g.awaiting_choice, "-1/-1")))
	resolve_stack()
	assert_eq(_minus(golem), 1)
	assert_eq(golem.regeneration_shields, 1)
	assert_eq(brute.damage, 3)
	assert_false(g.awaiting_regeneration or g.awaiting_damage_prevention)
	advance_to_step(Mtg.Step.MAIN2)
