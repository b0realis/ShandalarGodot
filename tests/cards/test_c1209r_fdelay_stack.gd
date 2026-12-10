extends GameTest
## END-OF-COMBAT AND END-STEP EFFECTS ARE DELAYED TRIGGERS ON THE STACK
## (rules and AI campaign 2026-12-09, R3, duel-011).
##
## "Destroy that creature at end of combat" (Cockatrice), "destroy it at
## the beginning of the next end step if it attacked this turn" (Berserk),
## "sacrifice this creature at the beginning of the next end step" (Dragon
## Whelp), "create a 4/4 Bird ... at the beginning of the next end step"
## (Rukh Egg), "return this artifact to its owner's hand at the beginning
## of the next end step" (Rakalite) — each is a DELAYED TRIGGERED ABILITY
## (CR 603.7): it triggers as the step begins (CR 511.2, 513.1a), goes on
## the stack with the step's other triggers in APNAP order (CR 603.3b),
## and both players may answer it before it resolves. Its controller is the
## player who controlled the spell or ability that made it, its source that
## spell or ability's source (CR 603.7d-e). An intervening "if it attacked"
## is checked as it would trigger and again as it resolves (CR 603.4).
##
## Under RulesOptions.delayed_effects_at_once — the 1997 answer, `Duel.hlp`:
## *"Neither player can do anything during this step"* — they happen as
## the step begins, as they always did here.


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func _priority_to(pid: int) -> void:
	if g.priority_player != pid: assert_ok(g.pass_priority(g.priority_player))


func _cast(pid: int, card_name: String, targets: Array) -> CardInstance:
	_priority_to(pid)
	var card := give_hand(pid, card_name)
	for color in Mtg.WUBRG: add_mana(pid, color, 3)
	assert_ok(g.cast_spell(pid, card, targets))
	return card


func _triggers() -> Array[StackItem]:
	var out: Array[StackItem] = []
	for item in g.stack:
		if item.kind == Mtg.StackKind.TRIGGER:
			out.append(item)
	return out


## P0's [param attacker] attacks; P1's Cockatrice blocks it; play reaches
## the end-of-combat step.
func _gazed(attacker: CardInstance) -> CardInstance:
	var cockatrice := put_battlefield(1, "Cockatrice")
	run_combat([attacker.id], {cockatrice.id: attacker.id})
	return cockatrice


# ------------------------------------------------------- end of combat --

func test_the_gaze_waits_on_the_stack_at_end_of_combat() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	var cockatrice := _gazed(giant)
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "nothing has happened yet")
	assert_eq(g.stack.size(), 1, "the delayed trigger is on the stack")
	if g.stack.is_empty(): return
	var item: StackItem = g.stack.back()
	assert_eq(item.kind, Mtg.StackKind.TRIGGER)
	assert_eq(item.controller, 1, "the Cockatrice's controller's trigger (CR 603.7e)")
	assert_eq(item.card, cockatrice, "its source is the Cockatrice")
	assert_eq(item.description, "Cockatrice — At end of combat, destroy Hill Giant.")
	assert_eq(g.priority_player, 0, "the active player may answer it first")
	resolve_stack()
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "it resolves: the Giant is destroyed")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)


func test_an_answer_saves_the_gazed_creature() -> void:
	var giant := put_battlefield(0, "Hill Giant")
	_gazed(giant)
	assert_eq(g.stack.size(), 1)
	_cast(0, "Unsummon", [TargetRef.card(giant)])
	resolve_stack()
	assert_eq(giant.zone, Mtg.Zone.HAND, "bounced in response")
	assert_true(g.stack.is_empty(), "the trigger resolved and found nothing to destroy")
	advance_to_step(Mtg.Step.MAIN2)
	assert_eq(giant.zone, Mtg.Zone.HAND)


func test_the_1997_answer_destroys_it_as_the_step_begins() -> void:
	g.rules.delayed_effects_at_once = true
	var giant := put_battlefield(0, "Hill Giant")
	_gazed(giant)
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "at once, with nothing on the stack")
	assert_true(g.stack.is_empty())


func test_a_gaze_on_a_creature_already_dead_puts_nothing_on_the_stack() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_gazed(bears)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the Cockatrice's damage killed it")
	assert_eq(g.current_step(), Mtg.Step.COMBAT_END)
	assert_true(g.stack.is_empty(), "a trigger that would do nothing is not shown")


func test_two_gazes_go_on_in_apnap_order() -> void:
	# P0's Thicket Basilisk is blocked by P1's Craw Wurm (and dies to it);
	# P0's Hill Giant by P1's Cockatrice. Both dooms trigger together: the
	# active player's goes on first and resolves last (CR 603.3b).
	var basilisk := put_battlefield(0, "Thicket Basilisk")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(1, "Craw Wurm")
	var cockatrice := put_battlefield(1, "Cockatrice")
	run_combat([basilisk.id, giant.id], {wurm.id: basilisk.id, cockatrice.id: giant.id})
	assert_eq(basilisk.zone, Mtg.Zone.GRAVEYARD, "the Basilisk died in the damage step")
	var items := _triggers()
	assert_eq(items.size(), 2)
	if items.size() != 2: return
	assert_eq(items[0].controller, 0, "the active player's first (bottom)")
	assert_eq(items[0].description, "Thicket Basilisk — At end of combat, destroy Craw Wurm.")
	assert_eq(items[0].card, basilisk, "its source left the battlefield; the trigger stays (CR 603.7a)")
	assert_eq(items[1].controller, 1, "the other player's on top")
	assert_eq(items[1].description, "Cockatrice — At end of combat, destroy Hill Giant.")
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD, "the top one resolved first")
	assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD)
	resolve_stack()
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD)


func test_an_end_of_combat_duration_still_ends_as_the_step_begins() -> void:
	# schedule_end_of_combat_action is a duration's end (Goblin Flotilla's
	# "this combat"), not a trigger: it stays a turn-based moment.
	g.schedule_end_of_combat_action(func(game: MtgGame) -> void: game.adjust_life(1, -1))
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(g.players[1].life, 19)
	assert_true(g.stack.is_empty())


# ----------------------------------------------------------- end step --

func test_berserks_doom_waits_on_the_stack() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_cast(0, "Berserk", [TargetRef.card(bears)])
	resolve_stack()
	run_combat([bears.id])
	advance_to_step(Mtg.Step.END)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "nothing has happened yet")
	var items := _triggers()
	assert_eq(items.size(), 1)
	if items.is_empty(): return
	assert_eq(items[0].controller, 0, "the caster's (CR 603.7d)")
	assert_eq(items[0].card.data.card_name, "Berserk", "its source is the spell")
	assert_eq(items[0].description,
		"Berserk — At the beginning of the end step, destroy Grizzly Bears if it attacked this turn.")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_berserk_on_a_creature_that_did_not_attack_triggers_nothing() -> void:
	var bears := put_battlefield(0, "Grizzly Bears")
	_cast(0, "Berserk", [TargetRef.card(bears)])
	resolve_stack()
	advance_to_step(Mtg.Step.END)
	assert_true(g.stack.is_empty(), "an intervening if that is false: no trigger (CR 603.4)")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


func test_the_1997_answer_destroys_it_as_the_end_step_begins() -> void:
	g.rules.delayed_effects_at_once = true
	var bears := put_battlefield(0, "Grizzly Bears")
	_cast(0, "Berserk", [TargetRef.card(bears)])
	resolve_stack()
	run_combat([bears.id])
	advance_to_step(Mtg.Step.END)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "at once")
	assert_true(g.stack.is_empty())


func test_sirens_call_is_one_trigger_for_all_its_creatures() -> void:
	# One spell, one delayed triggered ability: "destroy all non-Wall
	# creatures that player controls that didn't attack this turn" — the
	# creatures go together, not one trigger each.
	var bears := put_battlefield(0, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var call := _cast(1, "Siren's Call", [])
	resolve_stack()
	assert_true(g.is_doomed_at_end_step(bears))
	assert_true(g.is_doomed_at_end_step(giant))
	bears.tapped = true   # setup: neither can attack now
	giant.tapped = true
	advance_to_step(Mtg.Step.END)
	var items := _triggers()
	assert_eq(items.size(), 1, "one trigger")
	if items.is_empty(): return
	assert_eq(items[0].controller, 1, "the caster's")
	assert_eq(items[0].card, call)
	assert_eq(items[0].description, "Siren's Call — At the beginning of the end step, "
		+ "destroy Grizzly Bears and Hill Giant if they didn't attack this turn.")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


func test_the_whelps_fourth_breath_is_a_sacrifice_on_the_stack() -> void:
	var whelp := put_battlefield(0, "Dragon Whelp")
	for i in 4:
		add_mana(0, Mtg.ManaColor.R, 1)
		assert_ok(g.activate_ability(0, whelp, 0, []))
		resolve_stack()
	advance_to_step(Mtg.Step.END)
	var items := _triggers()
	assert_eq(items.size(), 1)
	if items.is_empty(): return
	assert_eq(items[0].card, whelp)
	assert_eq(items[0].description,
		"Dragon Whelp — At the beginning of the end step, sacrifice Dragon Whelp.")
	assert_eq(whelp.zone, Mtg.Zone.BATTLEFIELD)
	resolve_stack()
	assert_eq(whelp.zone, Mtg.Zone.GRAVEYARD)


func test_the_rukh_comes_from_a_trigger_on_the_stack() -> void:
	var egg := put_battlefield(0, "Rukh Egg")
	g.destroy(egg)
	resolve_stack()   # its "when this dies" trigger schedules the bird
	assert_eq(egg.zone, Mtg.Zone.GRAVEYARD)
	advance_to_step(Mtg.Step.END)
	var items := _triggers()
	assert_eq(items.size(), 1)
	if items.is_empty(): return
	assert_eq(items[0].controller, 0)
	assert_eq(items[0].card, egg, "the Egg, from its graveyard")
	assert_eq(items[0].description, "Rukh Egg — At the beginning of the end step, create a Rukh token.")
	var before := g.players[0].battlefield.size()
	resolve_stack()
	assert_eq(g.players[0].battlefield.size(), before + 1)
	var bird: CardInstance = g.players[0].battlefield.back()
	assert_eq(bird.data.card_name, "Rukh")
	assert_true(bird.is_token)
	assert_eq(bird.cur_power, 4)


func test_rakalite_goes_home_from_a_trigger_on_the_stack() -> void:
	var rakalite := put_battlefield(0, "Rakalite")
	add_mana(0, Mtg.ManaColor.C, 2)
	assert_ok(g.activate_ability(0, rakalite, 0, [TargetRef.player(0)]))
	resolve_stack()
	advance_to_step(Mtg.Step.END)
	var items := _triggers()
	assert_eq(items.size(), 1)
	if items.is_empty(): return
	assert_eq(items[0].card, rakalite)
	assert_eq(items[0].description,
		"Rakalite — At the beginning of the end step, return Rakalite to its owner's hand.")
	assert_eq(rakalite.zone, Mtg.Zone.BATTLEFIELD, "still there to be used in response")
	resolve_stack()
	assert_eq(rakalite.zone, Mtg.Zone.HAND)


func test_a_doom_made_during_the_end_step_waits_for_the_next_one() -> void:
	var giant := put_battlefield(0, "Stone Giant")
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.END)
	assert_true(g.stack.is_empty())
	_priority_to(0)
	assert_ok(g.activate_ability(0, giant, 0, [TargetRef.card(bears)]))
	resolve_stack()
	assert_eq(g.current_step(), Mtg.Step.END)
	assert_true(g.is_doomed_at_end_step(bears), "doomed for the NEXT end step")
	advance_to_next_turn()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "this end step had begun already")
	advance_to_step(Mtg.Step.END)
	assert_eq(_triggers().size(), 1, "the next end step's trigger")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# -------------------------------------------------------- determinism --

func _played(at_once: bool) -> Dictionary:
	before_each()
	g.rules.delayed_effects_at_once = at_once
	var giant := put_battlefield(0, "Hill Giant")
	_gazed(giant)
	advance_to_step(Mtg.Step.MAIN2)
	return {"zone": giant.zone, "rng": g.rng.state, "log": g.log_lines.duplicate()}


func test_the_same_actions_replay_the_same_duel() -> void:
	var one := _played(false)
	var two := _played(false)
	assert_eq(one["log"], two["log"])
	assert_eq(one["rng"], two["rng"])
	var at_once := _played(true)
	assert_eq(at_once["zone"], one["zone"], "both answers destroy the Giant in the end")
