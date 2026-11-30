extends GameTest
## THE PLAYER REPORT OF 2026-11-30 (on 0.70.18): *"Sometimes the AI won't
## swing for damage even though it's wide open (no creatures on my side)."*
## (engine/ai/attack_first.gd)
##
## The one wrong reason the probe found against a side with no creature: a
## card cast in the FIRST main phase whose cast or arrival takes our own
## attackers out of the attack — it taps them (Thundermare's "tap all
## other creatures"), forbids them (Evil Eye of Orms-by-Gore's "Non-Eye
## creatures you control can't attack", Moat), or a permanent of ours
## leaves when we cast it (Jackalope Herd's "When you cast a spell, return
## this creature to its owner's hand", Skittering Skirge's sacrifice), and
## the land drop that does the same (Glacial Chasm's "Creatures you control
## can't attack.").
## Cast after combat the same card costs nothing, so it waits for the
## second main phase — when the attack it would cost is bigger than the
## one it brings, and the mana for it is still there after the attackers
## have tapped; a land whose peace is ours alone waits while our attack is
## the bigger one, as Peacekeeper does. Each beside the gate's null arm ([member
## AiProfile.forecasts_tactics] off: the pilot as it was) and a board
## where casting first is right.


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


func _null(base: AiProfile = null) -> AiProfile:
	var p := base if base != null else AiProfile.wizard()
	p.mistake_chance = 0.0
	p.forecasts_tactics = false
	return p


## The pilot's whole turn from its first main phase, against a side with
## no creature. [param s]: field (ours), hand (ours), theirs (their
## permanents; tapped with "tapped"), life, their_life. [param seat] is
## the pilot's. Returns
## "attack" (the names declared, sorted), "lines" ("step: line" the pilot
## spoke), "life" (theirs at the end of the turn), "on" (our
## battlefield's names at the end of the turn), "dropped" (the step our
## land drop was made in, "" for none) and "hand" (ours at the end).
func _turn(p: AiProfile, s: Dictionary, seat := 0) -> Dictionary:
	super.before_each()   # a fresh table; the packs are already on
	var foe := 1 - seat
	if seat == 1:
		advance_to_next_turn()
	else:
		advance_to_step(Mtg.Step.MAIN1)
	var ai := AiPlayer.new(seat, p)
	g.set_agent(seat, ai)
	g.players[seat].life = int(s.get("life", 20))
	g.players[foe].life = int(s.get("their_life", 20))
	for n in s.get("field", []): put_battlefield(seat, n)
	for n in s.get("hand", []): give_hand(seat, n)
	for n in s.get("theirs", []): put_battlefield(foe, n).tapped = bool(s.get("tapped", false))
	g.recalculate()
	var out := {"attack": [], "lines": [], "life": 0, "on": [], "dropped": "", "hand": []}
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 300:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			for id in g.combat.attackers.keys(): out["attack"].append(g.find_instance(id).data.card_name)
			out["attack"].sort()
		elif g.awaiting_blockers:
			g.declare_blockers(foe, {})
		elif g.priority_player == seat:
			var at := Mtg.step_name(g.current_step())
			var line := ai.act(g)
			if line == "": g.pass_priority(seat)
			elif line == "played a land": out["dropped"] = at
			elif line != "pass": out["lines"].append("%s: %s" % [at, line])
		else:
			g.pass_priority(g.priority_player)
	out["life"] = g.players[foe].life
	for inst in g.players[seat].battlefield:
		if not inst.is_land(): out["on"].append(inst.data.card_name)
	out["on"].sort()
	for inst in g.players[seat].hand: out["hand"].append(inst.data.card_name)
	return out


func _cast_in(r: Dictionary, card_name: String) -> String:
	for line in r["lines"]:
		if String(line).contains("cast " + card_name):
			return String(line).get_slice(":", 0)
	return ""


func _lands(land: String, n: int) -> Array:
	var out: Array = []
	for i in n: out.append(land)
	return out


# ------------------------------------------------- the arrival that taps --

## Three bodies and seven damage against a Thundermare's five: the team
## swings, and the Thundermare comes down after combat.
func test_a_tap_all_arrival_waits_for_the_attack() -> void:
	var board := {"field": ["Grizzly Bears", "Grizzly Bears", "Hill Giant"] + _lands("Mountain", 6),
		"hand": ["Thundermare"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Grizzly Bears", "Grizzly Bears", "Hill Giant"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(r["life"], 13, p.profile_name)
		assert_eq(_cast_in(r, "Thundermare"), "Second Main", p.profile_name + ": " + str(r["lines"]))
	var off := _turn(_null(), board)
	assert_eq(off["attack"], ["Thundermare"], "gate off: cast first, the team tapped")
	assert_eq(_cast_in(off, "Thundermare"), "First Main", "gate off")


## One bear's two against the Thundermare's five, haste: casting first is
## the bigger attack, and it is still made.
func test_a_tap_all_arrival_that_is_the_bigger_attack_comes_first() -> void:
	var board := {"field": ["Grizzly Bears"] + _lands("Mountain", 6), "hand": ["Thundermare"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Thundermare"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(_cast_in(r, "Thundermare"), "First Main", p.profile_name)
		assert_eq(r["life"], 15, p.profile_name)


## The pilot in the second seat reads the same.
func test_the_second_seat_reads_the_same() -> void:
	var board := {"field": ["Grizzly Bears", "Grizzly Bears", "Hill Giant"] + _lands("Mountain", 6),
		"hand": ["Thundermare"]}
	var r := _turn(AiProfile.wizard(), board, 1)
	assert_eq(r["attack"], ["Grizzly Bears", "Grizzly Bears", "Hill Giant"], str(r["lines"]))
	assert_eq(_cast_in(r, "Thundermare"), "Second Main", str(r["lines"]))


# ---------------------------------------------- the static that forbids --

# ------------------------------------------- the land drop that forbids --

## "Creatures you control can't attack." on a land, against a side with no
## creature: a peace of our own while ours is the only attack — the land
## stays in hand and the team swings.
func test_a_land_whose_peace_is_ours_waits_while_we_attack() -> void:
	var board := {"field": ["Grizzly Bears", "Hill Giant"] + _lands("Plains", 3), "hand": ["Glacial Chasm"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Grizzly Bears", "Hill Giant"], p.profile_name + ": " + str(r))
		assert_eq(r["dropped"], "", p.profile_name + ": not played")
		assert_true((r["hand"] as Array).has("Glacial Chasm"), p.profile_name)
	var off := _turn(_null(), board)
	assert_eq(off["dropped"], "First Main", "gate off: played first")
	assert_eq(off["attack"], [], "gate off: and nothing attacks")


## Their attack is the bigger one (a tapped Craw Wurm untaps for it): the
## peace is wanted — after our bear has swung into the open table.
func test_a_wanted_peace_comes_after_the_attack() -> void:
	var board := {"field": ["Grizzly Bears"] + _lands("Plains", 3), "hand": ["Glacial Chasm"],
		"theirs": ["Craw Wurm"], "tapped": true}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Grizzly Bears"], p.profile_name + ": " + str(r))
		assert_eq(r["dropped"], "Second Main", p.profile_name + ": " + str(r))


## "Non-Eye creatures you control can't attack": the bear swings first.
func test_a_static_that_stops_our_attack_waits() -> void:
	var board := {"field": ["Grizzly Bears"] + _lands("Swamp", 5), "hand": ["Evil Eye of Orms-by-Gore"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Grizzly Bears"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(_cast_in(r, "Evil Eye of Orms-by-Gore"), "Second Main", p.profile_name + ": " + str(r["lines"]))
		assert_true((r["on"] as Array).has("Evil Eye of Orms-by-Gore"), p.profile_name + ": still cast")
	var off := _turn(_null(), board)
	assert_eq(off["attack"], [], "gate off: the Eye first, no attack")


## The same Eye with no attack of ours to cost — no creature on our side —
## is cast when it always was.
func test_a_static_that_costs_no_attack_comes_when_it_did() -> void:
	var board := {"field": _lands("Swamp", 5), "hand": ["Evil Eye of Orms-by-Gore"]}
	for p in _rungs():
		var r := _turn(p, board)
		var off := _turn(_null(p), board)
		assert_eq(_cast_in(r, "Evil Eye of Orms-by-Gore"), "First Main", p.profile_name + ": " + str(r["lines"]))
		assert_eq(_cast_in(off, "Evil Eye of Orms-by-Gore"), "First Main", p.profile_name + ": gate off")


# --------------------------------------------- the cast that loses a body --

## "When you cast a spell, return this creature to its owner's hand": the
## Herd swings for four, then the bear is cast and the Herd goes home.
func test_a_body_that_leaves_on_our_cast_attacks_first() -> void:
	var board := {"field": ["Jackalope Herd"] + _lands("Forest", 2), "hand": ["Grizzly Bears"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Jackalope Herd"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(r["life"], 16, p.profile_name)
		assert_eq(_cast_in(r, "Grizzly Bears"), "Second Main", p.profile_name + ": " + str(r["lines"]))
	var off := _turn(_null(), board)
	assert_eq(off["attack"], [], "gate off: the bear first, the Herd bounced")


## "When you cast a creature spell, sacrifice this creature": the Skirge's
## three in the air first. A spell that is no creature spell costs it
## nothing, and is cast when it always was.
func test_a_body_sacrificed_to_our_cast_attacks_first() -> void:
	var board := {"field": ["Skittering Skirge"] + _lands("Swamp", 2) + ["Forest"], "hand": ["Grizzly Bears"]}
	for p in _rungs():
		var r := _turn(p, board)
		assert_eq(r["attack"], ["Skittering Skirge"], p.profile_name + ": " + str(r["lines"]))
		assert_eq(_cast_in(r, "Grizzly Bears"), "Second Main", p.profile_name + ": " + str(r["lines"]))


## The bear is paid for by the Elves, and the Elves are an attacker: after
## combat there is no mana for it, so the old order stands.
func test_no_wait_when_the_mana_attacks_too() -> void:
	var board := {"field": ["Jackalope Herd", "Llanowar Elves", "Forest"], "hand": ["Grizzly Bears"]}
	for p in _rungs():
		var r := _turn(p, board)
		var off := _turn(_null(p), board)
		assert_eq(_cast_in(r, "Grizzly Bears"), _cast_in(off, "Grizzly Bears"), p.profile_name + ": " + str(r["lines"]))
		assert_eq(r["attack"], off["attack"], p.profile_name)
