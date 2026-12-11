extends GameTest
## THE ANSWER THEY HAVE SHOWN, BEHIND THE MANA THEY HAVE OPEN (AI campaign
## 2026-12-11, fread R1; [member AiProfile.reads_shown_answers],
## [member AiProfile.holds_for_shown_answers]; engine/ai/shown_answers.gd).
##
## Public information only (the lead's ruling): what the opponent has CAST
## in this duel (and, in a match, in its earlier duels) and what their open
## mana pays. Their hand is never read — pinned below by substituting it.
## Nothing shown means no hedge, and neither hedge is a veto.


func _ai(reads := true, holds := false, seat := 0) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.reads_shown_answers = reads
	profile.holds_for_shown_answers = holds
	var ai := AiPlayer.new(seat, profile)
	g.set_agent(seat, ai)
	return ai


func _lands(seat: int, land_name: String, count: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for _i in count:
		out.append(put_battlefield(seat, land_name))
	return out


## Seat 1 casts [param card_name] at seat 0's face (or at [param target])
## in seat 0's main phase, and it resolves: the opponent has SHOWN it.
func _they_cast(card_name: String, target: TargetRef = null) -> void:
	var card := give_hand(1, card_name)
	var cost := card.data.cost
	for color in cost.colored:
		add_mana(1, int(color), int(cost.colored[color]))
	if cost.generic > 0:
		add_mana(1, Mtg.ManaColor.C, cost.generic)
	assert_ok(g.pass_priority(0))
	assert_ok(g.cast_spell(1, card, [target if target != null else TargetRef.player(0)]))
	resolve_stack()


func before_each() -> void:
	super()
	advance_to_step(Mtg.Step.MAIN1)


# ---------------------------------------------------------- what is an answer --

func test_the_answers_are_instant_speed_creature_answers() -> void:
	for card_name in ["Lightning Bolt", "Terror", "Swords to Plowshares", "Psionic Blast"]:
		assert_true(SHOWN.is_answer(CardRegistry.get_card(card_name)), card_name)
	for card_name in ["Giant Growth", "Fireball", "Counterspell", "Stone Rain",
			"Grizzly Bears", "Earthquake"]:
		assert_false(SHOWN.is_answer(CardRegistry.get_card(card_name)), card_name)


# ------------------------------------------------------------ the memory --

func test_a_bolt_they_cast_is_remembered() -> void:
	var ai := _ai()
	assert_true(ai.shown_answers.is_empty(), "nothing shown yet")
	_they_cast("Lightning Bolt")
	assert_true(ai.shown_answers.has("Lightning Bolt"))


func test_our_own_bolt_is_not_their_answer() -> void:
	var ai := _ai()
	var bolt := give_hand(0, "Lightning Bolt")
	add_mana(0, Mtg.ManaColor.R)
	assert_ok(g.cast_spell(0, bolt, [TargetRef.player(1)]))
	resolve_stack()
	assert_false(ai.shown_answers.has("Lightning Bolt"))


func test_a_spell_that_answers_nothing_is_not_remembered() -> void:
	var ai := _ai()
	_they_cast("Giant Growth", TargetRef.card(put_battlefield(1, "Grizzly Bears")))
	assert_true(ai.shown_answers.is_empty())


func test_a_new_game_forgets() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	assert_false(ai.shown_answers.is_empty())
	var fresh := MtgGame.new()
	var filler: Array = []
	for i in 30:
		filler.append("Forest")
	fresh.setup(filler, filler, "P0", "P1", 20, 20, 7)
	fresh.set_agent(0, ai)
	assert_true(ai.shown_answers.is_empty(), "the next game starts with nothing shown")


func test_a_match_remembers_the_earlier_duels() -> void:
	var ai := _ai()
	var memory := AiMatchMemory.new(0)
	memory.seen["Lightning Bolt"] = 2
	memory.duels = 1
	ai.match_memory = memory
	_lands(1, "Mountain", 1)
	assert_true(SHOWN.fragile(g, ai, give_hand(0, "Savannah Lions")),
		"game two remembers game one's Bolts")


# ------------------------------------------------------------ fragile --

func test_a_shown_bolt_behind_an_open_mountain_takes_a_lions() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	assert_true(SHOWN.fragile(g, ai, give_hand(0, "Savannah Lions")))
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "Serra Angel")), "a 4/4 survives a Bolt")


func test_nothing_shown_no_hedge() -> void:
	var ai := _ai()
	_lands(1, "Mountain", 3)
	give_hand(1, "Lightning Bolt")   # in their hand, and never read
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "Savannah Lions")))


func test_no_open_red_no_hedge() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	for land in _lands(1, "Mountain", 2):
		land.tapped = true
	_lands(1, "Forest", 2)
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "Savannah Lions")), "Forests pay no Bolt")


func test_the_removals_filter_is_read() -> void:
	var ai := _ai()
	var bears := put_battlefield(0, "Grizzly Bears")
	_they_cast("Terror", TargetRef.card(bears))
	_lands(1, "Swamp", 2)
	assert_true(SHOWN.fragile(g, ai, give_hand(0, "Serra Angel")), "Terror takes an Angel")
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "Hypnotic Specter")), "but not a black body")
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "Clockwork Beast")), "nor an artifact")


func test_protection_from_the_answers_color() -> void:
	var ai := _ai()
	var bears := put_battlefield(0, "Grizzly Bears")
	_they_cast("Terror", TargetRef.card(bears))
	_lands(1, "Swamp", 2)
	assert_false(SHOWN.fragile(g, ai, give_hand(0, "White Knight")), "protection from black")


func test_their_hand_is_never_read() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	var lions := give_hand(0, "Savannah Lions")
	var with_bolt := SHOWN.exposure(g, ai, lions, 3.0)
	give_hand(1, "Lightning Bolt")
	assert_eq(SHOWN.exposure(g, ai, lions, 3.0), with_bolt)
	for card in g.players[1].hand.duplicate():
		g.players[1].hand.erase(card)
	give_hand(1, "Forest")
	assert_eq(SHOWN.exposure(g, ai, lions, 3.0), with_bolt, "a hand of lands reads the same")
	assert_gt(with_bolt, 0.0)


# ------------------------------------------------------------ the hedges --

func test_the_exposure_is_half_the_trade_and_never_more_than_half_the_cast() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	var phantom := give_hand(0, "Phantom Monster")
	var lost: float = ai._card_value(phantom.data) - Evaluator.card_value(CardRegistry.get_card("Lightning Bolt"))
	var value := 100.0
	assert_almost_eq(SHOWN.exposure(g, ai, phantom, value), lost * 0.5, 0.001)
	assert_almost_eq(SHOWN.exposure(g, ai, phantom, 1.0), 0.5, 0.001, "capped at half the cast")
	var off := _ai(false)
	assert_eq(SHOWN.exposure(g, off, phantom, value), 0.0, "off: nothing")


func test_the_survivor_is_cast_first() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	_lands(0, "Forest", 4)
	give_hand(0, "War Mammoth")
	give_hand(0, "Giant Spider")
	assert_string_contains(ai._try_cast_best(g), "Giant Spider", "the 2/4 outlives the Bolt")


func test_off_the_mammoth_goes_first() -> void:
	var ai := _ai(false)
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	_lands(0, "Forest", 4)
	give_hand(0, "War Mammoth")
	give_hand(0, "Giant Spider")
	assert_string_contains(ai._try_cast_best(g), "War Mammoth", "the null ranks by worth alone")


func test_with_their_red_tapped_the_mammoth_goes_first() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)[0].tapped = true
	_lands(0, "Forest", 4)
	give_hand(0, "War Mammoth")
	give_hand(0, "Giant Spider")
	assert_string_contains(ai._try_cast_best(g), "War Mammoth", "no open red, no hedge")


func test_a_fragile_creature_alone_is_still_cast() -> void:
	var ai := _ai()
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	_lands(0, "Plains", 1)
	give_hand(0, "Savannah Lions")
	assert_string_contains(ai._try_cast_best(g), "Savannah Lions", "a hedge is never a veto")


func test_the_hold_waits_one_turn_and_no_more() -> void:
	var ai := _ai(true, true)
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	_lands(0, "Plains", 1)
	var lions := give_hand(0, "Savannah Lions")
	assert_eq(ai._try_cast_best(g), "", "held: it cannot attack this turn and no block is needed")
	assert_eq(lions.zone, Mtg.Zone.HAND)
	advance_to_next_turn()   # theirs
	advance_to_next_turn()   # ours again
	assert_eq(g.active_player, 0)
	assert_string_contains(ai._try_cast_best(g), "Savannah Lions", "held once, cast now")


func test_the_hold_never_waits_when_nothing_is_shown() -> void:
	var ai := _ai(true, true)
	_lands(1, "Mountain", 1)
	_lands(0, "Plains", 1)
	give_hand(0, "Savannah Lions")
	assert_string_contains(ai._try_cast_best(g), "Savannah Lions")


func test_the_hold_never_waits_in_danger() -> void:
	var ai := _ai(true, true)
	_they_cast("Lightning Bolt")
	_lands(1, "Mountain", 1)
	_lands(0, "Plains", 1)
	g.players[0].life = 4
	put_battlefield(1, "Hill Giant")
	give_hand(0, "Savannah Lions")
	assert_string_contains(ai._try_cast_best(g), "Savannah Lions", "the block is needed")


func test_the_lab_can_name_both() -> void:
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("reads_shown_answers=on,holds_for_shown_answers=on"), "")
	assert_true(profile.reads_shown_answers)
	assert_true(profile.holds_for_shown_answers)
	assert_false(AiProfile.new().reads_shown_answers, "a bare profile is the null")
	assert_false(AiProfile.new().holds_for_shown_answers)


const SHOWN := preload("res://engine/ai/shown_answers.gd")
