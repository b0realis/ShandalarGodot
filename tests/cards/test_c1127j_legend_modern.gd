extends GameTest
## THE MODERN LEGEND RULE, A SWITCH OF ITS OWN (player report 2026-11-30:
## "When playing a second Tolarian Academy the game does not let you choose
## which one to keep"; the owner's word the same day: *"keep [the rules] as
## is but let's implement a new modern legend rule on/off switch in Options
## that lets you pick which one"*). RulesOptions.modern_legend_rule, Options
## › Rules "Modern legend rule (choose which to keep)".
##
## OFF — every preset, and a fresh engine — the 1997 rule plays as before:
## of two legends of one name, whoever controls them, the newest is buried
## and nobody is asked ([method MtgGame._newest_duplicate_legend]).
##
## ON — CR 704.5j: "If a player controls two or more legendary permanents
## with the same name, that player chooses one of them, and the rest are put
## into their owners' graveyards." Per controller (each player may have one
## of their own), the controller chooses, the rest go to the graveyard — not
## destroyed, so no regeneration ([LegendRule]). A human seat's question is
## HELD where the state-based actions are checked: at the end of a land
## play, as a player would receive priority ([RegenerationHold.hold_sweep])
## and inside a resolution by the pre-flight. The question lists the copies
## best first, and its hint is the computer's pick: the one worth most.

const ACADEMY := "Tolarian Academy"
const LEGEND := "Sir Shandlar of Eberyn"
const FORK := "modern_legend_rule"


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	g.rules.set_fork(FORK, true)
	advance_to_step(Mtg.Step.MAIN1)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _human(pid: int) -> void:
	g.set_agent(pid, HumanAgent.new())
	g.interactive_choices = true


func _computer(pid: int) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	var ai := AiPlayer.new(pid, profile)
	g.set_agent(pid, ai)
	return ai


## Pass until a question holds the duel or the stack is empty.
func _pass_until_held() -> void:
	var guard := 0
	while g.awaiting_choice == null and not g.stack.is_empty() and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1


func _logged(part: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(part):
			return true
	return false


func _cast_clone(pid: int) -> CardInstance:
	var clone := give_hand(pid, "Clone")
	add_mana(pid, Mtg.ManaColor.U, 2)
	add_mana(pid, Mtg.ManaColor.C, 3)
	assert_ok(g.cast_spell(pid, clone, []))
	return clone


# ============================================================== the switch ==

func test_every_preset_keeps_the_1997_rule_and_a_fresh_engine_too() -> void:
	assert_false(RulesOptions.new().get_fork(FORK), "a fresh engine plays the 1997 rule")
	assert_eq(RulesOptions.new().preset(), "modern")
	for entry in RulesOptions.PRESETS:
		var rules := RulesOptions.new()
		rules.set_preset(entry["id"])
		assert_false(rules.get_fork(FORK), "%s keeps the 1997 legend rule" % entry["id"])
		assert_eq(rules.preset(), entry["id"])
		rules.set_fork(FORK, true)
		assert_eq(rules.preset(), "custom", "%s with the switch on is a custom mix" % entry["id"])
	var modern := RulesOptions.new()
	modern.set_edition("modern")
	assert_true(modern.get_fork(FORK), "modern Magic's own answer is the modern rule")
	modern.set_edition("fifth")
	assert_false(modern.get_fork(FORK))


func test_off_the_newest_is_buried_across_both_players_and_nobody_is_asked() -> void:
	g.rules.set_fork(FORK, false)
	_human(0)
	_human(1)
	var mine := put_battlefield(0, LEGEND)
	var theirs := put_battlefield(1, LEGEND)
	g._open_priority()
	assert_null(g.awaiting_choice, "the 1997 rule asks nobody")
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD, "first in time, first in right")
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD, "the newcomer is buried")
	assert_true(_logged("is buried — the legend rule"))
	var first := put_battlefield(0, ACADEMY)
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	assert_null(g.awaiting_choice)
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)
	assert_true(g.unanswered_choices.is_empty())


func test_on_one_each_for_two_players_coexist() -> void:
	var mine := put_battlefield(0, LEGEND)
	var theirs := put_battlefield(1, LEGEND)
	g.check_state_based_actions()
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD, "each player may have their own")
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD)
	var academy := put_battlefield(0, ACADEMY)
	var other := put_battlefield(1, ACADEMY)
	g.check_state_based_actions()
	assert_eq(academy.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(other.zone, Mtg.Zone.BATTLEFIELD)
	# The switch back off: the 1997 rule buries the newest of each name.
	g.rules.set_fork(FORK, false)
	g.check_state_based_actions()
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(academy.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(other.zone, Mtg.Zone.GRAVEYARD)


# ===================================================== a human, asked ==

func test_a_second_academy_holds_the_land_play_on_which_to_keep() -> void:
	var first := put_battlefield(0, ACADEMY)
	first.tapped = true                      # tapped for mana this turn
	_human(0)
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	assert_not_null(g.awaiting_choice, "the player chooses which one to keep")
	if g.awaiting_choice == null: return
	var question: PlayerChoice = g.awaiting_choice
	assert_eq(question.kind, PlayerChoice.Kind.CARD)
	assert_eq(question.pid, 0)
	assert_eq(question.prompt, "Keep which Tolarian Academy?")
	assert_eq(question.source, ACADEMY)
	assert_false(question.optional, "one of them is kept")
	assert_eq(question.candidates.size(), 2)
	assert_true(question.candidates.has(first) and question.candidates.has(second))
	assert_eq(question.hint, second, "the computer's pick: the untapped one")
	assert_eq(question.candidates[0], second, "listed best first")
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "nothing has happened yet")
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].lands_played_this_turn, 1, "the land is played, once")
	assert_refused(g.cancel_choice(), "must be answered")
	assert_refused(g.pass_priority(g.priority_player), "choice")
	assert_ok(g.answer_choice(first.id))     # the player's own pick: the tapped one
	assert_null(g.awaiting_choice)
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD, "the one chosen stays")
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD, "the other goes to the graveyard")
	assert_eq(g.players[0].lands_played_this_turn, 1)
	assert_eq(g.priority_player, 0, "the land's player keeps priority")
	assert_true(_logged("Tolarian Academy is put into the graveyard — the legend rule"))
	assert_false(_logged("is buried"), "the 1997 word stays with the 1997 rule")
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_the_player_may_keep_the_new_one() -> void:
	var first := put_battlefield(0, ACADEMY)
	first.tapped = true
	_human(0)
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_ok(g.answer_choice(second.id))
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(second.tapped, "the untapped Academy is the one kept")
	assert_eq(first.zone, Mtg.Zone.GRAVEYARD)


func test_only_the_controller_is_asked() -> void:
	_human(0)
	_human(1)
	put_battlefield(1, ACADEMY)
	var mine := put_battlefield(0, ACADEMY)
	# A tapped one: identical copies are no question (LegendRule.twins).
	mine.tapped = true
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 0, "the other player's Academy is not in it")
	assert_eq(g.awaiting_choice.candidates.size(), 2)
	assert_ok(g.answer_choice(mine.id))
	assert_null(g.awaiting_choice, "no question for the other seat")
	assert_eq(g.players[1].battlefield.filter(func(c: CardInstance) -> bool:
		return c.data.card_name == ACADEMY).size(), 1)


func test_two_names_at_once_are_each_asked_and_go_together() -> void:
	_human(0)
	var academy := put_battlefield(0, ACADEMY)
	var academy2 := put_battlefield(0, ACADEMY)
	var knight := put_battlefield(0, LEGEND)
	var knight2 := put_battlefield(0, LEGEND)
	# Copies that differ, so each name is a real question (LegendRule.twins).
	academy.tapped = true
	knight.tapped = true
	g._open_priority()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	var first_name := String(g.awaiting_choice.prompt)
	var keep_first: CardInstance = academy2 if first_name.contains(ACADEMY) else knight2
	assert_ok(g.answer_choice(keep_first.id))
	assert_not_null(g.awaiting_choice, "then the other name")
	if g.awaiting_choice == null: return
	assert_ne(String(g.awaiting_choice.prompt), first_name)
	for inst in [academy, academy2, knight, knight2]:
		assert_eq(inst.zone, Mtg.Zone.BATTLEFIELD, "nothing has gone before every answer is in")
	var keep_second: CardInstance = knight if keep_first == academy2 else academy
	assert_ok(g.answer_choice(keep_second.id))
	assert_null(g.awaiting_choice)
	var kept := [keep_first, keep_second]
	for inst in [academy, academy2, knight, knight2]:
		assert_eq(inst.zone, Mtg.Zone.BATTLEFIELD if kept.has(inst) else Mtg.Zone.GRAVEYARD,
			"%s #%d" % [inst.data.card_name, inst.id])
	assert_true(g.unanswered_choices.is_empty())


func test_a_cast_second_legend_is_held_by_the_preflight() -> void:
	_human(0)
	var first := put_battlefield(0, LEGEND)
	var second := give_hand(0, LEGEND)
	add_mana(0, Mtg.ManaColor.G)
	add_mana(0, Mtg.ManaColor.W)
	add_mana(0, Mtg.ManaColor.C, 4)
	assert_ok(g.cast_spell(0, second, []))
	_pass_until_held()
	assert_not_null(g.awaiting_choice, "the resolution waits for the choice")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, "Keep which Sir Shandlar of Eberyn?")
	assert_eq(g.awaiting_choice.hint, first, "the one that can attack this turn")
	assert_eq(second.zone, Mtg.Zone.STACK, "nothing has resolved yet")
	assert_ok(g.answer_choice(second.id))
	assert_null(g.awaiting_choice)
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(first.zone, Mtg.Zone.GRAVEYARD)
	assert_true(g.unanswered_choices.is_empty())


# ================================================= the computer's pick ==

func test_the_computer_keeps_the_untapped_academy() -> void:
	_computer(0)
	var first := put_battlefield(0, ACADEMY)
	first.tapped = true
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	assert_null(g.awaiting_choice, "a computer seat is never held")
	assert_eq(second.zone, Mtg.Zone.BATTLEFIELD, "the untapped one is worth more")
	assert_eq(first.zone, Mtg.Zone.GRAVEYARD)


func test_the_default_seat_takes_the_hint_too() -> void:
	g.set_agent(0, DecisionAgent.new())
	var first := put_battlefield(0, ACADEMY)
	var second := put_battlefield(0, ACADEMY)
	second.tapped = true
	g.check_state_based_actions()
	assert_eq(first.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(second.zone, Mtg.Zone.GRAVEYARD)


func test_the_computer_keeps_the_enchanted_legend() -> void:
	_computer(0)
	var enchanted := put_battlefield(0, LEGEND)
	var strength := give_hand(0, "Holy Strength")
	g.attach_aura_from_anywhere(strength, enchanted, 0)
	assert_eq(strength.attached_to, enchanted.id)
	var bare := put_battlefield(0, LEGEND)
	g.check_state_based_actions()
	assert_eq(enchanted.zone, Mtg.Zone.BATTLEFIELD, "the Aura rides on it")
	assert_eq(bare.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(strength.zone, Mtg.Zone.BATTLEFIELD, "and stays with it")


func test_the_computer_lets_the_cursed_legend_go() -> void:
	_computer(0)
	var cursed := put_battlefield(0, LEGEND)
	var weakness := give_hand(1, "Weakness")
	g.attach_aura_from_anywhere(weakness, cursed, 1)
	assert_eq(weakness.attached_to, cursed.id)
	var bare := put_battlefield(0, LEGEND)
	g.check_state_based_actions()
	assert_eq(bare.zone, Mtg.Zone.BATTLEFIELD, "an opponent's Aura makes it worth less")
	assert_eq(cursed.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(weakness.zone, Mtg.Zone.GRAVEYARD, "and its Aura follows it")


func test_the_human_hint_is_the_enchanted_legend() -> void:
	var enchanted := put_battlefield(0, LEGEND)
	var strength := give_hand(0, "Holy Strength")
	g.attach_aura_from_anywhere(strength, enchanted, 0)
	var bare := put_battlefield(0, LEGEND)   # the newer one, bare
	_human(0)
	g._open_priority()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.hint, enchanted, "by value, not by age or name")
	assert_ok(g.answer_choice(bare.id))
	assert_eq(bare.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(enchanted.zone, Mtg.Zone.GRAVEYARD)
	g.check_state_based_actions()
	assert_eq(strength.zone, Mtg.Zone.GRAVEYARD, "the Aura has nothing to enchant")


# ============================================================== copies ==

func test_a_clone_of_your_own_legend_is_a_choice_later() -> void:
	_human(0)
	var legend := put_battlefield(0, LEGEND)
	var clone := _cast_clone(0)
	_pass_until_held()
	assert_not_null(g.awaiting_choice, "the Clone's arrival question")
	if g.awaiting_choice == null: return
	var arrival: PlayerChoice = g.awaiting_choice
	assert_true(arrival.copying)
	assert_false(arrival.prompt.contains("buried"), "no copy is buried at once under the modern rule")
	assert_string_contains(arrival.prompt, "keep only one")
	assert_ok(g.answer_choice(legend.id))
	assert_not_null(g.awaiting_choice, "then which of the two to keep")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.prompt, "Keep which Sir Shandlar of Eberyn?")
	assert_eq(g.awaiting_choice.candidates.size(), 2)
	assert_eq(g.awaiting_choice.hint, legend, "the one that can attack this turn")
	assert_ok(g.answer_choice(clone.id))
	assert_null(g.awaiting_choice)
	assert_eq(clone.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(clone.data.card_name, LEGEND, "the copy is kept")
	assert_eq(legend.zone, Mtg.Zone.GRAVEYARD)
	assert_true(g.unanswered_choices.is_empty())


func test_a_clone_of_the_opponents_legend_lives() -> void:
	g.set_agent(0, DecisionAgent.new())
	var theirs := put_battlefield(1, LEGEND)
	assert_false(g.legend_copy_is_buried(theirs), "nothing is buried at once under the modern rule")
	var clone := _cast_clone(0)
	resolve_stack()
	assert_eq(clone.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(clone.data.card_name, LEGEND, "a copy of the opponent's legend is fine")
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD)


func test_the_computer_copies_the_opponents_legend() -> void:
	_computer(0)
	var theirs := put_battlefield(1, LEGEND)
	put_battlefield(1, "Grizzly Bears")
	var clone := _cast_clone(0)
	resolve_stack()
	assert_eq(clone.data.card_name, LEGEND, "the best shape, the legend included")
	assert_eq(clone.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(theirs.zone, Mtg.Zone.BATTLEFIELD)


func test_off_the_clone_question_still_says_buried() -> void:
	g.rules.set_fork(FORK, false)
	_human(0)
	var legend := put_battlefield(1, LEGEND)
	put_battlefield(1, "Grizzly Bears")
	assert_true(g.legend_copy_is_buried(legend))
	_cast_clone(0)
	_pass_until_held()
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_string_contains(g.awaiting_choice.prompt, "A copy of a legend already in play is buried at once.")


# ========================================================== face down ==

func test_a_face_down_namesake_has_no_name() -> void:
	_human(0)
	var face_up := put_battlefield(0, LEGEND)
	var masked := give_hand(0, LEGEND)
	g.put_from_hand_face_down(masked, 0)
	g._open_priority()
	assert_null(g.awaiting_choice, "nameless, so no second legend")
	assert_eq(face_up.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(masked.zone, Mtg.Zone.BATTLEFIELD)


# ======================================================== determinism ==

func _played(human: bool) -> Dictionary:
	before_each()
	var first := put_battlefield(0, ACADEMY)
	first.tapped = true
	if human:
		_human(0)
	else:
		g.set_agent(0, DecisionAgent.new())
	var second := give_hand(0, ACADEMY)
	assert_ok(g.play_land(0, second))
	if human:
		assert_not_null(g.awaiting_choice)
		if g.awaiting_choice != null:
			assert_ok(g.answer_choice(second.id))
	advance_to_step(Mtg.Step.MAIN2)
	return {"kept": second.zone, "gone": first.zone, "rng": g.rng.state,
		"turn": g.turn_number, "graveyard": g.players[0].graveyard.size(),
		"log": g.log_lines.duplicate()}


func test_the_held_choice_ends_where_an_unheld_one_does() -> void:
	var held := _played(true)
	var again := _played(true)
	var unheld := _played(false)
	assert_eq(held["log"], again["log"], "the same actions replay the same duel")
	for key in ["kept", "gone", "rng", "turn", "graveyard"]:
		assert_eq(held[key], unheld[key], "%s: the probe left no trace" % key)
	assert_eq(held["kept"], Mtg.Zone.BATTLEFIELD)
	assert_eq(held["gone"], Mtg.Zone.GRAVEYARD)


## THE COMPUTER'S CAST CHECK (`AiPlayer._arrival_wasted`): under the 1997
## rule a legend the opponent holds makes its own copy go at once, so it is
## not cast; under the switch the opponent's copy is theirs and costs
## nothing, and only its own copy still makes the cast a waste.
func test_the_computer_casts_a_legend_the_opponent_holds_under_the_switch() -> void:
	var ai := _computer(0)
	var data := CardRegistry.get_card("Jacques le Vert")
	put_battlefield(1, "Jacques le Vert")
	g.rules.set(FORK, false)
	assert_true(ai._arrival_wasted(g, data), "1997: theirs buries ours")
	g.rules.set(FORK, true)
	assert_false(ai._arrival_wasted(g, data), "modern: theirs is theirs")
	put_battlefield(0, "Jacques le Vert")
	assert_true(ai._arrival_wasted(g, data), "modern: our own copy still makes it a waste")

