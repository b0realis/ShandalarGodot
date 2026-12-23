extends RefCounted
## A TAPPED BLOCKER DEALS NOTHING — the 1997 rule in the computer's hands
## (the owner, 2026-12-23; [method RulesOptions.tapped_blockers_deal_nothing]
## has the sources). Under the Fifth Edition rules a blocker tapped before
## the combat damage deals none and still takes it, so a {T} ability used by
## a blocker is a choice: a Prodigal Sorcerer pings OR fights. Under the
## modern rules (CR 506.4b) it does both, and everything here is silent.
##
## Three readings, all [member AiProfile.forecasts_tactics], all of the
## public board, and all measured by the engine's own combat ([method
## CombatReads._forecast_with], [method MtgGame.forecast_damage]) under the
## search journal, never by a second arithmetic:
##
##  * THE PRICE ([method price]) of a {T} ability of our own blocker, for
##    [method AiPlayer._ability_option]: what the declared combat loses when
##    the ability is used, its own effect counted.
##  * THE LAST PING ([method _ping]), after their attack is blocked: the shot
##    of a blocker of ours that leaves the combat better than fighting on —
##    the attacker killed before it strikes, or a last point from a body that
##    dies anyway.
##  * THEIR BLOCKER, TAPPED ([method _tap_theirs]), after our attack is
##    blocked: an Icy Manipulator or a Twiddle on the blocker whose damage
##    decides the fight. Our attacker stays blocked and is not struck back.

const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const KEYWORD_PUMPS := preload("res://engine/ai/keyword_pumps.gd")
const SPELL_TIMING := preload("res://engine/ai/spell_timing.gd")

## The most targets one source is forecast on.
const AIM_CAP := 8


static func applies(g: MtgGame, pilot) -> bool:
	return g.rules.tapped_blockers_deal_nothing() and pilot.profile.forecasts_tactics


## What the declared combat is worth less to the pilot when [param inst], a
## blocker of ours with its damage still to deal, taps for its ability
## [param index] at [param targets]: 0.0 when it is no such blocker, when the
## ability has no {T}, and when the ability wins at least what the tap loses.
static func price(g: MtgGame, pilot, inst: CardInstance, index: int, targets: Array) -> float:
	var ability: ActivatedAbility = inst.cur_activated_abilities[index]
	if not ability.tap_cost or not applies(g, pilot) or not g.tap_forfeits_damage(inst):
		return 0.0
	var base := g.forecast_damage(true)
	var after: Dictionary = COMBAT_READS._forecast_with(g, inst, index, targets)
	if after.is_empty():
		after = _with_tapped(g, inst)   # not to be forecast whole: the tap alone
	return maxf(-COMBAT_READS._fight_gain(g, pilot, base, after), 0.0)


## The declared combat with [param body] tapped and nothing else changed.
static func _with_tapped(g: MtgGame, body: CardInstance) -> Dictionary:
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec(body, &"tapped")
	body.tapped = true
	var out := g.forecast_damage(true)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return out


## One play in a declared combat whose blocks are made, or "".
static func respond(g: MtgGame, pilot) -> String:
	if not applies(g, pilot) or g.current_step() != Mtg.Step.DECLARE_BLOCKERS \
			or g.awaiting_blockers or g.combat.blocks.is_empty() \
			or g.combat_damage_prevented or not g.stack.is_empty():
		return ""
	return _tap_theirs(g, pilot) if g.active_player == pilot.pid else _ping(g, pilot)


# --------------------------------------------------- their blocker, tapped --

static func _tap_theirs(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var marks: Array[CardInstance] = []
	for id in g.combat.blocks:
		var blocker := g.find_instance(int(id))
		if blocker != null and blocker.controller_id != pid and marks.size() < AIM_CAP \
				and g.tap_forfeits_damage(blocker):
			marks.append(blocker)
	if marks.is_empty():
		return ""
	var base := g.forecast_damage(true)
	# Which of them is worth it at all, before any source is looked for.
	marks = marks.filter(func(b: CardInstance) -> bool:
		return COMBAT_READS._fight_gain(g, pilot, base, _with_tapped(g, b)) > 0.0)
	if marks.is_empty():
		return ""
	var best := {}
	for source in g.players[pid].battlefield:
		for index in source.cur_activated_abilities.size():
			var ability: ActivatedAbility = source.cur_activated_abilities[index]
			var intent := EffectIntent.read(ability.effects, source.data.card_name)
			if not intent.is_tap_utility() or not _usable(g, pilot, source, index):
				continue
			best = _better(best, _best_aim(g, pilot, base, source, index, intent, marks, []))
	if not best.is_empty() and float(best["value"]) >= float(pilot.ABILITY_BAR_UPKEEP):
		var used := _activate(g, pilot, best, "taps %s with %s")
		if used != "":
			return used
	return _tap_spell(g, pilot, marks)


## The instant that taps a creature, on the blocker it turns the fight on:
## worth more than the card, and than the mana held for a better one
## ([method KeywordPumps._cast]).
static func _tap_spell(g: MtgGame, pilot, marks: Array[CardInstance]) -> String:
	var cards: Array[CardInstance] = KEYWORD_PUMPS._candidates(g, pilot,
		func(it: EffectIntent) -> bool: return it.is_tap_utility())
	if cards.is_empty():
		return ""
	var before: Dictionary = SPELL_TIMING.combat_baseline(g, pilot)
	var best: CardInstance = null
	var aim: CardInstance = null
	var best_value := 0.0
	for inst in cards:
		if inst.data.cost.has_x:
			continue
		var spec := EffectIntent.read(inst.data.spell_effects, inst.data.card_name).target_spec
		for mark in marks:
			if spec == null or not spec.is_legal(g, TargetRef.card(mark), inst):
				continue
			var seen: Dictionary = SPELL_TIMING.forecast(g, pilot, inst,
				[TargetRef.card(mark)], 0, 0, true)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var value := float(seen["swing"]) - float(before["swing"])
			if value > best_value:
				best = inst
				aim = mark
				best_value = value
	return KEYWORD_PUMPS._cast(g, pilot, best, aim, best_value, "%s taps their blocker %s")


# ------------------------------------------------------------ the last ping --

static func _ping(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var base := {}
	var best := {}
	for id in g.combat.blocks:
		var body := g.find_instance(int(id))
		if body == null or body.controller_id != pid or body.zone != Mtg.Zone.BATTLEFIELD \
				or body.tapped:
			continue
		for index in body.cur_activated_abilities.size():
			var ability: ActivatedAbility = body.cur_activated_abilities[index]
			if not ability.tap_cost:
				continue
			var intent := EffectIntent.read(ability.effects, body.data.card_name)
			if intent.damage <= 0 or intent.target_spec == null or intent.self_damage > 0 \
					or not _usable(g, pilot, body, index):
				continue
			if base.is_empty():
				base = g.forecast_damage(true)
			var marks: Array[CardInstance] = []
			for attacker_id in g.combat.attackers:
				var attacker := g.find_instance(int(attacker_id))
				if attacker != null and attacker.zone == Mtg.Zone.BATTLEFIELD \
						and marks.size() < AIM_CAP:
					marks.append(attacker)
			var option := _best_aim(g, pilot, base, body, index, intent, marks,
				[TargetRef.player(g.opponent_of(pid))])
			# A body that lives through the combat has the same shot at their
			# end step, so a small gain waits for it; one that dies anyway
			# has not.
			var bar: float = pilot.ABILITY_BAR_UPKEEP \
				if (base["alive"] as Dictionary).has(body.id) else pilot.ABILITY_BAR_SINK
			if not option.is_empty() and float(option["value"]) >= bar:
				best = _better(best, option)
	return "" if best.is_empty() else _activate(g, pilot, best, "shoots %s with %s")


# ---------------------------------------------------------------- helpers --

## May the pilot use ability [param index] of [param source] now, at a price
## that is mana and a tap and nothing else, and can it pay?
static func _usable(g: MtgGame, pilot, source: CardInstance, index: int) -> bool:
	var ability: ActivatedAbility = source.cur_activated_abilities[index]
	if ability.sacrifice_cost or ability.sacrifice_filter.is_valid() or ability.return_cost \
			or ability.cost == null or ability.cost.has_x or ability.discard_cost > 0 \
			or ability.random_discard_cost > 0 or ability.tap_permanent_count > 0 \
			or ability.counter_cost_kind != "" or not ability.object_costs.is_empty() \
			or pilot._refused.has("%d:%d" % [source.id, index]) \
			or not pilot._ability_available(g, source, index) \
			or g.ability_announce_refusal(pilot.pid, source, index) != "":
		return false
	var pay := g.ability_payment(pilot.pid, source, index, 0)
	var extra := int(pay.extra)
	if pilot._cost_is_free(pay.cost) and extra == 0:
		return true
	return not ManaPlanner.plan(g, pilot.pid, pay.cost, extra, pay.usage,
		pilot._tap_spared(source, ability)).is_empty()


static func _best_aim(g: MtgGame, pilot, base: Dictionary, source: CardInstance, index: int,
		intent: EffectIntent, marks: Array[CardInstance], players: Array) -> Dictionary:
	var ability: ActivatedAbility = source.cur_activated_abilities[index]
	var refs: Array = players.duplicate()
	for mark in marks:
		refs.append(TargetRef.card(mark))
	var mana := maxf(ability.cost.mana_value() - 1, 0) * 0.5   # [method AiPlayer._ability_option]'s
	var best := {}
	for ref: TargetRef in refs:
		if not intent.target_spec.is_legal(g, ref, source) \
				or not g.target_legal_at(intent.target_spec, ref, source, 0):
			continue
		var after: Dictionary = COMBAT_READS._forecast_with(g, source, index, [ref])
		if after.is_empty():
			continue
		best = _better(best, {"src": source, "index": index, "target": ref,
			"value": float(COMBAT_READS._fight_gain(g, pilot, base, after)) - mana})
	return best


static func _better(a: Dictionary, b: Dictionary) -> Dictionary:
	if b.is_empty() or (not a.is_empty() and float(a["value"]) >= float(b["value"])):
		return a
	return b


static func _activate(g: MtgGame, pilot, option: Dictionary, verb: String) -> String:
	var source: CardInstance = option["src"]
	var index := int(option["index"])
	var ability: ActivatedAbility = source.cur_activated_abilities[index]
	var targets := [option["target"]]
	# A held instant's mana is spent only on something half again its worth,
	# unless both can be paid ([method SpellTiming._heal_reserve_ok]).
	if not SPELL_TIMING._heal_reserve_ok(g, pilot, option, float(option["value"])):
		return ""
	var pay := g.ability_payment(pilot.pid, source, index, 0)
	if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
			pilot._spared_for(g, source, ability, targets)):
		return ""
	var err := g.activate_ability(pilot.pid, source, index, targets)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [source.data.card_name, err])
		pilot._refused["%d:%d" % [source.id, index]] = true
		return ""
	return verb % [g.target_label(option["target"]), source.data.card_name]
