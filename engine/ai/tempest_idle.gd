extends RefCounted
## THE TEMPEST CARDS PLAYED PLAINLY (the AI campaign of 2026-12-11, ftmp;
## [member AiProfile.wakes_tempest_cards]). The Tempest-block names the
## 2026-12-09 idle-cards entry left (docs/ROADMAP.md, "The Pack 8–10 cards
## the computer played poorly"; ledger duel-048), with the two Urza's Saga
## names of the same list, which the fair AI held or never used:
##  * A PUMP PAID WITH A CARD ([method card_pump_option]: Vampire Hounds,
##    Skyshroud Vampire, Canyon Drake). Every combat pump path asked the
##    discard gate unpriced ([method AiPlayer._ability_available]) and was
##    refused, and the priced scorer has no pump arm. Once blocks are known
##    the pump is bought when the combat it changes — read off the engine's
##    own damage forecast ([method combat_gain]) — is worth more than the
##    card thrown.
##  * A +1/+1 COUNTER PAID WITH A CARD ([method grow_option]: Flowstone
##    Sculpture, Amok): in a declared combat on the same reading; at the
##    mana sink only with a spare card, a land the table no longer needs
##    ([method spare_lands]) — for a random discard, a hand of nothing else.
##    The Sculpture's choice ([method answer]): flying while nothing of
##    theirs flies or has reach, else the counter; in combat the counter.
##  * MIND OVER MATTER ([method twiddle_option]): their blocker tapped
##    before our attack when that makes the attack lethal, or the attack
##    gains more than the card thrown. Its other moments keep the shared
##    tap reading.
##  * VOLRATH'S DUNGEON ([method dungeon_option]): a spare card for one of
##    their hand put back on top — a fresh draw they do not get. And THEIR
##    Dungeon ([method breakout_option]) paid off for its 5 life on our turn
##    while our life is high, our hand holds what it would take and theirs
##    holds what feeds it.
##  * CRAZED ARMODON and MOGG CANNON ([method doomed_pump_option], [method
##    cannon_option]), from the same 2026-10 list: a pump or a flight whose
##    price is the creature at the end step — the Armodon's once its body
##    is worth less than the combat it changes (the lethal point first), the
##    Cannon's for a lethal attack only.
##  * MANA LEECH ([method leech_option]): their land that costs them most
##    held down ([method choke_value]) when that is worth the body — their
##    only source of a color, a land of a small table — and let go at our
##    untap step once the body must block ([method leech_untap]).
##  * CARRION BEETLES ([method beetles_option]): their graveyard's best cards
##    exiled with mana the untap step would waste.
##  * TEMPTING LICID'S LURE ([method lure_licid_option], [method
##    lured_attack]): every creature of theirs able to block the lured
##    attacker must, so the rest of the attack meets only those that cannot
##    ([method lured_through]) — the licid hung, and the attack sent, when
##    that is lethal.
## Reads the public board, the opponent's hand SIZE, our own hand and the
## cost's cards only (docs/fair-play.md): a random discard is priced at the
## hand's average, never at the card it will be. No card is named; each
## shape is read off the typed effect, the role its card declares
## (`hand_to_library_top`, `destroy_source_for_life`, `licid`) or the
## ability's printed text (the constants below). Off, every
## function here answers as if it were absent (null, -1, or the
## declaration it was given).

const IDLE := preload("res://engine/ai/idle_cards.gd")
const HOMELANDS_TACTICS := preload("res://engine/ai/homelands_tactics.gd")
const TEMPEST_TACTICS := preload("res://engine/ai/tempest_tactics.gd")

## A land our table no longer needs, as the card a cost throws (the
## Evaluator's 1.5 is a land's worth to a deck still making its drops).
const SPARE_LAND := 0.25
## A +1/+1 counter, a lasting point of power and of toughness.
const COUNTER_WORTH := 2.0
## A fresh draw denied (the repeatable discard's card, [method
## AiPlayer._ability_option]).
const DENIED_DRAW := 3.0
## The turns of draws the opponent's Volrath's Dungeon is counted over.
const DUNGEON_TURNS := 2.0
## The least [method choke_value] a Mana Leech holds down: their only
## source of a color (+1.5 over a basic's 2.0), or a land of a table of four
## or fewer (+1.0) that is also one of two sources (+0.75).
const CHOKE_WORTH := 3.5
## Flowstone Sculpture's resolution prompt (cards/sets/tmp/_artifacts.gd).
const SCULPT_PROMPT_TAIL := ": a +1/+1 counter, or a keyword"
## The lure's static line (Tempting Licid's Aura half, Lure).
const LURE_LINE := "able to block enchanted creature do so"
## The shapes read off an ability's printed text (never an effect's
## describe(), which a self pump cannot answer): a pump's own end-step doom
## (Crazed Armodon), a flight lent until the end step that then destroys the
## creature (Mogg Cannon), the graveyard exile (Carrion Beetles).
const DOOM_SELF := "Destroy this creature at the beginning of the next end step."
const DOOM_FLIGHT := "gains flying until end of turn. Destroy that creature at the beginning of the next end step."
const GRAVE_EXILE := "Exile up to three target cards from a single graveyard."


static func on(pilot) -> bool:
	return pilot.profile.wakes_tempest_cards


# ------------------------------------------------------------------ the arm --

## [method AiPlayer._ability_option]'s arm for these shapes: null for any
## other ability (the other readers then answer), {} to refuse, or
## `{value, targets, bar?}`. A Pack 8–10 card only.
static func option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Variant:
	if not on(pilot) or s.data.script_set not in IDLE.PACK_SETS:
		return null
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	if a.effects.is_empty():
		return null
	var e: EffectBase = a.effects[0]
	if e.ai_role == &"destroy_source_for_life":
		return breakout_option(g, pilot, s, e, window)
	if s.controller_id != pilot.pid:
		return null
	if e.ai_role == &"hand_to_library_top":
		return dungeon_option(g, pilot, s, a, e, window)
	if e.ai_role == &"licid":
		return lure_licid_option(g, pilot, s, e, window)
	var thrown := a.discard_cost + a.random_discard_cost > 0
	if thrown and e is PumpEffect and (e as PumpEffect).self_mode \
			and not (e as PumpEffect).use_x_power:
		return card_pump_option(g, pilot, s, a, e, window)
	if thrown and e is CounterMarkerEffect and (e as CounterMarkerEffect).kind == "+1/+1":
		return grow_option(g, pilot, s, a, e, window)
	if thrown and e is TapEffect:
		return twiddle_option(g, pilot, s, a, e, window)
	if not thrown and e is PumpEffect and (e as PumpEffect).self_mode \
			and a.effects.size() > 1 and a.text.contains(DOOM_SELF):
		return doomed_pump_option(g, pilot, s, e, window)
	if a.tap_cost and e.target_spec != null and a.text.contains(DOOM_FLIGHT):
		return cannon_option(g, pilot, s, e, window)
	if a.tap_cost and s.data.may_skip_untap and e is TapEffect:
		return leech_option(g, pilot, s, e, window)
	if e.target_spec != null and e.target_spec.kind == TargetSpec.Kind.CARD_IN_ANY_GRAVEYARD \
			and e.target_max > 1 and a.text.contains(GRAVE_EXILE):
		return beetles_option(g, pilot, s, e, window)
	return null


# ------------------------------------------------------------ the card price --

## The lands of [param pid]'s hand the table no longer needs: every one
## once [constant IdleCards.LAND_DROP_TABLE] lands are down, else those
## beyond the drops still to make.
static func spare_lands(g: MtgGame, pid: int) -> int:
	var in_hand := 0
	for card in g.players[pid].hand:
		if card.is_land():
			in_hand += 1
	var table := 0
	for perm in g.players[pid].battlefield:
		if perm.is_land():
			table += 1
	return maxi(in_hand - maxi(IDLE.LAND_DROP_TABLE - table, 0), 0)


## What the cards [param a]'s discard throws are worth to us: the cheapest
## eligible card for a chosen discard (the one the cost question answers
## with), the hand's average for a random one; a spare land ([method
## spare_lands]) at [constant SPARE_LAND], any other card at its
## Evaluator worth. INF when the hand cannot pay.
static func thrown_price(g: MtgGame, pilot, a: ActivatedAbility) -> float:
	var spare := spare_lands(g, pilot.pid)
	var prices: Array[float] = []
	for card in g.players[pilot.pid].hand:
		if a.discard_cost > 0 and a.discard_filter.is_valid() and not a.discard_filter.call(card):
			continue
		var worth := Evaluator.card_value(card.data)
		if card.is_land() and spare > 0:
			spare -= 1
			worth = SPARE_LAND
		prices.append(worth)
	if prices.size() < a.discard_cost + a.random_discard_cost or prices.is_empty():
		return INF
	prices.sort()
	var total := 0.0
	for i in a.discard_cost:
		total += prices[i]
	if a.random_discard_cost > 0:
		var sum := 0.0
		for worth in prices:
			sum += worth
		total += sum / float(prices.size()) * float(a.random_discard_cost)
	return total


## Does [param a]'s discard throw only spare lands — the cheapest card a
## spare land for a chosen discard, every card of the hand one for a random
## discard?
static func throws_only_spares(g: MtgGame, pilot, a: ActivatedAbility) -> bool:
	var cards := a.discard_cost + a.random_discard_cost
	return thrown_price(g, pilot, a) <= SPARE_LAND * float(cards) + 0.001


## `{value, targets}` for the shared scorer, which charges every discard
## at [method AiPlayer._discard_price] (a land at its full worth): the
## value carries the difference to [method thrown_price], so the scorer's
## sum is ours. {} when the hand cannot pay.
static func priced(g: MtgGame, pilot, a: ActivatedAbility, value: float,
		targets: Array, bar := -1.0) -> Dictionary:
	var thrown := thrown_price(g, pilot, a)
	var charged: float = pilot._discard_price(g, a)
	if thrown == INF or charged == INF:
		return {}
	var out := {"value": value + charged - thrown, "targets": targets}
	if bar >= 0.0:
		out["bar"] = bar
	return out


# ---------------------------------------------------------------- the combat --

## Is [param inst] in the declared combat — attacking, or blocking?
static func fighting(g: MtgGame, inst: CardInstance) -> bool:
	return g.combat.attackers.has(inst.id) or g.combat.blocks.has(inst.id)


## What [param change] (a Callable that writes the board under the search
## journal) does to the declared combat: the engine's own damage forecast
## before and after ([method TempestTactics.combat_forecast]), priced by
## [method HomelandsTactics.swing] — the bodies saved or lost on both
## sides, the life, the game. 0.0 outside a declared combat's damage
## window or with the stack not empty.
static func combat_gain(g: MtgGame, pilot, change: Callable) -> float:
	var before := TEMPEST_TACTICS.combat_forecast(g)
	if before.is_empty():
		return 0.0
	var nested := g.undo_log != null
	var mark := g.make_mark()
	change.call()
	g.recalculate()
	var after := g.forecast_damage(true)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return HOMELANDS_TACTICS.swing(g, pilot, before, after)


## A +1/+1 counter put on [param inst] under the search journal (no log
## line, no state-based check: the forecast makes those).
static func _counter_on(g: MtgGame, inst: CardInstance) -> void:
	g._rec(inst, &"counters")
	inst.counters["+1/+1"] = int(inst.counters.get("+1/+1", 0)) + 1


## VAMPIRE HOUNDS, SKYSHROUD VAMPIRE ("Discard a creature card: +2/+2"),
## CANYON DRAKE ("{1}, discard a card at random: +2/+0"): once blocks are
## known, the pump the forecast prices above the card it throws — the
## blocker it kills, the body it saves, the lethal point. Never outside a
## declared combat: a pump for nothing is a card for nothing.
static func card_pump_option(g: MtgGame, pilot, s: CardInstance, a: ActivatedAbility,
		e: PumpEffect, window: String) -> Dictionary:
	if window not in ["RESPONSE", "COMBAT"] or not fighting(g, s):
		return {}
	var gain := combat_gain(g, pilot, func() -> void:
		g.continuous.add_until_eot_pump(s.id, e.power, e.toughness, e.granted_keywords))
	if gain <= 0.0:
		return {}
	return priced(g, pilot, a, gain, [])


## FLOWSTONE SCULPTURE ("{2}, Discard a card: a +1/+1 counter on it, or
## flying, first strike or trample") and AMOK ("{1}, Discard a card at
## random: a +1/+1 counter on target creature"). In a declared combat: the
## counter on the body of ours in the fight it swings most, plus the
## counter's lasting worth when that body lives. At the mana sink (their
## end step, or our second main phase): the growth, only when the card is
## a spare land — the Sculpture's own choice ([method sculpt_choice]),
## Amok's counter on our best attacker.
static func grow_option(g: MtgGame, pilot, s: CardInstance, a: ActivatedAbility,
		e: CounterMarkerEffect, window: String) -> Dictionary:
	var pid: int = pilot.pid
	var homes: Array[CardInstance] = []
	if e.target_spec == null:
		if s.is_creature():
			homes.append(s)
	else:
		for inst in g.players[pid].battlefield:
			if inst.is_creature() and not inst.phased_out \
					and e.target_spec.is_legal(g, TargetRef.card(inst), s):
				homes.append(inst)
	if homes.is_empty():
		return {}
	var targets_home := e.target_spec != null
	if window in ["RESPONSE", "COMBAT"]:
		var best := {}
		for home in homes:
			if not fighting(g, home):
				continue
			var gain := combat_gain(g, pilot, func() -> void: _counter_on(g, home))
			if gain <= 0.0:
				continue
			var value := gain + COUNTER_WORTH * 0.5
			if best.is_empty() or value > float(best["value"]):
				best = {"value": value, "targets": [TargetRef.card(home)] if targets_home else []}
		if best.is_empty():
			return {}
		return priced(g, pilot, a, float(best["value"]), best["targets"])
	var sink: bool = window == "SINK" \
		or (window == "MAIN" and g.active_player == pid and g.current_step() == Mtg.Step.MAIN2)
	if not sink or not g.stack.is_empty() or not throws_only_spares(g, pilot, a):
		return {}
	if not targets_home:
		var worth := COUNTER_WORTH if sculpt_choice(g, pilot, s) == 0 \
			else float(Evaluator.KEYWORD_VALUE[Mtg.Keyword.FLYING]) + 0.5
		return priced(g, pilot, a, worth, [], AiPlayer.ABILITY_BAR_SINK)
	var home := best_attacker(g, pilot, homes)
	if home == null:
		return {}
	return priced(g, pilot, a, COUNTER_WORTH + (0.5 if unblockable(g, pilot, home) else 0.0),
		[TargetRef.card(home)], AiPlayer.ABILITY_BAR_SINK)


## The creature of [param homes] a counter does most for: one no creature
## of theirs can block first, then the most valuable.
static func best_attacker(g: MtgGame, pilot, homes: Array[CardInstance]) -> CardInstance:
	var best: CardInstance = null
	var best_value := -INF
	for home in homes:
		if home.has_keyword(Mtg.Keyword.DEFENDER) or home.cur_cant_attack:
			continue
		var value: float = Evaluator.permanent_value(home, pilot.profile) \
			+ (10.0 if unblockable(g, pilot, home) else 0.0)
		if value > best_value:
			best_value = value
			best = home
	return best


## Could no creature of theirs block [param inst] (flying, shadow,
## landwalk: the engine's block rules)?
static func unblockable(g: MtgGame, pilot, inst: CardInstance) -> bool:
	var foe := g.opponent_of(pilot.pid)
	for blocker in g.players[foe].battlefield:
		if blocker.is_creature() and not blocker.phased_out \
				and CombatState.block_illegality(g, blocker, inst, foe, true, pilot.pid) == "":
			return false
	return true


## The Sculpture's choice for [param s]: 1 (flying) while it lacks flying
## and nothing of theirs has flying or reach, 0 (the counter) otherwise.
static func sculpt_choice(g: MtgGame, pilot, s: CardInstance) -> int:
	if s.has_keyword(Mtg.Keyword.FLYING):
		return 0
	for inst in g.players[g.opponent_of(pilot.pid)].battlefield:
		if inst.is_creature() and (inst.has_keyword(Mtg.Keyword.FLYING)
				or inst.has_keyword(Mtg.Keyword.REACH)):
			return 0
	return 1


## [method AiPlayer.answer_option]'s arm: the untap step's "Untap <name>?"
## for a Mana Leech ([method leech_untap]); Flowstone Sculpture's "a +1/+1
## counter, or a keyword" — the counter in a declared combat it fights
## in (what [method grow_option] priced there), else [method
## sculpt_choice]. -1 for any other question, or with the switch off.
static func answer(g: MtgGame, pilot, prompt: String, options: Array[String]) -> int:
	if not on(pilot):
		return -1
	if options.size() == 2 and prompt.begins_with("Untap ") and options[1] == "Don't untap.":
		return leech_untap(g, pilot, options)
	if not prompt.ends_with(SCULPT_PROMPT_TAIL) or options.size() < 2:
		return -1
	var s: CardInstance = null
	for inst in g.players[pilot.pid].battlefield:
		if prompt.begins_with(inst.data.card_name + ":") and inst.is_creature():
			s = inst
			break
	if s == null:
		return -1
	if fighting(g, s):
		return 0
	return sculpt_choice(g, pilot, s)


# ------------------------------------------------------- the dooming pumps --

## CRAZED ARMODON ("{G}: +3/+0 and trample until end of turn. Destroy this
## creature at the beginning of the next end step. Activate only once each
## turn"): once blocks are known, when the combat the pump changes (the
## forecast's swing, [method combat_gain]) is worth more than the body —
## which is charged whenever the forecast has it alive through the combat,
## since the end step then destroys it. The lethal point first of all.
static func doomed_pump_option(g: MtgGame, pilot, s: CardInstance, e: PumpEffect,
		window: String) -> Dictionary:
	if window not in ["RESPONSE", "COMBAT"] or not fighting(g, s):
		return {}
	var before := TEMPEST_TACTICS.combat_forecast(g)
	if before.is_empty():
		return {}
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g.continuous.add_until_eot_pump(s.id, e.power, e.toughness, e.granted_keywords)
	g.recalculate()
	var after := g.forecast_damage(true)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	var value: float = HOMELANDS_TACTICS.swing(g, pilot, before, after)
	if value < AiPlayer.LETHAL_WORTH and after["alive"].has(s.id):
		value -= float(pilot._own_value(g, s))
	if value <= 0.0:
		return {}
	return {"value": value, "targets": []}


## MOGG CANNON ("{T}: Target creature you control gets +1/+0 and gains
## flying until end of turn. Destroy that creature at the beginning of the
## next end step"): in our first main phase, on the creature of ours whose
## flight makes the attack lethal ([method AiPlayer._damage_through_blocks]
## with the flight lent under the search journal) when the attack is not
## lethal without it. The attack planner's lethal push then sends it. Never
## otherwise: the creature is the price.
static func cannon_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		window: String) -> Dictionary:
	var pid: int = pilot.pid
	if window != "MAIN" or g.active_player != pid or g.current_step() != Mtg.Step.MAIN1 \
			or not g.stack.is_empty() or e.target_spec == null or not pilot._has_attackers(g):
		return {}
	var foe := g.opponent_of(pid)
	var life := g.players[foe].life
	var blockers: Array[CardInstance] = []
	for inst in g.players[foe].battlefield:
		if inst.is_creature() and not inst.tapped and not inst.phased_out:
			blockers.append(inst)
	var group: Array[CardInstance] = pilot._attack_candidates(g, foe)
	if group.is_empty() or int(pilot._damage_through_blocks(g, group, blockers, foe)) >= life:
		return {}
	for inst in group:
		if inst == s or not e.target_spec.is_legal(g, TargetRef.card(inst), s):
			continue
		var nested := g.undo_log != null
		var mark := g.make_mark()
		var flying: Array[int] = [Mtg.Keyword.FLYING]
		g.continuous.add_until_eot_pump(inst.id, 1, 0, flying)
		g.recalculate()
		var through := int(pilot._damage_through_blocks(g, pilot._attack_candidates(g, foe), blockers, foe))
		g.unmake_to(mark)
		if not nested:
			g.end_search()
		if through >= life:
			return {"value": AiPlayer.LETHAL_WORTH, "targets": [TargetRef.card(inst)]}
	return {}


# ---------------------------------------------------------- Mind Over Matter --

## MIND OVER MATTER ("Discard a card: You may tap or untap target artifact,
## creature, or land"): in our first main phase with an attack to make,
## their untapped creature whose absence makes the attack lethal ([method
## AiPlayer._damage_through_blocks]); else their best one, when the attack
## planner's own reading of the attack ([method TempestTactics.attack_worth])
## gains more with it tapped than the card thrown. Null at every other
## moment: the shared tap reading keeps them (their upkeep).
static func twiddle_option(g: MtgGame, pilot, s: CardInstance, a: ActivatedAbility,
		e: EffectBase, window: String) -> Variant:
	if window != "MAIN" or e.target_spec == null:
		return null
	var pid: int = pilot.pid
	if g.active_player != pid or g.current_step() != Mtg.Step.MAIN1 \
			or not g.stack.is_empty() or not pilot._has_attackers(g):
		return {}
	var foe := g.opponent_of(pid)
	var group: Array[CardInstance] = pilot._attack_candidates(g, foe)
	if group.is_empty():
		return {}
	var blockers: Array[CardInstance] = []
	for inst in g.players[foe].battlefield:
		if inst.is_creature() and not inst.tapped and not inst.phased_out:
			blockers.append(inst)
	if blockers.is_empty():
		return {}
	var life := g.players[foe].life
	if int(pilot._damage_through_blocks(g, group, blockers, foe)) >= life:
		return {}   # lethal already: the card stays
	var dearest: CardInstance = null
	for blocker in blockers:
		var ref := TargetRef.card(blocker)
		if not e.target_spec.is_legal(g, ref, s):
			continue
		var rest: Array[CardInstance] = blockers.filter(
			func(x: CardInstance) -> bool: return x != blocker)
		if int(pilot._damage_through_blocks(g, group, rest, foe)) >= life:
			return priced(g, pilot, a, AiPlayer.LETHAL_WORTH, [ref])
		var blocks_one := group.any(func(inst: CardInstance) -> bool:
			return CombatState.block_illegality(g, blocker, inst, foe, true, pid) == "")
		if not blocks_one:
			continue
		if dearest == null or Evaluator.permanent_value(blocker, pilot.profile) \
				> Evaluator.permanent_value(dearest, pilot.profile):
			dearest = blocker
	if dearest == null:
		return {}
	var before := TEMPEST_TACTICS.attack_worth(g, pilot, foe)
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec(dearest, &"tapped")
	dearest.tapped = true
	var after := TEMPEST_TACTICS.attack_worth(g, pilot, foe)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	if after - before <= 0.0:
		return {}
	return priced(g, pilot, a, after - before, [TargetRef.card(dearest)])


# --------------------------------------------------------- Volrath's Dungeon --

## OUR VOLRATH'S DUNGEON ("Discard a card: Target player puts a card from
## their hand on top of their library. Activate only as a sorcery"): in our
## main phase, at the opponent while their hand holds a card, for a spare
## land only — each activation is a fresh draw they do not get. The mana
## sink's bar: the rider leaves no later moment this turn.
static func dungeon_option(g: MtgGame, pilot, s: CardInstance, a: ActivatedAbility,
		e: EffectBase, window: String) -> Dictionary:
	var pid: int = pilot.pid
	if window != "MAIN" or g.active_player != pid or not g.stack.is_empty():
		return {}
	var foe := g.opponent_of(pid)
	var held := g.players[foe].hand.size()
	if held == 0 or e.target_spec == null:
		return {}
	var ref := TargetRef.player(foe)
	if not e.target_spec.is_legal(g, ref, s) or not throws_only_spares(g, pilot, a):
		return {}
	var value := DENIED_DRAW + (1.0 if held <= 2 else 0.0)
	return priced(g, pilot, a, value, [ref], AiPlayer.ABILITY_BAR_SINK)


## THEIR VOLRATH'S DUNGEON ("Pay 5 life: Destroy this enchantment. Any
## player may activate this ability but only during their turn"): in our
## main phase, while its controller holds a card to feed it (their draw
## refills it every turn) and our hand holds one it would take — the draws
## it denies us over [constant DUNGEON_TURNS] turns against the life at our
## life's price — never down to within their creatures' power of our life.
## Ours stays.
static func breakout_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		window: String) -> Dictionary:
	var pid: int = pilot.pid
	if s.controller_id == pid or window != "MAIN" or g.active_player != pid \
			or not g.stack.is_empty():
		return {}
	var me := g.players[pid]
	var feed := g.players[s.controller_id].hand.size()
	if feed == 0 or me.hand.is_empty():
		return {}
	var cost := int(e.ai_parameters.get("life", 5))
	var reach := 0
	for inst in g.players[s.controller_id].battlefield:
		if inst.is_creature() and not inst.has_keyword(Mtg.Keyword.DEFENDER):
			reach += maxi(inst.cur_power, 0)
	if me.life - cost <= reach:
		return {}
	var value: float = DENIED_DRAW * DUNGEON_TURNS \
		- float(cost) * float(pilot._life_price(me.life))
	if value <= 0.0:
		return {}
	return {"value": value, "targets": []}


# ---------------------------------------------------------------- Mana Leech --

## MANA LEECH ("{T}: Tap target land. It doesn't untap during its
## controller's untap step for as long as this creature remains tapped";
## the untap step's hint keeps it tapped while it holds one): their land
## that costs them most ([method choke_value]) held down, at the first
## moment — our main phase, their upkeep or their end step — when holding
## it costs them more than the body on our side is worth: their only
## source of a color, or a land of a small table ([constant CHOKE_WORTH];
## the Magician study, 2026-12-11: a Leech that held the seventh land of
## seven gave up its blocks for nothing). The sink's bar: a {T} that costs
## no mana competes with no spell. Not while the Leech is the chump our
## life needs ([method AiPlayer._in_danger]), and let go at our untap step
## once it is ([method answer]).
static func leech_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		window: String) -> Dictionary:
	if window not in ["MAIN", "UPKEEP", "SINK"] or not g.stack.is_empty() \
			or e.target_spec == null or pilot._in_danger(g):
		return {}
	var foe := g.opponent_of(pilot.pid)
	var best := {}
	for land in g.players[foe].battlefield:
		if not land.is_land() or land.phased_out or land.cur_skips_untap:
			continue
		var ref := TargetRef.card(land)
		if not e.target_spec.is_legal(g, ref, s):
			continue
		var worth := choke_value(g, foe, land)
		if best.is_empty() or worth > float(best["value"]):
			best = {"value": worth, "targets": [ref]}
	if best.is_empty() or float(best["value"]) < CHOKE_WORTH:
		return {}
	best["bar"] = AiPlayer.ABILITY_BAR_SINK
	return best


## The untap step's "Untap <name>?" for a Leech of ours holding a land
## (the engine's hint keeps it tapped): 0 — untap it, the land goes free —
## once the body is the chump our life needs ([method AiPlayer._in_danger]);
## -1 (the hint) otherwise, and for anything that is not such a Leech.
static func leech_untap(g: MtgGame, pilot, options: Array[String]) -> int:
	var label := String(options[0])
	if not label.begins_with("Untap ") or not label.ends_with("."):
		return -1
	var card_name := label.substr(6, label.length() - 7)
	for perm in g.players[pilot.pid].battlefield:
		if perm.data.card_name != card_name or not perm.tapped or not perm.is_creature() \
				or not perm.data.may_skip_untap or not perm.memory.has("holding"):
			continue
		var held := g.find_instance(int(perm.memory["holding"]))
		if held == null or not held.is_land():
			return -1
		return 0 if pilot._in_danger(g) else -1
	return -1


## What holding [param land] down costs [param foe]: the mana it makes,
## more for their only source of a color (less for one of two), more when
## it does anything else (a land that becomes a creature, a utility land),
## more while their table is small.
static func choke_value(g: MtgGame, foe: int, land: CardInstance) -> float:
	var made := 0
	var colors := {}
	for ability in land.cur_mana_abilities:
		var amount := 0
		for pair in ability.produces:
			amount += int(pair[1])
			colors[int(pair[0])] = true
		made = maxi(made, amount)
	var value := 1.0 + float(made)
	var scarcest := 99
	for color in colors:
		if int(color) == Mtg.ManaColor.C:
			continue
		var others := 0
		for perm in g.players[foe].battlefield:
			if perm == land or not perm.is_land():
				continue
			for ability in perm.cur_mana_abilities:
				var makes := false
				for pair in ability.produces:
					if int(pair[0]) == int(color):
						makes = true
				if makes:
					others += 1
					break
		scarcest = mini(scarcest, others)
	if scarcest == 0:
		value += 1.5
	elif scarcest == 1:
		value += 0.75
	if not land.cur_activated_abilities.is_empty():
		value += 1.0
	var lands := 0
	for perm in g.players[foe].battlefield:
		if perm.is_land():
			lands += 1
	if lands <= 4:
		value += 1.0
	return value


# ----------------------------------------------------------- Carrion Beetles --

## CARRION BEETLES ("{2}{B}, {T}: Exile up to three target cards from a
## single graveyard"): at their end step, with the mana the untap step
## would waste, their graveyard's dearest cards — creature cards first.
## Worth a little for any card a raise or a regrowth in their hand could
## want (never read: a hand is hidden), and the best card's half more while
## their table or graveyard shows a card that uses their graveyard
## ([method feeds_on_graveyard]). Never our own graveyard.
static func beetles_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		window: String) -> Dictionary:
	if window != "SINK" or not g.stack.is_empty():
		return {}
	var foe := g.opponent_of(pilot.pid)
	var cards: Array[CardInstance] = []
	for card in g.players[foe].graveyard:
		if e.target_spec.is_legal(g, TargetRef.card(card), s):
			cards.append(card)
	if cards.is_empty():
		return {}
	cards.sort_custom(func(x: CardInstance, y: CardInstance) -> bool:
		var kx := 1 if x.data.is_creature() else 0
		var ky := 1 if y.data.is_creature() else 0
		if kx != ky:
			return kx > ky
		return Evaluator.card_value(x.data) > Evaluator.card_value(y.data))
	var targets: Array = []
	for card in cards:
		if targets.size() >= maxi(e.target_max, 1):
			break
		targets.append(TargetRef.card(card))
	var value := 1.0 + 0.25 * float(targets.size())
	if feeds_on_graveyard(g, foe):
		value += Evaluator.card_value(cards[0].data) * 0.5
	return {"value": value, "targets": targets, "bar": AiPlayer.ABILITY_BAR_SINK}


## Does [param foe]'s table or graveyard show a card that brings cards back
## from a graveyard — an ability that returns a card from one, or one that
## is used from their graveyard? Public cards only.
static func feeds_on_graveyard(g: MtgGame, foe: int) -> bool:
	for zone in [g.players[foe].battlefield, g.players[foe].graveyard]:
		for card in zone:
			for ability in card.cur_activated_abilities:
				if ability.activation_zone == Mtg.Zone.GRAVEYARD:
					return true
				for effect in ability.effects:
					if effect is ReturnFromGraveyardEffect:
						return true
	return false


# ----------------------------------------------------------- the lure licid --

## Does [param s]'s Aura half carry the lure ("All creatures able to block
## enchanted creature do so")?
static func lures(s: CardInstance) -> bool:
	for st in s.data.static_abilities:
		if st.text.contains(LURE_LINE):
			return true
	return false


## TEMPTING LICID: in our first main phase, hung on the attacker of ours
## whose lure makes the attack lethal ([method lured_through], under the
## search journal) — LETHAL_WORTH. Null otherwise: the licid's own reading
## (tempest_tactics.gd `licid_option`) answers as before.
static func lure_licid_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		window: String) -> Variant:
	var pid: int = pilot.pid
	if not lures(s) or window != "MAIN" or g.active_player != pid \
			or g.current_step() != Mtg.Step.MAIN1 or not g.stack.is_empty() \
			or e.target_spec == null:
		return null
	var foe := g.opponent_of(pid)
	var life := g.players[foe].life
	var hosts: Array[CardInstance] = pilot._attack_candidates(g, foe)
	if hosts.size() < 2:
		return null
	for host in hosts:
		if host == s or not e.target_spec.is_legal(g, TargetRef.card(host), s):
			continue
		var nested := g.undo_log != null
		var mark := g.make_mark()
		var through := 0
		if g.become_licid_aura(s, host):
			through = lured_through(g, pilot, host, pilot._attack_candidates(g, foe), foe)
		g.unmake_to(mark)
		if not nested:
			g.end_search()
		if through >= life:
			return {"value": AiPlayer.LETHAL_WORTH, "targets": [TargetRef.card(host)]}
	return null


## Does [param inst] carry a lure that binds every creature able to block
## it ([method CombatDeclaration.lure_binds]'s "by all")?
static func lured(inst: CardInstance) -> bool:
	return inst.cur_must_be_blocked \
		and (inst.cur_must_be_blocked_by_all or not inst.cur_must_be_blocked_filter.is_valid())


## The damage [param group] puts through when [param host] (one of it)
## carries a lure: every untapped creature of [param foe] able to block the
## host blocks it, and the rest of the group meets only the others
## ([method AiPlayer._damage_through_blocks], the defender's best matching).
## A body that may block more than one attacker is counted among the
## others as well (it may block the host and another). The host itself
## adds its power with nothing able to block it, its trample's excess
## over the bound blockers' toughness otherwise.
static func lured_through(g: MtgGame, pilot, host: CardInstance,
		group: Array[CardInstance], foe: int) -> int:
	var pid: int = pilot.pid
	var bound: Array[CardInstance] = []
	var free: Array[CardInstance] = []
	for blocker in g.players[foe].battlefield:
		if not blocker.is_creature() or blocker.tapped or blocker.phased_out:
			continue
		if CombatState.block_illegality(g, blocker, host, foe, true, pid) == "":
			bound.append(blocker)
			if g.blocks_allowed(blocker) != 1:
				free.append(blocker)
		else:
			free.append(blocker)
	var others: Array[CardInstance] = []
	for inst in group:
		if inst != host:
			others.append(inst)
	var through: int = pilot._damage_through_blocks(g, others, free, foe) if not others.is_empty() else 0
	if bound.is_empty():
		through += maxi(host.cur_power, 0)
	elif host.has_keyword(Mtg.Keyword.TRAMPLE):
		var soak := 0
		for blocker in bound:
			soak += maxi(blocker.cur_toughness - blocker.damage, 0)
		through += maxi(host.cur_power - soak, 0)
	return through


## [method AiPlayer._declare_attacks]'s arm: when one of our [param
## candidates] carries a lure binding every creature able to block it and
## sending them all is lethal ([method lured_through]), every candidate
## attacks; otherwise [param attackers], the planner's declaration, as it
## was.
static func lured_attack(g: MtgGame, pilot, attackers: Array,
		candidates: Array[CardInstance], foe: int) -> Array:
	if not on(pilot) or candidates.size() < 2:
		return attackers
	var life := g.players[foe].life
	for host in candidates:
		if not lured(host):
			continue
		if lured_through(g, pilot, host, candidates, foe) >= life:
			var all: Array = []
			for inst in candidates:
				all.append(inst.id)
			return all
	return attackers
