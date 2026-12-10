extends RefCounted
## THE URZA BLOCK'S CARDS THE COMPUTER PLAYED POORLY (AI campaign
## 2026-12-10, fcards2) — docs/pack-10-urza-block.md, "Known AI limits".
## Static functions in the shape of the other expansion modules; each is
## gated by its own [AiProfile] switch and answers as if it were absent
## when the switch is off (the pilot then plays exactly as before):
##  * FEND OFF ([member AiProfile.fends_combat_damage], [method fend_off]):
##    a spell whose only effect prevents the combat damage ONE target
##    creature deals (Fend Off, Warning) — read as a Fog with no target
##    before, and so never cast — once blocks are declared, on the
##    opponent's creature whose damage costs us the most.
##  * OKK'S BLOCKS ([member AiProfile.blocks_with_companions], [method
##    settle_companions]): "can't block unless a creature with greater
##    power also blocks" (CR 509.1b). The planners read the restriction as
##    met whenever ANY bigger body could block, put the cheap 4/4 on an
##    attacker, and the declaration's repair then trimmed it — leaving that
##    attacker unblocked, lethal or not.
##  * SERRA'S HYMN DIVIDED ([member AiProfile.splits_prevention], [method
##    hymn_split], from UrzaTactics.hymn_cash): "divided as you choose"
##    (CR 601.2d) split between the creatures of ours that die at once.
##  * A DISCARD INTO AN EMPTY HAND ([member AiProfile.holds_empty_discards],
##    [method discard_hold]): Hymn to Tourach held while it has nothing to
##    take.
##  * DONATE ([member AiProfile.weighs_gifts], [method gift_value], from
##    UrzaSpells.donate): the gift weighed on both sides of the table.
## Reads the public board, the stack, life totals and the pilot's own hand
## only (docs/fair-play.md): every damage outcome is the engine's own
## forecast of the declared combat or the damage spell on top
## ([method MtgGame.forecast_damage], public by construction). No card is
## named; each reading is of a typed effect, a companion entry, or a
## printed upkeep line.

const HOMELANDS_TACTICS := preload("res://engine/ai/homelands_tactics.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")

## The least a Fend Off must buy beyond the card it spends (the combat
## moment's bar, [constant ShrinkReads.INSTANT_BAR]).
const FEND_BAR := 2.0
## How many upkeeps a gift's toll is counted over ([constant
## UrzaSpells.GIFT_TURNS]).
const GIFT_TURNS := 3
## A point of mana an escape spends at each upkeep, on the pilot's scale.
const ESCAPE_MANA := 0.5
## The game, on the pilot's scale ([constant AiPlayer.LETHAL_WORTH]).
const LETHAL_WORTH := 1000.0
## The words of a toll whose escape is another creature of its controller
## ("sacrifice a creature other than this creature. If you can't, ...").
const FEED_WORDS := "sacrifice a creature other than"


# ================================================================ Fend Off --

## Is [param data] a FEND: a spell whose every effect prevents the combat
## damage one target creature DEALS this turn ([PreventCombatDamageEffect]'s
## targeted form; Maze of Ith's "dealt to it" half is not asked for)?
## False with [member AiProfile.fends_combat_damage] off.
static func fends(pilot, data: CardData) -> bool:
	if not pilot.profile.fends_combat_damage or data.spell_effects.is_empty() or data.is_modal():
		return false
	for e in data.spell_effects:
		if not (e is PreventCombatDamageEffect) or e.target_spec == null:
			return false
		var fend := e as PreventCombatDamageEffect
		if not fend.targeted_mode or not fend.prevent_dealt:
			return false
	return true


## FEND OFF, asked by [method UrzaSpells.respond] in a combat whose blocks
## are declared (the stack empty): the opponent's creature in combat — their
## attacker, or their blocker of our attacker — whose combat damage
## prevented saves us the most, read off the damage forecast with and
## without it ([method HomelandsTactics.swing]: our life, theirs, the bodies
## that live). Cast when that beats the card itself (the cycling it would
## otherwise be), by [constant FEND_BAR] at least. "" when nothing is cast.
static func fend_off(g: MtgGame, pilot, inst: CardInstance) -> String:
	var pid: int = pilot.pid
	if g.combat_damage_prevented or g.combat.attackers.is_empty():
		return ""
	var e: EffectBase = inst.data.spell_effects[0]
	var bodies: Array[CardInstance] = []
	for id in g.combat.attackers:
		bodies.append(g.find_instance(int(id)))
	for id in g.combat.blocks:
		bodies.append(g.find_instance(int(id)))
	var before := g.forecast_damage(true)
	var best := {}
	for body in bodies:
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD or body.controller_id == pid \
				or body.cur_power <= 0 or body.cur_prevent_combat_damage_dealt:
			continue
		var ref := TargetRef.card(body)
		if not g.target_legal_at(e.target_spec, ref, inst, 0):
			continue
		var nested := g.undo_log != null
		var mark := g.make_mark()
		g.continuous.add_until_eot_combat_prevention(body.id, true, false)
		g.recalculate()
		var after := g.forecast_damage(true)
		g.unmake_to(mark)
		if not nested:
			g.end_search()
		var value: float = HOMELANDS_TACTICS.swing(g, pilot, before, after)
		if value > float(best.get("value", 0.0)) + 0.000001:
			best = {"value": value, "target": body}
	var bar := maxf(FEND_BAR, Evaluator.card_value(inst.data))
	if best.is_empty() or float(best["value"]) <= bar:
		return ""
	var target: CardInstance = best["target"]
	return pilot._cast_response(g, inst, [TargetRef.card(target)], 0,
		"cast %s on %s" % [inst.data.card_name, target.data.card_name])


# ============================================================ Okk's blocks --

## THE COMPANION SETTLED, right after the block plan is made ([method
## AiPlayer._declare_blocks], before every later pass): [param plan]
## (blocker id -> attacker id) for [param attackers], drawn from [param
## free], made legal for its companion-bound bodies (CR 509.1b) before the
## repair ([method CombatDeclaration._trim_block_companions]) can trim them
## and leave their attackers unblocked.
##  1. A bound blocker whose companion the plan lacks is given one: a free,
##     unplanned body its predicate accepts that LIVES through the attacker
##     it meets — the bound body's own attacker first (a double block),
##     else an unblocked one, else any — the cheapest such body.
##  2. When none can, the plan is made again without that body — the plan
##     the computer makes when it is not there, never a worse one.
##  3. A bound body the plan left out joins, when the plan holds its
##     companion, an attacker it blocks and lives through: an unblocked one
##     (its damage stopped), or one its band then kills.
## The very same [param plan] comes back with the switch off and on every
## board without a companion-bound body.
static func settle_companions(g: MtgGame, pilot, attackers: Array[CardInstance],
		free: Array[CardInstance], plan: Dictionary) -> Dictionary:
	if not pilot.profile.blocks_with_companions:
		return plan
	var bound: Array[CardInstance] = []
	for body in free:
		if not body.cur_block_companion.is_empty():
			bound.append(body)
	if bound.is_empty():
		return plan
	var out := plan.duplicate(true)
	var excluded: Array[CardInstance] = []
	for _round in bound.size() + 1:
		var lacking: Array[CardInstance] = []
		for body in bound:
			if not out.has(body.id) or excluded.has(body):
				continue
			if CombatState.companion_missing(body, _planned(g, out), true) == "":
				continue
			if not _supply_companion(g, pilot, attackers, free, out, body):
				lacking.append(body)
		if lacking.is_empty():
			break
		excluded.append_array(lacking)
		var rest: Array[CardInstance] = []
		for body in free:
			if not excluded.has(body):
				rest.append(body)
		var used: Array[int] = []
		out = pilot._block_choice_once_pumped(g, attackers, rest, used) \
			if COMBAT_READS.breathes(pilot.profile) else pilot._block_choice(g, attackers, rest, used)
	for body in bound:
		if not out.has(body.id):
			_join(g, pilot, attackers, out, body)
	return out


## The bodies [param plan] declares as blockers.
static func _planned(g: MtgGame, plan: Dictionary) -> Array:
	var out: Array = []
	for id in plan:
		var body := g.find_instance(int(id))
		if body != null:
			out.append(body)
	return out


## The attacker ids [param plan] gives blocker [param id].
static func _targets_of(plan: Dictionary, id: int) -> Array:
	if not plan.has(id):
		return []
	var value: Variant = plan[id]
	return (value as Array).duplicate() if value is Array else [int(value)]


## Is [param attacker] met by any blocker of [param plan]?
static func _blocked_in(plan: Dictionary, attacker: CardInstance) -> bool:
	for id in plan:
		if _targets_of(plan, int(id)).has(attacker.id):
			return true
	return false


## May one more blocker meet [param attacker] — its own cap and the
## table's ([member MtgGame.max_blockers])?
static func _room(g: MtgGame, plan: Dictionary, attacker: CardInstance) -> bool:
	if g.max_blockers > 0 and plan.size() >= g.max_blockers:
		return false
	if attacker.cur_max_blockers > 0:
		var n := 0
		for id in plan:
			if _targets_of(plan, int(id)).has(attacker.id):
				n += 1
		if n >= attacker.cur_max_blockers:
			return false
	return true


## Step 1 of [method settle_companions]: a companion for [param body]
## written into [param plan], or false.
static func _supply_companion(g: MtgGame, pilot, attackers: Array[CardInstance],
		free: Array[CardInstance], plan: Dictionary, body: CardInstance) -> bool:
	var own: Array = _targets_of(plan, body.id)
	var declared := _planned(g, plan)
	var best: CardInstance = null
	var best_attacker: CardInstance = null
	var best_rank := INF
	for other in free:
		if other == body or plan.has(other.id) or not other.cur_block_companion.is_empty():
			continue
		if CombatState.companion_missing(body, declared + [other], true) != "":
			continue   # its predicate does not accept this one
		var worth := Evaluator.permanent_value(other, pilot.profile)
		for attacker in attackers:
			if CombatState.block_illegality(g, other, attacker, pilot.pid) != "" \
					or not _room(g, plan, attacker) or pilot._dies_to(g, other, attacker):
				continue
			# Its own attacker first, then one nobody meets, then any.
			var tier := 0 if own.has(attacker.id) else (1 if not _blocked_in(plan, attacker) else 2)
			var rank := float(tier) * 1000.0 + worth
			if rank < best_rank:
				best_rank = rank
				best = other
				best_attacker = attacker
	if best == null:
		return false
	plan[best.id] = best_attacker.id
	return true


## Step 3 of [method settle_companions]: [param body], left out of [param
## plan], joins it where it blocks and lives — when the plan holds its
## companion.
static func _join(g: MtgGame, pilot, attackers: Array[CardInstance], plan: Dictionary,
		body: CardInstance) -> void:
	if CombatState.companion_missing(body, _planned(g, plan), true) != "":
		return
	var pick: CardInstance = null
	var pick_rank := -INF
	for attacker in attackers:
		if attacker.cur_power <= 0 and not pilot._dies_to(g, attacker, body):
			continue
		if CombatState.block_illegality(g, body, attacker, pilot.pid) != "" \
				or not _room(g, plan, attacker) or pilot._dies_to(g, body, attacker):
			continue
		var rank := -1.0
		if not _blocked_in(plan, attacker):
			rank = float(attacker.cur_power) + (Evaluator.permanent_value(attacker, pilot.profile)
				if pilot._dies_to(g, attacker, body) else 0.0)
		else:
			var band: Array[CardInstance] = []
			for id in plan:
				if _targets_of(plan, int(id)).has(attacker.id):
					var mate := g.find_instance(int(id))
					if mate != null:
						band.append(mate)
			if pilot._band_kills(g, attacker, band):
				continue
			band.append(body)
			if not pilot._band_kills(g, attacker, band):
				continue
			rank = Evaluator.permanent_value(attacker, pilot.profile)
		if rank > pick_rank:
			pick_rank = rank
			pick = attacker
	if pick != null:
		plan[body.id] = pick.id


# ======================================================= Serra's Hymn split --

## SERRA'S HYMN DIVIDED, asked by [method UrzaTactics.hymn_cash] with its
## own forecast [param before] (the damage spell on top when [param top], or
## the declared combat): each creature of ours that dies in it gets the least
## share of the X that saves it (asked of the forecast itself, so first
## strike, trample and deathtouch are the engine's), a 0/1 knapsack over
## [param x] keeps the set worth most, and what is left shields our own
## life when it takes damage — or rides on a chosen share. Every target at
## least one point, the shares adding to X (CR 601.2d). The split is
## forecast whole and priced as the single-target answer is ([method
## HomelandsTactics.swing]); {} when it names fewer than two targets.
static func hymn_split(g: MtgGame, pilot, s: CardInstance, e: EffectBase, x: int,
		top: bool, before: Dictionary) -> Dictionary:
	if not pilot.profile.splits_prevention or x < 2 or e.target_spec == null:
		return {}
	var pid: int = pilot.pid
	var me: TargetRef = null
	var rows: Array = []
	for ref in e.target_spec.legal_targets(g, s):
		if ref.is_player:
			if ref.player_id == pid:
				me = ref
			continue
		var body := g.find_instance(ref.instance_id)
		if body == null or body.controller_id != pid or (before["alive"] as Dictionary).has(body.id):
			continue
		# The combat waves count what lands on each body; a spell's damage
		# is not counted (0), and the search then starts from one point.
		var hit := int((before["incoming"] as Dictionary).get(body.id, 0))
		var need := _share_that_saves(g, body, hit, x, top)
		if need > 0:
			rows.append({"ref": ref, "need": need, "worth": maxf(float(pilot._own_value(g, body)), 0.0)})
	var lost := 0
	if me != null:
		lost = maxi(g.players[pid].life - int((before["life"] as Array)[pid]), 0)
	if rows.is_empty() or (rows.size() < 2 and lost <= 0):
		return {}
	# Our life as an item too when the forecast kills us: the points that
	# keep us at one or more.
	var life_need := 0
	if lost > 0 and int((before["life"] as Array)[pid]) <= 0:
		life_need = 1 - int((before["life"] as Array)[pid])
		if life_need <= x:
			rows.append({"ref": me, "need": life_need, "worth": LETHAL_WORTH})
	var chosen := _knapsack(rows, x)
	if chosen.is_empty():
		return {}
	var shares: Array = []
	var spent := 0
	var on_me := -1
	for index in chosen:
		var row: Dictionary = rows[index]
		shares.append([row["ref"], int(row["need"])])
		spent += int(row["need"])
		if (row["ref"] as TargetRef).is_player:
			on_me = shares.size() - 1
	var left := x - spent
	if left > 0:
		if me != null and lost > 0:
			if on_me < 0:
				shares.append([me, 0])
				on_me = shares.size() - 1
			shares[on_me][1] = int(shares[on_me][1]) + left
		else:
			shares[0][1] = int(shares[0][1]) + left
	if shares.size() < 2:
		return {}
	var targets: Array = []
	var nested := g.undo_log != null
	var mark := g.make_mark()
	for share in shares:
		var ref: TargetRef = share[0]
		targets.append(ref.with_amount(int(share[1])))
		_add_shield(g, ref, int(share[1]))
	var after := g.forecast_damage(true, top)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	var value: float = HOMELANDS_TACTICS.swing(g, pilot, before, after)
	if value <= 0.0:
		return {}
	return {"value": value, "targets": targets}


## The least share of at most [param most] points that keeps [param body]
## alive in the forecast, or 0 when none does (it dies of something no
## prevention reaches). [param hit]: the combat damage the forecast saw
## land on it (0: unknown), where the search starts.
static func _share_that_saves(g: MtgGame, body: CardInstance, hit: int, most: int, top: bool) -> int:
	var guess := 1
	if hit > 0 and body.cur_toughness > 0:
		guess = maxi(1, body.damage + hit - body.cur_toughness + 1)
	for k in range(mini(guess, most), most + 1):
		var nested := g.undo_log != null
		var mark := g.make_mark()
		_add_shield(g, TargetRef.card(body), k)
		var after := g.forecast_damage(true, top)
		g.unmake_to(mark)
		if not nested:
			g.end_search()
		if (after["alive"] as Dictionary).has(body.id):
			return k
	return 0


## A prevention shield of [param points] on [param ref], under the journal
## the caller holds (the same pools the Hymn's own resolution fills).
static func _add_shield(g: MtgGame, ref: TargetRef, points: int) -> void:
	var object: Object = g.players[ref.player_id] if ref.is_player else g.find_instance(ref.instance_id)
	var property := &"damage_prevention" if ref.is_player else &"prevention"
	g._rec(object, property)
	object.set(property, int(object.get(property)) + points)


## The row indices a 0/1 knapsack of capacity [param capacity] keeps
## (weight "need", value "worth"), the most worth first; ties keep the
## earlier rows (a deterministic answer).
static func _knapsack(rows: Array, capacity: int) -> Array:
	var best: Array = []   # best[c] = [worth, [indices]]
	for c in capacity + 1:
		best.append([0.0, []])
	for index in rows.size():
		var need := int(rows[index]["need"])
		var worth := float(rows[index]["worth"])
		if worth <= 0.0:
			continue
		for c in range(capacity, need - 1, -1):
			var with: float = float(best[c - need][0]) + worth
			if with > float(best[c][0]) + 0.000001:
				var picked: Array = (best[c - need][1] as Array).duplicate()
				picked.append(index)
				best[c] = [with, picked]
	return best[capacity][1]


# ======================================================= Hymn to Tourach --

## A DISCARD INTO AN EMPTY HAND ([method AiPlayer._size_and_aim]): `{}`
## (hold) for a spell whose every effect makes a target player discard,
## while the opponent's hand is empty; null otherwise (the next reader's).
static func discard_hold(g: MtgGame, pilot, inst: CardInstance) -> Variant:
	if not pilot.profile.holds_empty_discards or inst.data.is_modal():
		return null
	var effects: Array = inst.data.spell_effects
	if effects.is_empty():
		return null
	for e in effects:
		var aimed := (e is RandomHandDiscardEffect and not (e as RandomHandDiscardEffect).controller_mode) \
			or e is ChosenDiscardEffect
		if not aimed or e.target_spec == null or e.target_spec.kind != TargetSpec.Kind.PLAYER:
			return null
	if not g.players[g.opponent_of(pilot.pid)].hand.is_empty():
		return null
	return {}


# ================================================================== Donate --

## DONATE WEIGHED ON BOTH SIDES, asked by [method UrzaSpells.donate] for
## each permanent of ours it could hand over: what the gift is worth to us
## (keeping it, less having them hold it), or null for a permanent with no
## upkeep toll this reader sees (the old reading stands: Delusions of
## Mediocrity, Phyrexian Negator, a plain creature).
##
## The toll is the permanent's own "at the beginning of your upkeep" line
## ([method EffectIntent.toll_of_line]): its damage, and the escape it
## prints — mana ("unless you pay {G}{G}{G}{G}", Force of Nature), or
## another creature to feed it ("sacrifice a creature other than this
## creature. If you can't ...", Lord of the Pit). Per side, over [constant
## GIFT_TURNS] upkeeps ([method _toll]): an escape that side can pay is its
## price; a toll that kills that side at its NEXT upkeep is the game; one
## that kills it within the horizon leaves the body worth nothing to it.
##  * Lethal for them: their upkeep comes before their attack — the game.
##  * Lethal for us: our life back, if the body they get does not kill us
##    in their attack first (a blocker of ours, or its power under our
##    life); otherwise nothing changes and the card is kept.
##  * Otherwise: -(its worth to us) - (its worth to them), each the body
##    less the toll — so a 5/5 for a point a turn stays home.
static func gift_value(g: MtgGame, pilot, body: CardInstance) -> Variant:
	if not pilot.profile.weighs_gifts:
		return null
	var line := _toll_line(body)
	if line.is_empty():
		return null
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	var ours := _toll(g, pilot, body, pid, line)
	var theirs := _toll(g, pilot, body, foe, line)
	if bool(theirs["lethal"]):
		return LETHAL_WORTH
	var their_body := 0.0 if bool(theirs["doom"]) else float(pilot._victim_value(g, body))
	if bool(ours["lethal"]):
		var survive := body.cur_power < g.players[pid].life
		for other in g.players[pid].battlefield:
			if other != body and other.is_creature():
				survive = true
		return LETHAL_WORTH * 0.5 - their_body if survive else -1.0
	var our_body := 0.0 if bool(ours["doom"]) else maxf(float(pilot._own_value(g, body)), 0.0)
	var keep := our_body - float(ours["cost"])
	var give := their_body - float(theirs["cost"])
	return -keep - give


## The toll [param body] prints at its controller's upkeep: `{"damage",
## "escape", "feeds"}`, or {} for none this reader sees.
static func _toll_line(body: CardInstance) -> Dictionary:
	for t in body.data.triggered_abilities:
		if t.event_type != Mtg.EventType.UPKEEP_START:
			continue
		var lower: String = t.text.to_lower()
		if not lower.begins_with("at the beginning of your upkeep"):
			continue
		var read: Dictionary = EffectIntent.toll_of_line(t.text)
		if int(read["damage"]) <= 0:
			continue
		return {"damage": int(read["damage"]), "escape": String(read["escape"]),
			"feeds": lower.contains(FEED_WORDS)}
	return {}


## What holding [param body] costs seat [param who] over [constant
## GIFT_TURNS] of its upkeeps, on the pilot's scale: `{"cost", "lethal"
## (dead at the next upkeep), "doom" (dead within the horizon)}`.
static func _toll(g: MtgGame, pilot, body: CardInstance, who: int, line: Dictionary) -> Dictionary:
	var life := g.players[who].life
	var damage := int(line["damage"])
	var price: float = pilot._life_price(life)
	var escape := String(line["escape"])
	if escape != "" and _makes(g, who, ManaCost.parse(escape), body):
		return {"cost": float(ManaCost.parse(escape).mana_value()) * ESCAPE_MANA * GIFT_TURNS,
			"lethal": false, "doom": false}
	var turns := GIFT_TURNS
	var cost := 0.0
	if bool(line["feeds"]):
		var fodder: Array[float] = []
		for other in g.players[who].battlefield:
			if other != body and other.is_creature():
				fodder.append(float(Evaluator.permanent_value(other, pilot.profile)))
		fodder.sort()
		var fed := mini(fodder.size(), turns)
		for i in fed:
			cost += fodder[i]
		turns -= fed
		if fed > 0 and turns == 0:
			return {"cost": cost, "lethal": false, "doom": false}
		if fed > 0:
			var later := damage * turns
			return {"cost": cost + float(mini(later, life)) * price, "lethal": false,
				"doom": later >= life}
	if damage >= life:
		return {"cost": LETHAL_WORTH, "lethal": true, "doom": true}
	var total := damage * turns
	return {"cost": cost + float(mini(total, life)) * price, "lethal": false, "doom": total >= life}


## Can seat [param who]'s permanents make [param cost] at its next upkeep
## (everything untapped; [param skip] left out)? Every coloured pip needs a
## source of its colour, and the sources must add up to the mana value —
## public board only.
static func _makes(g: MtgGame, who: int, cost: ManaCost, skip: CardInstance) -> bool:
	var sources := 0
	var by_color := {}
	for perm in g.players[who].battlefield:
		if perm == skip or perm.cur_mana_abilities.is_empty():
			continue
		sources += 1
		var colors := {}
		for ability in perm.cur_mana_abilities:
			for pair in ability.produces:
				colors[int(pair[0])] = true
		for color in colors:
			by_color[color] = int(by_color.get(color, 0)) + 1
	if sources < cost.mana_value():
		return false
	for color in cost.colored:
		if int(color) == Mtg.ManaColor.C:
			continue
		var makers := 0
		for made in by_color:
			if (int(made) & int(color)) != 0 or int(made) == int(color):
				makers += int(by_color[made])
		if makers < int(cost.colored[color]):
			return false
	return true
