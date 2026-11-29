extends GameTest
## ROUND 5 OF THE PLAYER REPORT 2026-11-26, the computer's combat
## (engine/ai/combat_reads.gd), items 1 and 2:
##  1. THE SURPRISE BLOCKER an ability makes for one turn out of a card —
##     Sneak Attack (a creature card of our hand, lost at the end step) and
##     Apprentice Necromancer (aimed at a creature card of our graveyard,
##     itself the cost) — is made into their declared attack when the block
##     is worth what it costs, and not otherwise.
##  2. THE EVASION BOUGHT WITH THE BODY — "can't be blocked except by Walls
##     … sacrifice this creature at the next end step" (Varchild's
##     Crusader), "gains snow landwalk … return that creature to its
##     owner's hand at the next end step" (Barbarian Guides) — is bought
##     before our attack when the attack it opens ends the game or takes
##     half of what they have left, and not otherwise.
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off: the pilot as it was) or an unaffected control.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const SWAMPS3 := ["Swamp", "Swamp", "Swamp"]
const SWAMPS5 := ["Swamp", "Swamp", "Swamp", "Swamp", "Swamp"]
const MOUNTAINS := ["Mountain", "Mountain", "Mountain", "Mountain", "Mountain"]
const DECK := ["Mountain", "Mountain", "Mountain", "Mountain", "Mountain", "Mountain", "Mountain",
	"Mountain", "Mountain", "Mountain"]


func before_each() -> void:
	# One rebuild of the registry for the file, not ten for each board
	# (a no-op once the packs are on); switched off again in after_all.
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


## The rungs that pay a card of the graveyard as a cost at all
## ([member AiProfile.plays_engines], an older gate).
func _engine_rungs() -> Array:
	return _rungs().filter(func(p: AiProfile) -> bool: return p.plays_engines)


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


func _zone(pid: int, card_name: String, zone: int) -> CardInstance:
	var inst := give_hand(pid, card_name)
	g.players[pid].hand.erase(inst)
	if zone == Mtg.Zone.GRAVEYARD: g.players[pid].graveyard.append(inst)
	else: g.players[pid].library.append(inst)
	inst.zone = zone
	return inst


## One turn of the game with the pilot in seat 0. [param s]: field, grave,
## library, hand (ours); theirs (on the table), attack (theirs, declared
## on their turn); life. Ours from [param step], or theirs whole. What
## the pilot did, step by step, what attacked and blocked, and the end.
func _play(p: AiProfile, s: Dictionary, step: int, their_turn := false) -> Dictionary:
	before_each()
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	g.players[0].life = int(s.get("life", 20))
	g.players[1].life = int(s.get("their_life", 20))
	for n in s.get("field", []): put_battlefield(0, n)
	for n in s.get("grave", []): _zone(0, n, Mtg.Zone.GRAVEYARD)
	for n in s.get("library", []): _zone(0, n, Mtg.Zone.LIBRARY)
	if s.has("thin"):   # the last [code]thin[/code] cards of the library are all of it
		while g.players[0].library.size() > int(s["thin"]): g.players[0].library.pop_front()
	var ids: Array = []
	if their_turn:
		advance_to_step(Mtg.Step.MAIN1)
		advance_to_next_turn()
	for n in s.get("theirs", []): put_battlefield(1, n)
	for n in s.get("attack", []): ids.append(put_battlefield(1, n).id)
	for n in s.get("hand", []): give_hand(0, n)
	if not their_turn: advance_to_step(step)
	var out := {"did": [], "attacked": [], "blocks": [], "dead": 0}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			if g.active_player == 0:
				ai.act(g)
				for id in g.combat.attackers.keys(): out["attacked"].append(g.find_instance(id).data.card_name)
				out["attacked"].sort()
			else:
				assert_ok(g.declare_attackers(1, ids))
		elif g.awaiting_blockers:
			if g.active_player == 0: g.declare_blockers(1, {})
			else:
				ai.act(g)
				for b in g.combat.blocks:
					out["blocks"].append("%s>%s" % [g.find_instance(b).data.card_name,
						g.find_instance(int(g.combat.blocks[b])).data.card_name])
				out["blocks"].sort()
		elif g.priority_player == 0:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(0)
			elif line != "pass" and line != "played a land": out["did"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	for id in ids:
		if g.find_instance(id) == null or g.find_instance(id).zone != Mtg.Zone.BATTLEFIELD: out["dead"] += 1
	out["life"] = g.players[0].life
	out["their_life"] = g.players[1].life
	out["hand"] = g.players[0].hand.map(func(c: CardInstance) -> String: return c.data.card_name)
	out["exile"] = g.players[0].exile.map(func(c: CardInstance) -> String: return c.data.card_name)
	return out


func _did(out: Dictionary, what: String) -> String:
	for line in out["did"]:
		if String(line).contains(what): return String(line).get_slice(":", 0)
	return ""


const MAIN_1 := "First Main"
const ATTACKERS := "Declare Attackers"



func _line_of(card: String, index := 0) -> String:
	return CardRegistry.get_card(card).activated_abilities[index].text


# ----------------------------------------------- 1. the surprise blocker --

func _sneak(extra := {}) -> Dictionary:
	var s := {"field": MOUNTAINS + ["Sneak Attack"]}
	s.merge(extra, true)
	return s


func test_sneak_attack_makes_the_blocker_that_keeps_us_alive() -> void:
	for p in _rungs():
		var did := _play(p, _sneak({"hand": ["Hill Giant"], "attack": ["Craw Wurm"], "life": 6}), 0, true)
		assert_eq(_did(did, "Sneak Attack"), ATTACKERS, "%s: %s" % [p.profile_name, did])
		assert_eq(did["blocks"], ["Hill Giant>Craw Wurm"], p.profile_name)
		assert_eq([did["life"], did["hand"]], [6, []], p.profile_name)
	var was := _play(_null(), _sneak({"hand": ["Hill Giant"], "attack": ["Craw Wurm"], "life": 6}), 0, true)
	assert_eq(_did(was, "Sneak Attack"), "", "gate off")


## The hand card is lost: a chump at twenty life, a 3/3 for their 2/2, a
## flier it cannot block and no attack at all are not worth it.
func test_sneak_attack_spends_no_card_on_a_small_block() -> void:
	for p in _rungs():
		for attack in [[], ["Scryb Sprites"], ["Grizzly Bears"], ["Craw Wurm"]]:
			var did := _play(p, _sneak({"hand": ["Hill Giant"], "attack": attack}), 0, true)
			assert_eq(_did(did, "Sneak Attack"), "", "%s against %s: %s" % [p.profile_name, attack, did])
			assert_eq(did["hand"], ["Hill Giant"], p.profile_name)


## A flier it cannot block; two attackers, and the one block that keeps us alive.
func test_sneak_attack_reads_the_block_it_buys() -> void:
	for p in _rungs():
		var did := _play(p, _sneak({"hand": ["Craw Wurm"], "attack": ["Shivan Dragon"]}), 0, true)
		assert_eq(_did(did, "Sneak Attack"), "", "%s: a flier: %s" % [p.profile_name, did])
		did = _play(p, _sneak({"hand": ["Hill Giant"], "attack": ["Craw Wurm", "Craw Wurm"], "life": 12}), 0, true)
		assert_eq(_did(did, "Sneak Attack"), ATTACKERS, "%s: %s" % [p.profile_name, did])
		assert_eq(did["life"], 6, p.profile_name)


## The arrival of the body counts for the card: a Nekrataal that buries
## their attacker on its way in.
func test_an_arrival_trigger_counts_for_the_card() -> void:
	for p in _rungs():
		var did := _play(p, _sneak({"hand": ["Nekrataal"], "attack": ["Craw Wurm"]}), 0, true)
		assert_eq(_did(did, "Sneak Attack"), ATTACKERS, "%s: %s" % [p.profile_name, did])
		assert_eq(did["dead"], 1, p.profile_name)


func _necromancer(extra := {}) -> Dictionary:
	var s := {"field": SWAMPS3 + ["Apprentice Necromancer"], "grave": ["Craw Wurm"]}
	s.merge(extra, true)
	return s


## The rungs that pay a body as a cost at all ([member
## AiProfile.pays_sacrifices], an older gate).
func test_the_necromancer_raises_a_blocker() -> void:
	for p in _rungs():
		if not p.pays_sacrifices: continue
		var did := _play(p, _necromancer({"attack": ["Craw Wurm"], "life": 6}), 0, true)
		assert_eq(_did(did, "Apprentice Necromancer"), ATTACKERS, "%s: %s" % [p.profile_name, did])
		assert_eq(did["blocks"], ["Craw Wurm>Craw Wurm"], p.profile_name)
		assert_eq([did["dead"], did["life"]], [1, 6], p.profile_name)
	var was := _play(_null(), _necromancer({"attack": ["Craw Wurm"], "life": 6}), 0, true)
	assert_eq(_did(was, "Apprentice Necromancer"), "", "gate off")


func test_the_necromancer_is_not_spent_for_nothing() -> void:
	for p in _rungs():
		for attack in [[], ["Scryb Sprites"]]:
			var did := _play(p, _necromancer({"attack": attack}), 0, true)
			assert_eq(_did(did, "Apprentice Necromancer"), "", "%s against %s: %s" % [p.profile_name, attack, did])
		# A 1/1 raised before a Craw Wurm at twenty.
		var did := _play(p, _necromancer({"grave": ["Mons's Goblin Raiders"], "attack": ["Craw Wurm"]}), 0, true)
		assert_eq(_did(did, "Apprentice Necromancer"), "", "%s: %s" % [p.profile_name, did])
		# An empty graveyard.
		did = _play(p, _necromancer({"grave": [], "attack": ["Craw Wurm"], "life": 6}), 0, true)
		assert_eq(_did(did, "Apprentice Necromancer"), "", "%s: %s" % [p.profile_name, did])


# ------------------------------------- 2. the evasion bought with the body --

func test_the_shape_is_read_off_the_line() -> void:
	for card in ["Varchild's Crusader", "Barbarian Guides"]:
		assert_true(COMBAT_READS.evasion_line(_line_of(card)), "%s: %s" % [card, _line_of(card)])
	for card in ["Dark Maze", "Sneak Attack", "Apprentice Necromancer", "Zirilan of the Claw", "Rod of Ruin",
			"Joven's Tools", "Dwarven Pony", "Goblin Sappers", "Mishra's Factory", "Balduvian Dead"]:
		var data := CardRegistry.get_card(card)
		for index in data.activated_abilities.size():
			assert_false(COMBAT_READS.evasion_line(_line_of(card, index)), "%s: %s" % [card, _line_of(card, index)])


## THE SWEEP: every card of the pool with such an ability.
func test_the_pool_has_these_and_no_other() -> void:
	var found: Array = []
	for card_name in CardRegistry.all_names():
		var data := CardRegistry.get_card(card_name)
		for ability in data.activated_abilities:
			if COMBAT_READS.evasion_line(ability.text) and not found.has(card_name): found.append(card_name)
	found.sort()
	assert_eq(found, ["Barbarian Guides", "Varchild's Crusader"])


func test_the_crusader_goes_past_their_blocker_for_the_game() -> void:
	for p in _rungs():
		var did := _play(p, {"field": ["Varchild's Crusader"], "theirs": ["Hill Giant"], "their_life": 3}, Mtg.Step.MAIN1)
		assert_eq(_did(did, "Varchild's Crusader"), MAIN_1, "%s: %s" % [p.profile_name, did])
		assert_true(g.game_over and g.winner == 0, "%s: %s" % [p.profile_name, did])
		# ...and with the rest of the attack: a flier beside it, the Giant in the Crusader's way.
		did = _play(p, {"field": ["Varchild's Crusader", "Scryb Sprites"], "theirs": ["Hill Giant"], "their_life": 4}, Mtg.Step.MAIN1)
		assert_eq(_did(did, "Varchild's Crusader"), MAIN_1, "%s: %s" % [p.profile_name, did])
		assert_true(g.game_over and g.winner == 0, "%s: %s" % [p.profile_name, did])
	var was := _play(_null(), {"field": ["Varchild's Crusader"], "theirs": ["Hill Giant"], "their_life": 3}, Mtg.Step.MAIN1)
	assert_eq(_did(was, "Varchild's Crusader"), "", "gate off: never activated")


func test_the_crusader_is_not_thrown_away() -> void:
	for p in _rungs():
		# Three of twenty is no price for the body.
		var did := _play(p, {"field": ["Varchild's Crusader"], "theirs": ["Hill Giant"]}, Mtg.Step.MAIN1)
		assert_eq(_did(did, "Varchild's Crusader"), "", "%s: %s" % [p.profile_name, did])
		# A Wall still blocks it.
		did = _play(p, {"field": ["Varchild's Crusader"], "theirs": ["Wall of Stone"], "their_life": 3}, Mtg.Step.MAIN1)
		assert_eq(_did(did, "Varchild's Crusader"), "", "%s into a Wall: %s" % [p.profile_name, did])
		# Nothing to go past: the attack wins as it is, and the body stays.
		did = _play(p, {"field": ["Varchild's Crusader"], "their_life": 3}, Mtg.Step.MAIN1)
		assert_eq(_did(did, "Varchild's Crusader"), "", "%s, no blocker: %s" % [p.profile_name, did])
		assert_true(g.game_over and g.winner == 0, p.profile_name)
		# After combat, and in their turn.
		did = _play(p, {"field": ["Varchild's Crusader"], "theirs": ["Hill Giant"], "their_life": 3}, Mtg.Step.MAIN2)
		assert_eq(_did(did, "Varchild's Crusader"), "", "%s after combat: %s" % [p.profile_name, did])
		did = _play(p, {"field": ["Varchild's Crusader"], "attack": ["Hill Giant"], "their_life": 3}, 0, true)
		assert_eq(_did(did, "Varchild's Crusader"), "", "%s in their turn: %s" % [p.profile_name, did])


func _guides(extra := {}) -> Dictionary:
	var s := {"field": ["Mountain", "Mountain", "Mountain", "Barbarian Guides", "Craw Wurm"],
		"theirs": ["Snow-Covered Forest", "Hill Giant", "Hill Giant"]}
	s.merge(extra, true)
	return s


func test_the_guides_walk_a_body_past_their_blockers() -> void:
	for p in _rungs():
		var did := _play(p, _guides({"their_life": 6}), Mtg.Step.MAIN1)
		assert_eq(_did(did, "Barbarian Guides"), MAIN_1, "%s: %s" % [p.profile_name, did])
		assert_true(g.game_over and g.winner == 0, "%s: %s" % [p.profile_name, did])
		# Half of what they have left: the Wurm hits and is back in hand.
		did = _play(p, _guides({"their_life": 12}), Mtg.Step.MAIN1)
		assert_eq(_did(did, "Barbarian Guides"), MAIN_1, "%s: %s" % [p.profile_name, did])
		assert_eq([did["their_life"], did["hand"]], [6, ["Craw Wurm"]], "%s: %s" % [p.profile_name, did])
	var was := _play(_null(), _guides({"their_life": 6}), Mtg.Step.MAIN1)
	assert_eq(_did(was, "Barbarian Guides"), "", "gate off: never activated")


func test_the_guides_lead_nobody_nowhere() -> void:
	for p in _rungs():
		# Six of twenty.
		var did := _play(p, _guides(), Mtg.Step.MAIN1)
		assert_eq(_did(did, "Barbarian Guides"), "", "%s: %s" % [p.profile_name, did])
		# No snow land over there: the walk opens nothing.
		did = _play(p, _guides({"theirs": ["Forest", "Hill Giant"], "their_life": 6}), Mtg.Step.MAIN1)
		assert_eq(_did(did, "Barbarian Guides"), "", "%s, no snow land: %s" % [p.profile_name, did])
		# After combat.
		did = _play(p, _guides({"their_life": 6}), Mtg.Step.MAIN2)
		assert_eq(_did(did, "Barbarian Guides"), "", "%s after combat: %s" % [p.profile_name, did])
