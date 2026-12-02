extends GameTest
## ROUND 7, 2026-11-29 — the computer and an X PERMANENT under a land cap
## (own_goal.gd, "the other locks and taxes": the stock). Under a cap on
## the untap step (Winter Orb, Static Orb) or with the untap step gone
## (Stasis) the lands are a stock, not an income: a permanent with {X} in
## its cost (Rock Hydra, Shifting Wall, Krakilin, Iceberg ...) is sized by
## it — X is cut to what leaves a better card in hand its turn, the card
## waits when no X of one does, and under our own Stasis the X leaves the
## rent. With nothing better in hand, no cap, or the gate off, the whole
## stock goes into the X as before.

const OWN_GOAL := preload("res://engine/ai/own_goal.gd")


func before_each() -> void:
	# One rebuild of the registry for the file (a no-op once the packs are
	# on); switched off again in after_all.
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _ai(profile: AiProfile = null) -> AiPlayer:
	var p := profile if profile != null else AiProfile.wizard()
	p.develops_late = false
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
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


func _open_lands() -> int:
	var open := 0
	for inst in g.players[0].battlefield:
		if inst.is_land() and not inst.tapped: open += 1
	return open


func _heads(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0))


# ------------------------------------------------- 1 under a land cap --

## Winter Orb across the table, four Mountains, a Rock Hydra ({X}{R}{R})
## and — with [param better] — a Shivan Dragon two untaps away.
func _hydra(orb: bool, better: bool, profile: AiProfile = null) -> Array:
	var ai := _ai(profile)
	advance_to_step(Mtg.Step.MAIN1)
	if orb:
		put_battlefield(1, "Winter Orb")
	_many(0, "Mountain", 4)
	for _i in 2: put_battlefield(0, "Mountain").tapped = true   # the two untaps
	if better:
		give_hand(0, "Shivan Dragon")
	var hydra := give_hand(0, "Rock Hydra")
	g.recalculate()
	return [ai, hydra]


func test_the_x_permanent_waits_for_the_better_card() -> void:
	for profile in _rungs():
		before_each()
		var made := _hydra(true, true, profile)
		_drive(made[0])
		assert_eq((made[1] as CardInstance).zone, Mtg.Zone.HAND, profile.profile_name)
		assert_eq(_open_lands(), 4, "%s: two untaps from the Dragon" % profile.profile_name)


func test_the_x_permanent_without_a_lock_is_as_it_was() -> void:
	var made := _hydra(false, true)
	_drive(made[0])
	var hydra: CardInstance = made[1]
	assert_eq(hydra.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_heads(hydra), 2, "the whole mana into the X")


func test_the_x_permanent_with_nothing_to_save_for() -> void:
	var made := _hydra(true, false)
	_drive(made[0])
	var hydra: CardInstance = made[1]
	assert_eq(hydra.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_heads(hydra), 2, "nothing waits for the stock")


func test_null_arm_pours_the_x_permanent_under_the_orb() -> void:
	var made := _hydra(true, true, _null())
	_drive(made[0])
	var hydra: CardInstance = made[1]
	assert_eq(hydra.zone, Mtg.Zone.BATTLEFIELD, "the gate off is the pilot as it was")
	assert_eq(_heads(hydra), 2)


## Static Orb across the table (two untaps a turn), four Forests, a
## Shifting Wall ({X}) and a Craw Giant (7) two untaps away.
func _wall(profile: AiProfile = null, orb := true) -> Array:
	var ai := _ai(profile)
	advance_to_step(Mtg.Step.MAIN1)
	if orb:
		put_battlefield(1, "Static Orb")
	_many(0, "Forest", 4)
	for _i in 3: put_battlefield(0, "Forest").tapped = true   # the untaps the Giant waits on
	give_hand(0, "Craw Giant")
	var wall := give_hand(0, "Shifting Wall")
	g.recalculate()
	return [ai, wall]


func test_the_x_is_cut_to_what_the_stock_spares() -> void:
	var made := _wall()
	_drive(made[0])
	var wall: CardInstance = made[1]
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD, "a wall the stock can spare")
	assert_eq(_heads(wall), 1, "one land, and the Giant keeps its turn")
	assert_eq(_open_lands(), 3)


func test_the_wall_without_a_lock_is_whole() -> void:
	var made := _wall(null, false)
	_drive(made[0])
	var wall: CardInstance = made[1]
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_heads(wall), 4, "no cap: the whole mana into the X")


func test_the_body_is_cast_whole_against_the_bigger_attack() -> void:
	var made := _hydra(true, true)
	_many(1, "Craw Wurm", 1)
	_drive(made[0])
	var hydra: CardInstance = made[1]
	assert_eq(hydra.zone, Mtg.Zone.BATTLEFIELD, "the body is wanted now")
	assert_eq(_heads(hydra), 2)


func test_the_reading_leaves_other_casts_alone() -> void:
	var made := _hydra(true, true)
	var ai: AiPlayer = made[0]
	var sized := {"mode": 0, "x": 2, "targets": [], "value": 3.0}
	var dragon: CardInstance = g.players[0].hand[0]
	assert_false(OWN_GOAL.x_permanent_refused(g, ai, dragon, sized), "no X, no reading")
	assert_eq(int(sized["x"]), 2)
	var fireball := give_hand(0, "Fireball")
	assert_false(OWN_GOAL.x_permanent_refused(g, ai, fireball, sized),
		"an X spell is the timing's (x_refusal)")
	assert_eq(int(sized["x"]), 2)
	assert_true(OWN_GOAL.x_permanent_refused(g, ai, made[1], sized), "the Hydra waits")


# --------------------------------------------- 2 with the untap step gone --

## Stasis on the table ([param ours]: the pilot's own), [param lands] of
## [param land] and [param drops] more in hand, the X permanent [param x_card]
## and — with [param better] — [param better].
func _stasis(ours: bool, land: String, lands: int, drops: int, x_card: String,
		better: String, profile: AiProfile = null) -> Array:
	var ai := _ai(profile)
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0 if ours else 1, "Stasis")
	_many(0, land, lands)
	for _i in drops: give_hand(0, land)
	if better != "":
		give_hand(0, better)
	var card := give_hand(0, x_card)
	g.recalculate()
	return [ai, card]


func test_under_their_stasis_the_x_permanent_waits_for_the_land_drop() -> void:
	var made := _stasis(false, "Mountain", 4, 2, "Rock Hydra", "Shivan Dragon")
	_drive(made[0])
	assert_eq((made[1] as CardInstance).zone, Mtg.Zone.HAND,
		"no untap step: the Dragon is one land drop away")
	assert_eq(_open_lands(), 5, "the land drop made, nothing tapped")


func test_null_arm_pours_the_frozen_stock() -> void:
	var made := _stasis(false, "Mountain", 4, 2, "Rock Hydra", "Shivan Dragon", _null())
	_drive(made[0])
	var hydra: CardInstance = made[1]
	assert_eq(hydra.zone, Mtg.Zone.BATTLEFIELD, "the gate off is the pilot as it was")
	assert_eq(_heads(hydra), 3)


func test_under_our_stasis_the_x_leaves_the_rent() -> void:
	var made := _stasis(true, "Island", 4, 0, "Shifting Wall", "")
	_drive(made[0])
	var wall: CardInstance = made[1]
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_heads(wall), 3, "the {U} the Stasis charges stays open")
	assert_eq(_open_lands(), 1)


func test_under_our_stasis_an_iceberg_leaves_the_rent() -> void:
	var made := _stasis(true, "Island", 4, 0, "Iceberg", "")
	_drive(made[0])
	var berg: CardInstance = made[1]
	assert_eq(berg.zone, Mtg.Zone.BATTLEFIELD, "cast for what the rent spares")
	assert_eq(int(berg.counters.get("ice", 0)), 1)
	assert_eq(_open_lands(), 1)


func test_null_arm_iceberg_under_our_stasis() -> void:
	var made := _stasis(true, "Island", 4, 0, "Iceberg", "", _null())
	_drive(made[0])
	var berg: CardInstance = made[1]
	assert_eq(berg.zone, Mtg.Zone.HAND, "the gate off: the whole X or nothing, and the rent says nothing")
	assert_eq(_open_lands(), 4)
