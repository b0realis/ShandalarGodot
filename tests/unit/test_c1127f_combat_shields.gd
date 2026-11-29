extends GameTest
## ROUND 6, the computer's combat (engine/ai/combat_reads.gd):
##  3. THE BODY KEPT HOME UNDER A FLIP of our own permanents (Sands of
##     Time): untapped now, it is tapped through our next turn and their
##     turn after it — one block bought with two attacks and a block. It
##     attacks, unless the block it stays for is worth that.
##  4. "WHICH REGENERATION SHIELD?" (CR 616.1): the shield whose rider
##     grows the creature is used, a plain one is spent before one whose
##     rider costs us, and of two that cost the cheaper — read off the
##     labels the engine gives the shields.
## Each beside the gate's null arm ([member AiProfile.forecasts_tactics]
## off: the pilot as it was).

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const PLAIN := "Regenerate; nothing more"
const GROWS := "Regenerate; put a +1/+1 counter on it"
const SHRINKS := "Regenerate; put a -1/-1 counter on it"
const DRAWS := "Regenerate; opponent may draw"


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


## The pilot's attack in our first main phase (test_c1127e_combat_locks.gd's
## board): field (ours), tapped (theirs, tapped), table (on their side),
## life. The names that attacked.
func _attack(p: AiProfile, s: Dictionary) -> Array:
	before_each()
	var ai := AiPlayer.new(0, p)
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	g.players[0].life = int(s.get("life", 20))
	for n in s.get("field", []): put_battlefield(0, n)
	for n in s.get("tapped", []): put_battlefield(1, n).tapped = true
	for n in s.get("table", []): put_battlefield(1, n)
	g.recalculate()
	var out: Array = []
	var turn := g.turn_number
	var guard := 0
	while g.turn_number == turn and not g.game_over and guard < 200:
		guard += 1
		if g.awaiting_attackers:
			ai.act(g)
			for id in g.combat.attackers.keys(): out.append(g.find_instance(id).data.card_name)
			out.sort()
			return out
		elif g.priority_player == 0:
			if ai.act(g) == "": g.pass_priority(0)
		else:
			g.pass_priority(g.priority_player)
	return out


# --------------------------------------------------------------- the flip --

## Their tapped Wurm and Giant swing back for nine at our nine life: with
## no lock both of ours stay home to block. Under the flip a body kept
## home is tapped through our next turn and their attack after it, so the
## one whose block is not what keeps us alive attacks — and the other,
## without which the swing back is lethal, still stays.
func test_a_body_kept_home_under_the_flip_pays_two_turns() -> void:
	for field in [["Hill Giant", "Grizzly Bears"], ["Craw Wurm", "Grizzly Bears"]]:
		var board := {"field": field, "tapped": ["Craw Wurm", "Hill Giant"], "life": 9}
		var flipped := board.duplicate()
		flipped["table"] = ["Sands of Time"]
		for p in _rungs():
			if p.combat_search_nodes <= 0: continue   # the rungs that keep a blocker home at all
			assert_eq(_attack(p, board), [], p.profile_name + ": no lock, both block")
			assert_eq(_attack(p, flipped), [field[0]], p.profile_name + ": under the flip")
			assert_eq(_attack(_null(p), flipped), [], p.profile_name + ": gate off")


## The count behind it: what swings back, met by what stays home.
func test_the_crack_back_count() -> void:
	before_each()
	var ai := AiPlayer.new(0, AiProfile.wizard())
	g.set_agent(0, ai)
	advance_to_step(Mtg.Step.MAIN1)
	var giant := put_battlefield(0, "Hill Giant")
	var bears := put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Craw Wurm").tapped = true
	put_battlefield(1, "Hill Giant").tapped = true
	put_battlefield(1, "Grizzly Bears")   # untapped now: tapped at their upkeep, it swings at nobody
	put_battlefield(1, "Sands of Time")
	g.recalculate()
	assert_eq(COMBAT_READS._crack_back(g, ai, []), 0)
	assert_eq(COMBAT_READS._crack_back(g, ai, [giant.id]), 3)
	assert_eq(COMBAT_READS._crack_back(g, ai, [giant.id, bears.id]), 9)


# ------------------------------------------------------------ the shields --

func _taken() -> String:
	return "Regenerate; %s gains control of it" % g.players[1].player_name


func _ask(ai: AiPlayer, labels: Array, hint: int) -> int:
	var options: Array[String] = []
	for label in labels: options.append(String(label))
	return ai.answer_option(g, 0, RegenerationHold.PROMPT, options, hint)


func test_the_shield_is_chosen_by_its_rider() -> void:
	for p in _rungs():
		before_each()
		var ai := AiPlayer.new(0, p)
		g.set_agent(0, ai)
		var who: String = p.profile_name
		assert_eq(_ask(ai, [PLAIN, GROWS], 0), 1, who + ": the counter is taken")
		assert_eq(_ask(ai, [GROWS, PLAIN], 1), 0, who)
		assert_eq(_ask(ai, [SHRINKS, PLAIN], 0), 1, who + ": the plain one before a -1/-1 counter")
		assert_eq(_ask(ai, [_taken(), PLAIN], 0), 1, who + ": the plain one before the creature")
		assert_eq(_ask(ai, [DRAWS, PLAIN], 0), 1, who + ": the plain one before their card")
		assert_eq(_ask(ai, [_taken(), SHRINKS], 0), 1, who + ": a counter before the creature")
		assert_eq(_ask(ai, [_taken(), DRAWS], 0), 1, who + ": a card before the creature")
		assert_eq(_ask(ai, [SHRINKS, DRAWS, GROWS], 0), 2, who)
		# Our own name on the control rider costs nothing: as good as plain.
		var ours := "Regenerate; %s gains control of it" % g.players[0].player_name
		assert_eq(_ask(ai, [SHRINKS, ours], 0), 1, who)
		# Nothing tells them apart, or a label nobody reads: the hint.
		assert_eq(_ask(ai, [PLAIN, PLAIN], 1), 1, who)
		assert_eq(_ask(ai, [PLAIN, "Regenerate; something new"], 0), 0, who)
		var off := AiPlayer.new(0, _null(p))
		assert_eq(_ask(off, [_taken(), SHRINKS], 0), 0, who + ": gate off, the hint")


## A -1/-1 counter on a creature of one toughness is the creature: their
## card is the cheaper shield then.
func test_a_counter_that_kills_is_dearer_than_a_card() -> void:
	for p in _rungs():
		before_each()
		var ai := AiPlayer.new(0, p)
		g.set_agent(0, ai)
		var body := put_battlefield(0, "Drudge Skeletons")
		body.regeneration_shields = 2
		body.regeneration_draws = {0: {"rider": 1, "label": SHRINKS}, 1: {"beneficiary": 1, "controller": 0}}
		assert_eq(_ask(ai, [SHRINKS, DRAWS], 0), 1, p.profile_name)
		body.cur_toughness = 4   # a body that carries the counter: the counter, not their card
		assert_eq(_ask(ai, [SHRINKS, DRAWS], 1), 0, p.profile_name)


## Through the engine: two shields with riders and no plain one. The
## engine's default spends the first (the creature goes to them); the
## pilot spends the counter.
func test_destroy_spends_the_cheaper_shield() -> void:
	for p in _rungs():
		for gate in [true, false]:
			before_each()
			var ai := AiPlayer.new(0, p if gate else _null(p))
			g.set_agent(0, ai)
			var body := put_battlefield(0, "Craw Wurm")
			body.regeneration_shields = 2
			body.regeneration_draws = {0: {"rider": 1, "label": _taken()}, 1: {"rider": 2, "label": SHRINKS}}
			g.destroy(body)
			assert_eq(body.regeneration_shields, 1, p.profile_name)
			var left: Dictionary = body.regeneration_draws.get(0, {})
			assert_eq(String(left.get("label", "")), _taken() if gate else SHRINKS,
				"%s, gate %s: the shield left over" % [p.profile_name, gate])
