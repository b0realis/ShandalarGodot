extends GameTest
## THE PLAN'S BREATHS BEFORE THE SPELLS (campaign 2026-12-11, fplay P3;
## [member AiProfile.pumps_before_spells]). A block or an attack declared on
## breaths ([member AiPlayer._pump_plan]) is paid for first in the declared
## combat: 0.70.18 put the planned breaths ahead of every ABILITY of ours,
## but the spell arms of [method AiPlayer._respond_action] (the set arms,
## spell_timing.gd `respond`, combat_reads.gd `ambush`) still ran first and
## could spend the mana the declaration was priced with. Now, with the stack
## empty, the plan's breaths come first and the spells judge the board they
## made. With their spell on the stack the order is as it was.
##
## Each beside the switch's null arm.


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


func _null(base: AiProfile) -> AiProfile:
	base.mistake_chance = 0.0
	base.pumps_before_spells = false
	return base


## Their turn whole, the pilot in seat 0. [param s]: field (ours), hand
## (ours), attack (theirs, declared on their turn), block (ours name ->
## theirs name, declared for the pilot). The lines the pilot spoke and
## every permanent by its name.
func _their_turn(p: AiProfile, s: Dictionary) -> Dictionary:
	before_each()
	g.rules.mana_burn = true
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()
	var by_name := {}
	for n in s.get("field", []): by_name[n] = put_battlefield(0, n)
	for n in s.get("hand", []): by_name[n] = give_hand(0, n)
	var ids: Array = []
	for n in s.get("attack", []):
		by_name["their " + n] = put_battlefield(1, n)
		ids.append(by_name["their " + n].id)
	g.recalculate()
	var out := {"did": [], "at": by_name}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 400:
		guard += 1
		if g.awaiting_attackers:
			assert_ok(g.declare_attackers(1, ids))
		elif g.awaiting_blockers:
			if s.has("block"):
				var plan := {}
				for n in s["block"]:
					plan[by_name[n].id] = by_name["their " + String(s["block"][n])].id
				assert_ok(g.declare_blockers(0, plan))
			else:
				ai.act(g)
				if g.awaiting_blockers: assert_ok(g.declare_blockers(0, {}))
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["did"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	return out


func _alive(inst: CardInstance) -> bool:
	return inst.zone == Mtg.Zone.BATTLEFIELD


## The board the item was seen on: their Hill Giant into our Carrion Ants
## behind three Mountains, Blood Lust in hand. The block is declared on the
## three breaths that make the Ants a 3/4 (the Giant dies, the Ants live).
## Blood Lust was cast first and took two of the three Mountains: the Ants
## a 4/1 with one breath left, dead beside the Giant.
const BOARD := {"field": ["Carrion Ants", "Mountain", "Mountain", "Mountain"],
	"hand": ["Blood Lust"], "attack": ["Hill Giant"]}


func test_the_breaths_the_block_was_declared_on_come_first() -> void:
	for p in _rungs():
		var r := _their_turn(p, BOARD)
		assert_true(_alive(r["at"]["Carrion Ants"]), "%s: %s" % [p.profile_name, r["did"]])
		assert_false(_alive(r["at"]["their Hill Giant"]), "%s: %s" % [p.profile_name, r["did"]])
		assert_eq(r["at"]["Blood Lust"].zone, Mtg.Zone.HAND, "%s: no mana left for it" % p.profile_name)


func test_off_the_spell_spends_the_plan_as_before() -> void:
	# The rungs that hold instants cast Blood Lust ahead of the plan with
	# the switch off: the Ants die beside the Giant.
	for base in [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		var p := _null(base)
		var r := _their_turn(p, BOARD)
		assert_true(str(r["did"]).contains("Blood Lust"), "%s: %s" % [p.profile_name, r["did"]])
		assert_false(_alive(r["at"]["Carrion Ants"]), "%s: %s" % [p.profile_name, r["did"]])


func test_a_block_on_no_breaths_leaves_the_spells_their_turn() -> void:
	# Nothing planned: the switch changes nothing (a Grizzly Bears blocks
	# the Giant; whatever the pilot does with Blood Lust, it does both ways).
	for wizard in [false, true]:
		var base := AiProfile.wizard() if wizard else AiProfile.sorcerer()
		base.mistake_chance = 0.0
		var board := {"field": ["Grizzly Bears", "Mountain", "Mountain"],
			"hand": ["Blood Lust"], "attack": ["Hill Giant"],
			"block": {"Grizzly Bears": "Hill Giant"}}
		var on := _their_turn(base, board)
		var off := _their_turn(_null(AiProfile.wizard() if wizard else AiProfile.sorcerer()), board)
		assert_eq(str(on["did"]), str(off["did"]), base.profile_name)


func test_the_ladder() -> void:
	for p in _rungs():
		assert_true(p.pumps_before_spells, p.profile_name)
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("pumps_before_spells=off"), "")
	assert_false(profile.pumps_before_spells)
