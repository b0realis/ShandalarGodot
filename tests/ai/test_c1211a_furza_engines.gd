extends GameTest
## THE URZA BLOCK'S ACTIVATIONS NEVER USED (AI campaign 2026-12-11, furza U3;
## engine/ai/urza_engines.gd, hush_reads.gd `is_sculpt`, [member
## AiProfile.wakes_urza_engines]). Seat 0 is the computer.
##  * Goblin Welder swaps our cheapest artifact for the best artifact card in
##    our graveyard, or their best artifact for the worst card in theirs.
##  * Soul Sculptor takes their creature out of a declared combat.
##  * A creature of ours their spell kills is fed to an outlet that pays by
##    its power (Greater Good, Bloodshot Cyclops), the sacrifice steered to it.
## Each has its off arm (the pilot as before), and the decisions a hidden zone
## could sway replay with the opponent's hand and both libraries changed
## (docs/fair-play.md).

const UE := preload("res://engine/ai/urza_engines.gd")

const PACKS := ["pack-10"]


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
	profile.wakes_urza_engines = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(pid: int, land: String, n: int) -> void:
	for _i in n:
		put_battlefield(pid, land)


func _to_graveyard(pid: int, card_name: String) -> CardInstance:
	var inst := _make_instance(pid, card_name)
	inst.zone = Mtg.Zone.GRAVEYARD
	g.players[pid].graveyard.append(inst)
	return inst


## Both seats pass (seat 0 acting through [param ai]) until turn [param
## until] begins; returns the computer's lines.
func _play_until(ai: AiPlayer, until: int) -> Array:
	var seen: Array = []
	var guard := 0
	while guard < 800 and g.turn_number < until and not g.game_over:
		guard += 1
		if g.awaiting_blockers and g.block_chooser() == 0:
			seen.append(ai.act(g))
			continue
		if g.awaiting_attackers and g.active_player == 0:
			seen.append(ai.act(g))
			continue
		if g.awaiting_attackers and g.declare_attackers(1, []) != "":
			var all: Array = []
			for body in g.players[1].battlefield:
				if body.is_creature() and not body.tapped and not body.summoning_sick:
					all.append(body.id)
			assert_ok(g.declare_attackers(1, all))   # a Juggernaut must attack
			continue
		if g.priority_player == 0 and not g.awaiting_attackers and not g.awaiting_blockers:
			var line := ai.act(g)
			if line != "" and line != "pass":
				seen.append("%d %s: %s" % [g.turn_number, Mtg.step_name(g.current_step()), line])
			if line == "":
				g.pass_priority(0)
			continue
		_advance_once()
	return seen


func _has(lines: Array, words: String) -> bool:
	for line in lines:
		if String(line).contains(words):
			return true
	return false


# ------------------------------------------------------------- the knobs --

func test_the_presets_carry_the_reading() -> void:
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(p.wakes_urza_engines, p.profile_name)


func test_a_bare_profile_keeps_it_off() -> void:
	assert_false(AiProfile.new().wakes_urza_engines)


# ---------------------------------------------------------- Goblin Welder --

func test_the_welder_brings_back_our_better_artifact() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Goblin Welder")
	var thopter := put_battlefield(0, "Ornithopter")
	var jug := _to_graveyard(0, "Juggernaut")
	var lines := _play_until(ai, 2)
	assert_true(_has(lines, "Goblin Welder"), str(lines))
	assert_eq(jug.zone, Mtg.Zone.BATTLEFIELD, "the Juggernaut is back")
	assert_eq(thopter.zone, Mtg.Zone.GRAVEYARD)


func test_the_welder_takes_their_better_artifact_away() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Goblin Welder")
	var jug := put_battlefield(1, "Juggernaut")
	var thopter := _to_graveyard(1, "Ornithopter")
	_play_until(ai, 2)
	assert_eq(jug.zone, Mtg.Zone.GRAVEYARD, "their Juggernaut is gone")
	assert_eq(thopter.zone, Mtg.Zone.BATTLEFIELD, "their Ornithopter back in its place")
	assert_eq(thopter.controller_id, 1)


func test_the_welder_never_trades_down() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Goblin Welder")
	var jug := put_battlefield(0, "Juggernaut")
	var thopter := _to_graveyard(0, "Ornithopter")
	_play_until(ai, 2)
	assert_eq(jug.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(thopter.zone, Mtg.Zone.GRAVEYARD)


func test_off_arm_leaves_the_welder_idle() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	put_battlefield(0, "Goblin Welder")
	put_battlefield(0, "Ornithopter")
	var jug := _to_graveyard(0, "Juggernaut")
	_play_until(ai, 2)
	assert_eq(jug.zone, Mtg.Zone.GRAVEYARD)


func test_the_welder_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot(AiProfile.wizard())
		put_battlefield(0, "Goblin Welder")
		put_battlefield(0, "Ornithopter")
		_to_graveyard(0, "Juggernaut")
		if variant == 1:
			for card_name in ["Shatter", "Disenchant"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		answers.append(str(_play_until(ai, 2)))
		after_each()
	assert_eq(answers[0], answers[1])


# ----------------------------------------------------------- Soul Sculptor --

func _sculpt_board(on: bool) -> Dictionary:
	var ai := _pilot(AiProfile.wizard(), on)
	advance_to_step(Mtg.Step.MAIN1)
	_lands(0, "Plains", 2)
	var sculptor := put_battlefield(0, "Soul Sculptor")
	var wurm := put_battlefield(1, "Craw Wurm")
	g.players[0].life = 5
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, [wurm.id]))
	var lines: Array = []
	guard = 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() and not g.awaiting_blockers:
			break
		if g.awaiting_blockers and g.block_chooser() == 0:
			assert_ok(g.declare_blockers(0, {}))
			continue
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return {"lines": lines, "wurm": wurm, "sculptor": sculptor}


func test_the_sculptor_takes_a_lethal_attacker_out_of_the_fight() -> void:
	var board := _sculpt_board(true)
	assert_true(_has(board["lines"], "Soul Sculptor"), str(board["lines"]))
	assert_false(g.game_over)
	assert_eq(g.players[0].life, 5)
	assert_false((board["wurm"] as CardInstance).is_creature(), "an enchantment now")


func test_off_arm_takes_the_lethal_hit() -> void:
	_sculpt_board(false)
	assert_true(g.game_over)


# ------------------------------------------------------------ the outlets --

func _terror_at(ai: AiPlayer, victim: CardInstance) -> Array:
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	var terror := give_hand(1, "Terror")
	g.players[1].mana_pool.add(Mtg.ManaColor.B, 2)
	assert_ok(g.cast_spell(1, terror, [TargetRef.card(victim)]))
	var lines: Array = []
	var guard := 0
	while not g.stack.is_empty() and guard < 40:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return lines


func test_greater_good_eats_the_doomed_wurm() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Greater Good")
	var bears := put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(0, "Craw Wurm")
	var lines := _terror_at(ai, wurm)
	assert_true(_has(lines, "Greater Good"), str(lines))
	assert_eq(wurm.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(bears.zone, Mtg.Zone.BATTLEFIELD, "the doomed body, not the cheapest one")
	assert_eq(g.players[0].hand.size(), 3, "six drawn, three discarded")


func test_off_arm_lets_the_wurm_die_for_nothing() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	put_battlefield(0, "Greater Good")
	put_battlefield(0, "Grizzly Bears")
	var wurm := put_battlefield(0, "Craw Wurm")
	_terror_at(ai, wurm)
	assert_eq(g.players[0].hand.size(), 0)


func test_the_cyclops_throws_the_doomed_body() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Bloodshot Cyclops")
	var wurm := put_battlefield(0, "Craw Wurm")
	var angel := put_battlefield(1, "Serra Angel")
	var lines := _terror_at(ai, wurm)
	assert_true(_has(lines, "Bloodshot Cyclops"), str(lines))
	assert_eq(angel.zone, Mtg.Zone.GRAVEYARD, "six at their Angel")


func test_a_small_doomed_body_draws_nothing_worth_three_discards() -> void:
	var ai := _pilot(AiProfile.wizard())
	put_battlefield(0, "Greater Good")
	var bears := put_battlefield(0, "Grizzly Bears")
	var lines := _terror_at(ai, bears)
	assert_false(_has(lines, "Greater Good"), str(lines))
