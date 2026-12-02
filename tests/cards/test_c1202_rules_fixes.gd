extends GameTest
## Campaign 2026-12-02, fixer "rules":
##  E1/C1 a stolen permanent's TARGETED dies / leaves trigger draws its
##        candidates from the seat that controls the trigger (CR 603.3a,
##        608.2h) — the thief's graveyard for Junk Diver, Body Snatcher and
##        Sylvan Hierophant, the thief's opponent for Phantasmal Sphere —
##        as it already judged them on resolution; the held question and
##        the "change the target" list too;
##  E2    Veteran Bodyguard ("all damage") and an activated Kjeldoran Royal
##        Guard ("all combat damage") each keep their own redirect: the
##        Bodyguard still takes an unblocked creature's ability damage, and
##        combat damage is the player's choice of the two (CR 616.1);
##  C7    No Rest for the Wicked returns a creature CARD put into the
##        graveyard from the battlefield this turn whatever it was as it
##        left (Soul Sculptor's enchantment).


## Answers by name; notes every option question.
class Scripted extends DecisionAgent:
	var option := ""
	var asked: Array = []   # [prompt, options]

	func answer_yes_no(_game: MtgGame, _pid: int, _prompt: String, _hint: bool) -> bool:
		return true

	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append([prompt, options.duplicate()])
		for i in options.size():
			if option != "" and options[i] == option:
				return i
		return super.answer_option(game, pid, prompt, options, hint)


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)
	g.set_agent(0, Scripted.new())
	g.set_agent(1, Scripted.new())


func after_each() -> void:
	g = null


func _in_graveyard(pid: int, card_name: String) -> CardInstance:
	var inst := _make_instance(pid, card_name)
	inst.zone = Mtg.Zone.GRAVEYARD
	g.players[pid].graveyard.append(inst)
	return inst


## [param card_name] (owned by seat 1) stolen by seat 0, then destroyed:
## its trigger is on the stack, seat 0's.
func _steal_and_destroy(card_name: String) -> StackItem:
	var inst := put_battlefield(1, card_name)
	resolve_stack()   # an arrival question of its own, if any
	g.change_control(inst, 0)
	g.destroy(inst, false)
	assert_false(g.stack.is_empty(), "%s's trigger goes on the stack" % card_name)
	var item: StackItem = g.stack.back()
	assert_eq(item.controller, 0, "the trigger is the thief's (CR 603.3a)")
	return item


# ------------------------------------------- E1/C1 stolen targeted triggers --

func test_stolen_junk_diver_returns_from_the_thiefs_graveyard() -> void:
	var mine := _in_graveyard(0, "Ornithopter")
	var theirs := _in_graveyard(1, "Millstone")
	var item := _steal_and_destroy("Junk Diver")
	assert_eq(item.targets.size(), 1)
	assert_eq(item.targets[0].instance_id, mine.id, "\"your graveyard\" is the thief's")
	resolve_stack()
	assert_eq(mine.zone, Mtg.Zone.HAND)
	assert_eq(mine.owner_id, 0)
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)


func test_unstolen_junk_diver_still_reads_its_owners_graveyard() -> void:
	var mine := _in_graveyard(0, "Ornithopter")
	var theirs := _in_graveyard(1, "Millstone")
	var diver := put_battlefield(1, "Junk Diver")
	g.destroy(diver, false)
	var item: StackItem = g.stack.back()
	assert_eq(item.controller, 1)
	assert_eq(item.targets[0].instance_id, theirs.id)
	resolve_stack()
	assert_eq(theirs.zone, Mtg.Zone.HAND)
	assert_eq(mine.zone, Mtg.Zone.GRAVEYARD)


func test_stolen_body_snatcher_raises_from_the_thiefs_graveyard() -> void:
	var mine := _in_graveyard(0, "Craw Wurm")
	var theirs := _in_graveyard(1, "Craw Wurm")
	give_hand(1, "Grizzly Bears")   # its arrival: discard a creature card
	var item := _steal_and_destroy("Body Snatcher")
	assert_eq(item.targets[0].instance_id, mine.id)
	resolve_stack()
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(mine.controller_id, 0)
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)


## Only the thief has a creature card: the trigger is not dropped for
## having "no legal target" (the owner's empty graveyard).
func test_stolen_hierophant_with_only_the_thiefs_card() -> void:
	var mine := _in_graveyard(0, "Grizzly Bears")
	var item := _steal_and_destroy("Sylvan Hierophant")
	assert_eq(item.targets[0].instance_id, mine.id)
	var hierophant := g.find_instance(item.card.id)
	resolve_stack()
	assert_eq(mine.zone, Mtg.Zone.HAND)
	assert_eq(hierophant.zone, Mtg.Zone.EXILE)


func test_stolen_phantasmal_sphere_gives_its_owner_the_orb() -> void:
	var sphere := put_battlefield(1, "Phantasmal Sphere")
	g.add_counters(sphere, "+1/+1", 2)
	g.change_control(sphere, 0)
	g.destroy(sphere, false)
	var item: StackItem = g.stack.back()
	assert_eq(item.controller, 0)
	assert_true(item.targets[0].is_player)
	assert_eq(item.targets[0].player_id, 1, "the thief's opponent: the owner")
	resolve_stack()
	var orbs := [0, 0]
	for pid in 2:
		for inst in g.players[pid].battlefield:
			if inst.is_token: orbs[pid] += 1
	assert_eq(orbs, [0, 1])


## A person's held question offers the thief's cards, and the answer holds.
func test_stolen_junk_diver_held_question_offers_the_thiefs_cards() -> void:
	g.agents[0] = HumanAgent.new()
	g.interactive_choices = true
	var bird := _in_graveyard(0, "Ornithopter")
	var mill := _in_graveyard(0, "Millstone")
	var theirs := _in_graveyard(1, "Ornithopter")
	var item := _steal_and_destroy("Junk Diver")
	assert_true(item.target_held)
	g._open_priority()
	assert_not_null(g.awaiting_choice)
	var offered: Array = g.awaiting_choice.candidates
	assert_eq(offered.size(), 2, str(offered.map(func(c: CardInstance) -> int: return c.owner_id)))
	assert_true(offered.has(bird) and offered.has(mill))
	assert_false(offered.has(theirs))
	assert_ok(g.answer_choice("Millstone"))
	resolve_stack()
	assert_eq(mill.zone, Mtg.Zone.HAND)
	assert_eq(bird.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD)


## "Change the target": the other card of the thief's graveyard.
func test_stolen_junk_diver_retarget_list_is_the_thiefs() -> void:
	var bird := _in_graveyard(0, "Ornithopter")
	var mill := _in_graveyard(0, "Millstone")
	var theirs := _in_graveyard(1, "Ornithopter")
	var item := _steal_and_destroy("Junk Diver")
	var current := item.targets[0].instance_id
	assert_true(current == bird.id or current == mill.id)
	var other := mill if current == bird.id else bird
	var ids: Array = g.single_target_retargets(item).map(func(r: TargetRef) -> int: return r.instance_id)
	assert_eq(ids, [other.id], "the thief's other artifact card, never the owner's")
	assert_false(ids.has(theirs.id))


# ------------------------------------- E2 Bodyguard beside a Royal Guard --

## A 1/1 attacker with "{0}: this creature deals 1 damage to target player".
func _pinger() -> CardData:
	var ping := DamageEffect.new(1).target_player()
	return CardData.new("Test Pinger", "{1}", Mtg.CardType.CREATURE).pt(1, 1) \
		.activated(ActivatedAbility.new("", false, [ping], "{0}: 1 damage to target player."))


func _guards() -> Array[CardInstance]:
	var bodyguard := put_battlefield(1, "Veteran Bodyguard")
	var royal := put_battlefield(1, "Kjeldoran Royal Guard")
	g.priority_player = 1
	assert_ok(g.activate_ability(1, royal, 0, []))
	resolve_stack()
	assert_true(royal.tapped)
	return [bodyguard, royal]


func _attack_unblocked(attacker: CardInstance) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_ok(g.declare_blockers(1, {}))
	if g.priority_player != 0: assert_ok(g.pass_priority(g.priority_player))


func test_bodyguard_takes_ability_damage_beside_an_active_royal_guard() -> void:
	var pair := _guards()
	var pinger := put_synthetic(0, _pinger())
	_attack_unblocked(pinger)
	var life := g.players[1].life
	assert_ok(g.activate_ability(0, pinger, 0, [TargetRef.player(1)]))
	resolve_stack()
	assert_eq(g.players[1].life, life, "the untapped Bodyguard takes the ping")
	assert_eq(pair[0].damage, 1)
	assert_eq(pair[1].damage, 0, "the Royal Guard takes combat damage only")


func test_combat_damage_beside_both_guards_is_the_players_choice() -> void:
	var pair := _guards()
	var seat: Scripted = g.agents[1]
	seat.option = "Veteran Bodyguard"
	var bears := put_battlefield(0, "Grizzly Bears")
	var life := g.players[1].life
	run_combat([bears.id])
	assert_eq(g.players[1].life, life)
	assert_eq(pair[0].damage, 2, "the player chose the Bodyguard")
	assert_eq(pair[1].damage, 0)
	var offered := false
	for row in seat.asked:
		if (row[1] as Array).has("Veteran Bodyguard") and (row[1] as Array).has("Kjeldoran Royal Guard"):
			offered = true
	assert_true(offered, "both redirects are offered (CR 616.1): %s" % [seat.asked])


func test_both_guards_are_listed_among_the_players_protections() -> void:
	_guards()
	var rows := g.player_damage_effects(1)
	var text := "\n".join(rows)
	assert_eq(rows.size(), 2, text)
	assert_string_contains(text, "Damage from unblocked creatures goes to Veteran Bodyguard")
	assert_string_contains(text, "Unblocked combat damage goes to Kjeldoran Royal Guard")


# ---------------------------------------------- C7 No Rest for the Wicked --

func test_no_rest_returns_a_creature_card_that_left_as_an_enchantment() -> void:
	var rest := put_battlefield(0, "No Rest for the Wicked")
	var sculptor := put_battlefield(0, "Soul Sculptor")
	var bears := put_battlefield(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.activate_ability(0, sculptor, 0, [TargetRef.card(bears)]))
	resolve_stack()
	assert_false(bears.is_creature(), "Sculpted: an enchantment now")
	g.destroy(bears)
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	var discarded := give_hand(0, "Craw Wurm")
	g.discard_cards(0, [discarded])
	assert_eq(discarded.zone, Mtg.Zone.GRAVEYARD)
	var mill := put_battlefield(0, "Millstone")
	g.destroy(mill)
	assert_eq(mill.zone, Mtg.Zone.GRAVEYARD)
	assert_ok(g.activate_ability(0, rest, 0, []))
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.HAND, "a creature card put there from the battlefield")
	assert_eq(discarded.zone, Mtg.Zone.GRAVEYARD, "never on the battlefield")
	assert_eq(mill.zone, Mtg.Zone.GRAVEYARD, "not a creature card")


func test_no_rest_forgets_last_turns_departures() -> void:
	var rest := put_battlefield(0, "No Rest for the Wicked")
	var sculptor := put_battlefield(0, "Soul Sculptor")
	var bears := put_battlefield(0, "Grizzly Bears")
	add_mana(0, Mtg.ManaColor.W, 2)
	assert_ok(g.activate_ability(0, sculptor, 0, [TargetRef.card(bears)]))
	resolve_stack()
	g.destroy(bears)
	advance_to_next_turn()
	advance_to_next_turn()
	assert_eq(g.active_player, 0)
	assert_ok(g.activate_ability(0, rest, 0, []))
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD, "it left on an earlier turn")
