extends GameTest
## EVERY BODY A GAZE TOUCHES (campaign 2026-12-19, hgaze; Feature Ledger
## duel-121; [member AiProfile.counts_the_gaze], engine/ai/gaze_reads.gd).
##
## Found by the bug campaign of 2026-12-18 (hai-5): at every difficulty a
## two-blocker gang on a Thicket Basilisk was priced as losing one body at
## most — the ladder's rung 3 allowed a pair worth half again the prize, and
## the crack-back model's resolution of a gang ([method
## CombatSearch.resolve_block]) spent the Basilisk's two points on one Bear.
## Both Bears die at end of combat whatever the damage. Every behaviour is
## pinned with the switch ON and with it OFF, and the OFF arm is the pilot as
## it was. Seat 0 is the computer. Base cards only (the kin from the packs:
## test_c1218h_hgaze_kin.gd).

const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")
const FORMATION_READS := preload("res://engine/ai/formation_reads.gd")

const PRESETS := ["apprentice", "magician", "sorcerer", "wizard"]


func before_each() -> void:
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null


func _preset(preset_name: String) -> AiProfile:
	match preset_name:
		"apprentice": return AiProfile.apprentice()
		"magician": return AiProfile.magician()
		"sorcerer": return AiProfile.sorcerer()
	return AiProfile.wizard()


func _pilot(profile: AiProfile, on := true) -> AiPlayer:
	profile.mistake_chance = 0.0
	profile.counts_the_gaze = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Our [param ours]; their [param attacker_name]; their turn, attackers
## declared — the computer at its block declaration.
func _attacked(attacker_name: String, ours: Array, formation := false) -> Dictionary:
	if formation:
		put_battlefield(0, "Defensive Formation")
	var bodies: Array[CardInstance] = []
	for card_name in ours:
		bodies.append(put_battlefield(0, card_name))
	var attacker := put_battlefield(1, attacker_name)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # theirs
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		guard += 1
		assert_ok(g.pass_priority(g.priority_player))
	return {"bodies": bodies, "attacker": attacker}


## [param attacker_name] attacks into [param ours]; the computer declares its
## blocks and the combat ends.
func _their_attack(ai: AiPlayer, attacker_name: String, ours: Array, formation := false) -> Dictionary:
	var board := _attacked(attacker_name, ours, formation)
	ai.act(g)
	board["blocks"] = g.combat.blocks.size()
	advance_to_step(Mtg.Step.MAIN2)
	var alive := 0
	for body in board["bodies"]:
		if (body as CardInstance).zone == Mtg.Zone.BATTLEFIELD:
			alive += 1
	board["alive"] = alive
	return board


## [param aura_name] from seat 1's hand onto [param host] (a setup shortcut).
func _wear(aura_name: String, host: CardInstance) -> CardInstance:
	var aura := give_hand(host.controller_id, aura_name)
	g.attach_aura_from_anywhere(aura, host, host.controller_id)
	return aura


func _band(bodies: Array) -> Array[CardInstance]:
	var band: Array[CardInstance] = []
	band.assign(bodies)
	return band


# ------------------------------------------------- the ladder's gang rung --

func test_no_rung_gangs_two_bears_on_the_basilisk() -> void:
	for preset_name in PRESETS:
		before_each()
		var out := _their_attack(_pilot(_preset(preset_name)), "Thicket Basilisk",
			["Grizzly Bears", "Grizzly Bears"])
		assert_lt(int(out["blocks"]), 2, "%s: no gang the gaze takes whole" % preset_name)
		assert_eq(int(out["alive"]), 2, "%s: both Bears live (nothing worth a chump at 20)" % preset_name)


func test_off_arm_every_rung_gangs_it_and_loses_both() -> void:
	# The malfunction as it stood (hai-5), so the null is the pilot as it was.
	for preset_name in PRESETS:
		before_each()
		var out := _their_attack(_pilot(_preset(preset_name), false), "Thicket Basilisk",
			["Grizzly Bears", "Grizzly Bears"])
		assert_eq(int(out["blocks"]), 2, "%s: the pair gangs it" % preset_name)
		assert_eq(int(out["alive"]), 0, "%s: and the gaze takes both" % preset_name)


func test_the_gangs_certain_loss() -> void:
	var ai := _pilot(AiProfile.wizard())
	var board := _attacked("Thicket Basilisk", ["Grizzly Bears", "Grizzly Bears"])
	var bodies: Array = board["bodies"]
	var bear := Evaluator.permanent_value(bodies[0], ai.profile)
	assert_almost_eq(GAZE_READS.gang_losses(g, ai, board["attacker"], _band(bodies), Vector2i.ZERO),
		bear * 2.0, 0.001, "both Bears, whatever the damage")


func test_a_wall_is_spared_and_the_damage_takes_the_rest() -> void:
	# Wall of Wood is no prey for the gaze; the Basilisk's two points finish a
	# Grizzly Bears beside it all the same.
	var ai := _pilot(AiProfile.wizard())
	var board := _attacked("Thicket Basilisk", ["Wall of Wood", "Grizzly Bears"])
	var bodies: Array = board["bodies"]
	var bear := Evaluator.permanent_value(bodies[1], ai.profile)
	assert_almost_eq(GAZE_READS.gang_losses(g, ai, board["attacker"], _band(bodies), Vector2i.ZERO),
		bear, 0.001)


func test_no_gaze_no_change() -> void:
	# A Hill Giant into two Bears is the rung's own price: nothing destroys
	# whatever the damage, so gang_losses says so (-1) and the rung is untouched.
	var ai := _pilot(AiProfile.wizard())
	var board := _attacked("Hill Giant", ["Grizzly Bears", "Grizzly Bears"])
	assert_lt(GAZE_READS.gang_losses(g, ai, board["attacker"], _band(board["bodies"]), Vector2i.ZERO), 0.0)
	assert_eq(ai._best_block_for(g, board["attacker"], _band(board["bodies"]), [], false).size(),
		_pilot(AiProfile.wizard(), false)._best_block_for(g, board["attacker"],
			_band(board["bodies"]), [], false).size(), "the same block either way")


func test_when_the_swing_is_lethal_the_gang_still_stands() -> void:
	# Desperate, the rung buys the kill at any price, as it always did.
	var ai := _pilot(AiProfile.wizard())
	var board := _attacked("Thicket Basilisk", ["Grizzly Bears", "Grizzly Bears"])
	assert_eq(ai._best_block_for(g, board["attacker"], _band(board["bodies"]), [], true).size(), 2)


# ------------------------------------------------------ our own gazer --

func test_a_band_with_our_gazer_kills() -> void:
	# Our Cockatrice and a Wall of Wood on their Craw Wurm: two points of
	# damage, and the Wurm is destroyed at end of combat all the same.
	var on := _pilot(AiProfile.wizard())
	var board := _attacked("Craw Wurm", ["Cockatrice", "Wall of Wood"])
	assert_true(on._band_kills(g, board["attacker"], _band(board["bodies"])))
	var off := _pilot(AiProfile.wizard(), false)
	assert_false(off._band_kills(g, board["attacker"], _band(board["bodies"])), "the sum alone")


# ------------------------------------------- the crack-back model --

func test_the_model_resolves_the_gang_whole() -> void:
	var board := _attacked("Thicket Basilisk", ["Grizzly Bears", "Grizzly Bears"])
	var mine := _band(board["bodies"])
	var theirs := _band([board["attacker"]])
	var on := _pilot(AiProfile.wizard())
	var model := on._build_combat_model(g, mine, theirs, [], 1)
	assert_eq(model.resolve_block(0, [0, 1], false), [true, 3, 0], "both Bears and the Basilisk")
	var off := _pilot(AiProfile.wizard(), false)
	var old := off._build_combat_model(g, mine, theirs, [], 1)
	assert_eq(old.resolve_block(0, [0, 1], false), [true, 1, 0], "the model as it was: one Bear")


func test_a_gang_of_one_is_dies_to_both_ways() -> void:
	# Our Craw Wurm into their Cockatrice: the Wurm dies to the gaze, the
	# Cockatrice to the six — and the model says what _dies_to says.
	var ai := _pilot(AiProfile.wizard())
	var wurm := put_battlefield(0, "Craw Wurm")
	var cock := put_battlefield(1, "Cockatrice")
	var model := ai._build_combat_model(g, _band([wurm]), _band([cock]), [wurm], 1)
	var outcome := model.resolve_block(0, [0], true)
	assert_eq(bool(outcome[0]), ai._dies_to(g, wurm, cock), "the attacker's fate")
	assert_eq(int(outcome[1]) == 1, ai._dies_to(g, cock, wurm), "the blocker's fate")
	assert_eq(outcome, [true, 1, 0])
	var off := _pilot(AiProfile.wizard(), false)
	assert_eq(off._build_combat_model(g, _band([wurm]), _band([cock]), [wurm], 1)
		.resolve_block(0, [0], true), [false, 1, 0], "the model as it was")


func test_the_crack_back_does_not_count_on_our_gazer() -> void:
	# Their Craw Wurm swinging back into our Cockatrice: the block itself reads
	# the gaze both ways, but the crack-back's own ply (their swing, a forecast
	# of THEIR choice) reads only their fight on our bodies — measured.
	var ai := _pilot(AiProfile.wizard())
	var cock := put_battlefield(0, "Cockatrice")
	var wurm := put_battlefield(1, "Craw Wurm")
	var model := ai._build_combat_model(g, _band([cock]), _band([wurm]), [], 1)
	assert_eq(model.resolve_block(0, [0], false), [true, 1, 0], "the block: both die")
	assert_eq(model._resolved(0, [0]), [false, 1, 0], "their swing: the Wurm is not counted dead")


func test_the_crack_back_still_counts_their_gaze_on_our_gang() -> void:
	var ai := _pilot(AiProfile.wizard())
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	var bas := put_battlefield(1, "Thicket Basilisk")
	var model := ai._build_combat_model(g, _band([b1, b2]), _band([bas]), [], 1)
	assert_eq(model._resolved(0, [0, 1]), [true, 3, 0], "both Bears, in their swing too")


func test_our_gazer_attacking_takes_their_whole_gang() -> void:
	# Our Thicket Basilisk attacking, their two Grizzly Bears on it: the
	# forward combat the combat study reads.
	var ai := _pilot(AiProfile.wizard())
	var bas := put_battlefield(0, "Thicket Basilisk")
	var b1 := put_battlefield(1, "Grizzly Bears")
	var b2 := put_battlefield(1, "Grizzly Bears")
	var model := ai._build_combat_model(g, _band([bas]), _band([b1, b2]), [bas], 1)
	assert_eq(model.resolve_block(0, [0, 1], true), [true, 3, 0])


func test_a_first_striker_that_kills_the_gazer_is_still_destroyed() -> void:
	# The gaze triggered at the block: a Basilisk struck down by first strike
	# before it deals any damage still destroys its blockers at end of combat.
	var ai := _pilot(AiProfile.wizard())
	var bas := put_battlefield(1, "Thicket Basilisk")
	var k1 := put_battlefield(0, "White Knight")
	var k2 := put_battlefield(0, "White Knight")
	var model := ai._build_combat_model(g, _band([k1, k2]), _band([bas]), [], 1)
	assert_eq(model.resolve_block(0, [0, 1], false), [true, 3, 0])


func test_an_indestructible_or_shielded_body_lives_through_the_gaze() -> void:
	# A regeneration shield our open mana pays for answers a destruction.
	var ai := _pilot(AiProfile.wizard())
	var bas := put_battlefield(1, "Thicket Basilisk")
	var skel := put_battlefield(0, "Drudge Skeletons")
	var bear := put_battlefield(0, "Grizzly Bears")
	put_battlefield(0, "Swamp")
	put_battlefield(0, "Swamp")
	var model := ai._build_combat_model(g, _band([skel, bear]), _band([bas]), [], 1)
	var outcome := model.resolve_block(0, [0, 1], false)
	assert_eq(int(outcome[1]) & 1, 0, "the Skeletons regenerate")
	assert_eq(int(outcome[1]) & 2, 2, "the Bears do not")


# ------------------------------------------------------- the gaze's kin --

func test_venom_on_their_creature_is_a_gaze() -> void:
	var ai := _pilot(AiProfile.wizard())
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	var venom := _wear("Venom", bears)
	assert_eq(venom.attached_to, bears.id)
	assert_eq(GAZE_READS.kills(g, ai, bears, giant) & GAZE_READS.GAZE, GAZE_READS.GAZE)
	assert_true(ai._dies_to(g, giant, bears), "the Giant is destroyed at end of combat")
	var off := _pilot(AiProfile.wizard(), false)
	assert_false(off._dies_to(g, giant, bears), "reads_gaze reads the creature's own line only")


func test_venoms_wall_clause_answers_for_itself() -> void:
	var ai := _pilot(AiProfile.wizard())
	var bears := put_battlefield(1, "Grizzly Bears")
	var wall := put_battlefield(0, "Wall of Wood")
	_wear("Venom", bears)
	assert_eq(GAZE_READS.kills(g, ai, bears, wall), 0, "non-Wall")


func test_infinite_authority_takes_only_the_small() -> void:
	# Its Bears deal two: the 0/3 Wall lives through the damage and not
	# through the Aura; a 2/4 Giant Spider lives through both.
	var ai := _pilot(AiProfile.wizard())
	var host := put_battlefield(1, "Grizzly Bears")
	var small := put_battlefield(0, "Wall of Wood")
	var big := put_battlefield(0, "Giant Spider")
	_wear("Infinite Authority", host)
	assert_true(ai._dies_to(g, small, host), "toughness 3 or less, a Wall included")
	assert_false(ai._dies_to(g, big, host), "toughness 4 is not")
	assert_false(_pilot(AiProfile.wizard(), false)._dies_to(g, small, host))


func test_the_magician_reads_the_gaze_with_the_switch() -> void:
	# reads_gaze is the Sorcerer's; the switch reads the gaze wherever it is
	# on, a one-blocker read included.
	var ai := _pilot(AiProfile.magician())
	var giant := put_battlefield(0, "Hill Giant")
	var bas := put_battlefield(1, "Thicket Basilisk")
	assert_true(ai._dies_to(g, giant, bas))
	assert_false(_pilot(AiProfile.magician(), false)._dies_to(g, giant, bas))


func test_abominations_colour_rider() -> void:
	# Its two points kill neither; its line takes the green one.
	var ai := _pilot(AiProfile.magician())
	var abom := put_battlefield(1, "Abomination")
	var green := put_battlefield(0, "Craw Wurm")
	var red := put_battlefield(0, "Hill Giant")
	assert_true(ai._dies_to(g, green, abom), "green")
	assert_false(ai._dies_to(g, red, abom), "red bounces off the 2/6")


func test_the_medusa_takes_a_wall_it_blocks() -> void:
	# "Whenever this creature blocks a creature, destroy that creature" has no
	# Wall clause on the blocking side.
	var ai := _pilot(AiProfile.magician())
	var med := put_battlefield(1, "Infernal Medusa")
	var wall := put_battlefield(0, "Wall of Wood")
	assert_true(ai._dies_to(g, wall, med))


# ------------------------------------------------------------- fair play --

func test_hidden_cards_move_nothing() -> void:
	# The same board with their hand replaced and their library reversed:
	# the same reading, the same block plan.
	var ai := _pilot(AiProfile.wizard())
	var board := _attacked("Thicket Basilisk", ["Grizzly Bears", "Grizzly Bears", "Hill Giant"])
	var attacker: CardInstance = board["attacker"]
	var mine := _band(board["bodies"])
	var before := ai._best_block_for(g, attacker, mine, [], false)
	var model := ai._build_combat_model(g, mine, _band([attacker]), [], 1)
	var kills_before: PackedByteArray = model.get("d_kills")
	give_hand(1, "Giant Growth")
	give_hand(1, "Venom")
	give_hand(1, "Lightning Bolt")
	g.players[1].library.reverse()
	assert_eq(ai._best_block_for(g, attacker, mine, [], false), before)
	assert_eq(ai._build_combat_model(g, mine, _band([attacker]), [], 1).get("d_kills"), kills_before)


func test_a_public_change_is_read() -> void:
	# The control: the same Venom put on their Bears in play changes the
	# reading at once.
	var ai := _pilot(AiProfile.wizard())
	var bears := put_battlefield(1, "Grizzly Bears")
	var giant := put_battlefield(0, "Hill Giant")
	assert_false(ai._dies_to(g, giant, bears))
	_wear("Venom", bears)
	assert_true(ai._dies_to(g, giant, bears))
