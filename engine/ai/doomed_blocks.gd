extends RefCounted
## THIS BODY DIES EITHER WAY, SO SPEND THEIR MANA, NOT MY LIFE (AI campaign
## 2026-12-11, fread R2; [member AiProfile.spends_their_mana]; ledger
## duel-041; docs/ai-difficulty.md, the `reads_pumps` row: "the block ladder
## has nothing between the safe block (`cur_power >= 2`, which a printed 0/1
## never satisfies) and the chump").
##
## Two readings, both of public information only (their battlefield, their
## untapped mana sources, our own bodies), and both for the BLOCK:
##
##  * THE PUMPED HIT ([method face_reach]). Their attacker that pumps itself
##    from their open mana (a Frozen Shade behind four Swamps) is a 0/1 to
##    the panic line and to the ladder's safe-block rung, and this engine
##    breathes an UNBLOCKED attacker at the player: the Shade walked past a
##    Grizzly Bears for four. Read here, the hit it lands unblocked is its
##    power plus every breath their open mana pays for (the pool shared
##    among their attacking pumpers, the printed "only N times each turn",
##    their colors — [method AiPlayer._pump_reach] without its third cap,
##    which answers a kill-or-survive question and not a face one). The
##    panic line counts it; a body that lives through the printed hit is put
##    in front of it ([method breath_block]) — for nothing when their breath
##    cannot kill it, at the chump's price when it can (a body their breath
##    kills has SPENT their mana, which did not reach our face); and the
##    chump rung prices the life it buys with it.
##  * THE BODY THEIR TABLE SWEEPS ANYWAY ([method swept_anyway]): a creature
##    of ours that a repeatable "damage to each creature" ability on THEIR
##    battlefield (Pestilence; Ifh-Bíff Efreet for a flier), paid from their
##    open mana, kills whenever they like — one-sided: the same sweep kills
##    no creature of theirs. It is a throwaway blocker
##    ([method doomed_block]) the way a body gone at the end step is
##    (combat_reads.gd `throwaway_block`), and the combat study prices its
##    loss at nothing on defence.
##
## NOT READ (each a decision of ours or theirs, not a fate): an echo or an
## upkeep cost we may not pay (the choice is made at our upkeep, with mana
## that has not untapped yet), our own Pestilence (whether we sweep is ours
## to decide), and a single-target ping (one Prodigal Sorcerer does not doom
## every X/1 we have; the one-ply veto reads it for the cast). A body gone at
## the end step was already a throwaway blocker (forecasts_tactics).

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")


## The power [param attacker] (theirs) lands on our face when nothing blocks
## it, over its printed power: its self-pump times the activations their
## open, colored mana pays for, the pool shared among their attacking
## pumpers. 0 with the switch or [member AiProfile.reads_pumps] off.
static func face_reach(g: MtgGame, pilot, attacker: CardInstance) -> int:
	if not pilot.profile.spends_their_mana or attacker == null:
		return 0
	return maxi((pilot._pump_reach(g, attacker, false) as Vector2i).x, 0)


## The damage the unblocked attackers of [param plan] (blocker id ->
## attacker id) add with their breath — what the panic line adds to the
## printed damage that lands ([method AiPlayer._block_choice]).
static func unblocked_reach(g: MtgGame, pilot, attackers: Array[CardInstance],
		plan: Dictionary) -> int:
	if not pilot.profile.spends_their_mana:
		return 0
	var blocked := {}
	for blocker_id in plan:
		var value: Variant = plan[blocker_id]
		for id in (value as Array if value is Array else [value]):
			blocked[int(id)] = true
	var total := 0
	for attacker in attackers:
		if not blocked.has(attacker.id):
			total += face_reach(g, pilot, attacker)
	return total


## THE SAFE BLOCK A PUMPED HIT MAKES WORTH STOPPING — the rung of [method
## AiPlayer._best_block_for] beside the safe block, for an attacker whose
## printed power is under two and whose [param breath] lifts it to two or
## more: among [param legal], a body that lives through the PRINTED hit.
## One their breath cannot kill blocks for nothing; one it can is the
## chump's price ([method AiPlayer._face_damage_value] of the whole hit
## against the body's worth), the cheapest first. Empty when none pays.
static func breath_block(g: MtgGame, pilot, attacker: CardInstance,
		legal: Array[CardInstance], breath: int, grown: Vector2i) -> Array[int]:
	var hit: int = attacker.cur_power + breath
	var best: CardInstance = null
	var best_price := INF
	for body in legal:
		if pilot._dies_to(g, body, attacker, Vector2i.ZERO, grown):
			continue   # not a safe block: the chump rung's question
		var price := 0.0
		if pilot._damage_from(attacker, body, Vector2i(breath, 0) + grown) \
				>= body.cur_toughness - body.damage and not body.cur_indestructible:
			price = Evaluator.permanent_value(body, pilot.profile)
		if price < best_price:
			best = body
			best_price = price
	var out: Array[int] = []
	if best == null:
		return out
	if best_price > 0.0 and pilot._face_damage_value(g, hit, pilot.pid) < best_price:
		return out
	out.append(best.id)
	return out


## Is [param body] (ours) killed whenever they like by a repeatable "damage
## to each creature" ability on their battlefield — no tap cost, a mana cost
## their open sources pay often enough for its damage to reach the body's
## toughness left? Pestilence's {B} behind two Swamps dooms every 2/2 of
## ours. Protection from the source's color (the damage is prevented) and a
## creature the sweep's filter does not reach are not doomed.
static func swept_anyway(g: MtgGame, pilot, body: CardInstance) -> bool:
	if not pilot.profile.spends_their_mana or body == null or not body.is_creature():
		return false
	if body.cur_indestructible or body.controller_id != pilot.pid:
		return false
	var left := body.cur_toughness - body.damage
	if left <= 0:
		return false
	var them := g.opponent_of(pilot.pid)
	for source in g.players[them].battlefield:
		if source.cur_activated_abilities.is_empty():
			continue
		if (body.cur_protection & source.cur_colors) != 0:
			continue
		for index in source.cur_activated_abilities.size():
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			var per := _sweep_damage(ability, body)
			if per <= 0:
				continue
			var needed := ceili(float(left) / float(per))
			if _costs_them_a_body(g, pilot, source, ability, needed):
				continue   # not one-sided: their own bodies die in the same sweep
			if _activations_paid(g, pilot, them, source, ability, needed) >= needed:
				return true
	return false


## Would [param times] activations of the sweep also kill a creature of
## THEIRS? Then the sweep is not a doom they hand out whenever they like —
## it costs them a body too (found in the Lab: Centaur Shaman's Pestilence
## beside its 0/1 Carrion Ants was read as dooming every 2/2 of ours, and
## Big Green threw them in front of the Ants for nothing; 3 games flipped
## to a win against 6 to a loss at the Wizard).
static func _costs_them_a_body(g: MtgGame, pilot, source: CardInstance,
		ability: ActivatedAbility, times: int) -> bool:
	for theirs in g.players[source.controller_id].battlefield:
		if not theirs.is_creature() or theirs.cur_indestructible:
			continue
		if (theirs.cur_protection & source.cur_colors) != 0:
			continue
		var per := _sweep_damage(ability, theirs)
		if per > 0 and per * times >= theirs.cur_toughness - theirs.damage:
			return true
	return false


## The damage one activation of [param ability] deals [param body] when it
## is a repeatable, mana-only "damage to each creature" ability that reaches
## it; 0 otherwise.
static func _sweep_damage(ability: ActivatedAbility, body: CardInstance) -> int:
	if ability.tap_cost or ability.cost == null or ability.cost.has_x \
			or ability.cost.mana_value() <= 0:
		return 0
	if ability.sacrifice_cost or ability.sacrifice_filter.is_valid() \
			or ability.exile_cost or ability.exile_filter.is_valid() \
			or ability.discard_cost > 0 or ability.random_discard_cost > 0 \
			or ability.has_life_cost() or ability.counter_cost_kind != "" \
			or not ability.object_costs.is_empty() or ability.only_opponents_may_activate:
		return 0
	var per := 0
	for effect in ability.effects:
		if not (effect is DamageAllEffect):
			continue
		var sweep: DamageAllEffect = effect
		if sweep.use_x:
			continue
		if sweep.creature_filter.is_valid() and not sweep.creature_filter.call(body):
			continue
		per += sweep.amount
	return per


## How many times (up to [param wanted]) seat [param who] can pay
## [param ability]'s mana cost from what is open on its side, colors
## included, read through our seat ([method AiPlayer._their_payable]'s
## planner), the printed "only N times each turn" respected.
static func _activations_paid(g: MtgGame, pilot, who: int, source: CardInstance,
		ability: ActivatedAbility, wanted: int) -> int:
	var cap := wanted
	if ability.max_per_turn > 0:
		var index := source.cur_activated_abilities.find(ability)
		cap = mini(cap, maxi(ability.max_per_turn - source.ability_uses_at(index), 0))
	var paid := 0
	var total: ManaCost = ability.cost
	var extra: int = pilot._ability_extra(g, who, source, ability)
	while paid < cap and pilot._their_payable(g, who, total, extra * (paid + 1)):
		paid += 1
		total = pilot._combined_cost(total, ability.cost)
	return paid


## THE BLOCK A BODY THEIR TABLE SWEEPS ANYWAY MAKES FOR NOTHING — a rung of
## [method AiPlayer._best_block_for], beside the end-step throwaway: among
## [param legal], our bodies [method swept_anyway] dooms. The fewest of them
## that kill [param attacker] block it; when none can, one stands in its way
## (the damage it stops is free). Empty when no such body is here.
static func doomed_block(g: MtgGame, pilot, attacker: CardInstance,
		legal: Array[CardInstance]) -> Array[int]:
	var gone: Array[CardInstance] = []
	for body in legal:
		if swept_anyway(g, pilot, body):
			gone.append(body)
	var out: Array[int] = []
	if gone.is_empty() or attacker.cur_min_blockers > gone.size():
		return out
	gone.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	var cap: int = pilot._blocker_cap(g, attacker)
	var band: Array[CardInstance] = []
	for body in gone:
		if cap > 0 and band.size() >= cap:
			break
		band.append(body)
		if band.size() >= attacker.cur_min_blockers and pilot._band_kills(g, attacker, band):
			for b in band:
				out.append(b.id)
			return out
	if attacker.cur_power + face_reach(g, pilot, attacker) <= 0:
		return out
	for i in mini(maxi(attacker.cur_min_blockers, 1), gone.size()):
		out.append(gone[i].id)
	return out
