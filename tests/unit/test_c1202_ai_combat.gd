extends GameTest
## CAMPAIGN 2026-12-02, the computer's combat (engine/ai/combat_reads.gd,
## engine/ai/tempest_tactics.gd):
##
##  * THE ATTACK'S OWN TOLL: a Hasran Ogress ("Whenever this creature
##    attacks, it deals 3 damage to you unless you pay {2}") attacked its
##    own pilot to death at three life with no mana open, on every rung —
##    and at three life against THEIR three, the toll resolving first.
##  * THE TOLL FOR STAYING HOME: an Erg Raiders kept home at two life was
##    killed by its own end step; staying home is the loss, so it attacks.
##  * WHAT COMES BACK, ONCE PER BLOCKER: two Jackal Pups at four life were
##    cut to one by a single Grizzly Bears that can block one of them.
##  * THE SHADOW TRICK: the attack is priced only when an attacker has a
##    way to gain shadow (1.4 s a priority pass on a big board before).


const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const TEMPEST_TACTICS := preload("res://engine/ai/tempest_tactics.gd")


class CountingAi extends AiPlayer:
	var cohorts := 0

	func _init(p_pid: int, p_profile: AiProfile = null) -> void:
		super(p_pid, p_profile)

	func _cohort_value(game: MtgGame, group: Array[CardInstance],
			blockers: Array[CardInstance], defender: int, memo: Variant = null) -> float:
		cohorts += 1
		return super(game, group, blockers, defender, memo)


func before_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


func _null() -> AiProfile:
	var p := AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


## The pilot's whole turn from its first main phase (seat 0); the
## defender blocks nothing. [param s]: field, theirs, life, their_life.
func _turn(p: AiProfile, s: Dictionary) -> Dictionary:
	super.before_each()
	advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	for n in s.get("field", []): put_battlefield(0, n)
	for n in s.get("theirs", []): put_battlefield(1, n)
	g.recalculate()
	var out := {"attack": [], "our_life": 0, "over": false}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			for id in g.combat.attackers.keys(): out["attack"].append(g.find_instance(id).data.card_name)
		elif g.awaiting_blockers:
			g.declare_blockers(1, {})
		elif g.priority_player == 0:
			if ai.act(g) == "": g.pass_priority(0)
		else:
			g.pass_priority(g.priority_player)
	out["our_life"] = g.players[0].life
	out["over"] = g.game_over
	return out


func _many(card_name: String, n: int) -> Array:
	var out: Array = []
	for _i in n: out.append(card_name)
	return out


# ------------------------------------------------------ the attack's toll --

func test_the_toll_reader() -> void:
	super.before_each()
	var ogress := put_battlefield(0, "Hasran Ogress")
	var toll := COMBAT_READS.attack_toll_of(ogress)
	assert_eq(int(toll["damage"]), 3)
	assert_eq((toll["cost"] as ManaCost).mana_value(), 2)
	for card_name in ["Grizzly Bears", "Erg Raiders", "Mijae Djinn", "Jackal Pup"]:
		assert_eq(COMBAT_READS.attack_toll_of(put_battlefield(0, card_name)), {}, card_name)


func test_no_ogress_attack_into_its_own_lethal_toll() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Hasran Ogress"], "life": 3})
		assert_eq(r["attack"], [], p.profile_name)
		assert_false(r["over"], p.profile_name)
		assert_eq(r["our_life"], 3, p.profile_name)


func test_the_toll_comes_before_the_winning_attack() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Hasran Ogress"], "life": 3, "their_life": 3})
		assert_eq(r["attack"], [], p.profile_name)
		assert_false(r["over"], p.profile_name)


func test_a_paid_toll_and_a_survivable_one_still_attack() -> void:
	for p in _rungs():
		var paid := _turn(p, {"field": ["Hasran Ogress", "Mountain", "Mountain"], "life": 3})
		assert_eq(paid["attack"], ["Hasran Ogress"], p.profile_name + " pays {2}")
		assert_eq(paid["our_life"], 3, p.profile_name)
		var taken := _turn(p, {"field": ["Hasran Ogress"], "life": 4})
		assert_eq(taken["attack"], ["Hasran Ogress"], p.profile_name + " a choice, not a loss")
		assert_eq(taken["our_life"], 1, p.profile_name)


func test_two_ogresses_on_one_payment() -> void:
	var r := _turn(_rungs()[3], {"field": ["Hasran Ogress", "Hasran Ogress", "Mountain", "Mountain"], "life": 3})
	assert_eq(r["attack"], ["Hasran Ogress"], "one paid, the other would be the last three")
	assert_eq(r["our_life"], 3)


func test_null_arm_attacks_with_the_ogress_as_before() -> void:
	var r := _turn(_null(), {"field": ["Hasran Ogress"], "life": 3})
	assert_eq(r["attack"], ["Hasran Ogress"])
	assert_true(r["over"])


# ------------------------------------------------ the toll for staying home --

func test_the_home_toll_reader() -> void:
	super.before_each()
	var raiders := put_battlefield(0, "Erg Raiders")
	assert_eq(COMBAT_READS.home_toll_of(raiders), 2)
	raiders.summoning_sick = true
	assert_eq(COMBAT_READS.home_toll_of(raiders), 0, "it came under our control this turn")
	assert_eq(COMBAT_READS.home_toll_of(put_battlefield(0, "Grizzly Bears")), 0)


func test_erg_raiders_attacks_rather_than_die_at_home() -> void:
	for blocker in ["Hill Giant", "Grizzly Bears"]:
		for p in _rungs():
			var r := _turn(p, {"field": ["Erg Raiders"], "life": 2, "theirs": [blocker]})
			assert_eq(r["attack"], ["Erg Raiders"], p.profile_name + " into " + blocker)
			assert_false(r["over"], p.profile_name + " into " + blocker)


func test_a_survivable_toll_keeps_the_raiders_home_as_before() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Erg Raiders"], "life": 5, "theirs": ["Hill Giant"]})
		assert_eq(r["attack"], [], p.profile_name)
		assert_eq(r["our_life"], 3, p.profile_name)


func test_only_as_many_raiders_go_as_the_life_needs() -> void:
	var r := _turn(_rungs()[3], {"field": ["Erg Raiders", "Erg Raiders"], "life": 3, "theirs": ["Hill Giant"]})
	assert_eq(r["attack"], ["Erg Raiders"])
	assert_eq(r["our_life"], 1)


# ------------------------------------------ what comes back, once a blocker --

func test_one_blocker_sends_back_one_hit() -> void:
	for p in _rungs():
		var two := _turn(p, {"field": _many("Jackal Pup", 2), "life": 4, "theirs": ["Grizzly Bears"]})
		assert_eq(two["attack"].size(), 2, p.profile_name)
		var three := _turn(p, {"field": _many("Jackal Pup", 3), "life": 6, "theirs": ["Grizzly Bears"]})
		assert_eq(three["attack"].size(), 3, p.profile_name)


func test_what_one_blocker_sends_back_can_still_be_lethal() -> void:
	var r := _turn(_rungs()[3], {"field": _many("Jackal Pup", 2), "life": 2, "theirs": ["Grizzly Bears"]})
	assert_eq(r["attack"], [])


## The reading itself: the declaration in, the declaration out.
func _reflected(life: int, pups: int, bears: int) -> int:
	super.before_each()
	var ai := AiPlayer.new(0, _rungs()[3])
	g.set_agent(0, ai)
	g.players[0].life = life
	var ids: Array = []
	for _i in pups: ids.append(put_battlefield(0, "Jackal Pup").id)
	for _i in bears: put_battlefield(1, "Grizzly Bears")
	g.recalculate()
	return COMBAT_READS.reflect_attacks(g, ai, ids, 1).size()


func test_the_blockers_are_counted_once_each() -> void:
	assert_eq(_reflected(4, 2, 1), 2, "one Bears, one hit back")
	assert_eq(_reflected(3, 3, 1), 3)
	assert_eq(_reflected(2, 2, 1), 0, "the one hit is the last two")
	assert_eq(_reflected(4, 1, 2), 0, "two Bears on one Pup are four back")
	assert_eq(_reflected(5, 1, 2), 1)
	assert_eq(_reflected(5, 2, 2), 2)
	assert_eq(_reflected(4, 2, 2), 0)


# ---------------------------------------------------------- the shadow trick --

## Seat 0's [param mine] attack (every creature) into [param theirs] with
## [param hand]; the pilot holds priority in the declare-attackers step.
func _declared(ai: AiPlayer, mine: Array, theirs: Array, hand: Array) -> void:
	super.before_each()
	ai.profile.mistake_chance = 0.0
	g.set_agent(0, ai)
	for n in mine: put_battlefield(0, n)
	for n in theirs: put_battlefield(1, n)
	for n in hand: give_hand(0, n)
	g.recalculate()
	advance_to_step(Mtg.Step.COMBAT_BEGIN)
	var guard := 0
	while not g.awaiting_attackers and guard < 50:
		assert_ok(g.pass_priority(g.priority_player))
		guard += 1
	var ids: Array = []
	for inst in g.players[0].battlefield:
		if inst.is_creature(): ids.append(inst.id)
	assert_ok(g.declare_attackers(0, ids))
	assert_eq(g.priority_player, 0)


func test_no_shadow_tool_no_attack_forecast() -> void:
	var ai := CountingAi.new(0, AiProfile.wizard())
	_declared(ai, ["Hill Giant", "Grizzly Bears", "Island", "Island"], ["Wall of Stone"], ["Giant Growth"])
	ai.cohorts = 0
	assert_eq(TEMPEST_TACTICS.evasion_trick(g, ai), "")
	assert_eq(ai.cohorts, 0, "nothing to gain shadow with: nothing priced")


func test_a_shadow_tool_still_prices_the_attack() -> void:
	var ai := CountingAi.new(0, AiProfile.wizard())
	_declared(ai, ["Hill Giant", "Island", "Island"], ["Wall of Stone"], ["Shadow Rift"])
	ai.cohorts = 0
	assert_string_contains(TEMPEST_TACTICS.evasion_trick(g, ai), "Shadow Rift")
	assert_gt(ai.cohorts, 0)
