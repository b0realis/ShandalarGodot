extends GameTest
## ROUND 8, A PLAYER'S REPORT OF 2026-11-30, the computer's combat
## (engine/ai/combat_reads.gd): *"On the Magician difficulty level ... they
## never attack and pump with the 0/1 pumpable creatures such as Killer
## Bees and Carrion Ants."*
##
## THE BREATH ON EVERY RUNG. A creature of ours whose own ability pumps it
## for mana ("{G}: This creature gets +1/+1 until end of turn.") is judged,
## when an attack or a block is declared, at the size the mana we can
## spare for it reaches; the breaths are bought once the blocks are known —
## as many as the fight needs, or every spare one into an unblocked
## attacker — and never in a main phase for nothing. The Sorcerer and the
## Wizard have done this since 2026-09-09 ([member
## AiProfile.pumps_to_attack]); the Apprentice and the Magician now do it
## the plain way ([member AiProfile.breathes_plainly]): the same probe and
## the same purchase, without the burn save and the worn breath. Each
## beside its null arm: the knob off, and the gate ([member
## AiProfile.forecasts_tactics]) off.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")


func before_each() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), true)
	super()


func after_each() -> void:
	g = null


func after_all() -> void:
	CardPacks.set_enabled_many(CardPacks.available_ids(), false)


func _rungs() -> Array:
	var out := [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]
	for p in out: p.mistake_chance = 0.0
	return out


## The Magician as it was: the plain breath off.
func _null_knob() -> AiProfile:
	var p := AiProfile.magician()
	p.mistake_chance = 0.0
	p.breathes_plainly = false
	return p


## The Magician with the campaign's gate off.
func _null_gate() -> AiProfile:
	var p := AiProfile.magician()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


## One turn with the pilot in seat 0 — ours from the first main phase, or
## theirs whole. [param s]: field (ours), sick (ours, summoning sick),
## hand (ours), theirs, attack (theirs, declared on their turn),
## their_block (theirs name -> ours name, on our turn, if it attacked),
## life, their_life. Mana burn is ON (the default preset's rule). The
## lines the pilot spoke ("step: line"), the names it attacked or blocked
## with, every permanent by its name, and the highest power each body of
## ours reached.
func _turn(p: AiProfile, s: Dictionary, their_turn := false) -> Dictionary:
	before_each()
	g.rules.mana_burn = true
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	if their_turn:
		advance_to_next_turn()
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	var by_name := {}
	for n in s.get("field", []): by_name[n] = put_battlefield(0, n)
	for n in s.get("sick", []): by_name[n] = put_battlefield(0, n, true)
	for n in s.get("hand", []): by_name[n] = give_hand(0, n)
	var ids: Array = []
	for n in s.get("theirs", []): by_name["their " + n] = put_battlefield(1, n)
	for n in s.get("attack", []):
		by_name["their " + n] = put_battlefield(1, n)
		ids.append(by_name["their " + n].id)
	g.recalculate()
	var out := {"did": [], "at": by_name, "ai": ai, "attacked": [], "blocks": {}, "peak": {}}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 400:
		guard += 1
		for inst in g.players[0].battlefield:
			if inst.is_creature():
				out["peak"][inst.data.card_name] = maxi(int(out["peak"].get(inst.data.card_name, -99)), inst.cur_power)
		if g.awaiting_attackers:
			if g.active_player == 1: assert_ok(g.declare_attackers(1, ids))
			else:
				ai.act(g)
				if g.awaiting_attackers: assert_ok(g.declare_attackers(0, []))
				for id in g.combat.attackers: out["attacked"].append(g.find_instance(int(id)).data.card_name)
		elif g.awaiting_blockers:
			if g.active_player == 0:
				var plan := {}
				for n in s.get("their_block", {}):
					var target: CardInstance = by_name[String(s["their_block"][n])]
					if g.combat.attackers.has(target.id):
						plan[by_name["their " + n].id] = target.id
				assert_ok(g.declare_blockers(1, plan))
			else:
				ai.act(g)
				if g.awaiting_blockers: assert_ok(g.declare_blockers(0, {}))
				for id in g.combat.blocks:
					out["blocks"][g.find_instance(int(id)).data.card_name] = \
						g.find_instance(int(g.combat.blocks[id])).data.card_name
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["did"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	out["life"] = [g.players[0].life, g.players[1].life]
	out["won"] = g.game_over and g.winner == 0
	return out


## How many breaths of [param card_name] the pilot bought, and in which
## steps.
func _breaths(r: Dictionary, card_name: String) -> Array:
	var steps: Array = []
	for line in r["did"]:
		var text := String(line)
		if text.ends_with("pumps " + card_name) or text.ends_with("firebreathing on " + card_name) \
				or text.ends_with("activated " + card_name):
			steps.append(text.get_slice(":", 0))
	return steps


func _alive(inst: CardInstance) -> bool:
	return inst.zone == Mtg.Zone.BATTLEFIELD


func _tapped_lands(seat: int) -> int:
	var n := 0
	for inst in g.players[seat].battlefield:
		if inst.is_land() and inst.tapped:
			n += 1
	return n


func _say(p: AiProfile, r: Dictionary) -> String:
	return "%s: attacked %s blocks %s did %s life %s" % [p.profile_name, str(r["attacked"]),
		str(r["blocks"]), str(r["did"]), str(r["life"])]


# ----------------------------------------------------------- the pool --

## THE SWEEP: every creature of the pool whose own ability pumps its power
## for mana, untapped, read the way the pilot reads it — a [PumpEffect] on
## itself the reader prices whole, or a card-local breath the reader has a
## row for (Dragon Whelp's fuse). A toughness-only breath (Granite
## Gargoyle) buys no attack and is not one of them.
func test_the_pool_has_these_breathers() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(card_name)
		if data == null or not data.is_creature():
			continue
		for ability in data.activated_abilities:
			if ability.tap_cost or ability.cost == null:
				continue
			var intent := EffectIntent.read(ability.effects, card_name)
			var local := EffectIntent.card_local_pump(card_name)
			if (intent.pump_self and not intent.unknown and intent.pump_power > 0
					and intent.pump_toughness >= 0) or int(local.get("power", 0)) > 0:
				found.append(card_name)
				break
	found.sort()
	gut.p("breathers: %d %s" % [found.size(), str(found)])
	for card_name in ["Killer Bees", "Carrion Ants", "Frozen Shade", "Shivan Dragon",
			"Dragon Whelp", "Vampire Bats", "Fire Drake"]:
		assert_true(found.has(card_name), card_name)
	assert_false(found.has("Granite Gargoyle"))
	for p in _rungs():
		assert_true(COMBAT_READS.breathes(p), p.profile_name)
	assert_false(COMBAT_READS.breathes(_null_knob()))
	assert_false(COMBAT_READS.breathes(_null_gate()))


## THE LADDER: the plain breath on the two rungs below the full one, the
## full one above, so every preset reads it; the Lab can name both arms.
func test_the_ladder() -> void:
	assert_true(AiProfile.apprentice().breathes_plainly)
	assert_true(AiProfile.magician().breathes_plainly)
	assert_false(AiProfile.sorcerer().breathes_plainly, "the full reading reads it all")
	assert_false(AiProfile.wizard().breathes_plainly, "the full reading reads it all")
	for p in [AiProfile.apprentice(), AiProfile.magician(), AiProfile.sorcerer(), AiProfile.wizard()]:
		assert_true(COMBAT_READS.breathes(p), p.profile_name)
	var profile := AiProfile.magician()
	assert_eq(profile.apply_overrides("breathes_plainly=off"), "")
	assert_false(COMBAT_READS.breathes(profile))


# --------------------------------------------------------- the attack --

## The report's own board: Killer Bees behind three Forests, nothing over
## there. A 3/4 flier for the asking; every rung sends it and buys all
## three breaths once no block came — never in a main phase.
func test_the_bees_swing_into_an_empty_board() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"]})
		assert_true(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_eq(r["life"][1], 17, _say(p, r))
		assert_eq(r["life"][0], 20, p.profile_name + ": no mana burn")
		for step in _breaths(r, "Killer Bees"):
			assert_false(String(step).begins_with("MAIN"), p.profile_name + ": a breath in a main phase " + str(r["did"]))


func test_off_the_bees_stay_home() -> void:
	for p in [_null_knob(), _null_gate()]:
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"]})
		assert_false(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_eq(r["life"][1], 20, _say(p, r))
		assert_eq(_tapped_lands(0), 0, p.profile_name + ": the mana was never for anything")


## Carrion Ants behind four Swamps into an untapped Grizzly Bears: a 4/5
## for the asking, so it goes; blocked, it buys the two breaths that kill
## the Bears and live — not four.
func test_the_ants_buy_what_the_block_needs() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
			"theirs": ["Grizzly Bears"], "their_block": {"Grizzly Bears": "Carrion Ants"}})
		assert_true(r["attacked"].has("Carrion Ants"), _say(p, r))
		assert_false(_alive(r["at"]["their Grizzly Bears"]), _say(p, r))
		assert_true(_alive(r["at"]["Carrion Ants"]), _say(p, r))
		assert_eq(_breaths(r, "Carrion Ants").size(), 2, _say(p, r))
		assert_eq(r["life"][0], 20, p.profile_name + ": no mana burn")


## The same Ants unblocked: every spare Swamp is a point of damage.
func test_the_ants_unblocked_spend_every_spare_swamp() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
			"theirs": ["Grizzly Bears"]})
		assert_true(r["attacked"].has("Carrion Ants"), _say(p, r))
		assert_eq(r["life"][1], 16, _say(p, r))


## A flier into a ground board: nothing there can block it.
func test_the_bees_fly_over_a_ground_blocker() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"],
			"theirs": ["Grizzly Bears"]})
		assert_true(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_eq(r["life"][1], 17, _say(p, r))


## A flier that can block it: a 3/3 Phantom Monster dies to a 3/4 and
## does not kill it, so the Bees go, and blocked buy all three breaths.
func test_the_bees_beat_a_flier_that_blocks() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"],
			"theirs": ["Phantom Monster"], "their_block": {"Phantom Monster": "Killer Bees"}})
		assert_true(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_false(_alive(r["at"]["their Phantom Monster"]), _say(p, r))
		assert_true(_alive(r["at"]["Killer Bees"]), _say(p, r))


## A flier it cannot beat: a 4/4 Air Elemental kills a 3/4 and lives, so
## the Bees stay home — and the Forests are not spent in a main phase.
func test_the_bees_stay_home_from_a_flier_they_cannot_beat() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"],
			"theirs": ["Air Elemental"]})
		assert_false(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_eq(_breaths(r, "Killer Bees").size(), 0, _say(p, r))
		assert_eq(_tapped_lands(0), 0, _say(p, r))


## Their last three life: the three breaths are the game.
func test_the_breaths_are_lethal() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"],
			"theirs": ["Grizzly Bears"], "their_life": 3})
		assert_true(r["won"], _say(p, r))


## Summoning sick: no attack, and no breath for nothing.
func test_a_sick_pumper_is_left_alone() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Forest", "Forest", "Forest"], "sick": ["Killer Bees"]})
		assert_false(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_eq(_breaths(r, "Killer Bees").size(), 0, _say(p, r))
		assert_eq(_tapped_lands(0), 0, _say(p, r))


## The second main phase's cast is kept whole: Killer Bees behind four
## Forests with a Grizzly Bears in hand casts the Bears and breathes with
## the other two.
func test_the_cast_keeps_its_mana() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest", "Forest"],
			"hand": ["Grizzly Bears"]})
		assert_true(r["attacked"].has("Killer Bees"), _say(p, r))
		assert_true(_alive(r["at"]["Grizzly Bears"]), _say(p, r))
		assert_eq(r["life"][1], 18, _say(p, r))


## ONE POOL: two Carrion Ants behind four Swamps are not two 4/5s. Both
## go, and the four breaths between them land four.
func test_two_ants_share_the_pool() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Carrion Ants", "Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"]})
		assert_eq(r["life"][1], 16, _say(p, r))
		assert_eq(r["life"][0], 20, p.profile_name + ": no mana burn")


## A per-turn cap is counted at the cap: Vampire Bats ({B}: +1/+0, no more
## than twice each turn) behind four Swamps is a 2/1, and two Swamps stay.
func test_the_bats_breathe_to_their_cap() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Vampire Bats", "Swamp", "Swamp", "Swamp", "Swamp"]})
		assert_true(r["attacked"].has("Vampire Bats"), _say(p, r))
		assert_eq(r["life"][1], 18, _say(p, r))
		assert_eq(_tapped_lands(0), 2, _say(p, r))


## The held counterspell's mana is not a point of damage: Carrion Ants
## behind four Swamps and two Islands, a Counterspell in hand, breathes
## with the Swamps and keeps the Islands (the rungs that hold instants).
func test_the_counter_keeps_its_islands() -> void:
	for p in _rungs():
		if not p.holds_instants:
			continue
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp",
			"Island", "Island"], "hand": ["Counterspell"]})
		assert_true(r["attacked"].has("Carrion Ants"), _say(p, r))
		assert_eq(r["life"][1], 16, _say(p, r))
		assert_eq(_tapped_lands(0), 4, _say(p, r))


## THE CRACK-BACK: at five life, against two Hill Giants, the Ants that
## swings is the blocker that is not there when they swing back for six.
## A 4/5 for the asking is still a body the pilot needs at home, wherever
## the crack-back is read (the rungs that search it); and on every rung
## the pumpable body goes exactly when a printed Hill Giant would.
func test_the_ants_stay_home_for_the_crack_back() -> void:
	for p in _rungs():
		var board := {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
			"theirs": ["Hill Giant", "Hill Giant"], "life": 5}
		var r := _turn(p, board)
		var sent: bool = r["attacked"].has("Carrion Ants")
		if p.combat_search_nodes > 0:
			assert_false(sent, _say(p, r))
			assert_eq(_breaths(r, "Carrion Ants").size(), 0, _say(p, r))
		board["field"] = ["Hill Giant", "Swamp", "Swamp", "Swamp", "Swamp"]
		var printed := _turn(p, board)
		assert_eq(sent, printed["attacked"].has("Hill Giant"), _say(p, r) + " / " + _say(p, printed))


# -------------------------------------------------------- Dragon Whelp --

## The fourth breath sacrifices the Whelp at the end step: three and no
## more on a turn that does not end the game.
func test_the_whelp_breathes_three_times() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Dragon Whelp", "Mountain", "Mountain", "Mountain",
			"Mountain", "Mountain", "Mountain"]})
		assert_true(r["attacked"].has("Dragon Whelp"), _say(p, r))
		assert_true(_alive(r["at"]["Dragon Whelp"]), _say(p, r))
		assert_eq(r["life"][1], 15, _say(p, r))


## ...and the fourth when it is the game.
func test_the_whelp_lights_the_fuse_for_the_game() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Dragon Whelp", "Mountain", "Mountain", "Mountain",
			"Mountain", "Mountain", "Mountain"], "their_life": 6})
		assert_true(r["won"], _say(p, r))


# --------------------------------------------------------- the block --

## Their Hill Giant into our Carrion Ants behind four Swamps: block, and
## buy the three breaths that kill it and live.
func test_the_ants_block_and_win() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
			"attack": ["Hill Giant"]}, true)
		assert_eq(r["blocks"].get("Carrion Ants", ""), "Hill Giant", _say(p, r))
		assert_false(_alive(r["at"]["their Hill Giant"]), _say(p, r))
		assert_true(_alive(r["at"]["Carrion Ants"]), _say(p, r))
		assert_eq(r["life"][0], 20, _say(p, r))


## The same flier fight on their turn.
func test_the_bees_block_a_flier() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Killer Bees", "Forest", "Forest", "Forest"],
			"attack": ["Phantom Monster"]}, true)
		assert_eq(r["blocks"].get("Killer Bees", ""), "Phantom Monster", _say(p, r))
		assert_false(_alive(r["at"]["their Phantom Monster"]), _say(p, r))
		assert_true(_alive(r["at"]["Killer Bees"]), _say(p, r))


## Two Swamps make a 2/3, which neither kills a Hill Giant nor lives: at
## twenty life there is no block to make.
func test_no_block_the_mana_cannot_win() -> void:
	for p in _rungs():
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp"],
			"attack": ["Hill Giant"]}, true)
		assert_false(r["blocks"].has("Carrion Ants"), _say(p, r))
		assert_eq(r["life"][0], 17, _say(p, r))


func test_off_the_ants_watch_the_giant_go_past() -> void:
	for p in [_null_knob(), _null_gate()]:
		var r := _turn(p, {"field": ["Carrion Ants", "Swamp", "Swamp", "Swamp", "Swamp"],
			"attack": ["Hill Giant"]}, true)
		assert_false(r["blocks"].has("Carrion Ants"), _say(p, r))
		assert_eq(r["life"][0], 17, _say(p, r))



