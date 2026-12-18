extends RefCounted
## THE SACRIFICE OUTLETS' ONE PICK, AND EXTRUDER (campaign 2026-12-18, oai;
## Feature Ledger duel-104, "Pack 10 AI still lacks Extruder, Defensive
## Formation and the other sacrifice outlets"). Two switches, each answering
## as if this file were absent when it is off.
##
##  * THE ONE PICK ([member AiProfile.picks_outlet_fodder]; [method pick],
##    [method price], [method answer]). Every "Sacrifice a <thing>" cost of
##    ours — an activation (Barrin, Phyrexian Ghoul, Martyr's Cause,
##    Plaguelord, Goblin Bombardment, Zuran Orb ...) or a spell's additional
##    cost (Tinker, Crop Rotation, Raze, Fling ...) — took "the cheapest body
##    by worth" ([method AiPlayer._sacrifice_price], [method
##    AiPlayer.answer_card]'s cost branch), which ate an Elf while the Hill
##    Giant their Terror was about to kill died for nothing, ate the outlet
##    that the activation was for (a Phyrexian Ghoul pumping itself by eating
##    itself), and ate the one blocker that kept their next swing short of
##    our life. Now one picker answers both the scorer's price and the
##    engine's question, in this order:
##      1. a body that leaves anyway costs nothing ([method doomed]): their
##         spell or ability on top of the stack kills it (the engine's damage
##         forecast, a removal aimed at it, a destroy-all that takes it), it
##         is gone at the end step, or its echo goes unpaid; in a declared
##         combat each body in the fight is priced by what taking it out of
##         that combat does (the engine's own damage forecast, [method
##         _combat_price]) — a blocker that dies for nothing is free, one
##         whose damage wins the fight is not, and one the combat needs for
##         lethal, or to live, is never taken;
##      2. never the outlet whose effect is for itself (a Ghoul's pump, a
##         Wake of Vultures' regeneration), nor the activation's own target,
##         while anything else can pay; any other outlet counts its worth
##         twice, the body and the uses it would still give ([method
##         outlet_surcharge] — a Stronghold Assassin still trades itself for
##         their Hill Giant when nothing cheaper can pay);
##      3. never a blocker that their next swing needs met ([method
##         blockers_needed]) while anything else can pay;
##      4. then the least valuable ([method AiPlayer._own_value]).
##  * EXTRUDER ([member AiProfile.feeds_extruders]; [method extrude_option],
##    [method feed_echo]): "Sacrifice an artifact: Put a +1/+1 counter on
##    target creature" ([method is_extruder], by shape: one +1/+1 counter on
##    a target creature, paid by sacrificing a permanent) was never used. Its
##    moments: a creature of ours their burn on the stack kills and one
##    counter saves is saved first, with the fodder that costs least
##    ([method _save_option], bug campaign 2026-12-18); an artifact their
##    spell or our unpaid echo dooms becomes a counter (a body a shield in
##    reach regenerates is not doomed); once blocks are known the counter
##    goes where the engine's forecast says it wins most, paid with the
##    artifact that costs least ([method _combat_price] — an artifact creature dying in the fight
##    for nothing is free); at their end step (and in our second main phase)
##    an artifact worth less than a counter becomes one, on our best
##    attacker. Never Extruder itself unless it is doomed; never onto a body
##    that dies anyway.
##
## Fair play (docs/fair-play.md): the public board, the stack, the declared
## combat and the engine's damage forecast (which replaces both seats'
## agents with plain ones); never a hidden card. Forecasts run on the search
## journal and are undone. Nothing here is static mutable state: the steer
## is a meta entry on the pilot (one seat, one thread).

const TEMPEST_TACTICS := preload("res://engine/ai/tempest_tactics.gd")
const TEMPEST_IDLE := preload("res://engine/ai/tempest_idle.gd")
const HOMELANDS_TACTICS := preload("res://engine/ai/homelands_tactics.gd")
const COMBAT_READS := preload("res://engine/ai/combat_reads.gd")
const IDLE := preload("res://engine/ai/idle_cards.gd")

## The pilot's meta key for the outlet activation in flight: `{turn, step,
## id, targets, fodder}` — set by [method AiPlayer._try_activate] around the
## engine's call, read by [method answer].
const FLIGHT := &"oai_outlet"
## A +1/+1 counter, a lasting point of power and toughness (the Tempest
## counters' worth, tempest_idle.gd).
const COUNTER_WORTH := 2.0
## What a body the game needs costs: more than any body is worth, so it is
## taken only when nothing else can pay — far below the game's own price.
const NEEDED := 40.0
## The most a body may cost and still be turned into a counter at the sink.
const SPARE := 1.0


static func on(pilot) -> bool:
	return pilot.profile.picks_outlet_fodder


# ================================================================ the doom --

## Our permanents that leave the battlefield whatever we do now: `{id: true}`.
## Their spell or ability on top of the stack — the engine's own forecast of
## a damage spell, else a removal aimed at the body or a destroy-all that
## takes it (no regeneration in reach); our own echo trigger on top that we
## will not (or cannot) pay; and every body gone at the end step ([method
## CombatReads.worthless_tomorrow]). The declared combat is not here: a body
## in the fight is priced by [method _combat_price] instead, since taking it
## out of the fight changes the fight.
static func doomed(g: MtgGame, pilot) -> Dictionary:
	var pid: int = pilot.pid
	var out := {}
	if not g.stack.is_empty():
		var top: StackItem = g.stack.back()
		if top.controller != pid:
			_stack_doom(g, pilot, top, out)
		else:
			_echo_doom(g, pilot, top, out)
	for body in g.players[pid].battlefield:
		if COMBAT_READS.worthless_tomorrow(g, body):
			out[body.id] = true
	return out


static func _stack_doom(g: MtgGame, pilot, top: StackItem, out: Dictionary) -> void:
	var pid: int = pilot.pid
	if g.can_forecast_damage_top():
		var after := g.forecast_damage(false, true)
		for body in g.players[pid].battlefield:
			# ...not a body a shield in reach regenerates, as below and as
			# UrzaEngines.respond reads it (bug campaign 2026-12-18, hai-2:
			# a Bolted Clay Statue was fed to Extruder, not regenerated).
			if not (after["alive"] as Dictionary).has(body.id) \
					and not pilot._shieldable(g, body):
				out[body.id] = true
		return
	var intent := EffectIntent.read(top.effects, top.card.data.card_name if top.card != null else "")
	if intent.removes and not intent.bounces:
		for t in top.targets:
			if t == null or t.is_player or t.is_damage or t.is_ability:
				continue
			var body := g.find_instance(t.instance_id)
			if body == null or body.controller_id != pid or body.zone != Mtg.Zone.BATTLEFIELD \
					or body.cur_indestructible or pilot._shieldable(g, body):
				continue
			if not body.is_creature() or intent.kills_from(top, body, t):
				out[body.id] = true
	if intent.sweeper is DestroyAllEffect:
		for body in g.players[pid].battlefield:
			if not body.cur_indestructible and not pilot._shieldable(g, body) \
					and pilot._sweep_kills(intent.sweeper, body, 0):
				out[body.id] = true


## Our echo trigger on top of the stack, owed by a permanent of ours we will
## not pay for — it cannot be paid, or our own answer lets it go ([method
## AiPlayer.echo_hint]).
static func _echo_doom(g: MtgGame, pilot, top: StackItem, out: Dictionary) -> void:
	if top.kind != Mtg.StackKind.TRIGGER or not (top.trigger is EchoAbility.EchoTrigger):
		return
	var source := top.card
	if source == null or source.zone != Mtg.Zone.BATTLEFIELD or source.controller_id != pilot.pid \
			or not g.came_under_control_since_last_upkeep(source):
		return
	var cost := ManaCost.parse((top.trigger as EchoAbility.EchoTrigger).echo_cost)
	if not g.can_afford_cost(pilot.pid, cost, EchoAbility.USAGE) \
			or not pilot.echo_hint(g, pilot.pid, source, cost):
		out[source.id] = true


# ================================================================ the price --

## What our side loses by taking [param body] out of the declared combat
## now (blocks known, stack empty): the engine's damage forecast with it,
## [param before], and without it, priced as a swing ([method _swing]) — its
## own worth when it would have lived, nothing when it dies anyway, the fight
## it changes either way, the game when the combat needed it to win or to
## live. Clamped at 0.
static func _combat_price(g: MtgGame, pilot, body: CardInstance, before: Dictionary) -> float:
	var after := _forecast_with(g, func() -> void: _lift(g, body))
	return maxf(-_swing(g, pilot, before, after), 0.0)


## The engine's combat forecast after [param change] (a Callable that
## writes the board under the search journal), undone. [param include_combat]
## and [param resolve_top] are [method MtgGame.forecast_damage]'s own (their
## damage spell on top resolved: [method _save_option]).
static func _forecast_with(g: MtgGame, change: Callable, include_combat := true,
		resolve_top := false) -> Dictionary:
	var nested := g.undo_log != null
	var mark := g.make_mark()
	change.call()
	g.recalculate()
	var after := g.forecast_damage(include_combat, resolve_top)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return after


## [param body] off the battlefield under the search journal — the board
## [method MtgGame.value_without_permanent] reads, no leave hooks.
static func _lift(g: MtgGame, body: CardInstance) -> void:
	g._rec(g.players[body.controller_id], &"battlefield")
	g._rec(g, &"_battlefield_order")
	g._rec(body, &"zone")
	g.players[body.controller_id].battlefield.erase(body)
	g._battlefield_order.erase(body.id)
	body.zone = Mtg.Zone.GRAVEYARD
	g._battlefield_changed()


## [method HomelandsTactics.swing], with the one case it leaves out: a
## combat that killed them and no longer does is the game lost to us.
static func _swing(g: MtgGame, pilot, before: Dictionary, after: Dictionary) -> float:
	var foe: int = 1 - int(pilot.pid)
	if int(before.life[foe]) <= 0 and int(after.life[foe]) > 0 \
			and int(after.life[pilot.pid]) > 0:
		return -AiPlayer.LETHAL_WORTH
	return HOMELANDS_TACTICS.swing(g, pilot, before, after)


## Would their next swing, met by our blockers one apiece on its biggest
## attackers, kill us with one blocker fewer and not with all of them?
## [param blockers] gets the bodies that count as our blockers then: every
## creature of ours on their turn (ours untap before their next one), our
## untapped ones on ours. Public board only.
static func blockers_needed(g: MtgGame, pilot, blockers: Dictionary) -> bool:
	var pid: int = pilot.pid
	var swing: Dictionary = pilot._next_swing(g)
	if swing.is_empty():
		return false
	var powers: Array[int] = []
	for id in swing:
		powers.append(int(swing[id]))
	powers.sort()
	powers.reverse()
	var theirs := g.active_player != pid
	for body in g.players[pid].battlefield:
		if body.is_creature() and not body.phased_out \
				and (theirs or not body.tapped):
			blockers[body.id] = true
	var life := g.players[pid].life
	var n := blockers.size()
	return _through(powers, n - 1) >= life and _through(powers, n) < life


## The power past the [param met] biggest attackers of [param powers]
## (biggest first).
static func _through(powers: Array[int], met: int) -> int:
	var out := 0
	for i in range(maxi(met, 0), powers.size()):
		out += powers[i]
	return out


## What each of [param candidates] costs to sacrifice now: `{id: price}`.
## [param spared] (ids: the activation's own targets) are surcharged
## [constant NEEDED] unless the body is doomed, as is a blocker their next
## swing needs met; [param outlet] (may be null) is surcharged [param
## outlet_extra] ([method outlet_surcharge]).
static func prices(g: MtgGame, pilot, candidates: Array[CardInstance],
		outlet: CardInstance = null, spared: Dictionary = {},
		outlet_extra := NEEDED) -> Dictionary:
	var out := {}
	var doom := doomed(g, pilot)
	var before := TEMPEST_TACTICS.combat_forecast(g)
	var needed := {}
	var asked_needed := false
	for body in candidates:
		var price := 0.0
		var fighting: bool = not before.is_empty() and TEMPEST_IDLE.fighting(g, body)
		if doom.has(body.id):
			price = 0.0
		elif fighting:
			price = _combat_price(g, pilot, body, before)
		else:
			price = maxf(float(pilot._own_value(g, body)), 0.0)
			if body.is_creature():
				if not asked_needed:
					asked_needed = true
					var blockers := {}
					if blockers_needed(g, pilot, blockers):
						needed = blockers
				if needed.has(body.id):
					price += NEEDED
		if not doom.has(body.id) and outlet != null and body == outlet:
			price += outlet_extra
		elif not doom.has(body.id) and spared.has(body.id):
			price += NEEDED
		out[body.id] = price
	return out


## THE OUTLET ITSELF, as its own fodder: an outlet whose effect is FOR the
## outlet — "this creature gets +2/+2", a counter on it, its regeneration,
## its untap (Phyrexian Ghoul, Fallen Angel, Atog, Wake of Vultures, Black
## Carriage) — would eat its own reason to exist: [constant NEEDED], never
## while another body pays. Any other outlet (Stronghold Assassin's kill,
## Goblin Bombardment's ping, Barrin's bounce) is a repeatable engine: its
## worth twice, the body and the uses it would still give. 0 for no outlet.
static func outlet_surcharge(g: MtgGame, pilot, outlet: CardInstance,
		ability: ActivatedAbility) -> float:
	if outlet == null or ability == null:
		return 0.0
	return NEEDED if feeds_itself(outlet, ability) \
		else maxf(float(pilot._own_value(g, outlet)), 0.0)


## Is [param ability]'s effect for [param outlet] itself (a pump, a counter,
## a regeneration or an untap of the source)? Read off the typed effects and
## the printed line.
static func feeds_itself(outlet: CardInstance, ability: ActivatedAbility) -> bool:
	for e in ability.effects:
		if e is PumpEffect and (e as PumpEffect).self_mode:
			return true
		if e is CounterMarkerEffect and e.target_spec == null:
			return true
	var line := ability.text.to_lower()
	var own := outlet.data.card_name.to_lower()
	for words in ["this creature gets", "on this creature", "regenerate this",
			"untap this", own + " gets"]:
		if line.contains(words):
			return true
	return false


## THE ONE PICK: the cheapest of [param candidates] by [method prices] (ties:
## the lesser worth, then the candidates' own order). Null for none.
static func pick(g: MtgGame, pilot, candidates: Array[CardInstance],
		outlet: CardInstance = null, spared: Dictionary = {},
		outlet_extra := NEEDED) -> CardInstance:
	if candidates.is_empty():
		return null
	var table := prices(g, pilot, candidates, outlet, spared, outlet_extra)
	var best: CardInstance = null
	var best_price := INF
	var best_worth := INF
	for body in candidates:
		var p := float(table[body.id])
		var worth := float(pilot._own_value(g, body))
		if best == null or p < best_price - 1e-6 \
				or (absf(p - best_price) <= 1e-6 and worth < best_worth - 1e-6):
			best = body
			best_price = p
			best_worth = worth
	return best


## What [param ability] of [param inst] costs in bodies when the picker eats
## them ([member AiProfile.picks_outlet_fodder]): its "sacrifice <count>
## <thing>" bodies, picked one at a time, priced by [method prices]; INF
## when too few can pay. [param targets] are the activation's own.
static func price(g: MtgGame, pilot, inst: CardInstance, ability: ActivatedAbility,
		targets: Array = []) -> float:
	var left: Array[CardInstance] = []
	for body in g.players[pilot.pid].battlefield:
		if (body != inst or ability.sacrifice_may_be_source) and ability.sacrifice_filter.call(body):
			left.append(body)
	if left.size() < ability.sacrifice_count:
		return INF
	var spared := _target_ids(targets)
	var table := prices(g, pilot, left, inst, spared, outlet_surcharge(g, pilot, inst, ability))
	var total := 0.0
	for _i in ability.sacrifice_count:
		var best: CardInstance = null
		for body in left:
			if best == null or float(table[body.id]) < float(table[best.id]) - 1e-6:
				best = body
		total += float(table[best.id])
		left.erase(best)
	return total


static func _target_ids(targets: Array) -> Dictionary:
	var out := {}
	for t in targets:
		if t is TargetRef and not (t as TargetRef).is_player:
			out[(t as TargetRef).instance_id] = true
	return out


## [method AiPlayer.answer_card]'s cost branch for a "Select <thing> to
## sacrifice." question of ours: the body the activation in flight was
## chosen with (an Extruder's), else — the switch on — [method pick], with
## the outlet in flight (or, for a question nobody announced, the permanents
## named like the asking card) and the activation's targets spared, as is
## [param freed] (the creature a Volrath's Curse cost is paid to free) and
## [param spared] (the spell's own targets). Null: the old answer stands.
static func answer(g: MtgGame, pilot, candidates: Array[CardInstance], asked: PlayerChoice,
		prompt: String, freed: CardInstance, spared: Dictionary) -> CardInstance:
	if candidates.is_empty() or not prompt.ends_with(" to sacrifice."):
		return null
	var flight: Dictionary = pilot.get_meta(FLIGHT, {}) if pilot.has_meta(FLIGHT) else {}
	if not flight.is_empty() and (int(flight.get("turn", -1)) != g.turn_number
			or int(flight.get("step", -1)) != g.current_step()):
		flight = {}
	var meant := int(flight.get("fodder", -1))
	if meant >= 0:
		for body in candidates:
			if body.id == meant:
				return body
	if not on(pilot):
		return null
	var pool: Array[CardInstance] = []
	for body in candidates:
		if body != freed:
			pool.append(body)
	if pool.is_empty():
		return null
	var outlet: CardInstance = null
	var extra := NEEDED
	var id := int(flight.get("id", -1))
	if id >= 0:
		outlet = g.find_instance(id)
		var index := int(flight.get("index", -1))
		if outlet != null and index >= 0 and index < outlet.cur_activated_abilities.size():
			extra = outlet_surcharge(g, pilot, outlet, outlet.cur_activated_abilities[index])
	var keep := spared.duplicate()
	keep.merge(_target_ids(flight.get("targets", [])))
	if outlet == null and asked != null and asked.source != "":
		# A question nobody announced: the permanents named like the asking
		# card, each priced as the outlet its sacrifice ability makes it.
		for body in pool:
			if body.data.card_name != asked.source:
				continue
			for a in body.cur_activated_abilities:
				if a.sacrifice_filter.is_valid() and feeds_itself(body, a):
					keep[body.id] = true
	return pick(g, pilot, pool, outlet, keep, extra)


# =============================================================== Extruder --

## Is [param a] Extruder's shape: one +1/+1 counter on a target creature,
## paid by sacrificing one permanent of a kind (no "any number")?
static func is_extruder(a: ActivatedAbility) -> bool:
	if a == null or not a.sacrifice_filter.is_valid() or a.sacrifice_count != 1 \
			or a.sacrifice_any_number or a.effects.size() != 1:
		return false
	var e: EffectBase = a.effects[0]
	return e is CounterMarkerEffect and (e as CounterMarkerEffect).kind == "+1/+1" \
		and e.target_spec != null


## [method AiPlayer._ability_option]'s arm for Extruder's shape: null for any
## other ability or with the switch off, {} to refuse, else `{value, targets,
## fodder, sacrifice_priced, bar}` — the arm prices the body it eats itself.
static func extrude_option(g: MtgGame, pilot, s: CardInstance, index: int, window: String) -> Variant:
	if not pilot.profile.feeds_extruders:
		return null
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	if not is_extruder(a) or s.controller_id != pilot.pid:
		return null
	var pid: int = pilot.pid
	var e: EffectBase = a.effects[0]
	var fodders: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if (body != s or a.sacrifice_may_be_source) and a.sacrifice_filter.call(body):
			fodders.append(body)
	if fodders.is_empty():
		return {}
	var doom := doomed(g, pilot)
	# 0. Their burn on the stack kills a creature of ours that one counter
	#    saves: the counter goes there, paid with the fodder that costs
	#    least ([method _save_option]; bug campaign 2026-12-18, hai-3).
	var saved := _save_option(g, pilot, s, e, fodders)
	var homes: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if body.is_creature() and not body.phased_out and not doom.has(body.id) \
				and e.target_spec.is_legal(g, TargetRef.card(body), s):
			homes.append(body)
	if homes.is_empty():
		return saved
	# 1. An artifact that leaves anyway becomes a counter, at any moment —
	#    unless the counter saves a body worth more than a counter.
	var lost: Array[CardInstance] = []
	for body in fodders:
		if doom.has(body.id):
			lost.append(body)
	if not lost.is_empty():
		var home := _best_home(g, pilot, homes, lost[0])
		if not saved.is_empty() and (home == null or float(saved["value"]) > COUNTER_WORTH):
			return saved
		if home == null:
			return {}
		return _option(COUNTER_WORTH, home, lost[0], AiPlayer.ABILITY_BAR_SINK)
	if not saved.is_empty():
		return saved
	# 2. Blocks known: the counter where the engine's forecast says it wins.
	if window in ["RESPONSE", "COMBAT"]:
		return _combat_option(g, pilot, homes, fodders, s)
	# 3. The sink: an artifact worth less than a counter becomes one.
	var sink: bool = window == "SINK" \
		or (window == "MAIN" and g.active_player == pid and g.current_step() == Mtg.Step.MAIN2)
	if not sink or not g.stack.is_empty():
		return {}
	var table := prices(g, pilot, fodders, s, {})
	var cheapest: CardInstance = null
	for body in fodders:
		if not doom.has(body.id) and not spare_source(g, pilot, body):
			continue
		if cheapest == null or float(table[body.id]) < float(table[cheapest.id]) - 1e-6:
			cheapest = body
	if cheapest == null:
		return {}
	var cost := float(table[cheapest.id])
	if cost > SPARE:
		return {}
	var spare_home: CardInstance = TEMPEST_IDLE.best_attacker(g, pilot, _without(homes, cheapest))
	if spare_home == null:
		return {}
	var bonus := 0.5 if TEMPEST_IDLE.unblockable(g, pilot, spare_home) else 0.0
	return _option(COUNTER_WORTH + bonus - cost, spare_home, cheapest, AiPlayer.ABILITY_BAR_SINK)


## Is [param body] a permanent our mana does without? Not a mana source at
## all, or one whose loss leaves the rest of our table making at least the
## dearest card of our hand and a working table ([constant
## IdleCards.LAND_DROP_TABLE]) — a Sol Ring is cheap on the Evaluator's
## scale and dear to a hand that waits on it.
static func spare_source(g: MtgGame, pilot, body: CardInstance) -> bool:
	if body.cur_mana_abilities.is_empty():
		return true
	var biggest := 0
	for card in g.players[pilot.pid].hand:
		if not card.is_land():
			biggest = maxi(biggest, card.data.cost.mana_value())
	return int(pilot._mana_reach(g, body)) >= maxi(biggest, IDLE.LAND_DROP_TABLE)


static func _option(value: float, home: CardInstance, fodder: CardInstance, bar: float) -> Dictionary:
	return {"value": value, "targets": [TargetRef.card(home)], "fodder": fodder.id,
		"sacrifice_priced": true, "bar": bar}


static func _without(bodies: Array[CardInstance], gone: CardInstance) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for body in bodies:
		if body != gone:
			out.append(body)
	return out


## THEIR BURN ON THE STACK (bug campaign 2026-12-18, hai-3): their damage
## spell or ability on top kills a creature of ours that one +1/+1 counter
## saves — by the engine's own forecast with the top resolved, the fodder
## lifted and the counter on — and no shield in reach saves it anyway
## (hai-2). Each such creature and each fodder but itself is tried, priced as
## [method _combat_option] prices its line ([method _swing]: the body saved,
## the fodder's loss, plus half a counter's lasting worth, less the
## picker's surcharge beyond a fodder's worth — the outlet itself, a needed
## blocker); the best line that gains, at the sink's bar. Extruder used to
## eat itself to a Bolt beside a spare Ornithopter. {} for none, or with
## nothing of theirs on top that the forecast can resolve.
static func _save_option(g: MtgGame, pilot, s: CardInstance, e: EffectBase,
		fodders: Array[CardInstance]) -> Dictionary:
	var pid: int = pilot.pid
	if g.stack.is_empty() or g.stack.back().controller == pid or not g.can_forecast_damage_top():
		return {}
	var before := g.forecast_damage(false, true)
	var alive: Dictionary = before["alive"]
	var table := {}
	var best := {}
	for home in g.players[pid].battlefield:
		if not home.is_creature() or home.phased_out or alive.has(home.id) \
				or home.cur_indestructible or pilot._shieldable(g, home) \
				or COMBAT_READS.worthless_tomorrow(g, home) \
				or not e.target_spec.is_legal(g, TargetRef.card(home), s):
			continue
		if table.is_empty():
			table = prices(g, pilot, fodders, s, {})
		for fodder in fodders:
			if fodder == home:
				continue
			var change: Callable = func() -> void:
				_lift(g, fodder)
				g._rec(home, &"counters")
				home.counters["+1/+1"] = int(home.counters.get("+1/+1", 0)) + 1
			var after := _forecast_with(g, change, false, true)
			if not (after["alive"] as Dictionary).has(home.id):
				continue   # one counter does not save it
			var gain := _swing(g, pilot, before, after) + COUNTER_WORTH * 0.5
			gain -= maxf(float(table[fodder.id]) - maxf(float(pilot._own_value(g, fodder)), 0.0), 0.0)
			if best.is_empty() or gain > float(best["value"]):
				best = _option(gain, home, fodder, AiPlayer.ABILITY_BAR_SINK)
	if best.is_empty() or float(best["value"]) <= 0.0:
		return {}
	return best


## Where a counter bought with [param fodder] goes when no fight decides it:
## our best attacker ([method TempestIdle.best_attacker]), else our most
## valuable creature that stays.
static func _best_home(g: MtgGame, pilot, homes: Array[CardInstance], fodder: CardInstance) -> CardInstance:
	var left := _without(homes, fodder)
	var home: CardInstance = TEMPEST_IDLE.best_attacker(g, pilot, left)
	if home != null:
		return home
	var best_value := -INF
	for body in left:
		var value := Evaluator.permanent_value(body, pilot.profile)
		if value > best_value:
			best_value = value
			home = body
	return home


## Blocks known, stack empty: for each body of ours in the fight and each of
## the fodders worth trying — the cheapest that is not in it and every one
## that is — the counter and the sacrifice played on the engine's forecast
## ([method _swing]: the fodder's loss included); the best line, plus half a
## counter's lasting worth when its home lives, at the moment's bar.
static func _combat_option(g: MtgGame, pilot, homes: Array[CardInstance],
		fodders: Array[CardInstance], s: CardInstance) -> Dictionary:
	var before := TEMPEST_TACTICS.combat_forecast(g)
	if before.is_empty():
		return {}
	var tried: Array[CardInstance] = []
	var outside: CardInstance = null
	var table := prices(g, pilot, fodders, s, {})
	for body in fodders:
		if TEMPEST_IDLE.fighting(g, body):
			tried.append(body)
		elif outside == null or float(table[body.id]) < float(table[outside.id]) - 1e-6:
			outside = body
	if outside != null and float(table[outside.id]) < NEEDED:
		tried.append(outside)
	var best := {}
	for home in homes:
		if not TEMPEST_IDLE.fighting(g, home):
			continue
		for fodder in tried:
			# Never the outlet itself unless the fight kills it anyway.
			if fodder == home or (fodder == s and (before["alive"] as Dictionary).has(s.id)):
				continue
			var after := _forecast_with(g, func() -> void:
				_lift(g, fodder)
				g._rec(home, &"counters")
				home.counters["+1/+1"] = int(home.counters.get("+1/+1", 0)) + 1)
			var gain := _swing(g, pilot, before, after)
			if (after["alive"] as Dictionary).has(home.id):
				gain += COUNTER_WORTH * 0.5   # the counter outlasts the fight
			# Lifted, the fodder was charged its whole worth by the swing when
			# it would have lived; an outside fodder that the picker prices
			# above its worth (the outlet, a needed blocker) pays the rest.
			if fodder == outside:
				gain -= maxf(float(table[fodder.id]) - maxf(float(pilot._own_value(g, fodder)), 0.0), 0.0)
			if best.is_empty() or gain > float(best["value"]):
				best = _option(gain, home, fodder, -1.0)
				best.erase("bar")
	if best.is_empty() or float(best["value"]) <= 0.0:
		return {}
	return best


## OUR UPKEEP, OUR ECHO TRIGGER ON TOP (asked from [method
## AiPlayer._respond_action]'s own-stack branch): the permanent we will not
## pay for is fed to an Extruder of ours first. "" otherwise.
static func feed_echo(g: MtgGame, pilot) -> String:
	if not pilot.profile.feeds_extruders or g.stack.is_empty():
		return ""
	var out := {}
	_echo_doom(g, pilot, g.stack.back(), out)
	if out.is_empty():
		return ""
	for s in g.players[pilot.pid].battlefield:
		for index in s.cur_activated_abilities.size():
			var a: ActivatedAbility = s.cur_activated_abilities[index]
			if not is_extruder(a) or not pilot._ability_available(g, s, index, true):
				continue
			var option: Variant = extrude_option(g, pilot, s, index, "RESPONSE")
			if option == null or (option as Dictionary).is_empty() \
					or not out.has(int((option as Dictionary)["fodder"])):
				continue
			return activate(g, pilot, s, index, option)
	return ""


## Pay for and activate ability [param index] of [param s] as [param option]
## chose it (`targets`, `fodder`), the cost question steered to the fodder
## ([constant FLIGHT]). "activated <name>", or "" when refused.
static func activate(g: MtgGame, pilot, s: CardInstance, index: int, option: Dictionary) -> String:
	var pid: int = pilot.pid
	var a: ActivatedAbility = s.cur_activated_abilities[index]
	var pay := g.ability_payment(pid, s, index, 0)
	if not pilot._plan_and_pay(g, pay.cost, int(pay.extra), pay.usage,
			pilot._spared_for(g, s, a, option["targets"])):
		return ""
	pilot.set_meta(FLIGHT, {"turn": g.turn_number, "step": g.current_step(), "id": s.id,
		"index": index, "targets": option["targets"], "fodder": int(option.get("fodder", -1))})
	var err := g.activate_ability(pid, s, index, option["targets"])
	pilot.remove_meta(FLIGHT)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [s.data.card_name, err])
		pilot._refused["%d:%d" % [s.id, index]] = true
		return ""
	return "activated %s" % s.data.card_name
