extends RefCounted
## A LAND STOOD BACK UP IS A LAND TAPPED TWICE (campaign 1210, ftricks T1;
## [member AiProfile.untaps_lands_for_mana]).
##
## Ley Druid's "{T}: Untap target land" (Juniper Order Druid's, Argothian
## Elder's two, Earthcraft's for a creature's tap) is not a mana ability —
## it targets (CR 605.1a) — so it uses the stack. Tap the land for mana,
## activate the untapper on it, let it resolve, tap the land again: one
## more land's mana for the untapper's cost. The mana waits in the pool
## meanwhile (it empties only as the step ends, CR 500.4). The pilot never
## did it: the cast ranking counted only untapped sources and the pool, and
## the ability scorer ([method AiPlayer._ability_option]) has no arm for an
## untap — the Druid stood beside a Treefolk it could have paid for.
##
## THE MANA IS LENT WHERE THE CAST IS PLANNED ([method lend]). Each untap
## the board offers becomes one LENT row — floating mana in
## [method ManaPlanner.sources]' own row shape, a null source and a unit
## number from [constant LENT_UNIT_BASE] — of the land's color.
## [method AiPlayer._try_cast_best] runs its ranking once with the rows
## lent ([member AiPlayer._lent_units], read by [method
## AiPlayer._mana_sources] and [method AiPlayer._plan_taps]), so every
## affordability check of that ranking sees them, and nothing else does.
##
## AND BOUGHT ONLY WHEN THE CHOSEN CAST NEEDS IT ([method buy]). At the
## ranking's final plan the rows are dropped: a cast the lands pay for is
## made as before, with no untapper tapped for nothing. One they do not pay
## for buys the untap first — an already-tapped land first (nothing
## floats), else the land is tapped for the color the plan counted on and
## then stood back up — and the spell is cast on the next action, from the
## pool and the land standing back up.
##
## THE UNTAPPER'S OWN PRICE. A summoning-sick Druid cannot pay {T} (CR
## 302.6; [method AiPlayer._ability_available]). A creature the defence
## needs stays home ([method AiPlayer._in_danger] — it would stay tapped
## through their turn), and so does one whose attack this turn is lethal
## with it and not without. A land whose tap costs life, or an Aura
## punishes, or that is sacrificed, is never lent, and under mana burn no
## mana floats that is our last life.
##
## "UNTAP UP TO N LANDS" ([method pick]). Peregrine Drake, Snap, Rewind,
## Frantic Search… ask the land one at a time, ranked own first and biggest
## first ([code]cards/sets/usg/_untap.gd[/code] `tapped_lands_for`), and
## the pilot took the first — our own lands, as many as it may, the most
## mana first, which was right but for the COLOR: among one-mana lands the
## oldest won, an Island before the Forest the Bears in hand waits for.
## Now the land whose color turns the best card in hand (castable at this
## moment) payable comes first, then the color the hand's pips want most.
##
## Fair play: our own board and hand; nothing of theirs is read but the
## public board ([method AiPlayer._in_danger]'s, the attack reading).

## The first unit number of a lent row; a unit's rows are
## LENT_UNIT_BASE + slot * UNIT_SPAN + j. Clear of the pool's own units,
## Mirage's lent land (1000) and the combo search's (7000).
const LENT_UNIT_BASE := 9000
const UNIT_SPAN := 10

## The engine's question for each land of "untap up to N lands".
const PICK_PROMPT := ": select a land to untap."

## The most activations lent for an untapper that taps another creature
## rather than itself (Earthcraft), one action at a time.
const MOST_REPEATS := 3


# ------------------------------------------------------------ the lending --

## The untaps on offer right now, one unit per land an activation would
## stand back up: `{source, index, act, land, color, amount, floats, slot}`
## — [code]floats[/code] when the land stands untapped now and must be
## tapped for its mana first. `[]` with the knob off, outside our own main
## phase with an empty stack, or with nothing to lend.
static func lend(g: MtgGame, pilot) -> Array:
	if not pilot.profile.untaps_lands_for_mana:
		return []
	var pid: int = pilot.pid
	if g.active_player != pid or not Mtg.is_main_step(g.current_step()) \
			or not g.stack.is_empty():
		return []
	var abilities := _untappers(g, pilot)
	if abilities.is_empty():
		return []
	var sources: Array = ManaPlanner.sources(g, pid, pilot._excluded_sources(g),
		pilot.profile.minds_pain)
	var hand := _wanting(g, pilot, sources)
	var want := _pips_wanted(g, pid, sources)
	var units: Array = []
	var taken := {}
	var act := 0
	for row in abilities:
		var source: CardInstance = row[0]
		var index: int = row[1]
		var e: EffectBase = source.cur_activated_abilities[index].effects[0]
		for _rep in int(row[2]):
			var lands := 0
			for _k in maxi(e.target_max, 1):
				var best := _best_option(g, pilot, source, e, taken, sources, units, hand, want)
				if best.is_empty():
					break
				best["source"] = source
				best["index"] = index
				best["act"] = act
				best["slot"] = units.size()
				taken[(best["land"] as CardInstance).id] = true
				units.append(best)
				lands += 1
			if lands == 0:
				break
			act += 1
	return units


## The rows of [param units], in [method ManaPlanner.sources]' shape: one
## unit of floating mana per point the land makes.
static func rows(units: Array) -> Array:
	var out: Array = []
	for u in units:
		for j in mini(int(u["amount"]), UNIT_SPAN):
			out.append([null, LENT_UNIT_BASE + int(u["slot"]) * UNIT_SPAN + j,
				int(u["color"]), 1, 0, "", 0, 0])
	return out


## Our permanents' free land-untapping abilities, usable now and not needed
## elsewhere: `[source, index, activations]`.
static func _untappers(g: MtgGame, pilot) -> Array:
	var pid: int = pilot.pid
	var out: Array = []
	var danger := -1   # asked once, and only when a creature pays
	for inst in g.players[pid].battlefield:
		for index in inst.cur_activated_abilities.size():
			var a: ActivatedAbility = inst.cur_activated_abilities[index]
			if a.effects.size() != 1 or not (a.effects[0] is UntapEffect) \
					or a.effects[0].target_spec == null:
				continue
			if a.cost.mana_value() > 0 or a.cost.has_x or a.sacrifice_cost \
					or a.sacrifice_filter.is_valid() or a.has_life_cost() \
					or a.discard_cost > 0 or a.random_discard_cost > 0:
				continue
			if not _admits_our_land(g, a.effects[0], inst, pid):
				continue
			if not pilot._ability_available(g, inst, index, true):
				continue
			var creature_pays := (a.tap_cost and inst.is_creature()) or a.tap_permanent_count > 0
			if creature_pays:
				if danger < 0:
					danger = 1 if pilot._in_danger(g) else 0
				if danger == 1:
					continue   # the blocker is needed through their turn
			if a.tap_cost and inst.is_creature() and _attack_needs(g, pilot, inst):
				continue
			var repeats := 1
			if not a.tap_cost and a.tap_permanent_count > 0:
				var bodies := 0
				for body in g.players[pid].battlefield:
					if not body.tapped and body != inst and a.tap_permanent_filter.call(body):
						bodies += 1
				repeats = mini(bodies / a.tap_permanent_count, MOST_REPEATS)
			if repeats > 0:
				out.append([inst, index, repeats])
	return out


static func _admits_our_land(g: MtgGame, e: EffectBase, source: CardInstance, pid: int) -> bool:
	for land in g.players[pid].battlefield:
		if land.is_land() and e.target_spec.is_legal(g, TargetRef.card(land), source):
			return true
	return false


## Is [param inst]'s attack this turn the game — lethal with it, not
## without? Only in our first main phase, while it can still attack.
static func _attack_needs(g: MtgGame, pilot, inst: CardInstance) -> bool:
	var pid: int = pilot.pid
	var foe: int = g.opponent_of(pid)
	if g.current_step() != Mtg.Step.MAIN1 or inst.cur_power <= 0 \
			or CombatState.attack_illegality(g, inst, foe) != "":
		return false
	var attackers: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if body.is_creature() and CombatState.attack_illegality(g, body, foe) == "":
			attackers.append(body)
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, foe)
	var life: int = g.players[foe].life
	if pilot._damage_through_blocks(g, attackers, blockers, foe) < life:
		return false
	attackers.erase(inst)
	return pilot._damage_through_blocks(g, attackers, blockers, foe) < life


## The best land for one more unit of [param e]'s untap — `{land, color,
## amount, floats}`, or `{}`.
static func _best_option(g: MtgGame, pilot, source: CardInstance, e: EffectBase,
		taken: Dictionary, sources: Array, units: Array, hand: Array,
		want: Dictionary) -> Dictionary:
	var pid: int = pilot.pid
	var base: Array = sources + rows(units)
	var best := {}
	var best_key: Array = []
	var order := 0
	for land in g.players[pid].battlefield:
		order += 1
		if not land.is_land() or land.phased_out or taken.has(land.id) or land == source:
			continue
		if not e.target_spec.is_legal(g, TargetRef.card(land), source):
			continue
		for option in _options(g, pilot, land, sources):
			var key := [_newly_payable(pilot, base, option, hand),
				0 if bool(option["floats"]) else 1,
				int(want.get(int(option["color"]), 0)), int(option["amount"]), -order]
			if best.is_empty() or _ahead(key, best_key):
				best = option
				best_key = key
	return best


## Does key [param a] rank before [param b]? Element by element, higher first.
static func _ahead(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] > b[i]
	return false


## What one more tap of [param land] would make: `{land, color, amount,
## floats}` per color it offers. An untapped land is read off its own
## planner rows (only a plain one: no life, no toll, no sacrifice, no
## restriction), a tapped one off its mana abilities.
static func _options(g: MtgGame, pilot, land: CardInstance, sources: Array) -> Array:
	var pid: int = pilot.pid
	var out: Array = []
	if not land.tapped:
		if g.rules.mana_burn and g.players[pid].life <= 1:
			return out   # floating mana that would burn our last life
		for s in sources:
			if s[0] != land or s.size() > 8 or ManaPlanner.source_rank(s) != 0 \
					or int(s[6]) > 0 or String(s[5]) != "":
				continue
			if g.rules.mana_burn and int(s[3]) >= g.players[pid].life:
				continue
			out.append({"land": land, "color": int(s[2]), "amount": int(s[3]), "floats": true})
		return out
	if ManaPlanner._tap_rank(g, land) & (ManaPlanner.RANK_TAP_TOLL | ManaPlanner.RANK_SPENDS_SOURCE):
		return out
	for i in land.cur_mana_abilities.size():
		var m := g.mana_ability_for(pid, land, i)
		if not m.taps_source or m.life_cost > 0 or int(m.pain) > 0 or m.instant_only \
				or m.sacrifice_filter.is_valid() or not m.object_costs.is_empty() \
				or m.counter_cost_kind != "" or m.restriction_key != "" \
				or (m.cost != null and not ManaPlanner.cost_is_free(m.cost)):
			continue
		var amount := m.amount_for(g, land, pid)
		if amount <= 0:
			continue
		var colors: Array = [int(m.produces[0][0])]
		if m.color_options.is_valid():
			colors = m.color_options.call(g, land)
		elif m.dynamic_color.is_valid():
			colors = [int(m.dynamic_color.call(g, land))]
		for color in colors:
			out.append({"land": land, "color": int(color), "amount": amount, "floats": false})
	return out


## The hand's cards the untap could matter to — not payable from [param
## sources] now, castable at this moment by timing: `[inst, cost, extra,
## keys, worth]`.
static func _wanting(g: MtgGame, pilot, sources: Array) -> Array:
	var pid: int = pilot.pid
	var ours := g.active_player == pid and Mtg.is_main_step(g.current_step())
	var out: Array = []
	for inst in g.players[pid].hand:
		if inst.is_land() or inst.data.cost.has_x:
			continue
		if not ours and not inst.is_type(Mtg.CardType.INSTANT) \
				and not g.casts_at_instant_speed(pid, inst):
			continue
		var extra := g.spell_surcharge(pid, inst.data)
		var keys: Array = g.mana_usage_keys(inst.data, inst)
		if pilot._free_at(inst.data.cost, extra) \
				or not ManaPlanner.plan_from(sources, inst.data.cost, extra, keys).is_empty():
			continue
		out.append([inst, inst.data.cost, extra, keys, Evaluator.card_value(inst.data)])
	return out


## The worth of the best card of [param hand] that [param option]'s mana,
## on top of [param base], makes payable — 0.0 when none.
static func _newly_payable(pilot, base: Array, option: Dictionary, hand: Array) -> float:
	var more: Array = base.duplicate()
	for j in int(option["amount"]):
		more.append([null, LENT_UNIT_BASE - 1 - j, int(option["color"]), 1, 0, "", 0, 0])
	var best := 0.0
	for row in hand:
		if float(row[4]) <= best:
			continue
		if ManaPlanner.plan_from(base, row[1], int(row[2]), row[3]).is_empty() \
				and not ManaPlanner.plan_from(more, row[1], int(row[2]), row[3]).is_empty():
			best = float(row[4])
	return best


## Per color: the pips the hand's deepest card of that color wants beyond
## the untapped sources that make it.
static func _pips_wanted(g: MtgGame, pid: int, sources: Array) -> Dictionary:
	var want := {}
	for inst in g.players[pid].hand:
		if inst.is_land():
			continue
		for color in inst.data.cost.colored:
			want[color] = maxi(int(want.get(color, 0)), int(inst.data.cost.colored[color]))
	var have := {}
	var seen := {}
	for s in sources:
		var key := ManaPlanner.source_key(s) + ":%d" % int(s[2])
		if seen.has(key):
			continue
		seen[key] = true
		have[int(s[2])] = int(have.get(int(s[2]), 0)) + 1
	var out := {}
	for color in want:
		out[int(color)] = int(want[color]) - int(have.get(int(color), 0))
	return out


# ------------------------------------------------------------- the buying --

## The cast [param spell] (its [param cost] plus [param extra] generic,
## mana [param keys], our own targets [param spared] kept out of the plan)
## cannot be paid without the lent [param units]: buy the untap its plan
## counts on — the activation whose land is already tapped first; a land
## that stands untapped is tapped for the planned color first. One
## activation per action; the cast follows on the next. "" when the plan
## needs no lent row or the engine refuses.
static func buy(g: MtgGame, pilot, units: Array, spell: CardInstance, cost: ManaCost,
		extra: int, keys: Array, spared: Dictionary) -> String:
	var pid: int = pilot.pid
	var real: Array = pilot._sources_sparing(pilot._spell_sources(g), spared)
	var plan: Array = ManaPlanner.plan_from(real + rows(units), cost, extra, keys)
	if plan.is_empty():
		return ""
	var used := {}
	for step in plan:
		if step[0] == null and int(step[1]) >= LENT_UNIT_BASE:
			used[(int(step[1]) - LENT_UNIT_BASE) / UNIT_SPAN] = true
	var pick := {}
	for u in units:
		if not used.has(int(u["slot"])):
			continue
		if pick.is_empty() or (bool(pick["floats"]) and not bool(u["floats"])):
			pick = u
	if pick.is_empty():
		return ""
	var source: CardInstance = pick["source"]
	var index: int = pick["index"]
	var e: EffectBase = source.cur_activated_abilities[index].effects[0]
	var lands: Array[CardInstance] = []
	var tap_first: Array = []
	for u in units:
		if (u["source"] as CardInstance) != source or int(u["index"]) != index \
				or int(u["act"]) != int(pick["act"]) or lands.size() >= maxi(e.target_max, 1):
			continue
		lands.append(u["land"])
		if bool(u["floats"]) and used.has(int(u["slot"])):
			tap_first.append(u)
	# "Untap two target lands" with one to stand up: any other legal land
	# of ours makes up the count (an untapped one untaps for nothing).
	if lands.size() < maxi(e.target_min, 1):
		for land in g.players[pid].battlefield:
			if lands.size() >= maxi(e.target_min, 1):
				break
			if land.is_land() and not lands.has(land) and land != source \
					and e.target_spec.is_legal(g, TargetRef.card(land), source):
				lands.append(land)
	if lands.size() < maxi(e.target_min, 1):
		return ""
	for u in tap_first:
		if not _tap_for(g, pid, u):
			return ""
	var targets: Array = []
	for land in lands:
		targets.append(TargetRef.card(land))
	var err := g.activate_ability(pid, source, index, targets, 0)
	if err != "":
		g.log_line("(AI activation of %s refused: %s)" % [source.data.card_name, err])
		pilot._refused["%d:%d" % [source.id, index]] = true
		return ""
	return "%s untaps %s for %s" % [source.data.card_name,
		(lands[0] as CardInstance).data.card_name, spell.data.card_name]


## Tap unit [param u]'s untapped land for the color the plan counted on,
## through the planner's own step for that row.
static func _tap_for(g: MtgGame, pid: int, u: Dictionary) -> bool:
	var land: CardInstance = u["land"]
	for s in ManaPlanner.sources(g, pid):
		if s[0] == land and int(s[2]) == int(u["color"]):
			return ManaPlanner.run_step(g, pid, ManaPlanner.step_of(s)) == ""
	return false


# ---------------------------------------------- "untap up to N lands" --

## The land of [param candidates] (the engine's ranked offer) to untap:
## our own, the one whose color turns the best card in hand payable, then
## the color the hand's pips want most, then the most mana, then the
## engine's own order. [param memo] holds `[id, color]` of the lands picked
## earlier in this resolution — they untap only after the last pick, so
## they are counted as standing. null when none of ours is offered.
static func pick(g: MtgGame, pilot, candidates: Array[CardInstance], memo: Array) -> CardInstance:
	var pid: int = pilot.pid
	var sources: Array = pilot._spell_sources(g)
	var base: Array = sources.duplicate()
	for row in memo:
		var land := g.find_instance(int(row[0]))
		if land == null or not land.tapped:
			continue
		base.append([null, LENT_UNIT_BASE - 100 - base.size(), int(row[1]), 1, 0, "", 0, 0])
	var hand := _wanting(g, pilot, base)
	var want := _pips_wanted(g, pid, base)
	var best: CardInstance = null
	var best_color := 0
	var best_key: Array = []
	var order := 0
	for land in candidates:
		order += 1
		if land.controller_id != pid:
			continue
		var options := _options(g, pilot, land, sources)
		if options.is_empty():
			options = [{"land": land, "color": Mtg.ManaColor.C, "amount": 0, "floats": false}]
		for option in options:
			var key := [_newly_payable(pilot, base, option, hand),
				int(want.get(int(option["color"]), 0)), int(option["amount"]), -order]
			if best == null or _ahead(key, best_key):
				best = land
				best_color = int(option["color"])
				best_key = key
	if best != null:
		memo.append([best.id, best_color])
	return best
