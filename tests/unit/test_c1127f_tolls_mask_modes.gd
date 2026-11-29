extends GameTest
## ROUND 6, 2026-11-28 — the computer and
##  1. its own Illusionary Mask (mask_reads.gd): a creature goes through
##     the Mask when its cast would be taxed or countered, or the other
##     side shows a counter; the cast is the default;
##  2. its own In the Eye of Chaos (own_goal.gd, "the typed toll"): cast
##     by the instants each side still has to cast;
##  3. a spell whose mode the OPPONENT chooses (mode_reads.gd): the
##     computer chooses from the board, and prices its own by the worse
##     mode;
##  4. a card a cast (Oppression): the card it costs is priced as the
##     discard picker prices it.

const OWN_GOAL := preload("res://engine/ai/own_goal.gd")
const MASK_READS := preload("res://engine/ai/mask_reads.gd")
const MODE_READS := preload("res://engine/ai/mode_reads.gd")

const U := Mtg.ManaColor.U
const B := Mtg.ManaColor.B
const R := Mtg.ManaColor.R
const G := Mtg.ManaColor.G
const C := Mtg.ManaColor.C


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _ai(profile: AiProfile = null, seat := 0) -> AiPlayer:
	var p := profile if profile != null else AiProfile.wizard()
	p.develops_late = false
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	return ai


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.forecasts_tactics = false
	return p


func _steady(p: AiProfile) -> AiProfile:
	p.mistake_chance = 0.0
	return p


func _rungs() -> Array:
	return [_steady(AiProfile.apprentice()), _steady(AiProfile.magician()),
		AiProfile.sorcerer(), AiProfile.wizard()]


func _drive(ai: AiPlayer, n := 8) -> void:
	for _i in n:
		var line := ai.act(g)
		if not g.stack.is_empty(): resolve_stack()
		if line == "" or line == "pass" or g.game_over: break


func _many(pid: int, card_name: String, n: int) -> void:
	for _i in n: put_battlefield(pid, card_name)


func _board(lands: String, n: int, profile: AiProfile = null) -> AiPlayer:
	var ai := _ai(profile)
	advance_to_step(Mtg.Step.MAIN1)
	_many(0, lands, n)
	return ai


func _untapped(pid: int) -> int:
	var count := 0
	for land in g.players[pid].battlefield:
		if land.is_land() and not land.tapped:
			count += 1
	return count


# ---------------------------------------------------------------- 1 the mask --

func test_the_mask_is_read_by_its_shape() -> void:
	var mask := CardRegistry.get_card("Illusionary Mask")
	assert_true(MASK_READS.is_mask(mask.activated_abilities[0]))
	for card_name in ["Rod of Ruin", "Jayemdae Tome", "Prodigal Sorcerer"]:
		for ability in CardRegistry.get_card(card_name).activated_abilities:
			assert_false(MASK_READS.is_mask(ability), card_name)
	assert_true(MASK_READS.plain(CardRegistry.get_card("Serra Angel")))
	assert_true(MASK_READS.plain(CardRegistry.get_card("Craw Wurm")))
	assert_false(MASK_READS.plain(CardRegistry.get_card("Triskelion")), "it enters with counters")
	assert_false(MASK_READS.plain(CardRegistry.get_card("Man-o'-War")), "its arrival does something")
	assert_false(MASK_READS.plain(CardRegistry.get_card("Lightning Bolt")))


func test_the_cast_is_the_default() -> void:
	var ai := _board("Plains", 5)
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_many(1, "Mountain", 4)
	assert_eq(ai._cast_gate(g, angel), "")
	assert_eq(MASK_READS.option(g, ai, mask, 0, "MAIN"), {}, "nothing to hide it from")
	_drive(ai)
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(angel.face_down, "cast, as ever")


func test_the_mask_hides_a_creature_from_open_blue_mana() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Plains", 5, profile)
		put_battlefield(0, "Illusionary Mask")
		var angel := give_hand(0, "Serra Angel")
		_many(1, "Island", 2)
		assert_true(MASK_READS.counter_shows(g, ai), profile.profile_name)
		assert_eq(ai._cast_gate(g, angel), MASK_READS.REASON, profile.profile_name)
		_drive(ai)
		assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, profile.profile_name)
		assert_true(angel.face_down, profile.profile_name)
		assert_eq(_untapped(0), 0, "five mana, as the cast would have cost")


func test_the_gate_off_never_touches_the_mask() -> void:
	var ai := _board("Plains", 5, _null())
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_many(1, "Island", 2)
	assert_eq(ai._cast_gate(g, angel), "")
	assert_false(ai._ability_available(g, mask, 0, true))
	_drive(ai)
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(angel.face_down)


func test_one_island_is_no_counter_until_one_was_shown() -> void:
	var ai := _board("Plains", 5)
	put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	put_battlefield(1, "Island")
	put_battlefield(1, "Mountain")
	assert_false(MASK_READS.counter_shows(g, ai))
	assert_eq(ai._cast_gate(g, angel), "")
	var spent := _make_instance(1, "Power Sink")
	spent.zone = Mtg.Zone.GRAVEYARD
	g.players[1].graveyard.append(spent)
	assert_true(MASK_READS.counter_shows(g, ai), "a counterspell in their graveyard, and the mana for it")
	assert_eq(ai._cast_gate(g, angel), MASK_READS.REASON)
	for land in g.players[1].battlefield:
		land.tapped = true
	assert_false(MASK_READS.counter_shows(g, ai), "tapped out")
	assert_eq(ai._cast_gate(g, angel), "")


func test_their_hand_is_not_read() -> void:
	var ai := _board("Plains", 5)
	put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_many(1, "Island", 2)
	var with_forests := ai._cast_gate(g, angel)
	give_hand(1, "Counterspell")
	give_hand(1, "Counterspell")
	assert_eq(ai._cast_gate(g, angel), with_forests)
	for land in g.players[1].battlefield:
		land.tapped = true
	assert_eq(ai._cast_gate(g, angel), "", "two Counterspells in a hand nobody has seen")


func test_the_mask_takes_a_creature_past_a_toll_on_the_cast() -> void:
	# Five Plains: the Angel and Nether Void's {3} cannot both be paid.
	for owner in 2:
		before_each()
		var ai := _board("Plains", 5)
		put_battlefield(0, "Illusionary Mask")
		put_battlefield(owner, "Nether Void")
		var angel := give_hand(0, "Serra Angel")
		assert_ne(ai._cast_gate(g, angel), "")
		_drive(ai)
		assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD, "owner %d" % owner)
		assert_true(angel.face_down)


func test_the_mask_takes_a_creature_past_the_bazaar() -> void:
	var ai := _board("Plains", 5)
	put_battlefield(0, "Illusionary Mask")
	put_battlefield(1, "Bazaar of Wonders")
	resolve_stack()
	put_battlefield(1, "Serra Angel")
	var angel := give_hand(0, "Serra Angel")
	assert_ne(ai._cast_gate(g, angel), "", "the table would counter the cast")
	_drive(ai)
	assert_eq(angel.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(angel.face_down)


func test_no_mask_for_a_creature_that_would_lose_its_arrival() -> void:
	var ai := _board("Plains", 6)
	var mask := put_battlefield(0, "Illusionary Mask")
	var trike := give_hand(0, "Triskelion")
	_many(1, "Island", 2)
	assert_eq(ai._cast_gate(g, trike), "")
	assert_eq(MASK_READS.option(g, ai, mask, 0, "MAIN"), {})
	_drive(ai)
	assert_eq(trike.zone, Mtg.Zone.BATTLEFIELD)
	assert_false(trike.face_down)
	assert_eq(int(trike.counters.get("+1/+1", 0)), 3)


func test_no_mask_the_mana_could_not_pay_the_colours_of() -> void:
	var ai := _board("Mountain", 5)
	var mask := put_battlefield(0, "Illusionary Mask")
	var angel := give_hand(0, "Serra Angel")
	_many(1, "Island", 2)
	assert_eq(MASK_READS.bill_x(g, ai, mask, 0, angel), 0)
	assert_eq(MASK_READS.option(g, ai, mask, 0, "MAIN"), {})
	assert_eq(ai._cast_gate(g, angel), "", "the Mask does not take it: the cast is not held for it")
	_drive(ai)
	assert_eq(angel.zone, Mtg.Zone.HAND)
	assert_eq(_untapped(0), 5, "no mana spent on a Mask that hides nothing")


func test_the_dearest_creature_is_the_one_hidden() -> void:
	var ai := _board("Forest", 6)
	put_battlefield(0, "Illusionary Mask")
	var bears := give_hand(0, "Grizzly Bears")
	var wurm := give_hand(0, "Craw Wurm")
	_many(1, "Island", 2)
	var line := ai.act(g)
	assert_string_contains(line, "Illusionary Mask")
	resolve_stack()
	assert_eq(wurm.zone, Mtg.Zone.BATTLEFIELD)
	assert_true(wurm.face_down)
	assert_eq(bears.zone, Mtg.Zone.HAND)
	# The question itself: the dearest that loses nothing.
	var offered: Array[CardInstance] = [bears, give_hand(0, "Craw Wurm"), give_hand(0, "Triskelion")]
	assert_eq(MASK_READS.pick(g, ai, offered, "Put a creature onto the battlefield face down"), offered[1])
	assert_null(MASK_READS.pick(g, ai, offered, "Search your library for a card"))


func test_the_mask_is_a_sorcery() -> void:
	var ai := _board("Plains", 5)
	put_battlefield(0, "Illusionary Mask")
	give_hand(0, "Serra Angel")
	_many(1, "Island", 2)
	advance_to_step(Mtg.Step.END)
	assert_eq(MASK_READS.usable(g, ai), [])


# ------------------------------------------------- 2 in the eye of chaos --

func _bury(pid: int, card_name: String, n: int) -> void:
	for _i in n:
		var card := _make_instance(pid, card_name)
		card.zone = Mtg.Zone.GRAVEYARD
		g.players[pid].graveyard.append(card)


func test_the_kind_a_cast_toll_names() -> void:
	assert_eq(OWN_GOAL.cast_kind_of_line(CardRegistry.get_card("In the Eye of Chaos").triggered_abilities[0].text),
		Mtg.CardType.INSTANT)
	assert_eq(OWN_GOAL.cast_kind_of_line(CardRegistry.get_card("Presence of the Master").triggered_abilities[0].text),
		Mtg.CardType.ENCHANTMENT)
	assert_eq(OWN_GOAL.cast_kind_of_line("Whenever a player casts a spell, that player discards a card."), -1)
	assert_eq(OWN_GOAL.cast_kind_of_line("Whenever a player casts a black spell, counter it unless that player pays {1}."), -1)


func test_no_eye_of_chaos_over_our_own_instants() -> void:
	for profile in _rungs():
		before_each()
		var ai := _board("Island", 3, profile)
		var eye := give_hand(0, "In the Eye of Chaos")
		for _i in 3: give_hand(0, "Lightning Bolt")
		_many(1, "Forest", 3)
		_bury(1, "Grizzly Bears", 3)
		assert_ne(ai._cast_gate(g, eye), "", profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, eye), "", "the gate off is the pilot as it was")


func test_the_eye_of_chaos_is_for_their_instants() -> void:
	var ai := _board("Island", 3)
	var eye := give_hand(0, "In the Eye of Chaos")
	for _i in 2: give_hand(0, "Grizzly Bears")
	_many(1, "Island", 3)
	for _i in 4: give_hand(1, "Forest")
	_bury(1, "Counterspell", 3)
	assert_eq(ai._cast_gate(g, eye), "")
	# What their hand holds is not read: the same hand of other cards.
	g.players[1].hand.clear()
	for _i in 4: give_hand(1, "Counterspell")
	assert_eq(ai._cast_gate(g, eye), "")
	_drive(ai, 1)
	assert_eq(eye.zone, Mtg.Zone.BATTLEFIELD)


func test_their_instants_are_counted_by_what_they_have_shown() -> void:
	var ai := _board("Island", 3)
	var eye := give_hand(0, "In the Eye of Chaos")
	give_hand(0, "Lightning Bolt")
	_many(1, "Island", 3)
	for _i in 4: give_hand(1, "Forest")
	_bury(1, "Grizzly Bears", 6)
	assert_ne(ai._cast_gate(g, eye), "", "six creatures shown and no instant: ours is the instant")
	g.players[1].graveyard.clear()
	_bury(1, "Counterspell", 6)
	assert_eq(ai._cast_gate(g, eye), "")


# ------------------------------------------------- 3 an opponent's mode --

func _cast_at_the_ai(card_name: String) -> int:
	var spell := give_hand(0, card_name)
	for color in [U, B, R, G]:
		add_mana(0, color, 2)
	add_mana(0, C, 4)
	assert_ok(g.cast_spell(0, spell, []))
	if g.stack.is_empty():
		return -1
	return int(g.stack[-1].cost_paid.get("_opponent_mode", -1))


func _chooser(profile: AiProfile = null) -> AiPlayer:
	var ai := _ai(profile, 1)
	advance_to_step(Mtg.Step.MAIN1)
	return ai


func test_misfortune_is_answered_from_the_board() -> void:
	for profile in _rungs():
		before_each()
		_chooser(profile)
		_many(0, "Craw Wurm", 3)
		assert_eq(_cast_at_the_ai("Misfortune"), 1,
			"%s: four damage rather than three bigger Wurms" % profile.profile_name)
		before_each()
		_chooser(profile)
		_many(1, "Llanowar Elves", 3)
		assert_eq(_cast_at_the_ai("Misfortune"), 0,
			"%s: four life for them rather than our three Elves" % profile.profile_name)


func test_misfortune_never_for_our_last_life() -> void:
	_chooser()
	_many(0, "Craw Wurm", 3)
	g.players[1].life = 4
	assert_eq(_cast_at_the_ai("Misfortune"), 0)


func test_the_gate_off_answers_with_the_cards_hint() -> void:
	_chooser(_null())
	_many(0, "Craw Wurm", 3)
	assert_eq(_cast_at_the_ai("Misfortune"), 0)


func test_library_of_lat_nam_by_the_cards_and_the_library() -> void:
	_chooser()
	assert_eq(_cast_at_the_ai("Library of Lat-Nam"), 1, "one searched card rather than three")
	before_each()
	_chooser()
	while g.players[0].library.size() > 3:
		g.players[0].library.pop_back()
	assert_eq(_cast_at_the_ai("Library of Lat-Nam"), 0, "three draws their library does not hold")
	before_each()
	_chooser()
	g.players[1].life = 2
	assert_eq(_cast_at_the_ai("Library of Lat-Nam"), 0, "in danger the card they would find is the worse one")


func test_fatal_lore_by_what_we_would_lose() -> void:
	_chooser()
	assert_eq(_cast_at_the_ai("Fatal Lore"), 1, "nothing to destroy: we draw three, they draw none")
	before_each()
	_chooser()
	put_battlefield(1, "Serra Angel")
	assert_eq(_cast_at_the_ai("Fatal Lore"), 0, "the Angel is worth more than three cards each way")
	before_each()
	_chooser()
	_many(1, "Serra Angel", 2)
	assert_eq(_cast_at_the_ai("Fatal Lore"), 0)


func test_reading_a_mode_leaves_the_game_as_it_was() -> void:
	var ai := _chooser()
	_many(0, "Craw Wurm", 2)
	_many(1, "Llanowar Elves", 2)
	for card_name in ["Misfortune", "Library of Lat-Nam", "Fatal Lore"]:
		var spell := give_hand(0, card_name)
		var state: int = g.rng.state
		var hands := [g.players[0].hand.size(), g.players[1].hand.size()]
		var libraries := [g.players[0].library.size(), g.players[1].library.size()]
		var top: CardInstance = g.players[0].library.back()
		var counted: Array = MODE_READS.outcomes(g, ai, spell, 0)
		assert_eq(counted.size(), 2, card_name)
		assert_eq(g.rng.state, state, card_name)
		assert_eq([g.players[0].hand.size(), g.players[1].hand.size()], hands, card_name)
		assert_eq([g.players[0].library.size(), g.players[1].library.size()], libraries, card_name)
		assert_eq(g.players[0].library.back(), top, card_name)
		assert_eq([g.players[0].life, g.players[1].life], [20, 20], card_name)
		assert_null(g.undo_log, card_name)
		assert_eq(g.agents[1], ai, card_name)
		assert_eq(g.delayed_triggers.size(), 0, card_name)
	assert_eq(MODE_READS.outcomes(g, ai, give_hand(0, "Lightning Bolt"), 0), [])


func test_no_fatal_lore_at_an_empty_board() -> void:
	# They would choose "destroy up to two of your creatures; you draw
	# three": nothing destroyed, three cards for them.
	for profile in _rungs():
		before_each()
		var ai := _board("Swamp", 4, profile)
		var lore := give_hand(0, "Fatal Lore")
		assert_eq(ai._cast_gate(g, lore), OWN_GOAL.MODE_REFUSAL, profile.profile_name)
		assert_eq(_ai(_null())._cast_gate(g, lore), "", "the gate off is the pilot as it was")


func test_fatal_lore_is_for_a_board_worth_destroying() -> void:
	var ai := _board("Swamp", 4)
	var lore := give_hand(0, "Fatal Lore")
	_many(1, "Serra Angel", 2)
	assert_eq(ai._cast_gate(g, lore), "")
	assert_gt(MODE_READS.worth(g, ai, lore), 0.0)
	_drive(ai, 1)
	assert_ne(lore.zone, Mtg.Zone.HAND)


func test_its_own_misfortune_is_worth_the_worse_mode() -> void:
	var ai := _board("Forest", 4)
	var misfortune := give_hand(0, "Misfortune")
	# Nothing of ours to grow, nothing of theirs to shrink: 4 life either way.
	assert_almost_eq(MODE_READS.worth(g, ai, misfortune), 4.0 * Evaluator.W_LIFE, 0.01)
	_many(0, "Craw Wurm", 2)
	_many(1, "Llanowar Elves", 2)
	var counted: Array = MODE_READS.outcomes(g, ai, misfortune, 0)
	assert_almost_eq(MODE_READS.worth(g, ai, misfortune), minf(counted[0], counted[1]), 0.01)
	assert_gt(float(counted[1]), 4.0, "their Elves die")
	assert_gt(float(counted[0]), 4.0, "our Wurms grow")
	assert_true(is_nan(MODE_READS.worth(g, ai, give_hand(0, "Lightning Bolt"))))


# ------------------------------------------------- 4 the card a cast costs --

func test_the_card_a_cast_costs_is_priced_as_the_discard_is() -> void:
	# One Forest: the Craw Wurm is five turns off, and it is the card the
	# discard picker would let go — not a reason to hold the Elves.
	for owner in 2:
		before_each()
		var ai := _board("Forest", 1)
		put_battlefield(owner, "Oppression")
		var elves := give_hand(0, "Llanowar Elves")
		var wurm := give_hand(0, "Craw Wurm")
		assert_eq(ai._cast_gate(g, elves), "", "owner %d" % owner)
		_drive(ai, 1)
		assert_eq(elves.zone, Mtg.Zone.BATTLEFIELD)
		assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD)


func test_a_card_castable_now_is_still_worth_itself() -> void:
	var ai := _board("Plains", 5)
	put_battlefield(1, "Oppression")
	var salve := give_hand(0, "Healing Salve")
	var angel := give_hand(0, "Serra Angel")
	assert_ne(ai._cast_gate(g, salve), "", "the Angel is castable: not the Salve's price")
	assert_eq(ai._cast_gate(g, angel), "")
