extends GameTest
## THE PREVENTION ABILITIES READ (AI campaign 2026-12-11, furza U1;
## engine/ai/hush_reads.gd, [member AiProfile.hushes_combat_damage]). Seat 0
## is the computer. An ability whose one effect prevents the combat damage
## target creature deals this turn — Lady Evangela, Horn of Deafening,
## Safeguard and kin — was never activated. Now: after blocks, on the
## opponent's creature whose combat damage costs us the most (the engine's
## own forecast); before blocks, on their attacker a blocker of ours kills and
## dies to. Each has its off arm (the pilot as before), and the decisions a
## hidden zone could sway replay with the opponent's hand and both libraries
## changed (docs/fair-play.md).

const HR := preload("res://engine/ai/hush_reads.gd")

## Visions (Resistance Fighter, Gossamer Chains), Tempest (Safeguard).
const PACKS := ["pack-8", "pack-9"]


func before_each() -> void:
	for id in PACKS: CardPacks.set_enabled(id, true)
	super()
	g.rules.set_edition("modern")


func after_each() -> void:
	g = null
	for id in PACKS: CardPacks.set_enabled(id, false)


func _pilot(profile: AiProfile, on := true) -> AiPlayer:
	profile.mistake_chance = 0.0
	profile.develops_late = false
	profile.hushes_combat_damage = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(pid: int, land: String, n: int) -> void:
	for _i in n:
		put_battlefield(pid, land)


## Seat 1 attacks with [param attackers] on its first turn; [param ai]
## (seat 0) responds and blocks — or [param blocks] is declared for it.
## Runs to the end of combat; returns the blocks declared and the lines.
func _defend(ai: AiPlayer, attackers: Array, blocks: Variant = null) -> Dictionary:
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, attackers))
	var declared := {}
	var lines: Array = []
	guard = 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() \
				and not g.awaiting_blockers:
			break
		if g.awaiting_blockers and g.block_chooser() == 0:
			if blocks is Dictionary:
				assert_ok(g.declare_blockers(0, blocks))
			else:
				lines.append(ai.act(g))
			declared = g.combat.blocks.duplicate()
			continue
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return {"blocks": declared, "lines": lines}


## Seat 0 attacks with [param attackers] (its first turn), seat 1 blocks
## with [param blocks]; the computer acts whenever it holds priority.
func _attack(ai: AiPlayer, attackers: Array, blocks: Dictionary) -> Array:
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(0, attackers))
	var lines: Array = []
	var guard := 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() \
				and not g.awaiting_blockers:
			break
		if g.awaiting_blockers:
			assert_ok(g.declare_blockers(1, blocks))
			continue
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append("%s: %s" % [Mtg.step_name(g.current_step()), line])
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return lines


func _line(lines: Array, card_name: String) -> String:
	for line in lines:
		if String(line).contains(card_name) and String(line).contains("activated"):
			return line
	return ""


# ------------------------------------------------------------- the knobs --

func test_the_presets_carry_the_hush() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(p.hushes_combat_damage, p.profile_name)


func test_a_bare_profile_keeps_the_hush_off() -> void:
	assert_false(AiProfile.new().hushes_combat_damage)


func test_the_shape_is_read_not_the_name() -> void:
	for card_name in ["Lady Evangela", "Horn of Deafening", "Safeguard", "Benalish Missionary",
			"Resistance Fighter", "Gossamer Chains"]:
		var data := CardRegistry.get_card(card_name)
		assert_not_null(data, card_name)
		var found := false
		for ability in data.activated_abilities:
			found = found or HR.is_hush(ability)
		assert_true(found, card_name)
	# A Fog-shaped ability (no target) and a healer are not hushes.
	for card_name in ["Samite Healer"]:
		for ability in CardRegistry.get_card(card_name).activated_abilities:
			assert_false(HR.is_hush(ability), card_name)


# ------------------------------------------------------------ after blocks --

func _evangela_board(life: int) -> Dictionary:
	advance_to_step(Mtg.Step.MAIN1)
	put_battlefield(0, "Plains")
	put_battlefield(0, "Swamp")
	var lady := put_battlefield(0, "Lady Evangela")
	var wurm := put_battlefield(1, "Craw Wurm")
	g.players[0].life = life
	return {"lady": lady, "wurm": wurm}


func test_evangela_silences_a_lethal_wurm_and_lives() -> void:
	for profile in [AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		before_each()
		var ai := _pilot(profile)
		var board := _evangela_board(5)
		var run := _defend(ai, [(board["wurm"] as CardInstance).id])
		var who: String = (profile as AiProfile).profile_name
		assert_ne(_line(run["lines"], "Lady Evangela"), "", who + ": " + str(run["lines"]))
		assert_false(g.game_over, who)
		assert_eq(g.players[0].life, 5, who + ": the Wurm's damage is prevented")
		assert_eq((board["lady"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, who + ": and the Lady lives")


func test_off_arm_chumps_with_the_lady() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	var board := _evangela_board(5)
	var run := _defend(ai, [(board["wurm"] as CardInstance).id])
	assert_eq(_line(run["lines"], "Lady Evangela"), "", "the pilot as before: no reading")
	assert_eq((board["lady"] as CardInstance).zone, Mtg.Zone.GRAVEYARD, "the old play: a chump")


func test_horn_saves_our_blocker() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	put_battlefield(0, "Horn of Deafening")
	var giant := put_battlefield(1, "Hill Giant")
	var bears := put_battlefield(0, "Grizzly Bears")
	var run := _defend(ai, [giant.id], {bears.id: giant.id})
	assert_ne(_line(run["lines"], "Horn of Deafening"), "", str(run["lines"]))
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the Giant's damage is prevented")


func test_horn_off_arm_loses_the_blocker() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	put_battlefield(0, "Horn of Deafening")
	var giant := put_battlefield(1, "Hill Giant")
	var bears := put_battlefield(0, "Grizzly Bears")
	_defend(ai, [giant.id], {bears.id: giant.id})
	assert_eq(bears.zone, Mtg.Zone.GRAVEYARD)


func test_safeguard_saves_our_attacker_from_their_blocker() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 3)
	put_battlefield(0, "Safeguard")
	var giant := put_battlefield(0, "Hill Giant")
	var angel := put_battlefield(1, "Serra Angel")
	var lines := _attack(ai, [giant.id], {angel.id: giant.id})
	assert_ne(_line(lines, "Safeguard"), "", str(lines))
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, "their blocker deals nothing")


func test_a_small_hit_at_high_life_is_not_worth_the_mana() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	put_battlefield(0, "Horn of Deafening")
	var bears := put_battlefield(1, "Grizzly Bears")
	var run := _defend(ai, [bears.id], {})
	assert_eq(_line(run["lines"], "Horn of Deafening"), "", str(run["lines"]))
	assert_eq(g.players[0].life, 18)


func test_never_aimed_at_a_creature_of_ours() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 3)
	put_battlefield(0, "Safeguard")
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(1, "Grizzly Bears")
	var lines := _attack(ai, [giant.id], {bears.id: giant.id})
	assert_eq(_line(lines, "Safeguard"), "", "our Giant kills their Bears and lives: " + str(lines))


func test_the_sacrifice_kin_saves_the_game() -> void:
	# Resistance Fighter: "Sacrifice this creature: Prevent all combat damage
	# target creature would deal this turn." The sacrifice is in the forecast.
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	var fighter := put_battlefield(0, "Resistance Fighter")
	var wurm := put_battlefield(1, "Craw Wurm")
	var angel := put_battlefield(1, "Serra Angel")
	g.players[0].life = 7
	_defend(ai, [wurm.id, angel.id], {})
	assert_false(g.game_over, "ten coming at seven: one of them is hushed")
	assert_eq(fighter.zone, Mtg.Zone.GRAVEYARD)


func test_after_blocks_under_the_1997_rules() -> void:
	g.rules.set_edition("fifth")
	var ai := _pilot(AiProfile.wizard())
	var board := _evangela_board(5)
	_defend(ai, [(board["wurm"] as CardInstance).id])
	assert_false(g.game_over)
	assert_eq(g.players[0].life, 5)


func test_the_hush_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot(AiProfile.wizard())
		var board := _evangela_board(5)
		if variant == 1:
			for card_name in ["Lightning Bolt", "Giant Growth", "Fog"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		var run := _defend(ai, [(board["wurm"] as CardInstance).id])
		answers.append(_line(run["lines"], "Lady Evangela"))
		after_each()
	assert_eq(answers[0], answers[1])


# ----------------------------------------------------------- before blocks --

func _dragon_board(on: bool) -> Dictionary:
	var ai := _pilot(AiProfile.wizard(), on)
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	put_battlefield(0, "Horn of Deafening")
	var dragon := put_battlefield(0, "Shivan Dragon")
	var wurm := put_battlefield(1, "Craw Wurm")
	var run := _defend(ai, [wurm.id])
	return {"run": run, "dragon": dragon, "wurm": wurm}


func test_before_blocks_the_hushed_wurm_is_blocked_for_nothing() -> void:
	var board := _dragon_board(true)
	var run: Dictionary = board["run"]
	assert_ne(_line(run["lines"], "Horn of Deafening"), "", str(run["lines"]))
	assert_eq((board["wurm"] as CardInstance).zone, Mtg.Zone.GRAVEYARD, "blocked and killed: " + str(run))
	assert_eq((board["dragon"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(g.players[0].life, 20)


func test_before_blocks_off_arm_keeps_the_dragon_home() -> void:
	var board := _dragon_board(false)
	assert_eq((board["wurm"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, str(board["run"]))


func test_a_hushed_attacker_reads_as_harmless_to_the_blockers() -> void:
	var ai := _pilot(AiProfile.wizard())
	advance_to_step(Mtg.Step.MAIN1)
	var dragon := put_battlefield(0, "Shivan Dragon")
	var wurm := put_battlefield(1, "Craw Wurm")
	assert_true(ai._dies_to(g, dragon, wurm))
	g.continuous.add_until_eot_combat_prevention(wurm.id, true, false)
	g.recalculate()
	assert_false(ai._dies_to(g, dragon, wurm), "the Wurm deals nothing this turn")
	ai.profile.hushes_combat_damage = false
	assert_true(ai._dies_to(g, dragon, wurm), "off: the predicate as before")
