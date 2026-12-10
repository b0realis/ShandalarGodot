extends GameTest
## THE 1997 BOARD-SCORING TERMS AND THE GANG'S WIDTH (campaign 2026-12-09,
## A4's constants and A5).
##
## A5: the 1997 combat-round scorer (`Ai.c:Ai_SimulateCombatRound`) weighed
## life by its own creature count, charged an empty board and valued mana
## colour by colour. Each is an AiProfile weight, 0.0 by default — today's
## scorer exactly — read by Evaluator.position_score and by the combat
## study's exchange (AiCombatStudy._board_terms).
##
## A4: CombatSearch.GANG_LIMIT / GANG_POOL, never measured, are carried on
## the model from AiProfile.gang_limit / gang_pool so the Deck Lab can
## sweep them; the defaults are the constants.

const US := 1
const THEM := 0


## The Wizard with every 1997 weight at the null, then [param spec].
func _profile(spec := "") -> AiProfile:
	var profile := AiProfile.wizard()
	assert_eq(profile.apply_overrides("life_by_creatures=0,empty_board_penalty=0,mana_by_color=0"), "")
	if spec != "":
		assert_eq(profile.apply_overrides(spec), "", "the knobs exist: " + spec)
	return profile


# ------------------------------------------------------------ the curve --

func test_the_life_curve_is_1997s_normalised_to_two_creatures() -> void:
	assert_eq(Evaluator.life_curve(0), 0.0)
	assert_almost_eq(Evaluator.life_curve(1), 36.0 / 60.0, 0.0001)
	assert_almost_eq(Evaluator.life_curve(2), 1.0, 0.0001)
	assert_almost_eq(Evaluator.life_curve(3), 80.0 / 60.0, 0.0001)
	assert_almost_eq(Evaluator.life_curve(4), 98.0 / 60.0, 0.0001)
	assert_almost_eq(Evaluator.life_curve(5), 114.0 / 60.0, 0.0001)
	assert_eq(Evaluator.weighted_life(17, 0, 0.0), 17.0, "weight 0 is plain life")
	assert_almost_eq(Evaluator.weighted_life(20, 1, 0.5), 20.0 * (0.5 + 0.5 * 0.6), 0.0001)


# --------------------------------------------------------- position_score --

func _board() -> void:
	put_battlefield(US, "Grizzly Bears")
	put_battlefield(US, "Forest")
	put_battlefield(US, "Forest")
	put_battlefield(US, "Llanowar Elves")
	put_battlefield(THEM, "Hill Giant")
	put_battlefield(THEM, "Gray Ogre")
	put_battlefield(THEM, "Grizzly Bears")
	put_battlefield(THEM, "Mountain")


func test_every_shipped_preset_scores_as_it_did() -> void:
	# Measured and left OFF (ai_profile.gd, life_by_creatures): every rung
	# scores as it did before the three terms existed.
	_board()
	g.players[THEM].life = 12
	for profile in [AiProfile.apprentice(), AiProfile.magician(),
			AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_eq(profile.life_by_creatures, 0.0, profile.profile_name)
		assert_eq(profile.empty_board_penalty, 0.0)
		assert_eq(profile.mana_by_color, 0.0)
		assert_eq(Evaluator.board_terms_1997(g, US, profile), 0.0, profile.profile_name)
		assert_eq(profile.gang_limit, CombatSearch.GANG_LIMIT)
		assert_eq(profile.gang_pool, CombatSearch.GANG_POOL)


func test_life_weighted_by_its_own_creatures() -> void:
	_board()
	g.players[US].life = 20
	g.players[THEM].life = 12
	# Ours: 2 creatures (f = 1); theirs: 3 (f = 4/3). Weight 1: our 20 is
	# 20, their 12 is 16 — four more on their side than plain life says.
	assert_almost_eq(Evaluator.board_terms_1997(g, US, _profile("life_by_creatures=1")),
		-4.0, 0.0001)
	assert_almost_eq(Evaluator.board_terms_1997(g, US, _profile("life_by_creatures=0.5")),
		-2.0, 0.0001)
	var plain := Evaluator.position_score(g, US, _profile())
	assert_almost_eq(Evaluator.position_score(g, US, _profile("life_by_creatures=1")),
		plain - 4.0, 0.0001, "position_score carries it")


func test_an_empty_board_is_charged() -> void:
	put_battlefield(THEM, "Grizzly Bears")
	var profile := _profile("empty_board_penalty=6")
	assert_eq(Evaluator.board_terms_1997(g, US, profile), -6.0)
	assert_eq(Evaluator.board_terms_1997(g, THEM, profile), 6.0)
	put_battlefield(US, "Grizzly Bears")
	assert_eq(Evaluator.board_terms_1997(g, US, profile), 0.0)


func test_mana_valued_colour_by_colour() -> void:
	_board()
	# Ours: three green sources (1 + 1/2 + 1/3); theirs: one red (1).
	assert_almost_eq(Evaluator.color_mana(g, US), 1.0 + 0.5 + 1.0 / 3.0, 0.0001)
	assert_almost_eq(Evaluator.color_mana(g, THEM), 1.0, 0.0001)
	assert_almost_eq(Evaluator.board_terms_1997(g, US, _profile("mana_by_color=2")),
		2.0 * (0.5 + 1.0 / 3.0), 0.0001)
	var elves: CardInstance = null
	for inst in g.players[US].battlefield:
		if inst.data.card_name == "Llanowar Elves":
			elves = inst
	assert_almost_eq(Evaluator.mana_share(g, elves), 1.0 / 3.0, 0.0001,
		"one green source of three")
	assert_eq(Evaluator.mana_share(g, g.players[US].battlefield[0]), 0.0, "the Bears make none")


# ------------------------------------------------------- the study's exchange --

func _model(profile: AiProfile) -> CombatSearch:
	var ai := AiPlayer.new(US, profile)
	g.set_agent(US, ai)
	var mine: Array[CardInstance] = []
	var theirs: Array[CardInstance] = []
	for inst in g.players[US].battlefield:
		if inst.is_creature(): mine.append(inst)
	for inst in g.players[THEM].battlefield:
		if inst.is_creature(): theirs.append(inst)
	return ai._build_combat_model(g, mine, theirs, [], THEM)


func test_the_model_carries_the_weights_and_counts() -> void:
	_board()
	var off := _model(_profile())
	assert_false(off.board_terms())
	assert_eq(off.gang_limit, 3)
	var on := _model(_profile("life_by_creatures=1,empty_board_penalty=5,mana_by_color=1,gang_limit=2,gang_pool=4"))
	assert_true(on.board_terms())
	assert_eq(on.my_creatures, 2)
	assert_eq(on.their_creatures, 3)
	assert_eq(on.a_mana.size(), 2)
	assert_almost_eq(on.a_mana[1], 1.0 / 3.0, 0.0001, "the Elves")
	assert_eq(on.gang_limit, 2)
	assert_eq(on.gang_pool, 4)


func test_the_exchange_adds_the_terms_from_the_attackers_seat() -> void:
	_board()
	var model := _model(_profile("life_by_creatures=1,empty_board_penalty=5,mana_by_color=1"))
	var study := AiCombatStudy.new(model)
	study.ours_attacks = false   # they attack us: attacker side = theirs
	# Nothing dies, three damage: our 20 at 2 creatures (f = 1) is plain.
	assert_almost_eq(study._board_terms(0, 0, 3), 0.0, 0.0001)
	# Both our creatures die (bits 0 and 1 of our rows): our weighted life
	# goes 20 -> 0 x 17, and our board is empty; our Elves' green is lost.
	var both := study._board_terms(0, 3, 3)
	assert_almost_eq(both, (20.0 - 0.0 - 3.0) + 5.0 + 1.0 / 3.0, 0.0001)
	# One of theirs dies (their life 20, 3 -> 2 creatures: 20 x 1/3 less).
	assert_almost_eq(study._board_terms(1, 0, 0), -20.0 * (80.0 / 60.0 - 1.0), 0.0001)


func test_with_the_weights_off_the_exchange_is_unchanged() -> void:
	_board()
	var model := _model(_profile())
	var study := AiCombatStudy.new(model)
	study.ours_attacks = false
	var plain := study._exchange_result(1, {0: 0})
	var model2 := _model(_profile("gang_pool=6"))   # a no-op override
	var study2 := AiCombatStudy.new(model2)
	study2.ours_attacks = false
	assert_eq(study2._exchange_result(1, {0: 0})["value"], plain["value"])


func test_the_penalty_keeps_the_last_body_out_of_a_trade() -> void:
	# Their Bears attack; ours would trade. Their second creature stays
	# home, so a trade leaves only OUR board empty. Weight 0: trade (the
	# study's own answer); penalty 8: keep the body.
	for spec in ["", "empty_board_penalty=8"]:
		before_each()
		var ours := put_battlefield(US, "Grizzly Bears")
		var bears := put_battlefield(THEM, "Grizzly Bears")
		put_battlefield(THEM, "Gray Ogre")
		var ai := AiPlayer.new(US, _profile(spec))
		g.set_agent(US, ai)
		advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
		assert_ok(g.declare_attackers(THEM, [bears.id]))
		var guard := 0
		while not g.awaiting_blockers and guard < 20:
			assert_ok(g.pass_priority(g.priority_player))
			guard += 1
		ai.act(g)
		assert_eq(g.combat.blocks.has(ours.id), spec == "", "spec '%s'" % spec)


# ------------------------------------------------------- the gang's width --

func test_the_gang_width_bounds_the_enumeration() -> void:
	var model := CombatSearch.new()
	var legal: Array[int] = [0, 1, 2, 3, 4]
	var sizes := func(gangs: Array) -> Dictionary:
		var out := {}
		for gang in gangs:
			out[gang.size()] = int(out.get(gang.size(), 0)) + 1
		return out
	assert_eq(sizes.call(model._gangs_of(legal)), {1: 5, 2: 10, 3: 10},
		"the constants: singles, pairs, triples")
	model.gang_limit = 2
	assert_eq(sizes.call(model._gangs_of(legal)), {1: 5, 2: 10})
	model.gang_limit = 4
	model.gang_pool = 4
	assert_eq(sizes.call(model._gangs_of(legal)), {1: 5, 2: 6, 3: 4, 4: 1},
		"gangs drawn from the best four only; every single still offered")
