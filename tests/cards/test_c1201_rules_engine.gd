extends GameTest
## Campaign 2026-12-01, fixer "rules" — the engine findings:
##  1. two Soldevi Sentry shields for the same opponent are alike: nobody
##     is asked "Which regeneration shield?" between two identical lines;
##  2. Word of Command: the state-based sweep after the forced spell is no
##     part of its resolution (CR 704.3), so the legend rule's and a
##     shield's questions go to the permanent's own controller;
##  3. a human seat's targeted trigger is logged with the target the player
##     named, never with the engine's provisional pick;
##  4. "change the target" (Deflection) moves Fatal Lore's mode target.

const C := Mtg.ManaColor.C


## Answers by name and word; notes every question with its seat.
class Scripted extends DecisionAgent:
	var asked: Array = []          # [pid, prompt]
	var card := ""
	var option := ""

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		asked.append([pid, prompt])
		for inst in candidates:
			if card != "" and inst.data.card_name == card:
				return inst
		return super.answer_card(game, pid, candidates, prompt)

	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append([pid, prompt])
		for i in options.size():
			if option != "" and options[i].contains(option):
				return i
		return super.answer_option(game, pid, prompt, options, hint)


## A synthetic artifact whose arrival deals 2 damage to target creature
## (the opponent's biggest ranked first).
class Beacon:
	static func data() -> CardData:
		return CardData.new("Test Beacon", "{1}", Mtg.CardType.ARTIFACT) \
			.triggered(TriggeredAbility.new(
				Mtg.EventType.ENTERS_BATTLEFIELD, Beacon.shoot,
				"When Test Beacon enters, it deals 2 damage to target creature.",
				Beacon.is_self) \
				.targeting(TargetSpec.creature(), Beacon.biggest_first,
					"Select a creature."))

	static func is_self(_game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
		return event.data.get("instance") == source

	static func shoot(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
		var refs: Array = game.current_targets()
		if not refs.is_empty():
			game.deal_damage(source, refs[0], 2)

	static func biggest_first(game: MtgGame, _source: CardInstance,
			a: TargetRef, b: TargetRef) -> bool:
		var ia := game.find_instance(a.instance_id)
		var ib := game.find_instance(b.instance_id)
		return ia.cur_power + ia.cur_toughness > ib.cur_power + ib.cur_toughness


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func after_each() -> void:
	g = null


func _priority_to(pid: int) -> void:
	if g.priority_player != pid: assert_ok(g.pass_priority(g.priority_player))


func _asked(agent: Scripted, words: String) -> int:
	var n := 0
	for a in agent.asked:
		if String(a[1]).contains(words): n += 1
	return n


func _log_with(words: String) -> Array:
	var out: Array = []
	for line in g.log_lines:
		if String(line).contains(words): out.append(line)
	return out


# ------------------------------------------------ 1. identical shields --

func test_two_sentry_shields_for_one_opponent_are_not_asked_about() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var sentry := put_battlefield(0, "Soldevi Sentry")
	for i in 2:
		_priority_to(0)
		add_mana(0, C, 1)
		assert_ok(g.activate_ability(0, sentry, 0, [TargetRef.player(1)]))
		resolve_stack()
	assert_eq(sentry.regeneration_shields, 2)
	assert_true(g._regeneration_shields_alike(sentry), "the same rider twice")
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	assert_true(RegenerationHold.names(g).is_empty(), "nothing a player could choose between")
	g.destroy(sentry)
	assert_null(g.awaiting_choice)
	assert_eq(sentry.zone, Mtg.Zone.BATTLEFIELD, "it regenerated")
	assert_eq(sentry.regeneration_shields, 1)


func test_a_sentry_shield_and_a_plain_one_still_differ() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var sentry := put_battlefield(0, "Soldevi Sentry")
	_priority_to(0)
	add_mana(0, C, 1)
	assert_ok(g.activate_ability(0, sentry, 0, [TargetRef.player(1)]))
	resolve_stack()
	sentry.regeneration_shields += 1   # a plain shield (Death Ward's shape), setup only
	assert_eq(sentry.regeneration_shields, 2)
	assert_false(g._regeneration_shields_alike(sentry), "a draw for the opponent or none")


# ------------------------------------ 2. Word of Command and the sweep --

func test_word_of_command_legend_question_goes_to_the_legends_controller() -> void:
	var boss := Scripted.new()
	var victim := Scripted.new()
	g.set_agent(0, boss)
	g.set_agent(1, victim)
	g.rules.set_fork("modern_legend_rule", true)
	put_battlefield(1, "Sir Shandlar of Eberyn")
	give_hand(1, "Sir Shandlar of Eberyn")
	for n in ["Forest", "Plains", "Plains", "Forest", "Forest", "Forest"]:
		put_battlefield(1, n)
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Sir Shandlar of Eberyn"
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	resolve_stack()
	var copies := 0
	for inst in g.players[1].battlefield:
		if inst.data.card_name == "Sir Shandlar of Eberyn": copies += 1
	assert_eq(copies, 1, "the forced copy was cast and the rule kept one")
	assert_eq(_asked(victim, "Keep which"), 1, "the legends' controller chooses (CR 704.3)")
	assert_eq(_asked(boss, "Keep which"), 0, "the command ended with the resolution")
	assert_eq(_asked(boss, "Choose a card for"), 1, "the Word's own choice is still its caster's")


func test_word_of_command_shield_question_goes_to_the_creatures_controller() -> void:
	var boss := Scripted.new()
	var victim := Scripted.new()
	g.set_agent(0, boss)
	g.set_agent(1, victim)
	var golem := put_battlefield(1, "Matopi Golem")
	g.players[1].mana_pool.add(C, 1)
	g.priority_player = 1
	assert_ok(g.activate_ability(1, golem, 0, []))
	resolve_stack()
	var ward := give_hand(1, "Death Ward")
	g.players[1].mana_pool.add(Mtg.ManaColor.W, 1)
	g.priority_player = 1
	assert_ok(g.cast_spell(1, ward, [TargetRef.card(golem)]))
	resolve_stack()
	assert_eq(golem.regeneration_shields, 2)
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	boss.option = "Matopi Golem"
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(_asked(victim, "regeneration shield"), 1, "the creature's controller picks its shield")
	assert_eq(_asked(boss, "regeneration shield"), 0)
	assert_eq(_asked(boss, "Lightning Bolt: choose a target"), 1,
		"the forced spell's own target is still the caster's")


# --------------------------------------- 3. a held trigger's log line --

func test_a_held_trigger_is_logged_with_the_named_target_only() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	var bears := put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	put_synthetic(0, Beacon.data())
	var item: StackItem = g.stack.back()
	assert_true(item.target_held)
	assert_eq(_log_with("Trigger: Test Beacon").size(), 0,
		"no line while the target is the engine's provisional pick")
	g._open_priority()
	assert_not_null(g.awaiting_choice)
	assert_ok(g.answer_choice("Grizzly Bears"))
	assert_null(g.awaiting_choice)
	var lines := _log_with("Trigger: Test Beacon")
	assert_eq(lines.size(), 1, "one line, once the player named the target")
	assert_true(String(lines[0]).ends_with("(targeting Grizzly Bears)"), str(lines))
	assert_eq(_log_with("targeting Hill Giant").size(), 0, "the guess is never written")
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_an_unheld_trigger_is_logged_as_it_goes_on() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(1, "Grizzly Bears")
	put_battlefield(1, "Hill Giant")
	put_synthetic(0, Beacon.data())
	var lines := _log_with("Trigger: Test Beacon")
	assert_eq(lines.size(), 1)
	assert_true(String(lines[0]).ends_with("(targeting Hill Giant)"), str(lines))


# ------------------------------------- 4. Deflection and Fatal Lore --

func test_deflection_moves_fatal_lores_mode_target() -> void:
	var caster := Scripted.new()
	var chooser := Scripted.new()
	chooser.option = "destroy"
	g.set_agent(0, caster)
	g.set_agent(1, chooser)
	advance_to_step(Mtg.Step.MAIN1)
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	caster.card = "Grizzly Bears"
	var lore := give_hand(0, "Fatal Lore")
	add_mana(0, Mtg.ManaColor.B, 4)
	assert_ok(g.cast_spell(0, lore, []))
	var item := g.find_stack_item(lore)
	assert_not_null(item)
	if item.targets.size() == 2:
		# The caster's seat took both: keep one so it has a single target.
		item.targets = [item.targets[0]]
		item.target_groups = [[item.targets[0]]]
	assert_eq(item.targets.size(), 1)
	var first := g.find_instance(item.targets[0].instance_id)
	var other := giant if first == bears else bears
	var offered := g.single_spell_retargets(lore)
	assert_eq(offered.size(), 1, "the other creature that player controls")
	assert_true(offered[0].same_object(TargetRef.card(other)))
	assert_true(g.retarget_spell(lore, 0, TargetRef.card(other)))
	assert_true(item.targets[0].same_object(TargetRef.card(other)))
	resolve_stack()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "the first pick was left alone")
	assert_eq(other.zone, Mtg.Zone.GRAVEYARD, "the new target was destroyed")


func test_a_mode_target_is_not_moved_to_the_casters_own_creature() -> void:
	var caster := Scripted.new()
	var chooser := Scripted.new()
	chooser.option = "destroy"
	g.set_agent(0, caster)
	g.set_agent(1, chooser)
	advance_to_step(Mtg.Step.MAIN1)
	var bears := put_battlefield(1, "Grizzly Bears")
	var mine := put_battlefield(0, "Hill Giant")
	var lore := give_hand(0, "Fatal Lore")
	add_mana(0, Mtg.ManaColor.B, 4)
	assert_ok(g.cast_spell(0, lore, []))
	var item := g.find_stack_item(lore)
	assert_eq(item.targets.size(), 1)
	assert_true(item.targets[0].same_object(TargetRef.card(bears)))
	assert_true(g.single_spell_retargets(lore).is_empty(), "nothing else that player controls")
	assert_false(g.retarget_spell(lore, 0, TargetRef.card(mine)),
		"\"target creature that player controls\" still holds")
