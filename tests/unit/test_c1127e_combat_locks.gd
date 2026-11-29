extends GameTest
## ROUND 5 OF THE PLAYER REPORT 2026-11-26, the computer's combat
## (engine/ai/combat_reads.gd), item 3: THE ATTACK UNDER A LOCK ON THE
## UNTAP STEP.
##  * Under a flip ("untaps each tapped … and taps each untapped …" at
##    upkeep — Sands of Time) what they leave untapped is tapped at their
##    upkeep and swings at nobody, so no blocker is kept home against it;
##    what they have tapped untaps and does.
##  * Under a lock that keeps a body tapped ("Creatures with power 3 or
##    greater don't untap during their controllers' untap steps" — Marble
##    Titan, Meekstone) an attack is the one attack that body has: made
##    for the game, or for half of what they have left, and not for a
##    chip. A small body, and one with vigilance, attack as ever.
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off: the pilot as it was) and the same board without the lock.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


## The pilot's attack in our first main phase. [param s]: field (ours),
## theirs, tapped (theirs, tapped), table (the lock, on their side), life,
## their_life. The names that attacked.
func _attack(p: AiProfile, s: Dictionary) -> Array:
	before_each()
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	for n in s.get("field", []): put_battlefield(0, n)
	for n in s.get("theirs", []): put_battlefield(1, n)
	for n in s.get("tapped", []): put_battlefield(1, n).tapped = true
	for n in s.get("table", []): put_battlefield(1, n)
	g.recalculate()
	var out: Array = []
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 200:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			for id in g.combat.attackers.keys(): out.append(g.find_instance(id).data.card_name)
			out.sort()
			return out
		elif g.priority_player == 0:
			if ai.act(g) == "": g.pass_priority(0)
		else:
			g.pass_priority(g.priority_player)
	return out


# ------------------------------------------------------------- the flip --

func test_the_shapes_are_the_tolls_reading_s() -> void:
	var own_goal = load("res://engine/ai/own_goal.gd")
	assert_eq(String(own_goal.lock_shape_of(CardRegistry.get_card("Sands of Time"))[0]), "flip")
	assert_eq(String(own_goal.lock_shape_of(CardRegistry.get_card("Marble Titan"))[0]), "carried")
	assert_true(COMBAT_READS.holds_tapped(CardRegistry.get_card("Marble Titan")))
	assert_true(COMBAT_READS.holds_tapped(CardRegistry.get_card("Meekstone")))
	for other in ["Sands of Time", "Magnetic Mountain", "Stasis", "Winter Orb", "Grizzly Bears", "Paralyze"]:
		assert_false(COMBAT_READS.holds_tapped(CardRegistry.get_card(other)), other)


## THE SWEEP: every card of the pool that holds a tapped creature tapped.
func test_the_pool_has_these_holders_and_no_other() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		if COMBAT_READS.holds_tapped(CardRegistry.get_card(card_name)): found.append(card_name)
	found.sort()
	assert_eq(found, ["An-Zerrin Ruins", "Arena of the Ancients", "Marble Titan", "Meekstone"])


## Their untapped Craw Wurm is the crack-back that keeps our flier home at
## six life. Under the flip it is tapped at their upkeep: the flier goes.
func test_no_blocker_is_kept_home_against_a_body_the_flip_taps() -> void:
	var board := {"field": ["Air Elemental"], "theirs": ["Craw Wurm"], "life": 6}
	var flipped := board.duplicate()
	flipped["table"] = ["Sands of Time"]
	for p in _rungs():
		if p.combat_search_nodes <= 0: continue
		assert_eq(_attack(p, board), [], p.profile_name + ": no lock, the blocker stays home")
		assert_eq(_attack(p, flipped), ["Air Elemental"], p.profile_name + ": under the flip it goes")
		assert_eq(_attack(_null(p), flipped), [], p.profile_name + ": gate off")


## Their TAPPED Wurm is the one the flip untaps: the flier stays home.
func test_the_body_the_flip_untaps_is_the_crack_back() -> void:
	for p in _rungs():
		if p.combat_search_nodes <= 0: continue
		assert_eq(_attack(p, {"field": ["Air Elemental"], "tapped": ["Craw Wurm"], "life": 6,
			"table": ["Sands of Time"]}), [], p.profile_name)


# ------------------------------------------------- the body held tapped --

## A 3/3 under the lock has one attack in it: not spent on three of twenty.
func test_a_held_body_does_not_attack_for_a_chip() -> void:
	for lock in ["Marble Titan", "Meekstone"]:
		var board := {"field": ["Hill Giant", "Grizzly Bears"], "tapped": [lock]}
		for p in _rungs():
			assert_eq(_attack(p, board), ["Grizzly Bears"], "%s under %s" % [p.profile_name, lock])
		assert_eq(_attack(_null(), board), ["Grizzly Bears", "Hill Giant"], "gate off: " + lock)
	for p in _rungs():
		assert_eq(_attack(p, {"field": ["Hill Giant", "Grizzly Bears"]}), ["Grizzly Bears", "Hill Giant"],
			p.profile_name + ": no lock")


func test_a_held_body_attacks_for_the_game_and_for_half_of_it() -> void:
	for p in _rungs():
		assert_eq(_attack(p, {"field": ["Hill Giant", "Grizzly Bears"], "tapped": ["Marble Titan"], "their_life": 5}),
			["Grizzly Bears", "Hill Giant"], p.profile_name + ": lethal")
		assert_eq(_attack(p, {"field": ["Craw Wurm"], "tapped": ["Marble Titan"], "their_life": 12}),
			["Craw Wurm"], p.profile_name + ": half of what is left")
		assert_eq(_attack(p, {"field": ["Craw Wurm"], "tapped": ["Marble Titan"], "their_life": 20}),
			[], p.profile_name + ": six of twenty")


func test_vigilance_is_not_held() -> void:
	for p in _rungs():
		assert_eq(_attack(p, {"field": ["Serra Angel"], "tapped": ["Marble Titan"]}), ["Serra Angel"], p.profile_name)


## Their tapped 6/4 under the lock stays tapped: no blocker is kept home
## against it.
func test_their_held_body_is_no_crack_back() -> void:
	var board := {"field": ["Scryb Sprites"], "tapped": ["Craw Wurm"], "life": 6}
	var locked := board.duplicate()
	locked["table"] = ["Meekstone"]
	for p in _rungs():
		if p.combat_search_nodes <= 0: continue
		assert_eq(_attack(p, board), [], p.profile_name + ": no lock")
		assert_eq(_attack(p, locked), ["Scryb Sprites"], p.profile_name + ": under the lock")
