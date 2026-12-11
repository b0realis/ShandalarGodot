extends GameTest
## THE CRACK-BACK WITH PUMPING BODIES (campaign 2026-12-11, fplay P4;
## [member AiProfile.breaths_in_crack_back]). The combat study, whose
## defence is searched, refuses a board with a self-pumping body on either
## side ([method AiPlayer._study_supported]), so such a board is left to the
## cohort and the crack-back search ([CombatSearch]), and that search had two
## blind spots there (docs/ROADMAP.md, 0.70.18's player report: "the
## crack-back study skips pumping bodies (at 3 life against two Bears the
## Ants still attack on the strong rungs)"):
##  1. THEIR ANSWER TO OUR ATTACK is the greedy one-blocker model, which has
##     a Bear chump our Carrion Ants grown to 4/5 by four Swamps; in play
##     they take the four and swing back for lethal. Now the defender's
##     other answer — no block at all — is read too, where it kills us on
##     the swing back ([member CombatSearch.no_block_line]).
##  2. THEIR PUMPERS swing back at their printed power: a Carrion Ants of
##     theirs behind four Swamps tapped now is a 4/5 on their turn. Now
##     their breaths with every mana source untapped, the pool split among
##     their pumpers, are counted in the reach gate and in the power each
##     swings back with ([method AiPlayer._crack_back_breaths]).
## The rungs that search the crack-back (Sorcerer, Wizard); each beside the
## switch's null arm, and a control where the swing back is not lethal.


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _searchers() -> Array:
	var out := [AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


func _nulls() -> Array:
	var out := _searchers()
	for p in out: p.breaths_in_crack_back = false
	return out


## Our turn from the first main phase, the pilot in seat 0. [param s]:
## field (ours), theirs, theirs_tapped (theirs, tapped now), life. What the
## pilot attacked with and every permanent by its name.
func _our_turn(p: AiProfile, s: Dictionary) -> Dictionary:
	before_each()
	g.rules.mana_burn = true
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].life = int(s.get("life", 20))
	var by_name := {}
	for n in s.get("field", []): by_name[n] = put_battlefield(0, n)
	for n in s.get("theirs", []): by_name["their " + n] = put_battlefield(1, n)
	for n in s.get("theirs_tapped", []):
		var land := put_battlefield(1, n)
		land.tapped = true
	g.recalculate()
	var out := {"attacked": [], "at": by_name}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 400:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			if g.awaiting_attackers: assert_ok(g.declare_attackers(0, []))
			for id in g.combat.attackers: out["attacked"].append(g.find_instance(int(id)).data.card_name)
		elif g.awaiting_blockers:
			assert_ok(g.declare_blockers(1, {}))
		elif g.priority_player == 0:
			if ai.act(g) == "": g.pass_priority(0)
		else:
			g.pass_priority(g.priority_player)
	return out


const OURS_GROWN := {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
	"theirs": ["Grizzly Bears", "Grizzly Bears"], "life": 3}

const THEIRS_GROWN := {"field": ["Grizzly Bears", "Forest"], "theirs": ["Carrion Ants"],
	"theirs_tapped": ["Swamp", "Swamp", "Swamp", "Swamp"], "life": 4}


# ------------------------------------------------------- 1 our pumper --

func test_the_ants_stay_home_at_three_against_two_bears() -> void:
	for p in _searchers():
		var r := _our_turn(p, OURS_GROWN)
		assert_false(r["attacked"].has("Carrion Ants"), "%s: %s" % [p.profile_name, r["attacked"]])


func test_off_the_ants_attack_as_before() -> void:
	for p in _nulls():
		var r := _our_turn(p, OURS_GROWN)
		assert_true(r["attacked"].has("Carrion Ants"), "%s: %s" % [p.profile_name, r["attacked"]])


func test_the_ants_still_attack_when_the_swing_back_is_not_lethal() -> void:
	for p in _searchers():
		var board := OURS_GROWN.duplicate(true)
		board["life"] = 20
		var r := _our_turn(p, board)
		assert_true(r["attacked"].has("Carrion Ants"), "%s: %s" % [p.profile_name, r["attacked"]])


# ----------------------------------------------------- 2 their pumper --

func test_the_bears_stay_home_before_their_ants_untap() -> void:
	for p in _searchers():
		var r := _our_turn(p, THEIRS_GROWN)
		assert_false(r["attacked"].has("Grizzly Bears"), "%s: %s" % [p.profile_name, r["attacked"]])


func test_off_the_bears_attack_as_before() -> void:
	for p in _nulls():
		var r := _our_turn(p, THEIRS_GROWN)
		assert_true(r["attacked"].has("Grizzly Bears"), "%s: %s" % [p.profile_name, r["attacked"]])


func test_their_breaths_are_read_with_their_lands_untapped_and_put_back() -> void:
	var p := AiProfile.wizard()
	before_each()
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	var ants := put_battlefield(1, "Carrion Ants")
	var bears := put_battlefield(1, "Grizzly Bears")
	var lands: Array = []
	for i in 4:
		var land := put_battlefield(1, "Swamp")
		land.tapped = true
		lands.append(land)
	g.recalculate()
	var state := g.rng.state
	var theirs: Array[CardInstance] = [ants, bears]
	var breaths: Dictionary = ai._crack_back_breaths(g, theirs)
	assert_eq(int(breaths.get(ants.id, 0)), 4, "four Swamps untap: +4 on their turn")
	assert_false(breaths.has(bears.id), "a body with no breath adds nothing")
	for land in lands:
		assert_true(land.tapped, "the probe put their lands back")
	assert_null(g.undo_log)
	assert_eq(g.rng.state, state)
	p.breaths_in_crack_back = false
	assert_true(ai._crack_back_breaths(g, theirs).is_empty(), "the switch off reads nothing")


func test_the_ladder() -> void:
	assert_false(AiProfile.apprentice().breaths_in_crack_back, "no crack-back search there")
	assert_false(AiProfile.magician().breaths_in_crack_back, "no crack-back search there")
	assert_true(AiProfile.sorcerer().breaths_in_crack_back)
	assert_true(AiProfile.wizard().breaths_in_crack_back)
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("breaths_in_crack_back=off"), "")
	assert_false(profile.breaths_in_crack_back)
