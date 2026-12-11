extends RefCounted
## THE HEADS A SHIELD KEEPS (campaign 2026-12-11, fplay P1;
## [member AiProfile.shields_heads]). Rock Hydra: "For each 1 damage that
## would be dealt to this creature, if it has a +1/+1 counter on it, remove
## a +1/+1 counter from it and prevent that 1 damage. {R}: Prevent the next
## 1 damage that would be dealt to this creature this turn." The {R} was
## never activated (docs/ROADMAP.md, 0.70.18 "Left"): the healer reading
## (spell_timing.gd `_heal_combat`, `_heal_stack`) judges a shield by the
## engine's damage forecast, whose walk takes the fixed order — the heads
## before the pool — so every point a shield could stop came after the last
## head, and a 0/0 dies whatever its pool holds.
##
## The order is the creature's controller's to choose (CR 616.1). Under the
## modern rules the pilot answers that question itself
## ([method AiPlayer._damage_order_pick]) and, with this switch, keeps the
## bigger body on a tie: the shields go first and each one keeps a head.
## Under the 1997 fixed order (`RulesOptions.damage_effects_fixed_order`)
## the heads go first, and none is bought — unless the table plays
## `RulesOptions.shields_before_damage_effects` (a Custom switch, off under
## every preset), which puts the shields first under that order too.
##
## So the damage about to land on such a body — the declared combat once
## the blocks are known, or their damage spell on top of the stack — is read
## RAW from the engine's own forecast, under the journal, with the heads
## turned into an equal until-end-of-turn pump (nothing to eat) and the
## pool emptied; then what 0..n more shields would leave is counted in the
## order the pilot will apply them, and one shield is bought while more of
## them keep the body or a head. The mana the pump plan keeps — the second
## main phase's cast, the held instant ([method AiPlayer._pump_reserve]) —
## is not spent. Public information only: the table, the stack, the
## declared combat.

const TIMING := preload("res://engine/ai/spell_timing.gd")

## The most shields one look counts.
const CAP := 12


## One shield bought for a body of ours, or "". [param combat_only]: the
## pilot that holds no instant answers nothing on the stack (its shields are
## the fight's, as its breaths are).
static func respond(g: MtgGame, pilot, combat_only := false) -> String:
	if not pilot.profile.shields_heads:
		return ""
	if g.rules.damage_effects_fixed_order:
		if not g.rules.shields_before_damage_effects:
			return ""   # the heads first: a shield only ever comes after them
	elif g.rules.damage_prevention_window:
		return ""
	var pid: int = pilot.pid
	var on_stack := not g.stack.is_empty()
	if on_stack:
		if combat_only or g.stack.back().controller == pid or not g.can_forecast_damage_top():
			return ""
	elif g.awaiting_blockers or g.combat_damage_prevented or not TIMING.attackers_declared(g) \
			or not g.current_step() in [Mtg.Step.DECLARE_BLOCKERS, Mtg.Step.FIRST_STRIKE_DAMAGE]:
		return ""
	var sources: Array = []
	for body in g.players[pid].battlefield:
		if not body.is_creature() or body.damage_eats_counters == "" \
				or int(body.counters.get(body.damage_eats_counters, 0)) <= 0:
			continue
		if not on_stack and not _in_combat(g, body):
			continue
		var index := _shield_index(g, pilot, body)
		if index < 0:
			continue
		if sources.is_empty():
			sources = pilot._mana_sources(g)
		var ability: ActivatedAbility = body.cur_activated_abilities[index]
		var reach: int = pilot._pumps_in_reach(g, body, ability, sources,
			pilot._pump_reserve(g, sources), pilot._activations_left(g, body, index))
		if wanted(g, pilot, body, mini(reach, CAP), on_stack) <= 0:
			continue
		var done: String = TIMING._activate_heal(g, pilot,
			{"src": body, "index": index, "kind": TIMING.HEAL_SELF}, [])
		if done != "":
			return done
	return ""


## How many more shields [param body] should take now, at most
## [param reach]: the fewest that leave it the best it can be — on the
## battlefield first, then with the most heads — or 0 when none does
## better than none.
static func wanted(g: MtgGame, pilot, body: CardInstance, reach: int, on_stack: bool) -> int:
	if reach <= 0:
		return 0
	var coming := raw_damage(g, body, on_stack)
	if coming <= 0:
		return 0
	# The order the damage will take: the fixed one, shields first only with
	# the switch; the pilot's own answer otherwise ([method
	# AiPlayer._damage_order_pick]).
	var pool_first: bool = g.rules.shields_before_damage_effects \
		if g.rules.damage_effects_fixed_order else pilot.profile.forecasts_tactics
	var heads := int(body.counters.get(body.damage_eats_counters, 0))
	var best := outcome(heads, body.cur_toughness, body.damage, coming, body.prevention, pool_first)
	var take := 0
	for more in range(1, reach + 1):
		var seen := outcome(heads, body.cur_toughness, body.damage, coming,
			body.prevention + more, pool_first)
		if seen.x > best.x or (seen.x == best.x and seen.y > best.y):
			best = seen
			take = more
	return take


## What [param coming] damage leaves a body with [param heads] counters that
## eat it, [param toughness] (heads included) and [param marked] damage,
## behind a pool of [param pool] — the pool applied before the heads with
## [param pool_first], after them otherwise: (1 alive / 0 not, heads left).
static func outcome(heads: int, toughness: int, marked: int, coming: int, pool: int,
		pool_first: bool) -> Vector2i:
	var eaten := 0
	var through := 0
	if pool_first:
		var left := maxi(coming - pool, 0)
		eaten = mini(heads, left)
		through = left - eaten
	else:
		eaten = mini(heads, coming)
		through = maxi(coming - eaten - pool, 0)
	var size := toughness - eaten
	var alive := size > 0 and marked + through < size
	return Vector2i(1 if alive else 0, heads - eaten)


## The damage about to land on [param body] with nothing of its own in the
## way: its heads made an equal until-end-of-turn pump and its pool emptied,
## under the journal; the declared combat, or the damage on top of the
## stack with [param on_stack] (where the body is grown out of reach of
## dying, so the damage stays marked to be read). Everything put back.
static func raw_damage(g: MtgGame, body: CardInstance, on_stack: bool) -> int:
	var kind := body.damage_eats_counters
	var heads := int(body.counters.get(kind, 0))
	var before := body.damage
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec(body, &"counters")
	body.counters.erase(kind)
	g._rec(body, &"prevention")
	body.prevention = 0
	g.continuous.add_until_eot_pump(body.id, heads, heads + (1000 if on_stack else 0))
	g.recalculate()
	var seen: Dictionary = g.forecast_damage(not on_stack, on_stack)
	var coming := 0
	if on_stack:
		coming = int(seen["damage"].get(body.id, before)) - before
	else:
		coming = int(seen["incoming"].get(body.id, 0))
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return maxi(coming, 0)


## The ability of [param body] that shields itself ("Prevent the next N
## damage that would be dealt to this creature this turn") and that the
## pilot may use now, or -1.
static func _shield_index(g: MtgGame, pilot, body: CardInstance) -> int:
	for index in body.cur_activated_abilities.size():
		var ability: ActivatedAbility = body.cur_activated_abilities[index]
		if ability.tap_cost or TIMING.heal_of(ability) != TIMING.HEAL_SELF:
			continue
		if pilot._ability_available(g, body, index, true):
			return index
	return -1


## Is [param body] an attacker or a blocker of the declared combat?
static func _in_combat(g: MtgGame, body: CardInstance) -> bool:
	if g.combat.attackers.has(body.id):
		return not g.combat.blockers_of(body.id).is_empty()
	return g.combat.blocks.has(body.id)
