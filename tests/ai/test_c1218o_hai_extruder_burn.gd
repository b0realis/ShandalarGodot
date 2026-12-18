extends GameTest
## EXTRUDER AGAINST THEIR BURN (bug campaign 2026-12-18, hai-2 and hai-3;
## engine/ai/outlet_picks.gd `extrude_option`, `_stack_doom`, [member
## AiProfile.feeds_extruders]). Seat 0 is the computer (Wizard):
##  * a creature their burn on the stack kills that a regeneration in reach
##    saves is not "doomed": the Clay Statue is shielded, not fed to Extruder
##    (the switch off already shielded it);
##  * a creature their burn kills and one +1/+1 counter saves is saved with
##    the artifact that costs least — Extruder eats the Ornithopter and lives
##    through the Bolt rather than eating itself;
##  * never with Extruder itself while it is not doomed, and nothing when one
##    counter is not enough;
## each with its off arm, and the reading does not move with the opponent's
## hand or either library (docs/fair-play.md).

const PACKS := ["pack-10"]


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


func _pilot(on := true) -> AiPlayer:
	var profile := AiProfile.wizard()
	profile.mistake_chance = 0.0
	profile.develops_late = false
	profile.feeds_extruders = on
	var ai := AiPlayer.new(0, profile)
	g.set_agent(0, ai)
	return ai


## Seat 0 answers through [param ai] while the stack holds anything; the
## other seat passes. Returns the computer's lines.
func _settle(ai: AiPlayer) -> Array:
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


## Their Lightning Bolt on the stack at [param target], on their turn.
func _bolt_at(target: CardInstance) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # theirs
	var bolt := give_hand(1, "Lightning Bolt")
	g.players[1].mana_pool.add(Mtg.ManaColor.R, 1)
	assert_ok(g.cast_spell(1, bolt, [TargetRef.card(target)]))


func _has(lines: Array, words: String) -> bool:
	for line in lines:
		if String(line).contains(words):
			return true
	return false


func _plus(inst: CardInstance) -> int:
	return int(inst.counters.get("+1/+1", 0))


# ----------------------------------------------------- hai-2: the shield --

func _statue(ai: AiPlayer) -> Dictionary:
	var extruder := put_battlefield(0, "Extruder")
	var statue := put_battlefield(0, "Clay Statue")   # {2}: Regenerate
	put_battlefield(0, "Plains")
	put_battlefield(0, "Plains")
	_bolt_at(statue)
	return {"lines": _settle(ai), "extruder": extruder, "statue": statue}


func test_a_statue_with_its_shield_in_reach_is_shielded_not_fed() -> void:
	var out := _statue(_pilot())
	assert_false(_has(out["lines"], "activated Extruder"), str(out["lines"]))
	assert_eq((out["statue"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, "regenerated")


func test_off_arm_shields_the_statue() -> void:
	var out := _statue(_pilot(false))
	assert_eq((out["statue"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


# ------------------------------------------------ hai-3: the counter saves --

func test_extruder_eats_the_ornithopter_and_lives_through_the_bolt() -> void:
	var ai := _pilot()
	var extruder := put_battlefield(0, "Extruder")
	var thopter := put_battlefield(0, "Ornithopter")
	_bolt_at(extruder)
	var lines := _settle(ai)
	assert_eq(extruder.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(_plus(extruder), 1)
	assert_eq(thopter.zone, Mtg.Zone.GRAVEYARD)


func test_a_counter_saves_the_giant_from_the_bolt() -> void:
	var ai := _pilot()
	put_battlefield(0, "Extruder")
	var thopter := put_battlefield(0, "Ornithopter")
	var giant := put_battlefield(0, "Hill Giant")
	_bolt_at(giant)
	var lines := _settle(ai)
	assert_eq(giant.zone, Mtg.Zone.BATTLEFIELD, str(lines))
	assert_eq(_plus(giant), 1)
	assert_eq(thopter.zone, Mtg.Zone.GRAVEYARD)


func test_off_arm_lets_the_bolt_take_the_giant() -> void:
	var ai := _pilot(false)
	put_battlefield(0, "Extruder")
	put_battlefield(0, "Ornithopter")
	var giant := put_battlefield(0, "Hill Giant")
	_bolt_at(giant)
	_settle(ai)
	assert_eq(giant.zone, Mtg.Zone.GRAVEYARD)


func test_extruder_never_eats_itself_to_save_another() -> void:
	var ai := _pilot()
	var extruder := put_battlefield(0, "Extruder")
	var giant := put_battlefield(0, "Hill Giant")
	_bolt_at(giant)
	var lines := _settle(ai)
	assert_false(_has(lines, "activated Extruder"), str(lines))
	assert_eq(extruder.zone, Mtg.Zone.BATTLEFIELD)


func test_one_counter_short_is_no_save() -> void:
	var ai := _pilot()
	var extruder := put_battlefield(0, "Extruder")
	var thopter := put_battlefield(0, "Ornithopter")
	var bears := put_battlefield(0, "Grizzly Bears")   # 3/3 still dies to 3
	_bolt_at(bears)
	var lines := _settle(ai)
	assert_false(_has(lines, "activated Extruder"), str(lines))
	assert_eq(thopter.zone, Mtg.Zone.BATTLEFIELD)
	assert_eq(_plus(extruder), 0)


func test_the_save_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot()
		put_battlefield(0, "Extruder")
		put_battlefield(0, "Ornithopter")
		var giant := put_battlefield(0, "Hill Giant")
		_bolt_at(giant)
		if variant == 1:
			for card_name in ["Lightning Bolt", "Giant Growth", "Disenchant"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		answers.append(str(_settle(ai)))
	assert_eq(answers[0], answers[1])
