extends RefCounted
## THE URZA BLOCK'S ACTIVATIONS NEVER USED (AI campaign 2026-12-11, furza
## U3; docs/pack-10-urza-block.md "Known AI limits": "Witch Engine, Goblin
## Welder, Soul Sculptor, ... Extruder ... are never activated"; the
## sacrifice outlets "take the generic pick"). Behind [member
## AiProfile.wakes_urza_engines]; every function answers as if it were absent
## when the switch is off. Soul Sculptor's combat reading lives with the
## hushes (hush_reads.gd `is_sculpt`).
##  * GOBLIN WELDER ([method weld_option], from [method UrzaSpells.option]):
##    "target artifact a player controls and target artifact card in that
##    player's graveyard ... simultaneously sacrifices the artifact and returns
##    the artifact card". Our cheapest artifact for the best artifact card in
##    our graveyard, or their best artifact for the worst card in theirs —
##    whichever gains most, when it clears the moment's bar. Graveyards and
##    the board are public (docs/fair-play.md).
##  * THE DOOMED BODY FED TO AN OUTLET ([method feed_doomed], from [method
##    UrzaSpells.respond]): their spell or ability on top of the stack kills
##    a creature of ours; an outlet of ours that eats "a creature" and pays
##    by the eaten body's power (Greater Good's cards, Bloodshot Cyclops's
##    damage) is activated with THAT body — the engine's question steered
##    to it ([method fodder_pick], asked by [method AiPlayer.answer_card]).
##    The generic pick fed the cheapest body and let the doomed one die for
##    nothing.

## The pilot's meta key for the body an activation of ours is to eat.
const _FODDER := &"furza_fodder"


# ============================================================ Goblin Welder --

## Is [param ability] a weld: two targets, an artifact a player controls and
## an artifact card in that player's graveyard, swapped as it resolves?
## Read by its printed line.
static func is_weld(ability: ActivatedAbility) -> bool:
	if ability == null or ability.effects.size() != 2:
		return false
	var line := ability.text.to_lower()
	return line.contains("sacrifices the artifact and returns the artifact card")


## GOBLIN WELDER, a line of the ability scorer through [method
## UrzaSpells.option]: null when [param s]'s ability [param index] is no
## weld or the switch is off; {} when no swap is worth it now; otherwise
## {value, targets}. In our main phase, their upkeep or the mana sink (the
## {T} untaps anyway); never in answer to something on the stack.
static func weld_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Variant:
	if not pilot.profile.wakes_urza_engines:
		return null
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	if not is_weld(a):
		return null
	if not window in ["MAIN", "UPKEEP", "SINK"] or not g.stack.is_empty():
		return {}
	var pid: int = pilot.pid
	var best := {}
	var best_value := 0.0
	for who in [pid, g.opponent_of(pid)]:
		for artifact in g.players[who].battlefield:
			if not artifact.is_type(Mtg.CardType.ARTIFACT):
				continue
			var first := TargetRef.card(artifact)
			if not a.effects[0].target_spec.is_legal(g, first, s):
				continue
			var here: float = float(pilot._own_value(g, artifact)) if who == pid \
				else float(pilot._victim_value(g, artifact))
			for card in g.players[who].graveyard:
				if card.owner_id != who or not card.data.is_type(Mtg.CardType.ARTIFACT):
					continue
				var second := TargetRef.card(card)
				if not g.target_legal_at(a.effects[1].target_spec, second, s, 0, [first]):
					continue
				var back := Evaluator.card_value(card.data)
				# Ours: what comes back less what goes; theirs: the other way.
				var gain: float = back - here if who == pid else here - back
				if gain > best_value:
					best_value = gain
					best = {"value": gain, "targets": [first, second]}
	return best


# =========================================================== the outlets --

## Does [param ability] eat "a creature" of ours as its cost and pay by the
## eaten body's power ("draw cards equal to the sacrificed creature's power",
## "damage equal to the sacrificed creature's power")?
static func power_outlet(ability: ActivatedAbility) -> String:
	if ability == null or not ability.sacrifice_filter.is_valid() or ability.sacrifice_count > 1:
		return ""
	var line := ability.text.to_lower()
	if not line.contains("sacrifice a creature"):
		return ""
	if line.contains("draw cards equal to the sacrificed creature's power"):
		return "draw"
	if line.contains("damage equal to the sacrificed creature's power"):
		return "damage"
	return ""


## THE DOOMED BODY FED TO AN OUTLET, asked by [method UrzaSpells.respond]
## with their spell or ability on top of the stack: [param doomed], our
## creature it kills (the pilot's own doom reading), eaten by the outlet of
## ours whose payment by its power is worth most — cards beyond the three
## discarded (Greater Good), or the shot at their best creature its power
## kills, else their face (Bloodshot Cyclops). "" when none is worth it.
static func feed_doomed(g: MtgGame, pilot, doomed: CardInstance) -> String:
	if not pilot.profile.wakes_urza_engines or doomed == null:
		return ""
	var pid: int = pilot.pid
	var power := maxi(doomed.cur_power, 0)
	if power <= 0:
		return ""
	var best := {}
	var best_value: float = float(pilot.ABILITY_BAR_UPKEEP)
	var sources: Array = []
	for src in g.players[pid].battlefield:
		for index in src.cur_activated_abilities.size():
			var a: ActivatedAbility = src.cur_activated_abilities[index]
			var kind := power_outlet(a)
			if kind == "" or not a.sacrifice_filter.call(doomed) \
					or (doomed == src and not a.sacrifice_may_be_source) \
					or not pilot._ability_available(g, src, index, true):
				continue
			if sources.is_empty():
				sources = pilot._mana_sources(g)
			if pilot.MIRAGE_TACTICS.ability_mana(g, pilot, src, index, sources) < 0:
				continue
			var option := _outlet_value(g, pilot, src, a, kind, power)
			if not option.is_empty() and float(option["value"]) > best_value:
				best_value = float(option["value"])
				best = option
				best["src"] = src
				best["index"] = index
	if best.is_empty():
		return ""
	pilot.set_meta(_FODDER, {"turn": g.turn_number, "step": g.current_step(), "id": doomed.id})
	var src: CardInstance = best["src"]
	var index := int(best["index"])
	var a: ActivatedAbility = src.cur_activated_abilities[index]
	var pay := g.ability_payment(pid, src, index, 0)
	if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
			pilot._spared_for(g, src, a, best["targets"])):
		pilot.remove_meta(_FODDER)
		return ""
	var err := g.activate_ability(pid, src, index, best["targets"])
	pilot.remove_meta(_FODDER)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [src.data.card_name, err])
		pilot._refused["%d:%d" % [src.id, index]] = true
		return ""
	return "activated %s with %s" % [src.data.card_name, doomed.data.card_name]


## What an outlet paid by [param power] buys: {value, targets} or {}.
static func _outlet_value(g: MtgGame, pilot, src: CardInstance, a: ActivatedAbility,
		kind: String, power: int) -> Dictionary:
	var pid: int = pilot.pid
	var foe := g.opponent_of(pid)
	if kind == "draw":
		var me := g.players[pid]
		var draws := mini(power, me.library.size() - 1)
		# Three are discarded after: the cards beyond them, and the pick of
		# the worst three among the hand and the draws.
		var net := draws - 3
		if draws <= 0 or (net <= 0 and me.hand.size() + draws < 4):
			return {}
		return {"value": float(net) * float(pilot.profile.w_hand) + float(draws) * 0.5, "targets": []}
	# Damage to any target: their best creature the power kills, else the face.
	var spec: TargetSpec = null
	for e in a.effects:
		if e.target_spec != null:
			spec = e.target_spec
	if spec == null:
		return {}
	var best := {}
	var best_value := 0.0
	for body in g.players[foe].battlefield:
		if not body.is_creature() or body.cur_indestructible:
			continue
		var ref := TargetRef.card(body)
		if not spec.is_legal(g, ref, src):
			continue
		if power < body.cur_toughness - body.damage:
			continue
		var worth := float(pilot._victim_value(g, body))
		if worth > best_value:
			best_value = worth
			best = {"value": worth, "targets": [ref]}
	var face := TargetRef.player(foe)
	if spec.is_legal(g, face, src):
		var life := g.players[foe].life
		var hit := float(power) * 0.75 if power < life else float(pilot.LETHAL_WORTH)
		if hit > best_value:
			best = {"value": hit, "targets": [face]}
	return best


## The body an activation of ours was steered to eat, when the engine's
## sacrifice question comes and that body is among the choices — asked by
## [method AiPlayer.answer_card]; null otherwise.
static func fodder_pick(g: MtgGame, pilot, p_pid: int, candidates: Array[CardInstance]) -> CardInstance:
	if p_pid != pilot.pid or not pilot.has_meta(_FODDER):
		return null
	var meant: Dictionary = pilot.get_meta(_FODDER)
	if int(meant.get("turn", -1)) != g.turn_number or int(meant.get("step", -1)) != g.current_step():
		return null
	for candidate in candidates:
		if candidate.id == int(meant.get("id", -1)):
			return candidate
	return null


## THE STACK'S MOMENT, asked by [method UrzaSpells.respond]: their spell or
## ability on top kills a creature of ours — by the engine's own damage
## forecast, or a destruction aimed at it ([method EffectIntent.kills_from])
## — that no regeneration in reach saves; the dearest such body by power is
## fed to an outlet ([method feed_doomed]). "" otherwise.
static func respond(g: MtgGame, pilot) -> String:
	if not pilot.profile.wakes_urza_engines or g.stack.is_empty():
		return ""
	var pid: int = pilot.pid
	var top: StackItem = g.stack.back()
	if top.controller == pid:
		return ""
	var outlet := false   # nothing is read on a board without one
	for src in g.players[pid].battlefield:
		for a in src.cur_activated_abilities:
			outlet = outlet or power_outlet(a) != ""
	if not outlet:
		return ""
	var doomed: Array[CardInstance] = []
	if g.can_forecast_damage_top():
		var after := g.forecast_damage(false, true)
		for body in g.players[pid].battlefield:
			if body.is_creature() and not (after["alive"] as Dictionary).has(body.id):
				doomed.append(body)
	else:
		var intent := EffectIntent.read(top.effects, top.card.data.card_name if top.card != null else "")
		if intent.removes and not intent.bounces:
			for t in top.targets:
				if t == null or t.is_player:
					continue
				var body := g.find_instance(t.instance_id)
				if body != null and body.controller_id == pid and body.is_creature() \
						and body.zone == Mtg.Zone.BATTLEFIELD and intent.kills_from(top, body, t):
					doomed.append(body)
	var best: CardInstance = null
	for body in doomed:
		if body.cur_indestructible or pilot._shieldable(g, body):
			continue
		if best == null or body.cur_power > best.cur_power:
			best = body
	return feed_doomed(g, pilot, best) if best != null else ""
