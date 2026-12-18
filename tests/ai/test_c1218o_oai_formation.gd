extends GameTest
## DEFENSIVE FORMATION (campaign 2026-12-18, oai; Feature Ledger duel-104;
## engine/ai/formation_reads.gd, [member AiProfile.reads_formations],
## [method CombatSearch.set_divides]).
## "Rather than the attacking player, you assign the combat damage of each
## creature attacking you."
##  * The engine asks the right seat: the Formation's controller, defending,
##    divides every blocked attacker's damage (in both damage steps), a person
##    there is held on the question, and the attacker's own Formation hands
##    nothing over.
##  * The computer, defending with it, divides to lose nobody it need not.
##  * Its block choices read it: a double block that kills the attacker and
##    that its division leaves whole is made (the ladder and the combat
##    study); a trampler spills nothing over its blockers.
##  * Its attack reads THEIR Formation: a gang that would cost them a body
##    under our division costs them none under theirs.
## Each reading has its off arm (the attacker divides, as before).

const PACKS := ["pack-10"]
const FORMATION_READS := preload("res://engine/ai/formation_reads.gd")


## Records which seat the engine asked to divide which source's damage.
class Recorder extends DecisionAgent:
	var seat := 0
	var log: Array = []
	func assign_combat_damage(game: MtgGame, source: CardInstance,
			targets: Array, amount: int, trample: bool,
			already: Dictionary, free_order := false) -> Dictionary:
		log.append([seat, source.data.card_name, free_order])
		return super(game, source, targets, amount, trample, already, free_order)


## A seat that wants to be asked for every division (a person's seat).
class Asked extends DecisionAgent:
	func wants_to_assign_combat_damage() -> bool:
		return true


func before_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	CardRegistry.ensure_loaded()


func after_all() -> void:
	for id in PACKS: CardPacks.set_enabled(id, false)


func before_each() -> void:
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null


func _recorders() -> Array:
	var out: Array = []
	for seat in 2:
		var r := Recorder.new()
		r.seat = seat
		g.set_agent(seat, r)
		out.append(r)
	return out


## Seat 0's [param attacker] attacks seat 1, blocked by [param blockers].
func _attack(attacker: CardInstance, blockers: Array) -> void:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [attacker.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var map := {}
	for b in blockers:
		map[(b as CardInstance).id] = attacker.id
	assert_ok(g.declare_blockers(1, map))


func test_a_bare_profile_reads_neither_side() -> void:
	assert_false(AiProfile.new().reads_formations)
	assert_false(AiProfile.new().reads_their_formations)


func test_the_presets() -> void:
	# Ours measured at the Magician, the Sorcerer (0.0 to +2.0, hai-4) and
	# the Wizard; theirs a wash, off everywhere.
	assert_true(AiProfile.magician().reads_formations)
	assert_true(AiProfile.sorcerer().reads_formations)
	assert_true(AiProfile.wizard().reads_formations)
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_false(p.reads_their_formations, p.profile_name)


func test_each_switch_reads_its_own_side() -> void:
	put_battlefield(0, "Defensive Formation")
	var profile := AiProfile.new()
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	profile.reads_their_formations = true
	assert_false(FORMATION_READS.divides(g, ai, 0), "ours reads reads_formations")
	profile.reads_formations = true
	assert_true(FORMATION_READS.divides(g, ai, 0))
	assert_false(FORMATION_READS.divides(g, ai, 1), "theirs has none")


# ------------------------------------------------- the engine asks the seat --

func test_the_defender_with_the_formation_divides() -> void:
	var recs := _recorders()
	put_battlefield(1, "Defensive Formation")
	var giant := put_battlefield(0, "Hill Giant")
	_attack(giant, [put_battlefield(1, "Grizzly Bears"), put_battlefield(1, "Grizzly Bears")])
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(recs[1].log.has([1, "Hill Giant", true]), str(recs[1].log))
	for row in recs[0].log:
		assert_ne(row[1], "Hill Giant", "the attacker was not asked")


func test_the_attackers_own_formation_hands_nothing_over() -> void:
	var recs := _recorders()
	put_battlefield(0, "Defensive Formation")
	var giant := put_battlefield(0, "Hill Giant")
	_attack(giant, [put_battlefield(1, "Grizzly Bears"), put_battlefield(1, "Grizzly Bears")])
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(recs[0].log.has([0, "Hill Giant", false]), str(recs[0].log))


func test_both_damage_steps_ask_the_defender() -> void:
	var recs := _recorders()
	put_battlefield(1, "Defensive Formation")
	var knight := put_battlefield(0, "White Knight")   # first strike
	var giant := put_battlefield(0, "Hill Giant")
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, [knight.id, giant.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	var a := put_battlefield(1, "Wall of Wood")
	var b := put_battlefield(1, "Wall of Wood")
	var c := put_battlefield(1, "Wall of Wood")
	var d := put_battlefield(1, "Wall of Wood")
	assert_ok(g.declare_blockers(1, {a.id: knight.id, b.id: knight.id, c.id: giant.id, d.id: giant.id}))
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_true(recs[1].log.has([1, "White Knight", true]), str(recs[1].log))
	assert_true(recs[1].log.has([1, "Hill Giant", true]), str(recs[1].log))


func test_a_person_defending_is_held_on_the_division() -> void:
	g.set_agent(1, Asked.new())
	put_battlefield(1, "Defensive Formation")
	var giant := put_battlefield(0, "Hill Giant")
	_attack(giant, [put_battlefield(1, "Grizzly Bears"), put_battlefield(1, "Grizzly Bears")])
	var guard := 0
	while not g.awaiting_damage_assignment and guard < 20:
		guard += 1
		assert_ok(g.pass_priority(g.priority_player))
	assert_true(g.awaiting_damage_assignment)
	assert_eq(int(g.damage_assignment_request()["assigner"]), 1)
	assert_refused(g.assign_combat_damage(0, {}), "not yours")


# ------------------------------------------------- the computer divides well --

func test_the_computer_defending_loses_nobody_it_need_not() -> void:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	g.set_agent(1, AiPlayer.new(1, profile))
	put_battlefield(1, "Defensive Formation")
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(1, "Grizzly Bears")
	var wall := put_battlefield(1, "Wall of Wood")
	_attack(giant, [bears, wall])
	advance_to_step(Mtg.Step.COMBAT_END)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "one on the Bears, two on the Wall")
	assert_eq(wall.zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------------- its block choices --

func _pilot(profile: AiProfile, on := true) -> AiPlayer:
	profile.mistake_chance = 0.0
	profile.reads_formations = on
	profile.reads_their_formations = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Their Hill Giant attacks into our Grizzly Bears and Giant Spider (and our
## Formation): the computer declares its blocks; returns the map.
func _their_giant(ai: AiPlayer, small := "Grizzly Bears") -> Dictionary:
	put_battlefield(0, "Defensive Formation")
	var bears := put_battlefield(0, small)
	var spider := put_battlefield(0, "Giant Spider")
	var giant := put_battlefield(1, "Hill Giant")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [giant.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		guard += 1
		assert_ok(g.pass_priority(g.priority_player))
	ai.act(g)
	var blocks := {}
	for id in g.combat.blocks:
		blocks[id] = true
	advance_to_step(Mtg.Step.COMBAT_END)
	return {"blocks": blocks, "bears": bears, "spider": spider, "giant": giant}


func test_the_ladder_takes_the_formations_safe_gang() -> void:
	var out := _their_giant(_pilot(AiProfile.magician()))
	assert_true((out["blocks"] as Dictionary).has((out["bears"] as CardInstance).id), str(out["blocks"]))
	assert_true((out["blocks"] as Dictionary).has((out["spider"] as CardInstance).id))
	assert_eq((out["giant"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)
	assert_eq((out["bears"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, "our division spares it")
	assert_eq((out["spider"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


func test_off_arm_the_ladder_blocks_with_the_spider_alone() -> void:
	var out := _their_giant(_pilot(AiProfile.magician(), false))
	assert_false((out["blocks"] as Dictionary).has((out["bears"] as CardInstance).id), str(out["blocks"]))
	assert_eq((out["giant"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


## The study reads the same board through the model's division (the
## gang's value, both bodies kept; the model's own off/on is pinned below).
func test_the_study_takes_the_formations_safe_gang() -> void:
	var out := _their_giant(_pilot(AiProfile.wizard()))
	assert_eq((out["giant"] as CardInstance).zone, Mtg.Zone.GRAVEYARD, str(out["blocks"]))
	assert_eq((out["bears"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)
	assert_eq((out["spider"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


func test_the_model_divides_for_the_formations_side() -> void:
	var model := CombatSearch.new()
	# ours: a 2/2 and a 2/4 blocking their 3/3 (the model's a and d rows).
	model.a_pow = PackedInt32Array([2, 2])
	model.a_val = PackedFloat32Array([4.0, 6.4])
	model.a_soak = PackedInt32Array([2, 4])
	model.a_first = PackedByteArray([0, 0])
	model.a_immune = PackedByteArray([0, 0])
	model.a_trample = PackedByteArray([0, 0])
	model.d_pow = PackedInt32Array([3])
	model.d_val = PackedFloat32Array([6.0])
	model.d_soak = PackedInt32Array([3])
	model.d_first = PackedByteArray([0])
	model.d_immune = PackedByteArray([0])
	model.d_trample = PackedByteArray([0])
	model.d_rampage = PackedInt32Array([0])
	model.a_rampage = PackedInt32Array([0, 0])
	model.hit_ours = PackedInt32Array([3, 3])
	model.hit_theirs = PackedInt32Array([2, 2])
	model.seal()
	var attacker_divides: Array = model.resolve_block(0, [0, 1], false)
	assert_true(bool(attacker_divides[0]), "their Giant dies")
	assert_ne(int(attacker_divides[1]), 0, "and takes a body with it")
	model.set_divides(true, false)
	var we_divide: Array = model.resolve_block(0, [0, 1], false)
	assert_true(bool(we_divide[0]))
	assert_eq(int(we_divide[1]), 0, "our division keeps both")
	# A trampler of theirs, 7 power, on our 2/2 alone: five spill over when
	# they divide, nothing when we do.
	model.d_pow = PackedInt32Array([7])
	model.d_trample = PackedByteArray([1])
	model.set_divides(false, false)
	assert_eq(int(model.resolve_block(0, [0], false)[2]), 5)
	model.set_divides(true, false)
	assert_eq(int(model.resolve_block(0, [0], false)[2]), 0)


# ---------------------------------------------------- its attack, their side --

## Our Craw Wurm, untapped, against their Serra Angel and Grizzly Bears
## under their Formation: the computer's attack.
func _our_wurm(ai: AiPlayer) -> Array:
	put_battlefield(1, "Defensive Formation")
	var wurm := put_battlefield(0, "Craw Wurm")
	put_battlefield(1, "Serra Angel")
	put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # theirs
	advance_to_next_turn()   # ours again
	var guard := 0
	while not g.awaiting_attackers and guard < 40:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			if line == "" or line == "pass":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	ai.act(g)
	return [g.combat.attackers.has(wurm.id)]


func test_the_wurm_stays_home_from_their_safe_gang() -> void:
	var sent: Array = _our_wurm(_pilot(AiProfile.wizard()))
	assert_false(bool(sent[0]), "their division gives up only the Bears")


func test_off_arm_the_wurm_attacks_into_it() -> void:
	var sent: Array = _our_wurm(_pilot(AiProfile.wizard(), false))
	assert_true(bool(sent[0]), "the attacker's division would kill both")
