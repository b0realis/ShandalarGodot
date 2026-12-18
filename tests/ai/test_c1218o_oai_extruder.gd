extends GameTest
## EXTRUDER (campaign 2026-12-18, oai; Feature Ledger duel-104;
## engine/ai/outlet_picks.gd `extrude_option`, `feed_echo`, [member
## AiProfile.feeds_extruders]). "Sacrifice an artifact: Put a +1/+1 counter
## on target creature." Seat 0 is the computer (Wizard):
##  * an artifact their Shatter is about to destroy becomes a counter first;
##  * once blocks are known, a counter that wins the fight is bought with the
##    artifact that costs least;
##  * at their end step an artifact worth less than a counter becomes one —
##    never Extruder itself, never a mana source the hand needs;
##  * Extruder's own echo, let go, is turned into a counter on another body;
## each with its off arm (Extruder idles, as before), and the decision does
## not move with the opponent's hand or either library (docs/fair-play.md).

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


func _counters(pid: int) -> int:
	var n := 0
	for body in g.players[pid].battlefield:
		n += int(body.counters.get("+1/+1", 0))
	return n


func _has(lines: Array, words: String) -> bool:
	for line in lines:
		if String(line).contains(words):
			return true
	return false


# ------------------------------------------------------------- the knobs --

func test_a_bare_profile_keeps_it_off() -> void:
	assert_false(AiProfile.new().feeds_extruders)


func test_the_rungs_that_pay_a_sacrifice_carry_it() -> void:
	# Measured at the Sorcerer and the Wizard (ai_profile.gd); below them no
	# sacrifice is ever paid, so it could not fire.
	assert_false(AiProfile.apprentice().feeds_extruders)
	assert_false(AiProfile.magician().feeds_extruders)
	assert_true(AiProfile.sorcerer().feeds_extruders)
	assert_true(AiProfile.wizard().feeds_extruders)


# ---------------------------------------------------- the doomed artifact --

func _shatter_at(target: CardInstance) -> void:
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	var shatter := give_hand(1, "Shatter")
	g.players[1].mana_pool.add(Mtg.ManaColor.R, 2)
	assert_ok(g.cast_spell(1, shatter, [TargetRef.card(target)]))


func test_the_shattered_tome_becomes_a_counter() -> void:
	var ai := _pilot()
	put_battlefield(0, "Extruder")
	var tome := put_battlefield(0, "Jalum Tome")
	_shatter_at(tome)
	var lines := _settle(ai)
	assert_true(_has(lines, "Extruder"), str(lines))
	assert_eq(tome.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(_counters(0), 1, "the Tome's last use")


func test_off_arm_lets_the_tome_go_for_nothing() -> void:
	var ai := _pilot(false)
	put_battlefield(0, "Extruder")
	var tome := put_battlefield(0, "Jalum Tome")
	_shatter_at(tome)
	_settle(ai)
	assert_eq(tome.zone, Mtg.Zone.GRAVEYARD)
	assert_eq(_counters(0), 0)


func test_the_reading_ignores_their_hidden_zones() -> void:
	var answers: Array = []
	for variant in 2:
		before_each()
		var ai := _pilot()
		put_battlefield(0, "Extruder")
		var tome := put_battlefield(0, "Jalum Tome")
		_shatter_at(tome)
		if variant == 1:
			for card_name in ["Lightning Bolt", "Giant Growth", "Disenchant"]:
				give_hand(1, card_name)
			g.players[1].library.reverse()
			g.players[0].library.reverse()
		answers.append(str(_settle(ai)))
	assert_eq(answers[0], answers[1])


# ----------------------------------------------------------- the combat --

func _bears_fight() -> Dictionary:
	put_battlefield(0, "Extruder")
	var star := put_battlefield(0, "Iron Star")
	var ours := put_battlefield(0, "Grizzly Bears")
	var theirs := put_battlefield(1, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	advance_to_step(Mtg.Step.DECLARE_ATTACKERS)
	assert_ok(g.declare_attackers(1, [theirs.id]))
	advance_to_step(Mtg.Step.DECLARE_BLOCKERS)
	assert_ok(g.declare_blockers(0, {ours.id: theirs.id}))
	return {"star": star, "ours": ours, "theirs": theirs}


func _fight_out(ai: AiPlayer) -> Array:
	var lines: Array = []
	var guard := 0
	while g.current_step() == Mtg.Step.DECLARE_BLOCKERS and guard < 20:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	advance_to_step(Mtg.Step.COMBAT_END)
	return lines


func test_the_counter_wins_the_bears_fight() -> void:
	var ai := _pilot()
	var b := _bears_fight()
	var lines := _fight_out(ai)
	assert_true(_has(lines, "Extruder"), str(lines))
	assert_eq((b["star"] as CardInstance).zone, Mtg.Zone.GRAVEYARD, "the Iron Star paid")
	assert_eq((b["ours"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, "ours lives at 3/3")
	assert_eq((b["theirs"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)


func test_off_arm_trades_the_bears() -> void:
	var ai := _pilot(false)
	var b := _bears_fight()
	_fight_out(ai)
	assert_eq((b["star"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)
	assert_eq((b["ours"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)


# --------------------------------------------------------------- the sink --

## Their end step with [param extra] beside Extruder and a Grizzly Bears.
func _sink(ai: AiPlayer, extra: String) -> Dictionary:
	put_battlefield(0, "Extruder")
	put_battlefield(0, "Grizzly Bears")
	var spare: CardInstance = put_battlefield(0, extra) if extra != "" else null
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	advance_to_step(Mtg.Step.END)
	var lines: Array = []
	var guard := 0
	while g.current_step() == Mtg.Step.END and guard < 20:
		guard += 1
		if g.priority_player == 0:
			var line := ai.act(g)
			lines.append(line)
			if line == "":
				g.pass_priority(0)
			continue
		assert_ok(g.pass_priority(g.priority_player))
	return {"lines": lines, "spare": spare}


func test_a_spare_trinket_becomes_a_counter_at_their_end_step() -> void:
	var ai := _pilot()
	var out := _sink(ai, "Iron Star")
	assert_true(_has(out["lines"], "Extruder"), str(out["lines"]))
	assert_eq((out["spare"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)
	assert_eq(_counters(0), 1)


func test_off_arm_keeps_the_trinket() -> void:
	var ai := _pilot(false)
	var out := _sink(ai, "Iron Star")
	assert_eq((out["spare"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD)


func test_the_sol_ring_the_hand_needs_stays() -> void:
	var ai := _pilot()
	give_hand(0, "Craw Wurm")
	var out := _sink(ai, "Sol Ring")
	assert_eq((out["spare"] as CardInstance).zone, Mtg.Zone.BATTLEFIELD, str(out["lines"]))


func test_extruder_never_eats_itself_for_nothing() -> void:
	var ai := _pilot()
	var out := _sink(ai, "")
	assert_false(_has(out["lines"], "Extruder"), str(out["lines"]))
	assert_eq(_counters(0), 0)


# --------------------------------------------------------------- the echo --

func _echo_upkeep(ai: AiPlayer) -> Dictionary:
	var extruder := put_battlefield(0, "Extruder")
	var bears := put_battlefield(0, "Grizzly Bears")
	advance_to_step(Mtg.Step.MAIN1)
	advance_to_next_turn()   # their turn
	var guard := 0
	while not (g.active_player == 0 and not g.stack.is_empty()) and guard < 200:
		guard += 1
		_advance_once()
	assert_eq(g.current_step(), Mtg.Step.UPKEEP, "our upkeep, the echo on the stack")
	var lines := _settle(ai)
	return {"lines": lines, "extruder": extruder, "bears": bears}


func test_the_unpaid_echo_becomes_a_counter() -> void:
	var ai := _pilot()
	var out := _echo_upkeep(ai)   # no land: the {4} cannot be paid
	assert_true(_has(out["lines"], "Extruder"), str(out["lines"]))
	assert_eq((out["extruder"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)
	assert_eq(int((out["bears"] as CardInstance).counters.get("+1/+1", 0)), 1)


func test_off_arm_lets_the_echo_take_it() -> void:
	var ai := _pilot(false)
	var out := _echo_upkeep(ai)
	assert_eq((out["extruder"] as CardInstance).zone, Mtg.Zone.GRAVEYARD)
	assert_eq(int((out["bears"] as CardInstance).counters.get("+1/+1", 0)), 0)
