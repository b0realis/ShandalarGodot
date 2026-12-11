extends RefCounted
## PHYREXIAN NEGATOR'S DRAWBACK READ (AI campaign 2026-12-11, furza U2;
## docs/pack-10-urza-block.md, "Known AI limits": "Phyrexian Negator's
## drawback (paid only when it is dealt damage) is not read"). Behind
## [member AiProfile.reads_negators]; every function answers as if it were
## absent when the switch is off.
##
## "Whenever this creature is dealt damage, sacrifice that many permanents."
## Read by its printed line ([method UrzaTactics.damage_costs_permanents]),
## never by name. Before, the pilot kept its own Negator out of fights
## ([method UrzaTactics.price_attackers], [method UrzaTactics.price_blocks]);
## the opponent's was a plain 5/5 trampler: no burn or ping was ever aimed at
## it unless it killed it, and no blocker stood in front of it unless the
## block paid in bodies or life alone. Now:
##  * THE TOLL AS A TARGET ([method toll], asked by [method
##    AiPlayer._best_victim] and the target picker): damage dealt to their
##    Negator is worth the permanents they sacrifice for it — the cheapest
##    of their permanents (they choose; the Negator itself among them unless
##    the damage kills it), on [method AiPlayer._victim_value]'s scale. A
##    Prodigal Sorcerer's ping is a permanent; a Lightning Bolt is three.
##  * THE TOLL IN A BLOCK ([method settle_blocks], right after the block
##    plan is made): a free body of ours put in front of their attacking
##    Negator when the permanents its damage costs them, and the trampling
##    damage it stops, outweigh the body when it dies.
##  * OUR OWN NEGATOR UNDER THEIR GUNS ([method hold], asked by [method
##    UrzaSpells.spell_choice]; its own switch, [member
##    AiProfile.holds_negators], off in every preset — measured a wash):
##    held while the opponent controls a repeatable damage source that
##    reaches it — every ping a permanent of ours.
## Reads the public board and the pilot's own hand only (docs/fair-play.md).

const URZA_TACTICS := preload("res://engine/ai/urza_tactics.gd")

## The least a block in front of their Negator must buy beyond the body:
## anything (the body is already priced in; a chump that costs them two lands
## for our Grizzly Bears and two points of trample is a card ahead).
const BLOCK_BAR := 0.0


## The worth to [param pilot] of [param amount] damage dealt to [param
## victim], a creature of the opponent's whose damage costs its controller
## that many permanents: the cheapest [param amount] of their permanents
## (the victim itself among them unless [param killed]), each on [method
## AiPlayer._victim_value]'s scale; [param source], when given, has the
## damage it really deals asked first ([method dealt]). 0.0 for any other
## creature, for one of ours, or with the switch off.
static func toll(g: MtgGame, pilot, amount: int, victim: CardInstance, killed: bool,
		source: CardInstance = null) -> float:
	if not pilot.profile.reads_negators or amount <= 0 or victim == null \
			or victim.controller_id == pilot.pid or not victim.is_creature() \
			or not URZA_TACTICS.damage_costs_permanents(victim):
		return 0.0
	amount = dealt(g, pilot, source, victim, amount)
	if amount <= 0:
		return 0.0
	var prices: Array[float] = []
	for perm in g.players[victim.controller_id].battlefield:
		if killed and perm == victim:
			continue
		prices.append(maxf(float(pilot._victim_value(g, perm)), 0.25))
	prices.sort()
	var total := 0.0
	for i in mini(amount, prices.size()):
		total += prices[i]
	return total


## The damage [param source] deals [param victim] for [param amount], as the
## engine's own prediction from our seat says (protection, prevention).
static func dealt(g: MtgGame, pilot, source: CardInstance, victim: CardInstance, amount: int) -> int:
	if source == null:
		return amount
	return int(g.predict_damage(source, TargetRef.card(victim), amount, false, -1, pilot.pid)["dealt"])


## THE TOLL IN A BLOCK, right after the block plan is made ([method
## AiPlayer._declare_blocks]): for each attacking creature of theirs whose
## damage costs its controller permanents and that [param plan] leaves
## unblocked, the free unplanned body of ours whose block is worth most —
## the toll of the damage it deals ([method toll]), the trampling damage it
## stops at our life's price, the attacker itself when it dies, less the
## body when it dies — written into the plan when that clears [constant
## BLOCK_BAR]. The very same [param plan] comes back with the switch off and
## on every board without such an attacker.
static func settle_blocks(g: MtgGame, pilot, attackers: Array[CardInstance],
		free: Array[CardInstance], plan: Dictionary) -> Dictionary:
	if not pilot.profile.reads_negators:
		return plan
	var tolled: Array[CardInstance] = []
	for attacker in attackers:
		if attacker.controller_id != pilot.pid and URZA_TACTICS.damage_costs_permanents(attacker) \
				and not _blocked_in(plan, attacker):
			tolled.append(attacker)
	if tolled.is_empty():
		return plan
	var out := plan.duplicate(true)
	var pid: int = pilot.pid
	var life := g.players[pid].life
	for attacker in tolled:
		var best: CardInstance = null
		var best_gain := BLOCK_BAR
		for body in free:
			if out.has(body.id) or body.tapped or body.cur_power <= 0:
				continue
			if g.max_blockers > 0 and out.size() >= g.max_blockers:
				break
			if CombatState.block_illegality(g, body, attacker, pid) != "":
				continue
			var hit: int = pilot._damage_after_prevention(body, attacker)
			if hit <= 0:
				continue
			var kills: bool = pilot._dies_to(g, attacker, body)
			var gain := toll(g, pilot, hit, attacker, kills)
			if kills:
				gain += float(pilot._victim_value(g, attacker))
			# What it stops: all of a non-trampler's damage, the body's
			# toughness of a trampler's.
			var power := maxi(attacker.cur_power, 0)
			var stopped := power
			if attacker.has_keyword(Mtg.Keyword.TRAMPLE):
				stopped = mini(power, maxi(body.cur_toughness - body.damage, 0))
			gain += float(stopped) * float(pilot._life_price(life))
			if pilot._dies_to(g, body, attacker):
				gain -= maxf(float(pilot._own_value(g, body)), 0.0)
			if gain > best_gain:
				best_gain = gain
				best = body
		if best != null:
			out[best.id] = attacker.id
	return out


## Is [param attacker] met by any blocker of [param plan]?
static func _blocked_in(plan: Dictionary, attacker: CardInstance) -> bool:
	for id in plan:
		var value: Variant = plan[id]
		if (value is Array and (value as Array).has(attacker.id)) or (not (value is Array) and int(value) == attacker.id):
			return true
	return false


## OUR OWN NEGATOR UNDER THEIR GUNS ([method UrzaSpells.spell_choice]): `{}`
## (hold) for a creature card of ours whose damage costs us permanents while
## the opponent controls a repeatable damage source that reaches it — an
## activated ability that deals damage to a target creature or to each
## creature, with no sacrifice of its own; null otherwise (the next reader's).
static func hold(g: MtgGame, pilot, inst: CardInstance) -> Variant:
	if not pilot.profile.holds_negators or not inst.data.is_creature():
		return null
	var costs := false
	for t in inst.data.triggered_abilities:
		var line := t.text.to_lower()
		if line.contains("is dealt damage") and line.contains("sacrifice that many permanents"):
			costs = true
	if not costs:
		return null
	for perm in g.players[g.opponent_of(pilot.pid)].battlefield:
		for ability in perm.cur_activated_abilities:
			if ability.sacrifice_cost or ability.sacrifice_filter.is_valid():
				continue
			for e in ability.effects:
				if e is DamageAllEffect:
					return {}
				if e is DamageEffect and e.target_spec != null \
						and e.target_spec.kind in [TargetSpec.Kind.CREATURE, TargetSpec.Kind.ANY]:
					return {}
	return null
