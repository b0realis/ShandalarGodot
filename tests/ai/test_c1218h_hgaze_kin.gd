extends GameTest
## THE GAZE'S KIN IN THE PACKS (campaign 2026-12-19, hgaze; [member
## AiProfile.counts_the_gaze], engine/ai/gaze_reads.gd): Kjeldoran
## Frostbeast and Venomous Breath (Pack 3), Rock Basilisk and Dread Specter
## (Pack 8), Lowland Basilisk (Pack 9), Venomous Fangs (Pack 10) — each a
## fight that destroys whatever the damage, read by its own line; the switch
## off, the pilot as it was. Seat 0 is the computer.

const PACKS := ["pack-3", "pack-8", "pack-9", "pack-10"]
const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")
const FORMATION_READS := preload("res://engine/ai/formation_reads.gd")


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


func _pilot(profile: AiProfile, on := true) -> AiPlayer:
	profile.mistake_chance = 0.0
	profile.counts_the_gaze = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _band(bodies: Array) -> Array[CardInstance]:
	var band: Array[CardInstance] = []
	band.assign(bodies)
	return band


const PRESETS := ["apprentice", "magician", "sorcerer", "wizard"]


func _preset(preset_name: String) -> AiProfile:
	match preset_name:
		"apprentice": return AiProfile.apprentice()
		"magician": return AiProfile.magician()
		"sorcerer": return AiProfile.sorcerer()
	return AiProfile.wizard()


## [param attacker_name] attacks into our Defensive Formation and [param
## ours]; the computer declares its blocks and the combat ends.
func _their_attack(ai: AiPlayer, attacker_name: String, ours: Array) -> Dictionary:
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
	ai.act(g)
	var blocks := g.combat.blocks.size()
	advance_to_step(Mtg.Step.MAIN2)
	var alive := 0
	for body in bodies:
		if body.zone == Mtg.Zone.BATTLEFIELD:
			alive += 1
	return {"blocks": blocks, "alive": alive}


# ------------------------------------------------- Defensive Formation --

func test_with_our_formation_no_rung_gangs_it_either() -> void:
	# hai-1 taught the Formation's gang the gaze at the rungs that read it;
	# the switch prices it as a trade there too.
	for preset_name in PRESETS:
		before_each()
		var ai := _pilot(_preset(preset_name))
		ai.profile.reads_formations = true
		var out := _their_attack(ai, "Thicket Basilisk", ["Grizzly Bears", "Grizzly Bears"])
		assert_eq(int(out["alive"]), 2, "%s with our Formation" % preset_name)


func test_the_formations_gang_reads_venom_on_the_attacker() -> void:
	# A Venom on their Grizzly Bears is a gaze the Formation's gang reads with
	# the switch on (gaze_reads.gd `gazes`); off, only a creature's own line,
	# and our division spreads its two points so that nobody dies.
	var ai := _pilot(AiProfile.wizard())
	ai.profile.reads_formations = true
	put_battlefield(0, "Defensive Formation")
	var b1 := put_battlefield(0, "Grizzly Bears")
	var b2 := put_battlefield(0, "Grizzly Bears")
	var host := put_battlefield(1, "Grizzly Bears")
	g.attach_aura_from_anywhere(give_hand(1, "Venom"), host, 1)
	var band := _band([b1, b2])
	assert_eq(FORMATION_READS.gang_dead(g, ai, host, band).size(), 2)
	var off := _pilot(AiProfile.wizard(), false)
	off.profile.reads_formations = true
	assert_eq(FORMATION_READS.gang_dead(g, off, host, band).size(), 0, "the division keeps both, as it read")


# ---------------------------------------------------- Kjeldoran Frostbeast --

func test_the_frostbeast_sweeps_what_it_outlives() -> void:
	var ai := _pilot(AiProfile.wizard())
	var beast := put_battlefield(1, "Kjeldoran Frostbeast")
	var giant := put_battlefield(0, "Hill Giant")
	var wurm := put_battlefield(0, "Craw Wurm")
	assert_eq(GAZE_READS.kills(g, ai, beast, giant), GAZE_READS.SWEEP)
	assert_true(ai._dies_to(g, giant, beast), "three points do not kill the 2/4: it sweeps the Giant")
	assert_false(ai._dies_to(g, wurm, beast), "the Wurm kills it first: nothing sweeps")
	assert_false(_pilot(AiProfile.wizard(), false)._dies_to(g, giant, beast))


func test_the_frostbeast_in_the_model() -> void:
	var ai := _pilot(AiProfile.wizard())
	var beast := put_battlefield(1, "Kjeldoran Frostbeast")
	var g1 := put_battlefield(0, "Hill Giant")
	var g2 := put_battlefield(0, "Hill Giant")
	var model := ai._build_combat_model(g, _band([g1, g2]), _band([beast]), [], 1)
	assert_eq(model.resolve_block(0, [0], false), [false, 1, 0], "one Giant: it lives and sweeps")
	assert_eq(model.resolve_block(0, [0, 1], false), [true, 0, 0],
		"two kill it: it sweeps nothing, and its two points kill no Giant")
	var off := _pilot(AiProfile.wizard(), false)
	assert_eq(off._build_combat_model(g, _band([g1, g2]), _band([beast]), [], 1)
		.resolve_block(0, [0], false), [false, 0, 0], "the model as it was")


func test_dread_wights_shared_words_are_no_sweep() -> void:
	var ai := _pilot(AiProfile.wizard())
	var wight := put_battlefield(1, "Dread Wight")
	var bears := put_battlefield(0, "Grizzly Bears")
	assert_eq(GAZE_READS.kills(g, ai, wight, bears), 0, "a paralysis, not a destruction")


# ------------------------------------------------------------ Pack 8 --

func test_the_mirage_gazes() -> void:
	# Bodies that live through the damage, so the line alone decides.
	var ai := _pilot(AiProfile.magician())
	var rock := put_battlefield(1, "Rock Basilisk")
	var spec := put_battlefield(1, "Dread Specter")
	var wurm := put_battlefield(0, "Craw Wurm")
	var wall := put_battlefield(0, "Wall of Stone")
	var black := put_battlefield(0, "Sengir Vampire")
	assert_true(ai._dies_to(g, wall, spec), "a Wall is no exception for the Specter")
	assert_false(ai._dies_to(g, wall, rock), "non-Wall")
	assert_true(ai._dies_to(g, wurm, spec))
	assert_false(ai._dies_to(g, black, spec), "nonblack")
	assert_false(_pilot(AiProfile.magician(), false)._dies_to(g, wurm, spec))


# ------------------------------------------------------- Lowland Basilisk --

func test_the_lowland_basilisk_kills_what_it_damages() -> void:
	var ai := _pilot(AiProfile.wizard())
	var low := put_battlefield(1, "Lowland Basilisk")
	var wurm := put_battlefield(0, "Craw Wurm")
	assert_eq(GAZE_READS.kills(g, ai, low, wurm), GAZE_READS.VENOM)
	assert_true(ai._dies_to(g, wurm, low), "one point, and the Wurm is destroyed at end of combat")
	assert_false(_pilot(AiProfile.wizard(), false)._dies_to(g, wurm, low))


func test_the_lowland_basilisk_in_the_model() -> void:
	var ai := _pilot(AiProfile.wizard())
	var low := put_battlefield(1, "Lowland Basilisk")
	var w1 := put_battlefield(0, "Craw Wurm")
	var w2 := put_battlefield(0, "Craw Wurm")
	var model := ai._build_combat_model(g, _band([w1, w2]), _band([low]), [], 1)
	# Its one point reaches the first Wurm in its order and no further.
	var outcome := model.resolve_block(0, [0, 1], false)
	assert_true(bool(outcome[0]))
	assert_true(int(outcome[1]) == 1 or int(outcome[1]) == 2, "exactly one Wurm: %s" % str(outcome))


func test_venomous_fangs_and_damage_that_does_not_land() -> void:
	# Venomous Fangs on their black Scathe Zombies: two points on a Hill Giant
	# destroy it; a White Knight takes none (protection from black, and its
	# first strike besides).
	var ai := _pilot(AiProfile.wizard())
	var host := put_battlefield(1, "Scathe Zombies")
	g.attach_aura_from_anywhere(give_hand(1, "Venomous Fangs"), host, 1)
	var knight := put_battlefield(0, "White Knight")
	var giant := put_battlefield(0, "Hill Giant")
	assert_eq(GAZE_READS.kills(g, ai, host, giant), GAZE_READS.VENOM)
	assert_true(ai._dies_to(g, giant, host), "two points land: destroyed")
	assert_false(ai._dies_to(g, knight, host), "protection from black: nothing lands")


# ------------------------------------------------------- Venomous Breath --

func test_a_breath_on_their_attacker_is_a_gaze() -> void:
	var ai := _pilot(AiProfile.wizard())
	var giant := put_battlefield(1, "Hill Giant")
	var wurm := put_battlefield(0, "Craw Wurm")
	assert_false(ai._dies_to(g, wurm, giant))
	var breath := give_hand(0, "Venomous Breath")
	for i in 4:
		put_battlefield(0, "Forest")
	add_mana(0, Mtg.ManaColor.G, 4)
	assert_ok(g.cast_spell(0, breath, [TargetRef.card(giant)]))
	resolve_stack()
	assert_eq(GAZE_READS.kills(g, ai, giant, wurm) & GAZE_READS.GAZE, GAZE_READS.GAZE,
		"marked this turn: whatever fights it dies")
	assert_true(ai._dies_to(g, wurm, giant))
	advance_to_next_turn()
	assert_eq(GAZE_READS.kills(g, ai, giant, wurm), 0, "the mark is this turn's")
