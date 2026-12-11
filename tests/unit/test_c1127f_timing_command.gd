extends GameTest
## ROUND 6, THE PILOT IN COMMAND (engine/ai/command_reads.gd, and
## engine/ai/spell_timing.gd `_command_refusal`, `_command_in_main`,
## `_respond_command`): Word of Command cast BY the computer. The printed
## card hands the commanded seat's questions to the caster; until this round
## the pilot answered them by the hints, which are written for the seat
## asked — their Giant Growth went on their own creature.
##  1. THE CARD: the one whose forced play hurts its owner most.
##  2. THE PLAY: its targets, its X against its owner.
##  3. THE WORTH of the cast: what the table knows (hand size, revealed
##     cards, their open mana) — and fair: a hidden hand changes nothing.
##  4. THE MOMENT: with mana of theirs to pay; held for their upkeep while
##     some of their lands are tapped.
## Seat 0 is the pilot throughout; beside each the gate's null arm
## ([member AiProfile.forecasts_tactics] off) where the old play is pinned.

const TIMING := preload("res://engine/ai/spell_timing.gd")
const READS := preload("res://engine/ai/command_reads.gd")


## Seat 1 must never be asked while it is commanded.
class Silent extends DecisionAgent:
	var asked: Array = []

	func answer_card(game: MtgGame, pid: int, candidates: Array[CardInstance],
			prompt: String) -> CardInstance:
		asked.append(prompt)
		return super(game, pid, candidates, prompt)

	func answer_option(game: MtgGame, pid: int, prompt: String,
			options: Array[String], hint: int) -> int:
		asked.append(prompt)
		return super(game, pid, prompt, options, hint)


var silent: Silent


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()
	silent = Silent.new()
	g.set_agent(1, silent)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _ai(profile: AiProfile = null) -> AiPlayer:
	var p := profile if profile != null else AiProfile.wizard()
	p.develops_late = false
	p.mistake_chance = 0.0
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.forecasts_tactics = false
	return p


## The pilot's Word of Command, cast at seat 1 and resolved.
func _command() -> CardInstance:
	advance_to_step(Mtg.Step.MAIN1)
	var word := give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(0, word, [TargetRef.player(1)]))
	resolve_stack()
	return word


func _their_lands(card_name: String, count: int) -> Array:
	var out: Array = []
	for i in count:
		out.append(put_battlefield(1, card_name))
	return out


# ------------------------------------------------------------- 1 the card --

func test_their_pump_goes_on_our_creature() -> void:
	_ai()
	var growth := give_hand(1, "Giant Growth")
	_their_lands("Forest", 1)
	var theirs := put_battlefield(1, "Grizzly Bears")
	var ours := put_battlefield(0, "Grizzly Bears")
	_command()
	assert_eq(growth.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(ours.cur_power, 5, "their Giant Growth, on our Bears")
	assert_eq(theirs.cur_power, 2)
	assert_eq(silent.asked, [])


func test_the_null_arm_aims_their_pump_at_their_side() -> void:
	_ai(_null())
	give_hand(1, "Giant Growth")
	_their_lands("Forest", 1)
	var theirs := put_battlefield(1, "Grizzly Bears")
	var ours := put_battlefield(0, "Grizzly Bears")
	_command()
	assert_eq(theirs.cur_power, 5, "the hints, as before")
	assert_eq(ours.cur_power, 2)


func test_their_removal_kills_their_best_creature() -> void:
	_ai()
	var terror := give_hand(1, "Terror")
	give_hand(1, "Grizzly Bears")
	_their_lands("Swamp", 2)
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	var ours := put_battlefield(0, "Craw Wurm")
	_command()
	assert_eq(terror.zone, Mtg.Zone.GRAVEYARD, "the removal, not the creature")
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "at their best creature")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD)


func test_the_card_that_hurts_most_is_chosen() -> void:
	# A Giant Growth on our Bears is a card of theirs; their Bolt at their
	# own Angel-killer is a card and a creature.
	_ai()
	var growth := give_hand(1, "Giant Growth")
	var bolt := give_hand(1, "Lightning Bolt")
	give_hand(1, "Forest")
	_their_lands("Forest", 1)
	_their_lands("Mountain", 1)
	var theirs := put_battlefield(1, "Hill Giant")
	var ours := put_battlefield(0, "Grizzly Bears")
	_command()
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(growth.zone, Mtg.Zone.HAND)
	assert_eq(theirs.zone, Mtg.Zone.GRAVEYARD, "their Bolt, at their own Giant")
	assert_eq(ours.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].life, 20)


func test_a_card_that_cannot_be_played_is_the_last_choice() -> void:
	# The Counterspell has no target and the Bolt no Mountain: the Bears,
	# which at least taps two of their lands in our turn.
	_ai()
	var counter := give_hand(1, "Counterspell")
	var bolt := give_hand(1, "Lightning Bolt")
	var bears := give_hand(1, "Grizzly Bears")
	_their_lands("Island", 2)
	_their_lands("Forest", 2)
	_command()
	assert_eq(counter.zone, Mtg.Zone.HAND)
	assert_eq(bolt.zone, Mtg.Zone.HAND)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)
	var tapped := 0
	for land in g.players[1].battlefield:
		if land.is_land() and land.tapped: tapped += 1
	assert_eq(tapped, 2)


func test_their_kind_aura_goes_on_our_creature() -> void:
	_ai()
	var aura := give_hand(1, "Holy Strength")
	_their_lands("Plains", 1)
	var theirs := put_battlefield(1, "Grizzly Bears")
	var ours := put_battlefield(0, "Grizzly Bears")
	_command()
	assert_eq(aura.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(aura.attached_to, ours.id, "their Holy Strength, on our Bears")
	assert_eq(theirs.cur_power, 2)


func test_their_curse_goes_on_their_own_creature() -> void:
	_ai()
	var aura := give_hand(1, "Weakness")
	_their_lands("Swamp", 1)
	var theirs := put_battlefield(1, "Hill Giant")
	var ours := put_battlefield(0, "Hill Giant")
	_command()
	assert_eq(aura.attached_to, theirs.id, "their Weakness, on their own Giant")
	assert_eq(ours.cur_power, 3)


# ------------------------------------------------------------- 2 the play --

func test_their_x_burn_is_cast_for_all_their_lands_at_their_own_face() -> void:
	_ai()
	var fireball := give_hand(1, "Fireball")
	var lands := _their_lands("Mountain", 5)
	_command()
	assert_eq(fireball.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(g.players[1].life, 16, "X is 4, at their own face")
	assert_eq(g.players[0].life, 20)
	for land in lands:
		assert_true(land.tapped)


func test_their_burn_finishes_them() -> void:
	_ai()
	give_hand(1, "Lightning Bolt")
	_their_lands("Mountain", 1)
	var angel := put_battlefield(1, "Serra Angel")
	g.players[1].life = 3
	_command()
	assert_true(g.game_over)
	assert_eq(g.winner, 0, "the face, not the Angel")
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)


func test_what_the_forced_spell_eats_is_their_dearest() -> void:
	# "As an additional cost to cast this spell, sacrifice a creature."
	_ai()
	var spell := give_hand(1, "Sacrifice")
	_their_lands("Swamp", 1)
	var bears := put_battlefield(1, "Grizzly Bears")
	var angel := put_battlefield(1, "Serra Angel")
	_command()
	assert_eq(spell.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "the Angel pays")
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD)


func test_their_discard_spell_takes_their_own_dearest_cards() -> void:
	# "Target player discards two cards": at themselves, and the two the
	# pilot would least like to face.
	_ai()
	var rot := give_hand(1, "Mind Rot")
	var angel := give_hand(1, "Serra Angel")
	var wurm := give_hand(1, "Craw Wurm")
	var forest := give_hand(1, "Forest")
	var plains := give_hand(1, "Plains")
	_their_lands("Swamp", 3)
	var mine := give_hand(0, "Serra Angel")
	_command()
	assert_eq(rot.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "their Angel is discarded")
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD, "and their Wurm")
	assert_eq(forest.zone, Mtg.Zone.HAND)
	assert_eq(plains.zone, Mtg.Zone.HAND)
	assert_eq(mine.zone, Mtg.Zone.HAND, "not at the pilot")
	assert_eq(silent.asked, [])


func test_the_plan_reads_nothing_of_the_real_game() -> void:
	# The look forecasts under the journal: nothing but the play remains.
	_ai()
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Giant Growth")
	_their_lands("Mountain", 1)
	_their_lands("Forest", 1)
	put_battlefield(1, "Grizzly Bears")
	put_battlefield(0, "Grizzly Bears")
	var state := g.rng.state
	_command()
	assert_eq(g.rng.state, state, "no forecast moved the random stream")
	assert_null(g.undo_log)
	assert_eq(g.flash_permissions.size(), 0)
	assert_eq(g.players[1].mana_pool.total(), 0, "no lent mana is left")
	assert_eq(PlayerCommand.decision_seat(g, 1), 1)


# ------------------------------------------------- 3 the worth, 4 the moment --

func _acts(ai: AiPlayer) -> String:
	advance_to_step(Mtg.Step.MAIN1)
	give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	return ai.act(g)


func test_it_is_not_cast_while_they_have_no_mana() -> void:
	var ai := _ai()
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	var mountain := put_battlefield(1, "Mountain")
	mountain.tapped = true
	assert_eq(_acts(ai), "pass", "nothing of theirs could be played")
	# The null arm: a card out of a hand, as before.
	before_each()
	ai = _ai(_null())
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	mountain = put_battlefield(1, "Mountain")
	mountain.tapped = true
	assert_eq(_acts(ai), "cast Word of Command")


func test_it_is_cast_with_their_lands_open() -> void:
	for profile in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(),
			AiProfile.wizard()]:
		before_each()
		var ai := _ai(profile)
		give_hand(1, "Lightning Bolt")
		give_hand(1, "Grizzly Bears")
		put_battlefield(1, "Mountain")
		put_battlefield(1, "Mountain")
		assert_eq(_acts(ai), "cast Word of Command", profile.profile_name)


func test_a_hidden_hand_changes_nothing() -> void:
	# Fair play: the same public table, another hidden hand — the same cast,
	# at the same worth.
	var seen: Array = []
	for hidden in [["Lightning Bolt", "Terror"], ["Forest", "Counterspell"]]:
		before_each()
		var ai := _ai()
		for card_name in hidden:
			give_hand(1, card_name)
		put_battlefield(1, "Mountain")
		put_battlefield(1, "Swamp")
		put_battlefield(1, "Serra Angel")
		advance_to_step(Mtg.Step.MAIN1)
		seen.append(READS.worth(g, ai))
		give_hand(0, "Word of Command")
		add_mana(0, Mtg.ManaColor.B, 2)
		assert_eq(ai.act(g), "cast Word of Command")
	assert_eq(seen[0], seen[1])
	assert_eq(int(seen[0]["known"]), 0)
	assert_eq(int(seen[0]["unseen"]), 2)


func test_a_revealed_hand_is_read_for_what_it_is() -> void:
	# All of it on the table and nothing in it that could hurt them: kept.
	# (The Wizard's turn search is off here: this file sets the DERIVED
	# `hand_revealed` by hand, and the search's unmake rebuilds the derived
	# layer, which no static here holds up — AI campaign 2026-12-11.)
	var ai := _ai()
	ai.profile.turn_search_nodes = 0
	give_hand(1, "Counterspell")
	give_hand(1, "Giant Growth")   # no Forest
	put_battlefield(1, "Island")
	put_battlefield(1, "Island")
	g.players[1].hand_revealed = true
	assert_eq(_acts(ai), "pass")
	# Their Terror and their Angel, revealed: worth the creature.
	before_each()
	ai = _ai()
	ai.profile.turn_search_nodes = 0
	give_hand(1, "Terror")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Swamp")
	put_battlefield(1, "Serra Angel")
	g.players[1].hand_revealed = true
	advance_to_step(Mtg.Step.MAIN1)
	var worth := READS.worth(g, ai)
	assert_eq(int(worth["known"]), 1)
	assert_gt(float(worth["best"]), TIMING.CARD_BAR, "the Angel and the card")
	give_hand(0, "Word of Command")
	add_mana(0, Mtg.ManaColor.B, 2)
	assert_eq(ai.act(g), "cast Word of Command")


func test_it_waits_for_their_upkeep_while_their_lands_are_tapped() -> void:
	var ai := _ai()
	for i in 2: put_battlefield(0, "Swamp")
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	var open := put_battlefield(1, "Mountain")
	var spent := put_battlefield(1, "Mountain")
	spent.tapped = true
	advance_to_step(Mtg.Step.MAIN1)
	var word := give_hand(0, "Word of Command")
	assert_eq(ai.act(g), "pass", "one of their two lands is tapped: their upkeep is better")
	assert_eq(word.zone, Mtg.Zone.HAND)
	advance_to_step(Mtg.Step.UPKEEP)
	assert_eq(g.active_player, 1)
	assert_false(open.tapped or spent.tapped)
	var line := ""
	var guard := 0
	while g.current_step() == Mtg.Step.UPKEEP and g.stack.is_empty() and guard < 6:
		guard += 1
		if g.priority_player == 0:
			line = ai.act(g)
		else:
			g.pass_priority(1)
	assert_eq(line, "responded with Word of Command")
	# A pilot that holds no instant casts it in its own main phase.
	before_each()
	ai = _ai(AiProfile.apprentice())
	give_hand(1, "Lightning Bolt")
	give_hand(1, "Grizzly Bears")
	put_battlefield(1, "Mountain")
	spent = put_battlefield(1, "Mountain")
	spent.tapped = true
	assert_eq(_acts(ai), "cast Word of Command")
