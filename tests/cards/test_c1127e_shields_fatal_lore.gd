extends GameTest
## Fatal Lore's creatures are TARGETS (the fidelity ledger's Fatal Lore
## row, lifted): "An opponent chooses one — … • You destroy up to two
## target creatures that player controls. They can't be regenerated. That
## player draws up to three cards." The opponent's mode comes first, then
## the caster chooses zero to two targets inside the same announcement
## (CR 601.2b-c) — held questions of the cast for a human seat — and the
## picks are the stack item's real targets: seen by "becomes the target"
## abilities, open to responses, judged again on resolution (CR 608.2b).
## ([OpponentModeCast], [member CardData.opponent_mode_effects].)

const B := Mtg.ManaColor.B


## The opponent: answers the mode question with [member pick].
class ModeSeat extends DecisionAgent:
	var pick := 1
	var draws := -1
	var draw_asks := 0
	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		if prompt.ends_with("— choose"):
			return pick
		if prompt == "How many cards to draw?":
			draw_asks += 1
			if draws >= 0: return draws
		return super(game, pid, prompt, options, hint)


## The caster: names [member wanted] in order, then declines.
class AimSeat extends DecisionAgent:
	var wanted: Array = []
	var offered: Array = []
	var stack_sizes: Array = []
	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		if not prompt.begins_with("Fatal Lore:"):
			return super(game, pid, candidates, prompt)
		offered.append(candidates.duplicate())
		stack_sizes.append(game.stack.size())
		for card in candidates:
			if wanted.has(card):
				wanted.erase(card)
				return card
		return null


var opponent: ModeSeat


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	advance_to_step(Mtg.Step.MAIN1)
	opponent = ModeSeat.new()
	g.agents[1] = opponent


func after_each() -> void:
	g = null
	opponent = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _lore() -> CardInstance:
	var spell := give_hand(0, "Fatal Lore")
	add_mana(0, B, 4)
	return spell


func _aim(wanted: Array) -> AimSeat:
	var seat := AimSeat.new()
	seat.wanted = wanted
	g.agents[0] = seat
	return seat


func _target_ids(spell: CardInstance) -> Array:
	var ids: Array = []
	var item := g.find_stack_item(spell)
	if item != null:
		for ref in item.targets: ids.append(ref.instance_id)
	return ids


func test_the_printed_text_carries_no_adaptation_note() -> void:
	var data := CardRegistry.get_card("Fatal Lore")
	assert_false(data.oracle_text.contains("SIMPLIFIED"))
	assert_true(data.oracle_text.contains("up to two target creatures that player controls"))


func test_the_creatures_are_targets_announced_after_the_mode() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	var ogre := put_battlefield(1, "Gray Ogre")
	var mine := put_battlefield(0, "Grizzly Bears")
	var seat := _aim([giant, ogre])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_eq(spell.zone, Mtg.Zone.STACK)
	assert_eq(seat.offered.size(), 2, "two picks, both as the spell is cast")
	assert_eq(seat.stack_sizes, [0, 0], "before it is on the stack")
	assert_false((seat.offered[0] as Array).has(mine), "only that player's creatures")
	assert_eq((seat.offered[0] as Array).size(), 3)
	assert_eq((seat.offered[1] as Array).size(), 2, "the same creature is not offered twice")
	assert_eq(_target_ids(spell), [giant.id, ogre.id], "the stack item's targets")
	var item := g.find_stack_item(spell)
	assert_eq(item.target_groups.size(), 1)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "nothing dies until it resolves")
	assert_eq(g.players[0].mana_pool.total(), 0)
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(seat.offered.size(), 2, "nobody is asked again on resolution")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(ogre.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].hand.size(), hand + 3, "that player draws up to three")
	assert_eq(spell.zone, Mtg.Zone.GRAVEYARD)


func test_the_draw_mode_has_no_targets_and_asks_the_caster_nothing() -> void:
	put_battlefield(1, "Grizzly Bears")
	opponent.pick = 0
	var seat := _aim([])
	var spell := _lore()
	var hand := g.players[0].hand.size()
	assert_ok(g.cast_spell(0, spell, []))
	assert_eq(seat.offered.size(), 0)
	assert_true(_target_ids(spell).is_empty())
	resolve_stack()
	assert_eq(g.players[0].hand.size(), hand - 1 + 3)


func test_zero_targets_is_a_legal_choice_and_the_rest_happens() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_aim([])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_true(_target_ids(spell).is_empty())
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].hand.size(), hand + 3)


func test_no_creature_to_aim_at_still_casts() -> void:
	var seat := _aim([])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_eq(seat.offered.size(), 0, "nothing to offer, nothing asked")
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(g.players[1].hand.size(), hand + 3)


func test_protection_and_shroud_keep_a_creature_out_at_announcement() -> void:
	var knight := put_battlefield(1, "White Knight")      # protection from black
	var willow := put_battlefield(1, "Autumn Willow")     # shroud
	var bears := put_battlefield(1, "Grizzly Bears")
	var seat := _aim([knight, willow, bears])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_eq(seat.offered[0], [bears], "the only legal target")
	assert_eq(_target_ids(spell), [bears.id])
	resolve_stack()
	assert_eq(knight.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(willow.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_becomes_the_target_abilities_see_the_creatures() -> void:
	var warrior := put_battlefield(1, "Tar Pit Warrior")
	var bears := put_battlefield(1, "Grizzly Bears")
	_aim([warrior, bears])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_eq(g.stack.size(), 2, "the Warrior's trigger went on above the spell")
	assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.pass_priority(g.priority_player))
	assert_eq(warrior.zone, Mtg.Zone.GRAVEYARD, "sacrificed in answer to being targeted")
	assert_eq(spell.zone, Mtg.Zone.STACK)
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "the target that is left is destroyed")
	assert_eq(g.players[1].hand.size(), hand + 3)


func test_it_fizzles_when_every_target_has_gone() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_aim([bears])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	g.return_to_hand(bears)
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(spell.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].hand.size(), hand, "countered on resolution: nobody draws (CR 608.2b)")
	assert_eq(opponent.draw_asks, 0)


func test_one_illegal_target_is_left_alone_and_the_rest_resolves() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_aim([bears, giant])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	# The Giant gains protection from black in response.
	g.continuous.add_until_eot_protection(giant.id, B)
	g.recalculate()
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "an illegal target is not affected")
	assert_eq(g.players[1].hand.size(), hand + 3)


func test_a_target_that_left_and_came_back_is_a_new_object() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	_aim([bears, giant])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	g.return_to_hand(bears)
	g.players[1].hand.erase(bears)
	g._put_on_battlefield(bears, 1)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "not the creature that was aimed at (CR 400.7)")
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


func test_they_cannot_be_regenerated() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	bears.regeneration_shields = 1
	_aim([bears])
	assert_ok(g.cast_spell(0, _lore(), []))
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_that_player_may_draw_fewer() -> void:
	opponent.draws = 1
	_aim([])
	assert_ok(g.cast_spell(0, _lore(), []))
	var hand := g.players[1].hand.size()
	resolve_stack()
	assert_eq(g.players[1].hand.size(), hand + 1)


func test_a_copy_keeps_the_mode_and_the_targets() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	var ogre := put_battlefield(1, "Gray Ogre")
	var seat := _aim([bears])
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	var copy := g.copy_spell_on_stack(spell, 0)
	assert_eq(_target_ids(copy), [bears.id], "a copy copies the targets (CR 707.10)")
	assert_eq(g.find_stack_item(copy).effects.size(), 1)
	assert_not_null(g.find_stack_item(copy).effects[0].target_spec, "and the mode's effect")
	# "You may choose new targets for the copy" reaches its slot.
	seat.wanted = []
	g.agents[0] = DecisionAgent.new()
	g.offer_new_targets(copy, 0)
	var aimed := _target_ids(copy)
	assert_eq(aimed.size(), 1)
	assert_true(aimed[0] in [bears.id, giant.id, ogre.id])
	resolve_stack()
	assert_eq(seat.offered.size(), 2, "the copy asked the caster nothing: both asks were the cast's")
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


# ------------------------------------------------------- the human seats --

func test_a_human_caster_is_asked_for_each_target_and_may_stop() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	var question: PlayerChoice = g.awaiting_choice
	assert_not_null(question, "the cast waits for the caster's first target")
	if question == null: return
	assert_eq(question.pid, 0)
	assert_eq(question.kind, PlayerChoice.Kind.CARD)
	assert_eq(question.source, "Fatal Lore")
	assert_true(question.optional, "up to two: none is an answer")
	assert_false(question.is_cost, "a target, not a price")
	assert_eq(question.candidates.size(), 2)
	assert_eq(spell.zone, Mtg.Zone.HAND, "nothing is paid or moved while it waits")
	assert_eq(g.players[0].mana_pool.total(), 4)
	assert_ok(g.answer_choice(giant.id))
	question = g.awaiting_choice
	assert_not_null(question, "the second target")
	if question == null: return
	assert_eq(question.candidates.size(), 1)
	assert_eq(question.candidates[0], bears)
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_ok(g.answer_choice(""))
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.STACK)
	assert_eq(_target_ids(spell), [giant.id])
	assert_eq(g.players[0].mana_pool.total(), 0)
	resolve_stack()
	assert_null(g.awaiting_choice)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(g.unanswered_choices.is_empty(), "nothing was decided for the player")


func test_a_human_caster_may_withdraw_the_cast_at_a_target_question() -> void:
	put_battlefield(1, "Grizzly Bears")
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_not_null(g.awaiting_choice)
	assert_ok(g.cancel_choice())
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_eq(g.players[0].mana_pool.total(), 4)
	assert_true(g.stack.is_empty())


func test_two_human_seats_the_mode_then_the_targets() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(1, "Hill Giant")
	g.agents[0] = HumanAgent.new()
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 1, "the opponent's mode first")
	assert_true(g.awaiting_choice.adverse)
	assert_ok(g.answer_choice(1))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 0, "then the caster's targets")
	assert_ok(g.answer_choice(bears.id))
	assert_eq(g.awaiting_choice.pid, 0)
	assert_ok(g.answer_choice(giant.id))
	assert_null(g.awaiting_choice, "two is the most")
	assert_eq(_target_ids(spell), [bears.id, giant.id])
	assert_true(g.find_stack_item(spell).description.contains("chose"))
	# The opponent answers "How many cards to draw?" on resolution.
	assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.pass_priority(g.priority_player))
	assert_not_null(g.awaiting_choice)
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 1)
	var hand := g.players[1].hand.size()
	assert_ok(g.answer_choice(2))
	assert_eq(g.players[1].hand.size(), hand + 2)
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


## The computer casts it at a player: the cast waits for the player's
## mode, and once it is the destroy mode the computer names its targets
## through its ordinary card answer (DecisionAgent.choose_card) — nothing
## is asked of the player for them.
func test_the_computer_names_its_targets_after_the_players_mode() -> void:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	g.set_agent(0, AiPlayer.new(0, profile))
	g.agents[1] = HumanAgent.new()
	g.interactive_choices = true
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	var wurm := put_battlefield(1, "Craw Wurm")
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_not_null(g.awaiting_choice, "the player's mode")
	if g.awaiting_choice == null: return
	assert_eq(g.awaiting_choice.pid, 1)
	assert_ok(g.answer_choice(1))
	assert_null(g.awaiting_choice, "the computer's targets hold nothing")
	assert_eq(spell.zone, Mtg.Zone.STACK)
	var aimed := _target_ids(spell)
	gut.p("the computer aimed Fatal Lore at %d creature(s): %s" % [aimed.size(), str(aimed)])
	assert_gt(aimed.size(), 0, "it uses its targets")
	for id in aimed:
		assert_true(id in [bears.id, angel.id, wurm.id])
	if aimed.size() == 2:
		assert_false(aimed.has(bears.id), "the two best bodies, not the Bears")


func test_the_draw_mode_holds_nothing_for_a_human_caster() -> void:
	put_battlefield(1, "Grizzly Bears")
	opponent.pick = 0
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	var spell := _lore()
	assert_ok(g.cast_spell(0, spell, []))
	assert_null(g.awaiting_choice)
	assert_eq(spell.zone, Mtg.Zone.STACK)


func test_the_journal_takes_the_cast_back() -> void:
	var bears := put_battlefield(1, "Grizzly Bears")
	_aim([bears])
	var spell := _lore()
	var mark := g.make_mark()
	assert_ok(g.cast_spell(0, spell, []))
	g.unmake_to(mark)
	g.end_search()
	assert_eq(spell.zone, Mtg.Zone.HAND)
	assert_true(g.stack.is_empty())
	assert_eq(g.players[0].mana_pool.total(), 4)
