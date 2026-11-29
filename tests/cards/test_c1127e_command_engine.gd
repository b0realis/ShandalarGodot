extends GameTest
## WORD OF COMMAND, the printed card (engine/player_command.gd,
## engine/effects/word_of_command_effect.gd): "Look at target opponent's hand
## and choose a card from it. You control that player until Word of Command
## finishes resolving. The player plays that card if able. While doing so,
## the player can activate mana abilities only if they're from lands that
## player controls and only if mana they produce is spent to activate other
## mana abilities of lands the player controls and/or to play that card. If
## the chosen card is cast as a spell, you control the player while that
## spell is resolving."
##
## Seat 0 casts it at seat 1 throughout. Every decision of the forced play
## must reach SEAT 0's agent and none seat 1's.


## An agent that answers by the words of the question and keeps a record.
class Scripted extends DecisionAgent:
	var asked: Array = []          # [pid, prompt]
	var card := ""                 # the card name to pick, "" = the default
	var option := ""               # a word of the option to pick
	var options_seen: Array = []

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
		options_seen.append(options.duplicate())
		for i in options.size():
			if option != "" and options[i].contains(option):
				return i
		return super.answer_option(game, pid, prompt, options, hint)

	func answer_yes_no(game: MtgGame, pid: int, prompt: String, hint: bool) -> bool:
		asked.append([pid, prompt])
		return super.answer_yes_no(game, pid, prompt, hint)


var boss: Scripted
var victim: Scripted


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	boss = Scripted.new()
	victim = Scripted.new()
	g.set_agent(0, boss)
	g.set_agent(1, victim)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _command() -> CardInstance:
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	return word


func _log_has(words: String) -> bool:
	for line in g.log_lines:
		if String(line).contains(words):
			return true
	return false


# ------------------------------------------------------------ the forced cast --

func test_the_opponents_bolt_is_cast_at_the_face_the_controller_names() -> void:
	var bolt := give_hand(1, "Lightning Bolt")
	var mountain := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	boss.option = "P1"
	var word := _command()
	resolve_stack()
	assert_eq(g.players[1].life, 17, "their own Bolt, at their own face")
	assert_eq(g.players[0].life, 20)
	assert_true(mountain.tapped, "paid from the opponent's land")
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bolt.owner_id, 1)
	assert_eq(word.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(victim.asked, [], "the controlled seat is asked nothing")
	assert_gt(boss.asked.size(), 1, "the card and its target were the caster's to choose")


func test_the_opponents_bolt_is_cast_at_their_own_creature() -> void:
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	var bears := put_battlefield(1, "Grizzly Bears")
	var mine := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	boss.option = "Grizzly Bears (P1"
	_command()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(mine.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[1].life, 20)


func test_a_card_that_cannot_be_played_is_looked_at_and_nothing_more() -> void:
	var bolt := give_hand(1, "Lightning Bolt")   # no Mountain
	var counter := give_hand(1, "Counterspell")
	put_battlefield(1, "Island")
	put_battlefield(1, "Island")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	var word := _command()
	resolve_stack()
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_eq(counter.zone, Mtg.Zone.HAND)
	assert_eq(g.players[1].life, 20)
	assert_eq(word.zone, Mtg.Zone.GRAVEYARD)
	for land in g.players[1].battlefield:
		assert_false(land.tapped, "nothing is tapped for a card that cannot be cast")
	assert_true(_log_has("can't play Lightning Bolt"))


func test_a_spell_with_no_legal_target_cannot_be_played() -> void:
	var counter := give_hand(1, "Counterspell")
	put_battlefield(1, "Island")
	put_battlefield(1, "Island")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Counterspell"
	_command()
	resolve_stack()
	assert_eq(counter.zone, Mtg.Zone.HAND, "Word of Command has left the stack: no spell to counter")
	for land in g.players[1].battlefield:
		assert_false(land.tapped)


func test_only_the_land_the_cost_needs_is_tapped() -> void:
	give_hand(1, "Lightning Bolt")
	var lands: Array = []
	for i in 3:
		lands.append(put_battlefield(1, "Mountain"))
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(1, Mtg.ManaColor.G, 2)
	boss.card = "Lightning Bolt"
	boss.option = "P1"
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))   # Word of Command resolves, the Bolt is on the stack
	var tapped := 0
	for land in lands:
		if land.tapped:
			tapped += 1
	assert_eq(tapped, 1, "one Mountain for {R}, no more")
	assert_eq(g.players[1].mana_pool.total(), 2, "what was floating before is still theirs")
	assert_eq(g.stack.size(), 1)
	resolve_stack()
	assert_eq(g.players[1].life, 17)


func test_only_lands_pay_for_the_card() -> void:
	var bears := give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	var ring := put_battlefield(1, "Sol Ring")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Grizzly Bears"
	_command()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.HAND, "{1}{G} of one Forest: the Ring is no land")
	assert_false(ring.tapped)
	assert_true(_log_has("can't play Grizzly Bears"))


func test_mana_a_tap_makes_beyond_the_cost_is_not_kept() -> void:
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mana Flare")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	boss.option = "P1"
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(g.stack.size(), 1, "the Bolt is cast")
	assert_eq(g.players[1].mana_pool.total(), 0, "the Flare's extra {R} was made for this card only")


func test_a_creature_is_cast_although_it_is_not_their_turn() -> void:
	var bears := give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Forest")
	put_battlefield(1, "Forest")
	advance_to_step(Mtg.Step.MAIN1)
	assert_eq(g.active_player, 0)
	boss.card = "Grizzly Bears"
	_command()
	resolve_stack()
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(bears.controller_id, 1)


func test_an_x_spell_is_cast_for_the_x_the_controller_names() -> void:
	give_hand(1, "Fireball")
	for i in 4:
		put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Fireball"
	boss.option = "P1"
	_command()
	resolve_stack()
	# The default X is the largest the opponent can pay: {3}{R} of four lands.
	assert_eq(g.players[1].life, 17)
	for land in g.players[1].battlefield:
		assert_true(land.tapped)


# -------------------------------------------------------------------- lands --

func test_a_land_is_not_played_on_the_casters_turn() -> void:
	var forest := give_hand(1, "Forest")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Forest"
	_command()
	resolve_stack()
	assert_eq(forest.zone, Mtg.Zone.HAND, "a player can't play a land outside their turn (CR 305.3)")
	assert_true(_log_has("can't play Forest"))


func test_a_land_is_played_on_their_turn_with_a_land_drop_left() -> void:
	var forest := give_hand(1, "Forest")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	assert_ok(g.pass_priority(1))
	assert_eq(g.priority_player, 0)
	boss.card = "Forest"
	var held := g.players[1].hand.size()   # the test's Forest and the one drawn
	_command()
	resolve_stack()
	assert_eq(g.players[1].hand.size(), held - 1)
	assert_eq(g.players[1].battlefield.size(), 1, "a Forest was played")
	assert_true(forest.zone == Mtg.Zone.BATTLEFIELD or forest.zone == Mtg.Zone.HAND)
	assert_eq(g.players[1].lands_played_this_turn, 1)


func test_a_second_land_is_not_played() -> void:
	var first := give_hand(1, "Forest")
	var second := give_hand(1, "Forest")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	assert_ok(g.play_land(1, first))
	assert_ok(g.pass_priority(1))
	boss.card = "Forest"
	_command()
	resolve_stack()
	assert_eq(second.zone, Mtg.Zone.HAND)
	assert_eq(g.players[1].battlefield.size(), 1, "only the land they played themselves")


# ------------------------------------------------ the forced spell resolving --

func test_choices_of_the_forced_spell_are_the_controllers_and_control_ends() -> void:
	var tutor := give_hand(1, "Demonic Tutor")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Demonic Tutor"
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(tutor.zone, Mtg.Zone.STACK)
	assert_eq(g.find_stack_item(tutor).controller, 1, "it is still the opponent's spell")
	var before := boss.asked.size()
	resolve_stack()
	assert_eq(tutor.zone, Mtg.Zone.GRAVEYARD)
	assert_gt(boss.asked.size(), before, "the search is the controller's to make")
	assert_eq(int(boss.asked[-1][0]), 1, "asked in the opponent's name")
	assert_eq(victim.asked, [])
	assert_eq(g.players[1].hand.size(), 1, "the card found goes to the opponent's hand")
	# Control is over: the opponent's next search is their own.
	assert_eq(PlayerCommand.decision_seat(g, 1), 1)
	var second := give_hand(1, "Demonic Tutor")
	advance_to_next_turn()
	assert_eq(g.active_player, 1)
	add_mana(1, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(1, second))
	var boss_before := boss.asked.size()
	resolve_stack()
	assert_eq(boss.asked.size(), boss_before)
	assert_gt(victim.asked.size(), 0)


func test_a_countered_word_of_command_does_nothing() -> void:
	var bolt := give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	var counter := give_hand(1, "Counterspell")
	advance_to_step(Mtg.Step.MAIN1)
	var word := _command()
	assert_ok(g.pass_priority(0))
	add_mana(1, Mtg.ManaColor.U, 2)
	assert_ok(g.cast_spell(1, counter, [TargetRef.card(word)]))
	resolve_stack()
	assert_eq(word.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_eq(boss.asked, [])
	assert_eq(g.players[1].life, 20)


# ------------------------------------------------------------ the pre-flight --

func test_a_human_caster_is_asked_step_by_step_and_the_play_happens_once() -> void:
	var human := HumanAgent.new()
	g.set_agent(0, human)
	g.interactive_choices = true
	var bolt := give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	var mountain := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var first := g.awaiting_choice
	assert_not_null(first, "the resolution waits for the caster")
	if first == null:
		return
	assert_eq(first.kind, PlayerChoice.Kind.CARD)
	assert_eq(first.pid, 0)
	assert_eq(first.candidates.size(), 2, "the whole hand is on offer")
	assert_eq(bolt.zone, Mtg.Zone.HAND, "nothing has happened yet")
	assert_false(mountain.tapped)
	assert_eq(g.answer_choice(bolt.id), "")
	var second := g.awaiting_choice
	assert_not_null(second, "then the target")
	if second == null:
		return
	assert_eq(second.kind, PlayerChoice.Kind.OPTION)
	assert_eq(second.pid, 0, "the opponent's target is the caster's question")
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_false(mountain.tapped)
	var face := -1
	for i in second.options.size():
		if second.options[i].begins_with("P1"):
			face = i
	assert_gt(face, -1)
	assert_eq(g.answer_choice(face), "")
	assert_null(g.awaiting_choice)
	assert_eq(bolt.zone, Mtg.Zone.STACK)
	assert_true(mountain.tapped)
	assert_eq(g.spells_cast_this_turn[1].size(), 1, "cast once, not once per probe")
	resolve_stack()
	assert_eq(g.players[1].life, 17)
	assert_eq(g.unanswered_choices.size(), 0, "nothing was decided for the player")


func test_a_human_victim_is_never_asked() -> void:
	var human := HumanAgent.new()
	g.set_agent(1, human)
	g.interactive_choices = true
	give_hand(1, "Demonic Tutor")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Demonic Tutor"
	_command()
	var guard := 0
	while not g.stack.is_empty() and guard < 20:
		assert_null(g.awaiting_choice, "the controlled player's screen never asks")
		if g.awaiting_choice != null:
			return
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	assert_null(g.awaiting_choice)
	assert_eq(g.players[1].hand.size(), 1)
	assert_eq(g.unanswered_choices.size(), 0)


# -------------------------------------------------------------- determinism --

func _play_out(seed_value: int) -> Array:
	var game := MtgGame.new()
	var filler: Array = []
	for i in 30:
		filler.append("Mountain")
	game.setup(filler, filler, "P0", "P1", 20, 20, seed_value)
	game.start(0)
	g = game
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Demonic Tutor")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	_command()
	resolve_stack()
	return [game.log_lines.duplicate(), game.players[1].life, game.rng.state]


func test_the_same_seed_plays_the_same_command() -> void:
	var one := _play_out(77)
	var two := _play_out(77)
	assert_eq(one[0], two[0])
	assert_eq(one[1], two[1])
	assert_eq(one[2], two[2])


# ------------------------------------------------------- the search journal --

func test_a_search_node_unmakes_the_whole_command() -> void:
	var bolt := give_hand(1, "Lightning Bolt")
	var mountain := put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	add_mana(1, Mtg.ManaColor.G, 1)
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	boss.card = "Lightning Bolt"
	boss.option = "P1"
	var mark := g.make_mark()
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	assert_eq(bolt.zone, Mtg.Zone.STACK)
	assert_true(g.find_stack_item(bolt).cost_paid.has(PlayerCommand.KEY))
	assert_ok(g.pass_priority(g.priority_player))
	assert_ok(g.pass_priority(g.priority_player))
	assert_eq(g.players[1].life, 17)
	g.unmake_to(mark)
	g.end_search()
	assert_eq(g.players[1].life, 20)
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_eq(word.zone, Mtg.Zone.HAND)
	assert_false(mountain.tapped)
	assert_eq(g.players[1].mana_pool.total(), 1, "the floating mana is as it was")
	assert_eq(g.players[0].mana_pool.total(), 2)
	assert_eq(g.priority_player, 0)
	assert_true(g.stack.is_empty())
	assert_eq(g.flash_permissions.size(), 0)
	assert_eq(PlayerCommand.decision_seat(g, 1), 1)


func test_nothing_of_the_command_outlives_it() -> void:
	give_hand(1, "Lightning Bolt")
	put_battlefield(1, "Mountain")
	advance_to_step(Mtg.Step.MAIN1)
	boss.card = "Lightning Bolt"
	_command()
	resolve_stack()
	assert_eq(g.flash_permissions.size(), 0, "the timing leave was for that one cast")
	assert_false(g.interactive_choices)
	assert_eq(g.priority_player, 0, "priority is the active player's again")
	assert_null(g.awaiting_choice)


# ------------------------------------------------------------- the computer --

func test_the_computer_casts_it_and_turns_their_bolt_on_them() -> void:
	var bolt := give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Mountain")
	var theirs := put_battlefield(1, "Grizzly Bears")
	var ours := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_eq(ai.act(g), "cast Word of Command")
	resolve_stack()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD, "the spell it can aim, not the creature")
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].life, 20)
	assert_true(g.players[1].life == 17 or theirs.zone == Mtg.Zone.GRAVEYARD,
		"aimed at the opponent's own side")
	assert_eq(victim.asked, [])


func test_the_computer_does_not_cast_it_into_an_empty_hand() -> void:
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_eq(ai.act(g), "pass")


# ------------------------------------------------- a cost of the forced cast --

func test_an_additional_cost_of_the_forced_cast_is_the_casters_question() -> void:
	var human := HumanAgent.new()
	g.set_agent(0, human)
	g.interactive_choices = true
	var spell := give_hand(1, "Sacrifice")
	put_battlefield(1, "Swamp")
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	advance_to_step(Mtg.Step.MAIN1)
	_command()
	assert_ok(g.pass_priority(0))
	assert_ok(g.pass_priority(1))
	var first := g.awaiting_choice
	assert_not_null(first)
	if first == null:
		return
	assert_eq(g.answer_choice(spell.id), "")
	var cost := g.awaiting_choice
	assert_not_null(cost, "which creature the opponent sacrifices is the caster's to say")
	if cost == null:
		return
	assert_eq(cost.pid, 0)
	assert_eq(cost.kind, PlayerChoice.Kind.CARD)
	assert_false(cost.is_cost, "a question of the resolution: it cannot be backed out of")
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, "nothing is paid before the answer")
	assert_eq(g.answer_choice(angel.id), "")
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(spell.zone, Mtg.Zone.STACK)
