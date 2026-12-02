extends GameTest
## CAMPAIGN 2026-12-02, the computer's casting (engine/ai/own_goal.gd,
## engine/ai/ai_player.gd, engine/ai/effect_intent.gd):
##
##  * THE STOCK'S CEILING: under their Winter Orb, with every land of ours
##    already untapped and no land in hand, two Elvish Archers waited forty
##    turns "for a better card" (a Giant Spider) the stock could never
##    reach — the untap step gives back only what is tapped.
##  * THE DRAIN: Drain Life at seven life against a burn deck's small
##    creatures was held all game — the life it gives back was never
##    priced, and the face shot counted one copy of the X burn in hand.


const OWN_GOAL := preload("res://engine/ai/own_goal.gd")


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out:
		p.mistake_chance = 0.0
		p.develops_late = false
	return out


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.mistake_chance = 0.0
	p.develops_late = false
	p.forecasts_tactics = false
	return p


func _ai(p: AiProfile) -> AiPlayer:
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	return ai


func _many(pid: int, card_name: String, n: int, tapped := false) -> void:
	for _i in n:
		put_battlefield(pid, card_name).tapped = tapped


## The pilot's first main phase: what it casts (names, in order).
func _main(ai: AiPlayer) -> Array:
	var cast: Array = []
	for _i in 8:
		var line := ai.act(g)
		if line.begins_with("cast "): cast.append(line)
		if not g.stack.is_empty(): resolve_stack()
		if line == "" or line == "pass" or g.game_over: break
	return cast


# ------------------------------------------------------- the stock's ceiling --

func test_the_stock_gain() -> void:
	assert_eq(OWN_GOAL._stock_gain(1, 0, 0, 2), 0, "nothing tapped, no land: nothing comes")
	assert_eq(OWN_GOAL._stock_gain(1, 0, 1, 2), 1, "one tapped land back, once")
	assert_eq(OWN_GOAL._stock_gain(1, 0, 5, 2), 2)
	assert_eq(OWN_GOAL._stock_gain(1, 1, 0, 2), 2, "a land a turn from hand")
	assert_eq(OWN_GOAL._stock_gain(0, 1, 4, 2), 2, "a skipped untap step gives back nothing")


func _orb_board(p: AiProfile, tapped: int, land_in_hand: bool) -> Array:
	super.before_each()
	var ai := _ai(p)
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(1, "Winter Orb")
	_many(0, "Forest", 3)
	_many(0, "Forest", tapped, true)
	var archers := give_hand(0, "Elvish Archers")
	give_hand(0, "Giant Spider")
	if land_in_hand:
		give_hand(0, "Forest")
	g.recalculate()
	return [ai, archers]


func test_no_saving_for_a_card_the_stock_never_reaches() -> void:
	for p in _rungs():
		var made := _orb_board(p, 0, false)
		var ai: AiPlayer = made[0]
		var archers: CardInstance = made[1]
		assert_eq(OWN_GOAL.stock_refusal(g, ai, archers), "", p.profile_name)
		_main(ai)
		assert_eq(archers.zone, Mtg.Zone.BATTLEFIELD, p.profile_name)


func test_a_tapped_land_or_a_land_in_hand_still_saves_for_the_spider() -> void:
	for row in [[1, false], [0, true]]:
		var made := _orb_board(_rungs()[3], int(row[0]), bool(row[1]))
		assert_ne(OWN_GOAL.stock_refusal(g, made[0], made[1]), "", str(row))


# ---------------------------------------------------------------- the drain --

func _drain_board(p: AiProfile, drains: int, life: int, their_life: int) -> AiPlayer:
	super.before_each()
	var ai := _ai(p)
	advance_to_step(Mtg.Step.MAIN1)
	_many(0, "Swamp", 7)
	for _i in drains: give_hand(0, "Drain Life")
	put_battlefield(1, "Llanowar Elves")
	g.players[0].life = life
	g.players[1].life = their_life
	g.recalculate()
	return ai


func test_the_drain_reading() -> void:
	var intent := EffectIntent.read(CardRegistry.get_card("Drain Life").spell_effects, "Drain Life")
	assert_true(intent.drains)
	assert_true(intent.damage_uses_x)
	var bolt := EffectIntent.read(CardRegistry.get_card("Disintegrate").spell_effects, "Disintegrate")
	assert_false(bolt.drains)


func test_drain_life_is_cast_at_low_life() -> void:
	for p in _rungs():
		var ai := _drain_board(p, 2, 7, 15)
		var cast := _main(ai)
		assert_eq(cast.size(), 1, p.profile_name)
		assert_eq(g.players[1].life, 10, p.profile_name)
		assert_eq(g.players[0].life, 12, p.profile_name)


func test_drain_life_is_held_at_full_life_as_before() -> void:
	for p in _rungs():
		var ai := _drain_board(p, 2, 20, 15)
		assert_eq(_main(ai), [], p.profile_name)


func test_three_x_burns_reach_their_life_between_them() -> void:
	var ai := _drain_board(_rungs()[3], 3, 20, 15)
	assert_eq(_main(ai).size(), 1)
	assert_eq(g.players[1].life, 10)


func test_null_arm_holds_the_drain_as_before() -> void:
	var ai := _drain_board(_null(), 2, 7, 15)
	assert_eq(_main(ai), [])
