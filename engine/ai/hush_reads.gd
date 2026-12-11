extends RefCounted
## THE PREVENTION ABILITIES READ (AI campaign 2026-12-11, furza U1;
## docs/ROADMAP.md 2026-12-08 "Left for later", 2026-12-10 "the prevention
## abilities ... are still not read"). Behind [member
## AiProfile.hushes_combat_damage]; every function answers as if it were
## absent when the switch is off.
##
## A HUSH is an activated ability whose one effect prevents all the combat
## damage its target creature would deal this turn ([PreventCombatDamageEffect]
## in its targeted form): Lady Evangela and Horn of Deafening (Legends),
## Safeguard (Tempest), Songstitcher (Urza's Saga), Benalish Missionary
## (Weatherlight), Resistance Fighter (Visions, its own sacrifice), Gossamer
## Chains (Visions, its own return). No card is named; each is read by its
## shape. Before, none was ever activated: the response moment admits only
## an expansion reading, and no reader knew the shape.
##
## Two moments, both on the engine's own forecast (docs/fair-play.md: the
## board, the stack, the declared combat; [method MtgGame.forecast_damage]
## is public by construction):
##  * AFTER BLOCKS ([method _after_blocks]), in its own attack or theirs:
##    the opponent's creature in the combat whose combat damage costs us the
##    most — their unblocked attacker at our life, their attacker about to
##    kill our blocker, their blocker about to kill our attacker — the
##    activation itself tried for real under the search journal (the mana
##    lent, the source tapped, a sacrifice or return paid: [method
##    SpellTiming.forecast_heal]) and taken when the board it leaves beats
##    the board without it by the response bar plus the mana it spends, or
##    when it saves the game. Fend Off's reading ([method UrzaCards.fend_off])
##    for an ability.
##  * BEFORE BLOCKS ([method _before_blocks]), in their attack only: their
##    attacker that a blocker of ours kills but dies to — hushed first, it is
##    blocked and killed for nothing (the block planner reads the hush: see
##    [method silenced]). Never while the attack as declared reaches our
##    panic line: the hush is then kept for whatever the blocks leave.
## Their side of the same shape is read where every planner reads combat
## damage: a hushed creature lands nothing ([method silenced], asked by
## [method AiPlayer._damage_after_prevention]).
##
## SOUL SCULPTOR (U3, [member AiProfile.wakes_urza_engines], [method
## is_sculpt]): "target creature becomes an enchantment and loses all
## abilities" takes their creature out of a declared combat — the same
## after-blocks reading, the same forecast.

const SPELL_TIMING := preload("res://engine/ai/spell_timing.gd")

## The most bodies of theirs a moment tries (each a forecast per hush).
const AIM_CAP := 8


## Does [param hitter] deal no combat damage this turn — a hush on it, read
## by the block and attack predicates ([method
## AiPlayer._damage_after_prevention])? False with the switch off.
static func silenced(pilot, hitter: CardInstance) -> bool:
	return pilot.profile.hushes_combat_damage and hitter.cur_prevent_combat_damage_dealt


## Is [param ability] a hush: one effect, a targeted prevention of the combat
## damage its target deals (the "dealt to it" half may ride along), no X?
static func is_hush(ability: ActivatedAbility) -> bool:
	if ability == null or ability.effects.size() != 1 or ability.cost == null \
			or ability.cost.has_x:
		return false
	var e: EffectBase = ability.effects[0]
	if not (e is PreventCombatDamageEffect) or e.target_spec == null:
		return false
	var hush := e as PreventCombatDamageEffect
	return hush.targeted_mode and hush.prevent_dealt


## Is [param ability] a SCULPT: one effect that turns target creature into
## an enchantment with no abilities ("Target creature becomes an enchantment
## and loses all abilities until a player casts a creature spell." — Soul
## Sculptor, U3)? In a declared combat it takes that creature out of the
## fight (CR 506.4), which the forecast reads; read by its line.
static func is_sculpt(ability: ActivatedAbility) -> bool:
	if ability == null or ability.effects.size() != 1 or ability.cost == null \
			or ability.cost.has_x:
		return false
	var e: EffectBase = ability.effects[0]
	if e.target_spec == null or e.target_spec.kind != TargetSpec.Kind.CREATURE:
		return false
	var line := ability.text.to_lower()
	return line.contains("target creature becomes an enchantment") \
		and line.contains("loses all abilities")


## The hushes of ours that may be used now, cheapest first: {src, index,
## price} — the pilot's own gate on the ability ([method
## AiPlayer._ability_available], its riders priced), payable from our sources
## without tapping itself; the price is the mana, the bodies a cost taps
## (the sacrifice or the return is in the forecast itself). The sculpts join
## them under [member AiProfile.wakes_urza_engines] unless [param
## hushes_only] (before blocks, where only a hush leaves the attacker to be
## blocked).
static func hushes(g: MtgGame, pilot, hushes_only := false) -> Array:
	var out: Array = []
	var sources: Array = []
	var hush_on: bool = pilot.profile.hushes_combat_damage
	var sculpt_on: bool = pilot.profile.wakes_urza_engines and not hushes_only
	for src in g.players[pilot.pid].battlefield:
		for index in src.cur_activated_abilities.size():
			var ability: ActivatedAbility = src.cur_activated_abilities[index]
			if not ((hush_on and is_hush(ability)) or (sculpt_on and is_sculpt(ability))) \
					or not pilot._ability_available(g, src, index, true):
				continue
			if sources.is_empty():
				sources = pilot._mana_sources(g)
			var mana: int = pilot.MIRAGE_TACTICS.ability_mana(g, pilot, src, index, sources)
			if mana < 0:
				continue
			out.append({"src": src, "index": index,
				"price": float(mana) * 0.5 + float(ability.tap_permanent_count) * 0.75})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if float(a["price"]) != float(b["price"]):
			return float(a["price"]) < float(b["price"])
		return (a["src"] as CardInstance).id < (b["src"] as CardInstance).id)
	return out


## THE MOMENT, asked by [method UrzaSpells.respond] (a seat that holds
## instants, [member AiProfile.forecasts_tactics]): one hush activated, or "".
static func respond(g: MtgGame, pilot) -> String:
	if not (pilot.profile.hushes_combat_damage or pilot.profile.wakes_urza_engines) \
			or not g.stack.is_empty() \
			or g.combat.attackers.is_empty() or g.combat_damage_prevented \
			or g.awaiting_attackers or g.awaiting_blockers:
		return ""
	var step := g.current_step()
	if step == Mtg.Step.DECLARE_BLOCKERS:
		return _after_blocks(g, pilot)
	if step == Mtg.Step.DECLARE_ATTACKERS and g.active_player != pilot.pid \
			and pilot.profile.hushes_combat_damage:
		return _before_blocks(g, pilot)
	return ""


## Their creatures in the declared combat that deal combat damage: their
## attackers, and their blockers of our attackers.
static func _their_bodies(g: MtgGame, pilot) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var ids: Array = []
	for id in g.combat.attackers:
		ids.append(int(id))
		for blocker in g.combat.blockers_of(int(id)):
			ids.append(int(blocker))
	for id in ids:
		var body := g.find_instance(int(id))
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD or body.controller_id == pilot.pid \
				or body.cur_power <= 0 or body.cur_prevent_combat_damage_dealt or out.has(body):
			continue
		out.append(body)
		if out.size() >= AIM_CAP:
			break
	return out


## May [param hush] name [param ref]?
static func _aims(g: MtgGame, hush: Dictionary, ref: TargetRef) -> bool:
	var src: CardInstance = hush["src"]
	var ability: ActivatedAbility = src.cur_activated_abilities[int(hush["index"])]
	return ability.effects[0].target_spec.is_legal(g, ref, src)


## AFTER BLOCKS: the hush on the body of theirs whose combat damage costs us
## the most, by the forecast with the activation made against the forecast
## without it.
static func _after_blocks(g: MtgGame, pilot) -> String:
	var bodies := _their_bodies(g, pilot)
	if bodies.is_empty():
		return ""
	var options := hushes(g, pilot)
	if options.is_empty():
		return ""
	var base: Dictionary = SPELL_TIMING._measure(g, pilot, SPELL_TIMING._census(g, pilot),
		g.forecast_damage(true))
	var best: Array = []
	var best_gain: float = float(pilot.ABILITY_BAR_UPKEEP)
	for body in bodies:
		var ref := TargetRef.card(body)
		for hush in options:
			if not _aims(g, hush, ref):
				continue
			var seen: Dictionary = SPELL_TIMING.forecast_heal(g, pilot, [[hush, [ref]]], true)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var gain: float = float(seen["swing"]) - float(base["swing"]) - float(hush["price"])
			if int(seen["end"]) > int(base["end"]):
				gain = SPELL_TIMING.GAME
			if (best.is_empty() and gain >= best_gain) or gain > best_gain:
				best = [hush, ref]
				best_gain = gain
	if best.is_empty() or not SPELL_TIMING._heal_reserve_ok(g, pilot, best[0], best_gain):
		return ""
	return _activate(g, pilot, best[0], [best[1]])


## BEFORE BLOCKS (their attack): their attacker that a free blocker of ours
## kills and dies to — hushed, the block kills it for nothing. The dearest
## such attacker, when it is worth the bar and the mana; never while the
## attack as declared reaches our panic line (the hush waits for the blocks).
static func _before_blocks(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	if pilot._in_danger(g):
		return ""
	var options := hushes(g, pilot, true)
	if options.is_empty():
		return ""
	var best: Array = []
	var best_gain: float = float(pilot.ABILITY_BAR_UPKEEP)
	for id in g.combat.attackers:
		var attacker := g.find_instance(int(id))
		if attacker == null or attacker.zone != Mtg.Zone.BATTLEFIELD \
				or attacker.controller_id == pid or attacker.cur_power <= 0 \
				or attacker.cur_prevent_combat_damage_dealt:
			continue
		var ref := TargetRef.card(attacker)
		for hush in options:
			if not _aims(g, hush, ref) or not _freed_kill(g, pilot, hush, attacker):
				continue
			var gain: float = float(pilot._victim_value(g, attacker)) - float(hush["price"])
			if (best.is_empty() and gain >= best_gain) or gain > best_gain:
				best = [hush, ref]
				best_gain = gain
			break   # the cheapest hush that reaches it
	if best.is_empty() or not SPELL_TIMING._heal_reserve_ok(g, pilot, best[0], best_gain):
		return ""
	return _activate(g, pilot, best[0], [best[1]])


## Is there a free blocker of ours — not the hush's own source when the
## ability taps it — that may block [param attacker], kills it, and dies to
## it unless it is hushed?
static func _freed_kill(g: MtgGame, pilot, hush: Dictionary, attacker: CardInstance) -> bool:
	var src: CardInstance = hush["src"]
	var ability: ActivatedAbility = src.cur_activated_abilities[int(hush["index"])]
	for body in g.players[pilot.pid].battlefield:
		if not body.is_creature() or body.tapped or (body == src and ability.tap_cost):
			continue
		if CombatState.block_illegality(g, body, attacker, pilot.pid) != "":
			continue
		if pilot._dies_to(g, attacker, body) and pilot._dies_to(g, body, attacker):
			return true
	return false


## The hush used for real, the pilot's own payer: "" when the engine refuses
## it (and it is not offered again this step).
static func _activate(g: MtgGame, pilot, hush: Dictionary, targets: Array) -> String:
	var pid: int = pilot.pid
	var src: CardInstance = hush["src"]
	var index := int(hush["index"])
	var ability: ActivatedAbility = src.cur_activated_abilities[index]
	if g.ability_announce_refusal(pid, src, index) != "":
		pilot._refused["%d:%d" % [src.id, index]] = true
		return ""
	var pay := g.ability_payment(pid, src, index, 0)
	if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
			pilot._spared_for(g, src, ability, targets)):
		return ""
	var err := g.activate_ability(pid, src, index, targets)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [src.data.card_name, err])
		pilot._refused["%d:%d" % [src.id, index]] = true
		return ""
	var hushed := g.find_instance((targets[0] as TargetRef).instance_id)
	return "activated %s on %s" % [src.data.card_name,
		hushed.data.card_name if hushed != null else "a creature"]
