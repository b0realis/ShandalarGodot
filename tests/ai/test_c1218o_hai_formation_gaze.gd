extends GameTest
## THE FORMATION'S GANG AND WHAT KILLS WITHOUT DAMAGE (bug campaign
## 2026-12-18, hai-1; engine/ai/formation_reads.gd `gang_dead`, `safe_gang`,
## [member AiProfile.reads_formations]). With our Defensive Formation the
## computer divides their attacker's damage so that nobody need die — but a
## Thicket Basilisk destroys every non-Wall creature blocking it at end of
## combat whatever the damage, and flanking shrinks each blocker before any
## damage is dealt. The Formation's gang readings (the ladder's safe gang, a
## gang's price, the reinforcement) read both; the switch off, nothing moves.
## Seat 0 is the computer.

const PACKS := ["pack-8", "pack-10"]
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
	profile.reads_formations = on
	profile.counts_the_gaze = false   # the Formation's own reading alone (2026-12-19, duel-121)
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Our Formation and [param ours]; their [param attacker_name]; their turn.
func _board(attacker_name: String, ours: Array) -> Dictionary:
	put_battlefield(0, "Defensive Formation")
	var bodies: Array[CardInstance] = []
	for card_name in ours:
		bodies.append(put_battlefield(0, card_name))
	var attacker := put_battlefield(1, attacker_name)
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # theirs
	return {"bodies": bodies, "attacker": attacker}


## [param attacker_name] attacks into our Formation and [param ours]; the
## computer declares its blocks and the combat ends.
func _their_attack(ai: AiPlayer, attacker_name: String, ours: Array) -> Dictionary:
	var board := _board(attacker_name, ours)
	var attacker: CardInstance = board["attacker"]
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [attacker.id]))
	var guard := 0
	while not g.awaiting_blockers and guard < 20:
		guard += 1
		assert_ok(g.pass_priority(g.priority_player))
	ai.act(g)
	board["blocks"] = g.combat.blocks.size()
	advance_to_step(Mtg.Step.MAIN2)
	var alive := 0
	for body in board["bodies"]:
		if (body as CardInstance).zone == Mtg.Zone.BATTLEFIELD:
			alive += 1
	board["alive"] = alive
	return board


# ------------------------------------------------------------- the gaze --

func test_the_formations_gang_dies_to_the_gaze() -> void:
	var ai := _pilot(AiProfile.wizard())
	var board := _board("Thicket Basilisk", ["Hill Giant", "Grizzly Bears"])
	var band: Array[CardInstance] = []
	band.assign(board["bodies"])
	var dead := FORMATION_READS.gang_dead(g, ai, board["attacker"], band)
	assert_eq(dead.size(), 2, "the Basilisk destroys both at end of combat")
	assert_eq(FORMATION_READS.safe_gang(g, ai, board["attacker"], band).size(), 0)
	assert_gt(FORMATION_READS.gang_price(g, ai, board["attacker"], band), 0.0)


func test_a_wall_is_not_gazed() -> void:
	var ai := _pilot(AiProfile.wizard())
	var board := _board("Thicket Basilisk", ["Wall of Wood", "Hill Giant"])
	var band: Array[CardInstance] = []
	band.assign(board["bodies"])
	var dead := FORMATION_READS.gang_dead(g, ai, board["attacker"], band)
	assert_eq(dead.size(), 1, str(dead))
	if dead.size() == 1:
		assert_eq(dead[0].data.card_name, "Hill Giant", "a non-Wall creature only")


func test_the_wizard_keeps_both_from_the_basilisk() -> void:
	var out := _their_attack(_pilot(AiProfile.wizard()), "Thicket Basilisk", ["Hill Giant", "Grizzly Bears"])
	assert_eq(int(out["alive"]), 2, "no gang the gaze takes whole (%d blocks)" % int(out["blocks"]))


func test_off_arm_the_wizard_keeps_both() -> void:
	var out := _their_attack(_pilot(AiProfile.wizard(), false), "Thicket Basilisk", ["Hill Giant", "Grizzly Bears"])
	assert_eq(int(out["alive"]), 2)


func test_the_magician_does_not_gang_the_basilisk() -> void:
	# The Magician does not read a gaze on a single block (reads_gaze is the
	# Sorcerer's): its Hill Giant alone is the off arm's own block.
	var out := _their_attack(_pilot(AiProfile.magician()), "Thicket Basilisk", ["Hill Giant", "Grizzly Bears"])
	assert_lt(int(out["blocks"]), 2)
	assert_eq(int(out["alive"]), 1)


func test_off_arm_the_magician_blocks_with_the_giant() -> void:
	var out := _their_attack(_pilot(AiProfile.magician(), false), "Thicket Basilisk", ["Hill Giant", "Grizzly Bears"])
	assert_eq(int(out["blocks"]), 1)
	assert_eq(int(out["alive"]), 1)


# ---------------------------------------------------------- flanking --

func test_the_formations_gang_reads_flanking() -> void:
	# Jolrael's Centaur (2/2, flanking): each Grizzly Bears is a 1/1 before
	# any damage, so no division keeps both — one dies.
	var ai := _pilot(AiProfile.wizard())
	var board := _board("Jolrael's Centaur", ["Grizzly Bears", "Grizzly Bears"])
	var band: Array[CardInstance] = []
	band.assign(board["bodies"])
	assert_eq(FORMATION_READS.gang_dead(g, ai, board["attacker"], band).size(), 1)
	assert_eq(FORMATION_READS.safe_gang(g, ai, board["attacker"], band).size(), 0)


func test_a_body_flanking_shrinks_to_nothing_is_lost_and_strikes_nothing() -> void:
	# Two Savannah Lions (2/1) under a flanking 2/2: both 1/0, gone before
	# any damage (CR 704.5f).
	var ai := _pilot(AiProfile.wizard())
	var board := _board("Jolrael's Centaur", ["Savannah Lions", "Savannah Lions"])
	var band: Array[CardInstance] = []
	band.assign(board["bodies"])
	assert_eq(FORMATION_READS.gang_dead(g, ai, board["attacker"], band).size(), 2)


func test_without_flanking_or_gaze_the_safe_gang_stands() -> void:
	# oai's own case, pinned beside the new readings: a Hill Giant into our
	# Grizzly Bears and Giant Spider — our division keeps both, it dies.
	var ai := _pilot(AiProfile.wizard())
	var board := _board("Hill Giant", ["Grizzly Bears", "Giant Spider"])
	var band: Array[CardInstance] = []
	band.assign(board["bodies"])
	assert_eq(FORMATION_READS.gang_dead(g, ai, board["attacker"], band).size(), 0)
	assert_eq(FORMATION_READS.safe_gang(g, ai, board["attacker"], band).size(), 2)
