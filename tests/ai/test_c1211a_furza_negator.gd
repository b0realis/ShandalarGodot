extends GameTest
## PHYREXIAN NEGATOR'S DRAWBACK READ (AI campaign 2026-12-11, furza U2;
## engine/ai/negator_reads.gd, [member AiProfile.reads_negators]). Seat 0 is
## the computer. "Whenever this creature is dealt damage, sacrifice that many
## permanents": damage at their Negator is worth the permanents it costs
## them (burn and pings aimed at it), a body of ours stands in front of their
## attacking Negator when the toll pays for it, and our own Negator waits
## while they control a gun that reaches it ([member AiProfile.holds_negators],
## off in every preset). Each has its off arm, and the
## decisions a hidden zone could sway replay with the opponent's hand and
## both libraries changed (docs/fair-play.md).

const NR := preload("res://engine/ai/negator_reads.gd")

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
	profile.reads_negators = on
	profile.holds_negators = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


func _lands(pid: int, land: String, n: int) -> void:
	for _i in n:
		put_battlefield(pid, land)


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
		assert_true(p.reads_negators, p.profile_name)


func test_a_bare_profile_keeps_it_off() -> void:
	assert_false(AiProfile.new().reads_negators)
	assert_false(AiProfile.new().holds_negators)


func test_the_hold_ships_off() -> void:
	# A wash against a toll-reading opponent's guns (34.0% -> 34.3%).
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_false(p.holds_negators, p.profile_name)


# --------------------------------------------------------------- the toll --

func test_the_toll_is_their_cheapest_permanents() -> void:
	var ai := _pilot(AiProfile.wizard())
	_lands(1, "Swamp", 3)
	var neg := put_battlefield(1, "Phyrexian Negator")
	var bears := put_battlefield(1, "Grizzly Bears")
	var one := NR.toll(g, ai, 1, neg, false)
	var three := NR.toll(g, ai, 3, neg, false)
	assert_gt(one, 0.0)
	assert_gt(three, one)
	assert_eq(NR.toll(g, ai, 1, bears, false), 0.0, "a plain creature costs nothing more")
	ai.profile.reads_negators = false
	assert_eq(NR.toll(g, ai, 3, neg, false), 0.0, "off: no reading")


func test_our_own_negator_is_no_target_of_the_toll() -> void:
	var ai := _pilot(AiProfile.wizard())
	_lands(0, "Swamp", 3)
	var ours := put_battlefield(0, "Phyrexian Negator")
	assert_eq(NR.toll(g, ai, 3, ours, false), 0.0)


# ------------------------------------------------------- burn and pings --

func _pinger_board(on: bool) -> Dictionary:
	var ai := _pilot(AiProfile.wizard(), on)
	_lands(1, "Swamp", 3)
	var neg := put_battlefield(1, "Phyrexian Negator")
	put_battlefield(0, "Prodigal Sorcerer")
	var lines := _play_until(ai, 3)
	return {"lines": lines, "neg": neg}


func test_the_sorcerer_pings_their_negator() -> void:
	var board := _pinger_board(true)
	assert_true(_has(board["lines"], "Prodigal Sorcerer"), str(board["lines"]))
	assert_lt(g.players[1].battlefield.size(), 4, "a permanent sacrificed: " + str(board["lines"]))
	assert_eq(g.players[1].life, 20, "not the face")


func test_off_arm_pings_the_face() -> void:
	_pinger_board(false)
	assert_eq(g.players[1].battlefield.size(), 4)
	assert_eq(g.players[1].life, 19)


func test_the_bolt_takes_three_permanents() -> void:
	var ai := _pilot(AiProfile.wizard())
	_lands(1, "Swamp", 3)
	put_battlefield(1, "Phyrexian Negator")
	put_battlefield(1, "Grizzly Bears")
	_lands(0, "Mountain", 1)
	var bolt := give_hand(0, "Lightning Bolt")
	var lines := _play_until(ai, 3)
	assert_eq(bolt.zone, Mtg.Zone.GRAVEYARD, str(lines))
	assert_eq(g.players[1].life, 20, "at the Negator, not the face")
	assert_eq(g.players[1].battlefield.size(), 2, "three of five permanents sacrificed")


func test_the_burn_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot(AiProfile.wizard())
		_lands(1, "Swamp", 3)
		put_battlefield(1, "Phyrexian Negator")
		put_battlefield(0, "Prodigal Sorcerer")
		if variant == 1:
			for card_name in ["Lightning Bolt", "Terror", "Giant Growth"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		answers.append(str(_play_until(ai, 3)))
		after_each()
	assert_eq(answers[0], answers[1])


# ---------------------------------------------------------------- blocks --

func _negator_attack(on: bool, life := 20) -> Dictionary:
	var ai := _pilot(AiProfile.wizard(), on)
	advance_to_step(Mtg.Step.MAIN1)
	_lands(1, "Swamp", 3)
	put_battlefield(1, "Llanowar Elves")
	var neg := put_battlefield(1, "Phyrexian Negator")
	var bears := put_battlefield(0, "Grizzly Bears")
	g.players[0].life = life
	var guard := 0
	while not (g.active_player == 1 and g.awaiting_attackers) and guard < 400:
		_advance_once()
		guard += 1
	assert_ok(g.declare_attackers(1, [neg.id]))
	var blocks := {}
	guard = 0
	while not g.game_over and guard < 300:
		guard += 1
		if g.current_step() >= Mtg.Step.COMBAT_END and g.stack.is_empty() and not g.awaiting_blockers:
			break
		if g.awaiting_blockers and g.block_chooser() == 0:
			ai.act(g)
			blocks = g.combat.blocks.duplicate()
			continue
		if g.priority_player == 0:
			if ai.act(g) == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return {"blocks": blocks, "bears": bears, "neg": neg}


func test_the_bears_stand_in_front_of_their_negator() -> void:
	var run := _negator_attack(true)
	assert_true((run["blocks"] as Dictionary).has((run["bears"] as CardInstance).id), str(run["blocks"]))
	assert_eq(g.players[1].battlefield.size(), 3, "two of five permanents sacrificed")
	assert_eq(g.players[0].life, 17, "three trample over the Bears")


func test_off_arm_takes_the_five() -> void:
	var run := _negator_attack(false)
	assert_true((run["blocks"] as Dictionary).is_empty(), str(run["blocks"]))
	assert_eq(g.players[0].life, 15)
	assert_eq(g.players[1].battlefield.size(), 5)


# -------------------------------------------------------- our own Negator --

func test_our_negator_waits_while_their_sorcerer_stands() -> void:
	var ai := _pilot(AiProfile.wizard())
	_lands(0, "Swamp", 3)
	var neg := give_hand(0, "Phyrexian Negator")
	put_battlefield(1, "Prodigal Sorcerer")
	_play_until(ai, 2)
	assert_eq(neg.zone, Mtg.Zone.HAND, "every ping would be a permanent of ours")


func test_our_negator_is_cast_without_a_gun_across() -> void:
	var ai := _pilot(AiProfile.wizard())
	_lands(0, "Swamp", 3)
	var neg := give_hand(0, "Phyrexian Negator")
	put_battlefield(1, "Grizzly Bears")
	_play_until(ai, 2)
	assert_eq(neg.zone, Mtg.Zone.BATTLEFIELD)


func test_off_arm_casts_into_the_sorcerer() -> void:
	var ai := _pilot(AiProfile.wizard(), false)
	_lands(0, "Swamp", 3)
	var neg := give_hand(0, "Phyrexian Negator")
	put_battlefield(1, "Prodigal Sorcerer")
	_play_until(ai, 2)
	assert_ne(neg.zone, Mtg.Zone.HAND)
