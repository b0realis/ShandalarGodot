extends RefCounted
## ONE BODY ON TWO ATTACKERS (campaign 2026-12-09, [member
## AiProfile.blocks_several]; CR 509.1b, CR 510.1a).
##
## The engine has let a creature block several attackers since 2026-09-02
## wherever an effect allows it — Two-Headed Giant of Foriys and Foriysian
## Brigade print one more, Wall of Glare any number, High Ground, Mounted
## Archers and Yare grant more, Blaze of Glory any number and every one
## ([method MtgGame.blocks_allowed]). The computer never chose it: the block
## ladder ([method AiPlayer._plan_blocks]) and the combat study
## ([AiCombatStudy]) both give a body ONE attacker, and only the
## requirement repair ([method AiPlayer._conscript_blocks]) ever wrote an
## Array into a block map. And a body that did block two (Blaze of Glory's
## conscript) divided its damage by the engine's lethal-first default in
## band order, whatever the attackers were worth.
##
## [method extend] is one pass over the finished plan: a body allowed more
## than one block takes on an attacker nobody blocks when that pays — it
## lives through all of them (a free soak, perhaps a free kill), it dies
## anyway to what it already blocks (the extra hit is soaked for nothing),
## or what it kills and stops is worth more than the body it newly loses.
## The fight is read with the engine's own predicates — prevention, first
## strike both ways, flanking's shrink, growth when blocked, a trampler's
## spill at its worst — and priced in the block ladder's currency
## ([method Evaluator.permanent_value], [method
## AiPlayer._face_damage_value]). A body the plan left at home adds
## attackers only when it lives through two or more of them: the ladder's
## refusal of a single block stands.
##
## [method split] is the division that goes with it: the blocker's damage
## kills the most valuable set of the attackers it can, and the rest lands
## on the best survivor. The blocker's request is `spill_to_last` (see
## `MtgGame._collect_damage_requests`), so any division is legal.
##
## [method forecast] (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]) is the same choice made for THEIR
## bodies in front of the attack we are pricing ([method
## AiPlayer._cohort_value]); the crack-back search and the combat study
## read it over their model ([method CombatSearch.several_blocks]).
##
## Public information only: both battlefields, both life totals, the
## declared attackers. Nothing here reads a hand, a library or the RNG.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const DECLARATION := preload("res://engine/core/combat_declaration.gd")

## The least an extra block must add, in stat points — so a tie between
## blocking and not blocking leaves the plan as it was.
const MARGIN := 0.25

## The value of losing the game, as [constant CombatSearch.LOSS] uses it.
const LOSS := 1.0e6

## Enumeration bound for the kill set: a body blocking more than this
## many attackers divides greedily by worth.
const SUBSET_LIMIT := 8


## [param plan] (blocker id -> attacker id, or an Array of them) with the
## extra blocks added. [param free] are the untapped bodies the plan was
## made from; [param barred] the ids of bodies a later pass of the
## declaration took OUT of the plan (the mistake roll, a block tax, a
## reflection) — never put back. Unchanged with the switch off.
static func extend(g: MtgGame, pilot, attackers: Array[CardInstance],
		free: Array[CardInstance], plan: Dictionary, barred: Array = []) -> Dictionary:
	if not pilot.profile.blocks_several or attackers.size() < 2:
		return plan
	var out := plan.duplicate(true)
	for body in free:
		if barred.has(body.id) or not g.is_present(body):
			continue
		var allowed: int = g.blocks_allowed(body)
		if allowed == 1 or allowed == 0:
			continue
		# A reflection (its own damage comes back) is priced by
		# combat_reads.gd `reflect_blocks`, which reads one attacker a body.
		if not COMBAT_READS.reflect_of(body).is_empty():
			continue
		var cap := allowed if allowed > 0 else attackers.size()
		var current := targets_of(out, body.id)
		# A body in a GANG is the gang's: who divides what among it is the
		# attacker's call, and the ladder priced it as a gang.
		var ganged := false
		for id in current:
			if blockers_on(out, id).size() > 1:
				ganged = true
		if ganged or current.size() >= cap:
			continue
		var open := _open_attackers(g, pilot, body, attackers, out)
		if open.is_empty():
			continue
		var chosen: Array[CardInstance] = _instances(g, current)
		if chosen.is_empty():
			chosen = _first_pair(g, pilot, body, open, out, attackers)
			if chosen.is_empty():
				continue
			for a in chosen:
				open.erase(a)
		while chosen.size() < cap and not open.is_empty():
			var base := score(g, pilot, body, chosen, out, attackers)
			var best: CardInstance = null
			var best_value := base + MARGIN
			for a in open:
				var trial: Array[CardInstance] = chosen.duplicate()
				trial.append(a)
				if not _fee_free(g, out, body, chosen, trial):
					continue
				var value := score(g, pilot, body, trial, out, attackers)
				if value > best_value:
					best_value = value
					best = a
			if best == null:
				break
			chosen.append(best)
			open.erase(best)
		_write(out, body, chosen)
	return out


## The attackers [param body] blocks in [param plan], as ids.
static func targets_of(plan: Dictionary, body_id: int) -> Array[int]:
	var out: Array[int] = []
	if not plan.has(body_id):
		return out
	var value: Variant = plan[body_id]
	for id in (value if value is Array else [value]):
		if not out.has(int(id)):
			out.append(int(id))
	return out


## The bodies [param plan] puts in front of [param attacker_id].
static func blockers_on(plan: Dictionary, attacker_id: int) -> Array[int]:
	var out: Array[int] = []
	for blocker_id in plan:
		if targets_of(plan, int(blocker_id)).has(attacker_id):
			out.append(int(blocker_id))
	return out


## What [param body] blocking [param targets] (and nothing else changing
## in [param plan]) is worth to us: the attackers it kills, less the body
## if it dies, less the clock-scaled face damage the whole attack still
## lands ([method AiPlayer._face_damage_value]) — the game when it is
## lethal. Comparable across alternatives for the same body.
static func score(g: MtgGame, pilot, body: CardInstance,
		targets: Array[CardInstance], plan: Dictionary,
		attackers: Array[CardInstance]) -> float:
	var fight := fight_of(g, pilot, body, targets)
	var value := 0.0
	for a in fight["killed"]:
		value += _worth(g, pilot, a)
	if bool(fight["dies"]):
		value -= _worth(g, pilot, body)
	var through := int(fight["through"])
	for a in attackers:
		if targets.has(a) or not g.is_present(a):
			continue
		var others := blockers_on(plan, a.id)
		others.erase(body.id)
		if others.is_empty():
			through += maxi(a.cur_power, 0)
	if through >= g.players[pilot.pid].life:
		return value - LOSS
	return value - pilot._face_damage_value(g, through, pilot.pid)


## [param body] alone in front of every one of [param targets]:
## `{killed: Array[CardInstance], dies: bool, through: int}` — the
## attackers its divided damage kills ([method kill_set]), whether it
## dies, and the damage the targets still land on us (a trampler's spill
## at its worst: assigned last, against what the others already put on
## it; everything, once the body is gone before it could soak).
static func fight_of(g: MtgGame, pilot, body: CardInstance,
		targets: Array[CardInstance]) -> Dictionary:
	# FLANKING (CR 702.25): each flanking attacker shrinks a blocker that
	# has none before any damage; at no toughness it is gone (CR 704.5f).
	var shrink := 0
	for a in targets:
		shrink += pilot._flank_pair(g, body, a).x
	var left := body.cur_toughness - body.damage - shrink
	# (Its shield as [method AiPlayer._shieldable] reads it: ours or theirs.)
	var immune: bool = body.cur_indestructible or pilot._shieldable(g, body)
	var growth: Array[Vector2i] = []
	var hits: Array[int] = []
	var firsts: Array[bool] = []
	var assigned := 0
	for a in targets:
		var grown: Vector2i = pilot._growth_vector(g, a)
		growth.append(grown)
		hits.append(pilot._damage_after_prevention(a, body, grown))
		firsts.append(pilot._strikes_first(g, a))
		assigned += maxi(a.cur_power + grown.x, 0)
	var own_first := body.has_keyword(Mtg.Keyword.FIRST_STRIKE)
	var early := 0
	for i in targets.size():
		if firsts[i]:
			early += hits[i]
	var gone_early := left <= 0 or (not own_first and not immune and early >= left)
	var killed: Array[CardInstance] = []
	if not gone_early:
		killed = kill_set(g, pilot, body, targets, maxi(body.cur_power - shrink, 0),
			growth, {})
	var incoming := early
	for i in targets.size():
		if firsts[i]:
			continue
		if own_first and killed.has(targets[i]):
			continue   # dead in the first-strike step before it struck
		incoming += hits[i]
	var dies := left <= 0 or (not immune and incoming >= left)
	var through := 0
	for i in targets.size():
		var a := targets[i]
		if not a.has_keyword(Mtg.Keyword.TRAMPLE):
			continue
		if own_first and killed.has(a) and not firsts[i]:
			continue
		var power := maxi(a.cur_power + growth[i].x, 0)
		if gone_early:
			through += power
			continue
		var rest := assigned - power
		through += maxi(power - maxi(left - rest, 0), 0)
	return {"killed": killed, "dies": dies, "through": through}


## The attackers among [param targets] that [param points] of [param
## body]'s damage kills when it is divided to kill the most worth — each
## needs its lethal ([param growth]: what it grows by once blocked;
## [param already]: what this damage step has assigned to each so far),
## and nothing that damage cannot finish (indestructible, a regeneration
## shield, the damage prevented) is counted. Ties go to the set that
## spends fewer points.
static func kill_set(g: MtgGame, pilot, body: CardInstance,
		targets: Array[CardInstance], points: int,
		growth: Array[Vector2i] = [], already: Dictionary = {}) -> Array[CardInstance]:
	var needs: Array[int] = []
	var worths: Array[float] = []
	for i in targets.size():
		var a := targets[i]
		var grown: int = growth[i].y if i < growth.size() else 0
		var need := a.cur_toughness + grown - a.damage - int(already.get(a.id, 0))
		var finishable: bool = need > 0 and not a.cur_indestructible \
			and not pilot._shieldable(g, a) \
			and pilot._damage_after_prevention(body, a) > 0
		needs.append(need if finishable else -1)
		worths.append(_worth(g, pilot, a) if finishable else 0.0)
	var out: Array[CardInstance] = []
	if targets.size() > SUBSET_LIMIT:
		var order: Array[int] = []
		for i in targets.size():
			order.append(i)
		order.sort_custom(func(x: int, y: int) -> bool: return worths[x] > worths[y])
		var left := points
		for i in order:
			if needs[i] > 0 and needs[i] <= left:
				out.append(targets[i])
				left -= needs[i]
		return out
	var best_mask := 0
	var best_worth := 0.0
	var best_cost := 0
	for mask in range(1, 1 << targets.size()):
		var cost := 0
		var worth := 0.0
		var ok := true
		for i in targets.size():
			if (mask & (1 << i)) == 0:
				continue
			if needs[i] <= 0:
				ok = false
				break
			cost += needs[i]
			worth += worths[i]
		if not ok or cost > points:
			continue
		if worth > best_worth + 0.000001 \
				or (is_equal_approx(worth, best_worth) and best_mask != 0 and cost < best_cost):
			best_worth = worth
			best_mask = mask
			best_cost = cost
	for i in targets.size():
		if (best_mask & (1 << i)) != 0:
			out.append(targets[i])
	return out


## THE DIVISION (CR 510.1a): [param source] — our blocker — deals
## [param amount] among the attackers [param targets] it blocks. The kill
## set of [method kill_set] gets its lethal each; what is left goes on the
## most valuable attacker that lives. Empty when the division is not this
## module's (the switch off, not our blocker, one target), and the caller
## takes its default.
static func split(g: MtgGame, pilot, source: CardInstance, targets: Array,
		amount: int, already: Dictionary) -> Dictionary:
	if not pilot.profile.blocks_several or source == null or amount <= 0 \
			or targets.size() < 2 or source.controller_id != pilot.pid \
			or not g.combat.blocks.has(source.id):
		return {}
	var bodies: Array[CardInstance] = []
	for id in targets:
		var a := g.find_instance(int(id))
		if a != null and a.zone == Mtg.Zone.BATTLEFIELD:
			bodies.append(a)
	if bodies.size() < 2:
		return {}
	var killed := kill_set(g, pilot, source, bodies, amount, [], already)
	var out: Dictionary = {}
	var left := amount
	for a in killed:
		var need := g.lethal_remaining(a, already)
		out[a.id] = need
		left -= need
	if left > 0:
		var rest: CardInstance = null
		for a in bodies:
			if killed.has(a) or pilot._damage_after_prevention(source, a) <= 0:
				continue
			if rest == null or _worth(g, pilot, a) > _worth(g, pilot, rest):
				rest = a
		if rest == null:
			rest = killed[0] if not killed.is_empty() else bodies[0]
		out[rest.id] = int(out.get(rest.id, 0)) + left
	return out


# ------------------------------------------- their bodies, our attack --

## THEIR BODIES IN FRONT OF OUR ATTACK (campaign 2026-12-10, [member
## AiProfile.reads_several_blocks]): what [method extend] would add, for
## the DEFENDER [param defender], to the one-blocker-per-attacker pairing
## [param blocked] (our attacker id -> their blocker) that [method
## AiPlayer._cohort_value] prices our attack [param attackers] with —
## [param blockers] are their untapped bodies. The same choice: a body
## already on one attacker takes the open attacker that most improves its
## [method forecast_score] by more than [constant MARGIN], up to its
## allowance; a body left home takes the best pair it lives through when
## that beats staying home. Open: nobody blocks it, the body may legally,
## no "two or more" minimum, not dealt as though unblocked. Returns
## `{blocker id: Array[CardInstance]}` for every body that changed, to be
## read with [method fight_of]. Nothing with the switch off.
static func forecast(g: MtgGame, pilot, defender: int, attackers: Array[CardInstance],
		blockers: Array[CardInstance], blocked: Dictionary) -> Dictionary:
	var out := {}
	if not pilot.profile.reads_several_blocks or attackers.size() < 2:
		return out
	var taken := {}   # attacker id -> blocker id
	for id in blocked:
		taken[int(id)] = (blocked[id] as CardInstance).id
	for body in blockers:
		if not g.is_present(body):
			continue
		var allowed: int = g.blocks_allowed(body)
		if allowed == 1 or allowed == 0 or not COMBAT_READS.reflect_of(body).is_empty():
			continue
		var cap := allowed if allowed > 0 else attackers.size()
		var chosen: Array[CardInstance] = []
		var skip := false
		for a in attackers:
			if int(taken.get(a.id, -1)) == body.id:
				chosen.append(a)
				skip = skip or a.cur_damage_as_unblocked or a.cur_damage_as_unblocked_forced
		if skip or chosen.size() >= cap:
			continue
		var open: Array[CardInstance] = []
		for a in attackers:
			if taken.has(a.id) or a.cur_min_blockers > 1 \
					or a.cur_damage_as_unblocked or a.cur_damage_as_unblocked_forced:
				continue
			if CombatState.block_illegality(g, body, a, defender, true, pilot.pid) == "":
				open.append(a)
		if open.is_empty():
			continue
		var before := chosen.size()
		if chosen.is_empty():
			chosen = _forecast_pair(g, pilot, defender, body, open, taken, attackers)
			if chosen.is_empty():
				continue
			for a in chosen:
				open.erase(a)
		while chosen.size() < cap and not open.is_empty():
			var best: CardInstance = null
			var best_value := forecast_score(g, pilot, defender, body, chosen, taken, attackers) + MARGIN
			for a in open:
				var trial: Array[CardInstance] = chosen.duplicate()
				trial.append(a)
				var value := forecast_score(g, pilot, defender, body, trial, taken, attackers)
				if value > best_value:
					best_value = value
					best = a
			if best == null:
				break
			chosen.append(best)
			open.erase(best)
		if chosen.size() == before:
			continue
		out[body.id] = chosen
		for a in chosen:
			taken[a.id] = body.id
	return out


## [method score] from the DEFENDER [param defender]'s seat: what their
## [param body] in front of [param targets] is worth to them, the rest of
## the pairing [param taken] (attacker id -> blocker id) unchanged.
static func forecast_score(g: MtgGame, pilot, defender: int, body: CardInstance,
		targets: Array[CardInstance], taken: Dictionary,
		attackers: Array[CardInstance]) -> float:
	var fight := fight_of(g, pilot, body, targets)
	var value := 0.0
	for a in fight["killed"]:
		value += _worth(g, pilot, a)
	if bool(fight["dies"]):
		value -= _worth(g, pilot, body)
	var through := int(fight["through"])
	for a in attackers:
		if targets.has(a):
			continue
		var on := int(taken.get(a.id, -1))
		if on == -1 or on == body.id:
			through += maxi(a.cur_power, 0)
	if through >= pilot._life_to_deal(g, defender):
		return value - LOSS
	return value - pilot._face_damage_value(g, through, defender)


## [method _first_pair] for [method forecast]: the best pair of [param
## open] attackers their body lives through that beats staying home.
static func _forecast_pair(g: MtgGame, pilot, defender: int, body: CardInstance,
		open: Array[CardInstance], taken: Dictionary,
		attackers: Array[CardInstance]) -> Array[CardInstance]:
	var none: Array[CardInstance] = []
	var best: Array[CardInstance] = []
	var best_value := forecast_score(g, pilot, defender, body, none, taken, attackers) + MARGIN
	for i in open.size():
		for j in range(i + 1, open.size()):
			var pair: Array[CardInstance] = [open[i], open[j]]
			if bool(fight_of(g, pilot, body, pair)["dies"]):
				continue
			var value := forecast_score(g, pilot, defender, body, pair, taken, attackers)
			if value > best_value:
				best_value = value
				best = pair
	return best


# ------------------------------------------------------------- helpers --

## The worth the block ladder prices a body at: [method
## Evaluator.permanent_value], nothing for one gone at end of turn anyway.
static func _worth(g: MtgGame, pilot, inst: CardInstance) -> float:
	if pilot.profile.forecasts_tactics and COMBAT_READS.worthless_tomorrow(g, inst):
		return 0.0
	return Evaluator.permanent_value(inst, pilot.profile)


## The declared attackers nobody in [param plan] blocks that [param body]
## may legally take on alone (no "two or more" minimum).
static func _open_attackers(g: MtgGame, pilot, body: CardInstance,
		attackers: Array[CardInstance], plan: Dictionary) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for a in attackers:
		if not g.is_present(a) or not g.combat.attackers.has(a.id):
			continue
		if not blockers_on(plan, a.id).is_empty() or a.cur_min_blockers > 1:
			continue
		if CombatState.block_illegality(g, body, a, pilot.pid) != "":
			continue
		out.append(a)
	return out


## A body the plan left at home: the best pair of open attackers it lives
## through and that is worth more than leaving it home. Empty for none.
static func _first_pair(g: MtgGame, pilot, body: CardInstance,
		open: Array[CardInstance], plan: Dictionary,
		attackers: Array[CardInstance]) -> Array[CardInstance]:
	var none: Array[CardInstance] = []
	var best: Array[CardInstance] = []
	var best_value := score(g, pilot, body, none, plan, attackers) + MARGIN
	for i in open.size():
		for j in range(i + 1, open.size()):
			var pair: Array[CardInstance] = [open[i], open[j]]
			if not _fee_free(g, plan, body, none, pair):
				continue
			if bool(fight_of(g, pilot, body, pair)["dies"]):
				continue
			var value := score(g, pilot, body, pair, plan, attackers)
			if value > best_value:
				best_value = value
				best = pair
	return best


## Does [param body] blocking [param after] instead of [param before]
## leave the declaration as cheap as it was (no new block tax, no new
## life to pay) and as legal (CombatDeclaration.block_error)?
static func _fee_free(g: MtgGame, plan: Dictionary, body: CardInstance,
		before: Array[CardInstance], after: Array[CardInstance]) -> bool:
	var old := plan.duplicate(true)
	_write(old, body, before)
	var new := plan.duplicate(true)
	_write(new, body, after)
	var old_map := g._normalise_block_map(old)
	var new_map := g._normalise_block_map(new)
	if DECLARATION.block_fee(g, new_map) > DECLARATION.block_fee(g, old_map):
		return false
	if DECLARATION.block_life_fee(g, new_map) > DECLARATION.block_life_fee(g, old_map):
		return false
	# A refusal the plan already had is the requirement repairs' to fix.
	return DECLARATION.block_error(g, new_map) == "" \
		or DECLARATION.block_error(g, old_map) != ""


## Write [param body]'s blocks into [param plan]: nothing, one id, or an
## Array of them (the shape `MtgGame.declare_blockers` reads).
static func _write(plan: Dictionary, body: CardInstance, targets: Array[CardInstance]) -> void:
	if targets.is_empty():
		plan.erase(body.id)
	elif targets.size() == 1:
		plan[body.id] = targets[0].id
	else:
		var ids: Array = []
		for a in targets:
			ids.append(a.id)
		plan[body.id] = ids


static func _instances(g: MtgGame, ids: Array[int]) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for id in ids:
		var inst := g.find_instance(id)
		if inst != null and g.is_present(inst):
			out.append(inst)
	return out
