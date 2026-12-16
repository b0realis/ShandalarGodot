extends RefCounted
## THE SHRINK IN THEIR COMBAT (campaign 2026-12-08, the owner's photo; the
## owner: "Yes as you suggest sorcerer and wizard", "Also expand the
## knowledge to other cards if possible"). Gated as the Maze of Ith is, by
## [member AiProfile.casts_timed_spells] (Sorcerer and Wizard).
##
## The photo: low on life, the computer held an Air Elemental raised by
## Animate Dead (a 3/4) and an untapped Sorceress Queen; the player's 4/4
## Air Elemental attacked alone and the computer took the hit. The Queen's
## 0/2 makes the 4/4 a body the 3/4 blocks, survives and kills. Nothing
## read the Queen: her effect was `unknown` to [EffectIntent], and no
## moment of [AiPlayer] asked an ability or an instant that makes THEIR
## attacker weaker.
##
## WHAT IS READ is a shape, never a name ([method EffectIntent.weakens]):
## a set base ([SetBasePowerToughnessEffect]: Sorceress Queen, Singing
## Tree, Island of Wak-Wak) or a pump that takes ([method
## EffectIntent.shrinks]: Pradesh Gypsies, Staff of Zegon, Ghosts of the
## Damned, Elven Palisade, Grandmother Sengir, Quicksand, the Phyrexian
## carriers, Shrink), on an activated ability of ours ([method
## AiPlayer._ability_option], moment COMBAT) or on an instant in hand
## ([method cast]). What the shrink DOES to one attacker is asked of the
## board itself: the until-end-of-turn set or pump is hung on under the
## search journal ([method MtgGame.make_mark]), the pilot's own readings
## are asked of that board, and everything is unmade. A shrink that takes
## the last of a body's toughness kills it (CR 704.5f), and is read so.
##
## TWO MOMENTS, both on their turn with the stack empty:
##  * BEFORE BLOCKS (their declare-attackers step, attackers declared): the
##    shrink after which one of our untapped creatures blocks that
##    attacker, survives and kills it — the photo. The pilot's own block
##    plan ([method AiPlayer._block_choice]) is asked of the shrunk board,
##    with the source taken out of it when the payment taps or sacrifices
##    it (a creature tapped for it cannot block), and the shrink is taken
##    only when that plan kills the shrunk attacker. Anything less waits
##    for the second moment, when the blocks are known.
##  * BLOCKS KNOWN (their declare-blockers step, the Maze's window): an
##    unblocked attacker whose damage matters, or a blocked one about to
##    kill our blocker without dying.
##
## THE PRICE OF EITHER is the outcome after the shrink less the outcome
## without it, both priced on the board AS IT STANDS — a 0/2 Air Elemental
## killed is a 4/4 killed: the attackers killed at [method
## AiPlayer._victim_value], our bodies lost at their worth, the damage that
## lands at [method AiPlayer._life_price] a point, and [constant LOST_GAME]
## for a swing that kills us. The bar is the caller's: the COMBAT moment's
## for an ability (its mana, tap and sacrifice priced by the scorer), the
## card's own worth for an instant.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")

## A combat that does not leave us alive ([constant COMBAT_READS.LOST_GAME]).
const LOST_GAME := -1000.0
## What an instant must buy, at the least, before it is a card well spent
## ([constant AiPlayer.ABILITY_BAR_UPKEEP], the COMBAT moment's own bar).
const INSTANT_BAR := 2.0


## The attacker best shrunk by [param intent] (read off [param source]'s
## ability or spell, aimed by [param spec]) at this moment of their combat
## — `{"target": CardInstance, "value": float}`, or `{}` for none worth it.
## [param spared]: our creature the payment taps or sacrifices, which
## blocks nothing afterwards (null: none).
static func pick(g: MtgGame, pilot, source: CardInstance, intent: EffectIntent,
		spec: TargetSpec, spared: CardInstance) -> Dictionary:
	var pid: int = pilot.pid
	if not pilot.profile.casts_timed_spells or intent == null or not intent.weakens():
		return {}
	if g.active_player == pid or g.combat_damage_prevented or g.awaiting_attackers \
			or g.awaiting_blockers or not g.stack.is_empty() or g.combat.attackers.is_empty():
		return {}
	var step := g.current_step()
	var before_blocks := step == Mtg.Step.DECLARE_ATTACKERS
	if not before_blocks and step != Mtg.Step.DECLARE_BLOCKERS:
		return {}
	# A blocker of ours that the payment taps or sacrifices is one whose
	# block the outcome below would still count: not read here.
	if not before_blocks and spared != null and g.combat.blocks.has(spared.id):
		return {}
	# The board as it stands, the source still free to block.
	var base_worth := _worth(g, pilot, _outcome(g, pilot, null, null, before_blocks, false))
	var best: Dictionary = {}
	for attacker in pilot._declared_attackers(g):
		if attacker.controller_id == pid:
			continue
		if spec != null and not g.target_legal_at(spec, TargetRef.card(attacker), source, 0):
			continue
		var after := _outcome(g, pilot, attacker, spared, before_blocks, true, intent)
		if before_blocks and not (after["killed"] as Array).has(attacker.id):
			continue   # no block kills it yet: the blocks-known moment's
		var gain := _worth(g, pilot, after) - base_worth
		if gain > float(best.get("value", 0.0)) + 0.000001:
			best = {"target": attacker, "value": gain}
	return best


## THE INSTANT IN HAND, an arm of [method AiPlayer._defensive_combat_response]:
## a spell whose every effect is a shrink of one creature ([method
## EffectIntent.weakens]), cast on the attacker [method pick] names when
## what it buys is worth the card. "" when none is cast.
static func cast(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	if not pilot.profile.casts_timed_spells or g.active_player == pid \
			or g.combat.attackers.is_empty() or not g.stack.is_empty():
		return ""
	var sources: Array = pilot._spell_sources(g)
	var best: CardInstance = null
	var best_pick: Dictionary = {}
	for inst in g.players[pid].hand:
		if inst.data.is_modal() or not _only_shrinks(inst.data.spell_effects):
			continue
		if pilot._refused.has(str(inst.id)) or pilot._cast_gate(g, inst) != "" \
				or not g.casts_at_instant_speed(pid, inst):
			continue
		var extra: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, extra,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, extra):
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		var chosen := pick(g, pilot, inst, intent, intent.target_spec, null)
		if chosen.is_empty():
			continue
		var bar := maxf(INSTANT_BAR, Evaluator.card_value(inst.data))
		if float(chosen["value"]) < bar \
				or float(chosen["value"]) <= float(best_pick.get("value", 0.0)):
			continue
		best = inst
		best_pick = chosen
	if best == null:
		return ""
	var target: CardInstance = best_pick["target"]
	return pilot._cast_response(g, best, [TargetRef.card(target)], 0,
		"cast %s on %s" % [best.data.card_name, target.data.card_name])


## Is every effect of [param effects] a shrink of ONE target creature — a
## set base or a pump that takes, aimed (no self pump, no role of its own,
## no second target)?
static func _only_shrinks(effects: Array) -> bool:
	if effects.is_empty():
		return false
	for e in effects:
		if e.target_spec == null or e.target_min > 1 or e.target_count_is_x \
				or e.ai_role != &"" or e.ai_helpful:
			return false
		if e is SetBasePowerToughnessEffect:
			continue
		if not (e is PumpEffect) or (e as PumpEffect).self_mode:
			return false
	return EffectIntent.read(effects).weakens()


## What the combat comes to — `{"through": damage that lands on us,
## "killed": their attackers that die, "lost": our creatures that die}` —
## on the board as it stands, or with [param target] shrunk by [param
## intent] ([param shrunk]). Before blocks it is the pilot's own block
## plan without [param spared]; once blocks are known it is the declared
## combat.
static func _outcome(g: MtgGame, pilot, target: CardInstance, spared: CardInstance,
		before_blocks: bool, shrunk: bool, intent: EffectIntent = null) -> Dictionary:
	if not shrunk:
		return _plan(g, pilot, spared) if before_blocks else _declared(g, pilot)
	var nested := g.undo_log != null
	var mark := g.make_mark()
	if intent.sets_base:
		g.continuous.add_until_eot_base_pt(target.id, intent.base_power, intent.base_toughness)
	if intent.pumps and (intent.pump_power != 0 or intent.pump_toughness != 0):
		g.continuous.add_until_eot_pump(target.id, intent.pump_power, intent.pump_toughness)
	g.recalculate()
	# THE SHRINK THAT KILLS (CR 704.5f, 704.5g): no toughness left, or the
	# damage already marked is lethal now. Such a body strikes nothing —
	# its power is taken too, for the readings below — and is counted dead.
	var dies := target.cur_toughness <= 0 \
		or (target.damage >= target.cur_toughness and not target.cur_indestructible)
	if dies and target.cur_power > 0:
		g.continuous.add_until_eot_pump(target.id, -target.cur_power, 0)
		g.recalculate()
	var out := _plan(g, pilot, spared) if before_blocks else _declared(g, pilot)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	if dies:
		var killed: Array = out["killed"]
		if not killed.has(target.id):
			killed.append(target.id)
		var lost: Array = []
		for id in out["lost"]:
			# Nothing it blocked dies to it any more.
			var body := g.find_instance(int(id))
			if body == null or not _faces_only(g, body, target):
				lost.append(id)
		out["lost"] = lost
	return out


## Is [param body] in combat against [param attacker] alone?
static func _faces_only(g: MtgGame, body: CardInstance, attacker: CardInstance) -> bool:
	var against: Variant = g.combat.blocks.get(body.id)
	if against == null:
		return false
	if against is Array:
		return (against as Array).size() == 1 and int((against as Array)[0]) == attacker.id
	return int(against) == attacker.id


## The pilot's own block plan for the declared attack, [param spared] left
## out of it: what it lets through, kills and loses ([method
## COMBAT_READS.defence_worth]'s reading, kept as ids for the pricing).
static func _plan(g: MtgGame, pilot, spared: CardInstance) -> Dictionary:
	var attackers: Array[CardInstance] = pilot._declared_attackers(g)
	attackers.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		return a.cur_power > b.cur_power)
	var free: Array[CardInstance] = pilot._untapped_creatures(g, pilot.pid)
	if spared != null:
		free.erase(spared)
	var used: Array[int] = []
	var plan: Dictionary = pilot._block_choice(g, attackers, free, used)
	var out := {"through": COMBAT_READS.damage_through(g, pilot, attackers, plan),
		"killed": [], "lost": []}
	for attacker in attackers:
		var band: Array[CardInstance] = []
		for blocker_id in plan:
			if int(plan[blocker_id]) == attacker.id:
				var body := g.find_instance(int(blocker_id))
				if body != null:
					band.append(body)
		if band.is_empty():
			continue
		if pilot._band_kills(g, attacker, band):
			(out["killed"] as Array).append(attacker.id)
		for body in band:
			if pilot._dies_to(g, body, attacker):
				(out["lost"] as Array).append(body.id)
	return out


## The declared combat's own outcome: the damage that lands ([method
## AiPlayer._declared_damage]) and who dies in it ([method
## AiPlayer._dies_in_combat]).
static func _declared(g: MtgGame, pilot) -> Dictionary:
	var through := 0
	for landed in (pilot._declared_damage(g) as Dictionary).values():
		through += int(landed)
	var out := {"through": through, "killed": [], "lost": []}
	for attacker in pilot._declared_attackers(g):
		if attacker.controller_id != pilot.pid and pilot._dies_in_combat(g, attacker):
			(out["killed"] as Array).append(attacker.id)
	for id in g.combat.blocks:
		var body := g.find_instance(int(id))
		if body != null and body.controller_id == pilot.pid and pilot._dies_in_combat(g, body):
			(out["lost"] as Array).append(body.id)
	return out


## [param outcome] priced on the board as it stands (see the note above).
static func _worth(g: MtgGame, pilot, outcome: Dictionary) -> float:
	var life: int = g.players[pilot.pid].life
	var through := int(outcome["through"])
	if through >= life:
		return LOST_GAME
	var worth := -float(through) * float(pilot._life_price(life))
	for id in outcome["killed"]:
		var body := g.find_instance(int(id))
		if body != null and not COMBAT_READS.worthless_tomorrow(g, body):
			worth += float(pilot._victim_value(g, body))
	for id in outcome["lost"]:
		var body := g.find_instance(int(id))
		if body != null and not COMBAT_READS.worthless_tomorrow(g, body):
			worth -= Evaluator.permanent_value(body, pilot.profile)
	return worth
