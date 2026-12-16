extends RefCounted
## THE KEYWORD PUMPS AND THE UNTAP TRICKS (campaign 1209r, fai A3,
## duel-042; [member AiProfile.casts_keyword_tricks]).
##
## [member EffectIntent.pump_keywords] was read twice — Teleport's
## "can't be blocked" in its own window and a self-pump's first strike —
## and [method AiPlayer._find_pump_instant] wants a single +N/+M with
## toughness, so Jump (target creature gains flying until end of turn) was
## held as a combat trick ([method AiPlayer._is_held_instant]) that no
## responder ever fired: a dead card in Sea Drake's hand, four of them. The
## tap policy's note wrote the untap halves down as "left OUT": the mana
## burst needed a two-step plan, the surprise blocker a read of their
## attack. Both readings exist now, and this file is where they are asked.
##
## THE RULES THAT DECIDE THE MOMENT. A creature that gains flying (or
## shadow, fear, "can't be blocked") AFTER blockers are declared stays
## blocked (CR 509.1h): an evasion grant is cast BEFORE blocks — on our
## attacker in our declare-attackers step, on our blocker (flying or reach,
## to meet a flier) in theirs. First strike, trample and power change the
## combat DAMAGE (CR 510, 702.7, 702.19) and are cast AFTER blocks, when
## the block they beat is on the table. An untapped creature may block; a
## tapped one may not (CR 509.1a), so an untap is a blocker in their
## declare-attackers step.
##
## EVERY PRICE IS TRIED ON THE TABLE, not argued. The spell is cast on the
## search journal with lent mana, resolved with nobody asked, and the
## pilot's own combat readers are put to the game as it then stands —
## [method AiPlayer._damage_through_blocks] and [method
## AiPlayer._attack_risk] before blocks, [method SpellTiming.forecast]
## through the declared combat after them — and everything is put back.
## It is cast when it WINS THE GAME (the swing becomes lethal; their
## lethal swing is stopped), or when what it wins in the combat is worth
## the card ([method Evaluator.card_value], the window caster's own bar),
## and never out of mana the reactive game holds for something dearer
## ([method AiPlayer._held_reserve]'s 1.5x rule).
##
## THE MANA BURST ([method mana_burst]): an untap on our own tapped
## permanent that makes two mana or more (a Sol Ring, a Mana Vault) is a
## ritual, and is cast when it turns a spell in hand from unaffordable
## into affordable — the rule [method AiPlayer._mana_spell_enables] reads
## for a Dark Ritual. Untapping a land for {U} is net nothing and is not.
##
## "Tapping an attacker" is the tap policy's strongest reading and was
## already built: [method AiPlayer._fire_tap_instant] taps their best
## untapped creature at their upkeep, so it cannot attack this turn.
##
## THE SORCERY KEYWORD PUMPS ([method main_pump]; campaign 1210, ftricks
## T2, [member AiProfile.times_sorcery_pumps]). Angelic Blessing, Cloak of
## Feathers, Fit of Rage, Wind Sail: a sorcery's only moment is a main
## phase (CR 307.1), and the only main phase a keyword changes anything in
## is the one BEFORE our attack. They went through the generic pricing —
## our best creature, the card's printed worth, either main phase: a
## summoning-sick body, one nothing could block, after combat. Now the
## evasion arm's reading is made in our first main phase instead, the
## pump put on the journal as the floating pump it resolves to (not the
## whole spell — Cloak's draw would read our library's top) on each body
## that will attack, and the card is cast when the swing becomes lethal or
## a body their blocks would stop or kill is set free and the damage it
## adds pays for the card; otherwise it is held — but for a cantrip's
## card, which our second main phase casts for its draw as it always did.
##
## Fair play: the hand read is our own, every other fact the public board
## (docs/fair-play.md). Nothing here names a card; the shapes are
## [EffectIntent]'s.

const SPELL_TIMING := preload("res://engine/ai/spell_timing.gd")

## The game, on the pilot's scale ([constant AiPlayer.LETHAL_WORTH]).
const LETHAL := 1000.0

## The keywords that decide whether a body can be blocked.
const EVASION: Array[int] = [Mtg.Keyword.FLYING, Mtg.Keyword.UNBLOCKABLE,
	Mtg.Keyword.SHADOW, Mtg.Keyword.FEAR]

## The keywords that let a body block a flier.
const SKY: Array[int] = [Mtg.Keyword.FLYING, Mtg.Keyword.REACH]


## The arm in [method AiPlayer._respond_action]'s combat branch: one cast,
## or "".
static func respond(g: MtgGame, pilot) -> String:
	if not pilot.profile.casts_keyword_tricks or not pilot.profile.holds_instants:
		return ""
	if g.combat.attackers.is_empty() or g.combat_damage_prevented or not g.stack.is_empty():
		return ""
	var ours: bool = g.active_player == pilot.pid
	match g.current_step():
		Mtg.Step.DECLARE_ATTACKERS:
			return _evade(g, pilot) if ours else _meet(g, pilot)
		Mtg.Step.DECLARE_BLOCKERS:
			return _strike(g, pilot)
	return ""


# ------------------------------------------------------ before the blocks --

## OUR ATTACK, BEFORE BLOCKS: an evasion grant on the attacker it frees.
static func _evade(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var foe: int = g.opponent_of(pid)
	var attackers: Array[CardInstance] = []
	for body in pilot._declared_attackers(g):
		if body.controller_id == pid:
			attackers.append(body)
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, foe)
	if attackers.is_empty() or blockers.is_empty():
		return ""
	var cards := _candidates(g, pilot, func(it: EffectIntent) -> bool:
		return _grants_any(it, EVASION))
	if cards.is_empty():
		return ""
	var life: int = g.players[foe].life
	var now: int = pilot._damage_through_blocks(g, attackers, blockers, foe)
	var best: CardInstance = null
	var aim: CardInstance = null
	var best_value := 0.0
	for inst in cards:
		for body in attackers:
			var risk: float = pilot._attack_risk(g, body, blockers, foe)
			if risk < 0.0:
				continue   # nothing of theirs may block it anyway
			var after: Variant = _tried(g, pilot, inst, [TargetRef.card(body)],
				func() -> Dictionary:
					var still: Array[CardInstance] = pilot._untapped_creatures(g, foe)
					return {"through": pilot._damage_through_blocks(g, attackers, still, foe),
						"risk": pilot._attack_risk(g, body, still, foe)})
			if after == null:
				continue
			var through: int = int(after["through"])
			var value: float = pilot._face_damage_value(g, through - now, foe) \
				+ maxf(risk - maxf(float(after["risk"]), 0.0), 0.0)
			if through >= life and now < life:
				value += LETHAL
			if value > best_value:
				best = inst
				aim = body
				best_value = value
	return _cast(g, pilot, best, aim, best_value, "%s gives %s evasion")


## THEIR ATTACK, BEFORE BLOCKS: flying or reach on our creature to meet a
## flier, or an untap on our tapped creature, when the block it opens kills
## an attacker and lives — or stops their lethal swing.
static func _meet(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var foe: int = g.opponent_of(pid)
	var attackers: Array[CardInstance] = []
	for body in pilot._declared_attackers(g):
		if body.controller_id == foe:
			attackers.append(body)
	if attackers.is_empty():
		return ""
	var cards := _candidates(g, pilot, func(it: EffectIntent) -> bool:
		return _grants_any(it, SKY) or (it.untaps and it.target_spec != null))
	if cards.is_empty():
		return ""
	var life: int = g.players[pid].life
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, pid)
	var now: int = pilot._damage_through_blocks(g, attackers, blockers, pid)
	var best: CardInstance = null
	var aim: CardInstance = null
	var best_value := 0.0
	for inst in cards:
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		for body in g.players[pid].battlefield:
			if not body.is_creature():
				continue
			if intent.untaps and not _grants_any(intent, SKY):
				if not body.tapped:
					continue   # an untap stands up a TAPPED body
			elif body.tapped or _has_any(body, SKY):
				continue   # it cannot block, or it meets the flier already
			if not intent.target_spec.is_legal(g, TargetRef.card(body), inst):
				continue
			# The attackers it could block already: the trick opens only
			# the others.
			var open := {}
			if not body.tapped:
				for attacker in attackers:
					if CombatState.block_illegality(g, body, attacker, pid, true, pid) == "":
						open[attacker.id] = true
			var after: Variant = _tried(g, pilot, inst, [TargetRef.card(body)],
				func() -> Dictionary:
					var stand: Array[CardInstance] = pilot._untapped_creatures(g, pid)
					return {"through": pilot._damage_through_blocks(g, attackers, stand, pid),
						"wins": _wins(g, pilot, body, attackers, open)})
			if after == null:
				continue
			var value := float(after["wins"])
			if now >= life and int(after["through"]) < life:
				value += LETHAL
			if value > best_value:
				best = inst
				aim = body
				best_value = value
	return _cast(g, pilot, best, aim, best_value, "%s readies %s to block")


## The worth of the best attacker [param body] could block, kill and
## survive, as the table stands — 0.0 when it can win no such block. The
## attackers in [param skip] (ids) it could block before are not asked.
static func _wins(g: MtgGame, pilot, body: CardInstance, attackers: Array[CardInstance],
		skip: Dictionary) -> float:
	if body.tapped:
		return 0.0
	var best := 0.0
	for attacker in attackers:
		if skip.has(attacker.id):
			continue
		if CombatState.block_illegality(g, body, attacker, pilot.pid, true, pilot.pid) != "":
			continue
		if pilot._dies_to(g, attacker, body) and not pilot._dies_to(g, body, attacker):
			best = maxf(best, Evaluator.permanent_value(attacker, pilot.profile))
	return best


# ------------------------------------------------------- after the blocks --

## EITHER SIDE'S COMBAT, AFTER BLOCKS: first strike, trample or power on a
## body of ours in the combat, through the declared combat.
static func _strike(g: MtgGame, pilot) -> String:
	var pid: int = pilot.pid
	var cards := _candidates(g, pilot, func(it: EffectIntent) -> bool:
		return it.pumps and not it.pump_keywords.is_empty() and not it.pump_self)
	if cards.is_empty():
		return ""
	var bodies: Array[CardInstance] = []
	for body in g.all_battlefield():
		if body.controller_id != pid or not body.is_creature():
			continue
		if g.combat.attackers.has(body.id) or g.combat.blocks.has(body.id):
			bodies.append(body)
	if bodies.is_empty():
		return ""
	var base: Dictionary = SPELL_TIMING.combat_baseline(g, pilot)
	var best: CardInstance = null
	var aim: CardInstance = null
	var best_value := 0.0
	for inst in cards:
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		for body in bodies:
			if intent.target_spec == null \
					or not intent.target_spec.is_legal(g, TargetRef.card(body), inst):
				continue
			var seen: Dictionary = SPELL_TIMING.forecast(g, pilot, inst,
				[TargetRef.card(body)], 0, 0, true)
			if seen.is_empty() or int(seen["end"]) < 0:
				continue
			var value := float(seen["swing"]) - float(base["swing"])
			if int(seen["end"]) > 0 and int(base["end"]) <= 0:
				value += LETHAL
			if int(base["end"]) < 0:
				value += LETHAL   # their lethal swing, stopped
			if value > best_value:
				best = inst
				aim = body
				best_value = value
	return _cast(g, pilot, best, aim, best_value, "%s wins the combat for %s")


# ---------------------------------------------------------- the mana burst --

## THE MANA BURST, for the tap policy's main-phase sizing ([method
## AiPlayer._size_tap]): an untap on a tapped permanent of OURS that makes
## two mana or more, when the mana it stands back up turns a spell in hand
## from unaffordable into affordable — the spell's cost PLANNED, colors and
## all, against our sources less the untap spell's own payment plus the
## source's own mana ([method _burst_rows]; until the bug campaign of
## 2026-12-16 a plain count, which read a Sol Ring's {C}{C} as paying a
## {W}{W}). `{x, targets, value}`, or `{}`.
static func mana_burst(g: MtgGame, pilot, inst: CardInstance, intent: EffectIntent) -> Dictionary:
	if not pilot.profile.casts_keyword_tricks or not intent.untaps \
			or intent.target_spec == null:
		return {}
	var pid: int = pilot.pid
	if g.active_player != pid or not (g.current_step() in [Mtg.Step.MAIN1, Mtg.Step.MAIN2]):
		return {}
	var source: CardInstance = null
	var source_ability: ManaAbility = null
	var made := 1
	for perm in g.players[pid].battlefield:
		if not perm.tapped or perm.cur_mana_abilities.is_empty():
			continue
		var output := 0   # the most one activation makes (a Birds' five are five choices of one)
		var best: ManaAbility = null
		for ability in perm.cur_mana_abilities:
			var once := 0
			for pair in ability.produces:
				once += int(pair[1])
			if once > output:
				output = once
				best = ability
		if output <= made:
			continue
		if not intent.target_spec.is_legal(g, TargetRef.card(perm), inst):
			continue
		source = perm
		source_ability = best
		made = output
	if source == null:
		return {}
	var rows: Array = pilot._spell_sources(g)
	var available := 0
	for s in rows:
		available += int(s[3])
	var after := available - inst.data.cost.mana_value() + made
	# THE COLORS (the bug campaign of 2026-12-16, hai-2): what the burst
	# leaves is our sources less the untap spell's own payment, plus the
	# source's own mana — a Sol Ring's {C}{C} pays no Serra Angel's {W}{W}.
	var own := _spell_plan(g, pid, rows, inst.data)
	if own.is_empty() and not ManaPlanner.cost_is_free(inst.data.cost):
		return {}
	var burst := _rows_left(rows, own) + _burst_rows(g, source, source_ability)
	var enabled := 0.0
	for other in g.players[pid].hand:
		if other == inst or other.is_land() or pilot._is_reactive(other.data):
			continue
		if pilot._cast_gate(g, other) != "":
			continue
		var mv: int = other.data.cost.mana_value() + g.spell_surcharge(pid, other.data)
		if mv > available and mv <= after \
				and not _spell_plan(g, pid, burst, other.data).is_empty():
			enabled = maxf(enabled, Evaluator.card_value(other.data))
	if enabled < 3.0:
		return {}
	return {"x": 0, "targets": [TargetRef.card(source)], "value": enabled * 0.5 + 1.0}


## The tap plan for casting [param data] out of [param rows] — the cost,
## surcharge and usage keys [method AiPlayer._could_afford_spell] asks
## with; `[]` when the rows do not pay it.
static func _spell_plan(g: MtgGame, pid: int, rows: Array, data: CardData) -> Array:
	var surcharge: int = maxi(g.spell_surcharge(pid, data), -data.cost.generic) \
		+ g.targeting_surcharge_floor(pid, data, null)
	return ManaPlanner.plan_from(rows, g.spell_cost_for(pid, data), surcharge,
		g.mana_usage_keys(data))


## [param rows] less every row [param plan] taps or spends: a permanent's
## rows by instance, a floating unit's by its number.
static func _rows_left(rows: Array, plan: Array) -> Array:
	var used := {}
	for step in plan:
		if step[0] != null:
			used["inst:%d" % (step[0] as CardInstance).id] = true
		else:
			used["unit:%d" % int(step[1])] = true
	return rows.filter(func(s: Array) -> bool:
		if s[0] != null:
			return not used.has("inst:%d" % (s[0] as CardInstance).id)
		return not used.has("unit:%d" % int(s[1])))


## The stand-in floating units' numbers for a mana ability that makes
## several colors at once ([method _burst_rows]), clear of every other base.
const BURST_UNIT_BASE := 50000


## The mana the burst stands back up — [param source]'s [param ability]
## once it is untapped — as planner rows: the source's own row, listed once
## per color it may make (one tap, one color: the rows share its instance's
## key), or, for an ability making several colors together, one floating
## unit each.
static func _burst_rows(g: MtgGame, source: CardInstance, ability: ManaAbility) -> Array:
	var out: Array = []
	if ability == null or ability.produces.is_empty():
		return out
	if ability.produces.size() == 1:
		var colors: Array = [int(ability.produces[0][0])]
		if ability.color_options.is_valid():
			colors = ability.color_options.call(g, source).duplicate()
			if colors.is_empty():
				colors = [Mtg.ManaColor.C]
		elif ability.dynamic_color.is_valid():
			colors = [int(ability.dynamic_color.call(g, source))]
		var index := source.cur_mana_abilities.find(ability)
		for color in colors:
			out.append([source, index, int(color), int(ability.produces[0][1]), 0,
				ability.restriction_key, 0, 0])
		return out
	for pair in ability.produces:
		for k in int(pair[1]):
			out.append([null, BURST_UNIT_BASE + out.size(), int(pair[0]), 1, 0,
				ability.restriction_key, 0, 0])
	return out


# --------------------------------------------- the sorcery-speed pumps --

## THE SORCERY KEYWORD PUMP, for the cast ranking's sizing ([method
## AiPlayer._size_and_aim]): `null` for any other card and with the knob
## off (the generic pricing goes on), `{}` to hold it, `{x, targets,
## value}` to cast it. Only in our first main phase, aimed at the body (or,
## for Wind Sail, the two) whose attack it changes most; the worth is
## [method _pump_worth]'s plus a card drawn, against the card's own
## ([method Evaluator.card_value], the bar [method _cast] holds the instant
## arms to).
static func main_pump(g: MtgGame, pilot, inst: CardInstance, intent: EffectIntent) -> Variant:
	if not pilot.profile.times_sorcery_pumps or not is_sorcery_pump(inst.data, intent):
		return null
	var pid: int = pilot.pid
	if g.active_player != pid or g.current_step() != Mtg.Step.MAIN1:
		# No attack of ours is left this turn for it to change. A CANTRIP's
		# card is not lost with the attack (Cloak of Feathers): after combat
		# it is the generic pricing's, which casts it for its draw.
		return null if intent.draws > 0 else {}
	var foe: int = g.opponent_of(pid)
	var pumps := _pump_effects(inst.data)
	var spec: TargetSpec = pumps[0].target_spec
	var hasty := false
	for e in pumps:
		hasty = hasty or (e as PumpEffect).granted_keywords.has(Mtg.Keyword.HASTE)
	var attackers := _able_attackers(g, pid)
	var blockers: Array[CardInstance] = pilot._untapped_creatures(g, foe)
	var now: int = pilot._damage_through_blocks(g, attackers, blockers, foe)
	var bodies: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if not body.is_creature() or not spec.is_legal(g, TargetRef.card(body), inst):
			continue
		if attackers.has(body) or (hasty and body.summoning_sick and not body.tapped):
			bodies.append(body)
	if bodies.is_empty():
		return {}
	var best: Array[CardInstance] = []
	var best_value := 0.0
	for body in bodies:
		var value := _pump_worth(g, pilot, pumps, [body], attackers, blockers, now)
		if value > best_value:
			best = [body]
			best_value = value
	# "One or two target creatures": the best body, then the best second.
	if maxi(pumps[0].target_max, 1) >= 2 and best.size() == 1:
		var second: CardInstance = null
		for body in bodies:
			if body == best[0]:
				continue
			var value := _pump_worth(g, pilot, pumps, [best[0], body], attackers, blockers, now)
			if value > best_value:
				second = body
				best_value = value
		if second != null:
			best.append(second)
	var worth: float = best_value + float(intent.draws) * pilot.profile.w_hand
	if best.is_empty() or worth < Evaluator.card_value(inst.data):
		return {}
	var targets: Array = []
	for body in best:
		targets.append(TargetRef.card(body))
	return {"x": 0, "targets": targets, "value": worth}


## Is [param data] a sorcery whose whole job is a keyword pump on a
## target creature (a card drawn beside it allowed — Cloak of Feathers)?
static func is_sorcery_pump(data: CardData, intent: EffectIntent) -> bool:
	if not data.is_type(Mtg.CardType.SORCERY) or data.is_modal() or data.cost.has_x:
		return false
	if not intent.pumps or intent.pump_self or intent.pump_keywords.is_empty() \
			or intent.target_spec == null or intent.target_spec.kind != TargetSpec.Kind.CREATURE:
		return false
	for e in data.spell_effects:
		if e is PumpEffect:
			if e.self_mode or e.use_x_power:
				return false
		elif not (e is DrawEffect and e.target_spec == null):
			return false
	return true


static func _pump_effects(data: CardData) -> Array[PumpEffect]:
	var out: Array[PumpEffect] = []
	for e in data.spell_effects:
		if e is PumpEffect:
			out.append(e)
	return out


## Our creatures that may attack this turn, as the board stands.
static func _able_attackers(g: MtgGame, pid: int) -> Array[CardInstance]:
	var foe := g.opponent_of(pid)
	var out: Array[CardInstance] = []
	for body in g.players[pid].battlefield:
		if body.is_creature() and CombatState.attack_illegality(g, body, foe) == "":
			out.append(body)
	return out


## What [param pumps] on [param bodies] do to the coming attack, read on
## the search journal: the damage it adds through their best blocks
## ([method AiPlayer._damage_through_blocks] over every body that may then
## attack, so a haste grant counts), the attack risk it takes off the
## bodies ([method AiPlayer._attack_risk]), and the game when the swing
## becomes lethal — the evasion arm's own price ([method _evade]).
static func _pump_worth(g: MtgGame, pilot, pumps: Array[PumpEffect], bodies: Array,
		attackers: Array[CardInstance], blockers: Array[CardInstance], now: int) -> float:
	var pid: int = pilot.pid
	var foe: int = g.opponent_of(pid)
	var life: int = g.players[foe].life
	var risk := 0.0
	for body in bodies:
		if attackers.has(body):
			risk += maxf(pilot._attack_risk(g, body, blockers, foe), 0.0)
	var nested := g.undo_log != null
	var mark := g.make_mark()
	for body in bodies:
		for e in pumps:
			g.continuous.add_until_eot_pump(body.id, e.power, e.toughness, e.granted_keywords)
	g.recalculate()
	var still: Array[CardInstance] = pilot._untapped_creatures(g, foe)
	var through: int = pilot._damage_through_blocks(g, _able_attackers(g, pid), still, foe)
	var left := 0.0
	for body in bodies:
		left += maxf(pilot._attack_risk(g, body, still, foe), 0.0)
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	var value: float = pilot._face_damage_value(g, through - now, foe) + maxf(risk - left, 0.0)
	if through >= life and now < life:
		value += LETHAL
	return value


# ---------------------------------------------------------------- helpers --

## The instant-speed cards in our hand [param want] accepts, castable now
## and payable from the mana on the table. A card whose own rider names a
## window (Teleport) is [method AiPlayer._cast_in_window]'s.
static func _candidates(g: MtgGame, pilot, want: Callable) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var pid: int = pilot.pid
	var sources: Array = []
	var looked := false
	for inst in g.players[pid].hand:
		if inst.is_land() or inst.data.cast_condition.is_valid():
			continue
		if not inst.is_type(Mtg.CardType.INSTANT) \
				and not (pilot.profile.forecasts_tactics and g.casts_at_instant_speed(pid, inst)):
			continue
		if pilot._choice_modal(inst.data) or pilot._refused.has(str(inst.id)) \
				or pilot._cast_gate(g, inst) != "":
			continue
		var intent := EffectIntent.read(inst.data.spell_effects, inst.data.card_name)
		if not want.call(intent):
			continue
		if not looked:
			sources = pilot._spell_sources(g)
			looked = true
		var surcharge: int = g.spell_surcharge(pid, inst.data)
		if pilot._plan_taps_from(sources, inst.data.cost, surcharge,
				g.mana_usage_keys(inst.data, inst)).is_empty() \
				and not pilot._free_at(inst.data.cost, surcharge):
			continue
		out.append(inst)
	return out


static func _grants_any(intent: EffectIntent, keywords: Array[int]) -> bool:
	for keyword in keywords:
		if intent.pump_keywords.has(keyword):
			return true
	return false


static func _has_any(body: CardInstance, keywords: Array[int]) -> bool:
	for keyword in keywords:
		if body.has_keyword(keyword):
			return true
	return false


## Cast [param inst] at [param targets] on the search journal — the mana
## lent, the stack resolved with nobody asked — call [param read] on the
## table as it then stands, and put everything back. null when the engine
## refuses the cast or the stack does not settle. The pattern of
## [method SpellTiming.forecast].
static func _tried(g: MtgGame, pilot, inst: CardInstance, targets: Array,
		read: Callable) -> Variant:
	var pid: int = pilot.pid
	var nested := g.undo_log != null
	var mark := g.make_mark()
	g._rec_turn()
	g._rec(g, &"agents")
	g.agents = [DecisionAgent.new(), DecisionAgent.new()]   # nobody is asked
	for color in SPELL_TIMING._COLORS:
		g.players[pid].mana_pool.add(color, 60)
	var depth := g.stack.size()
	var result: Variant = null
	if g.cast_spell(pid, inst, targets, 0, 0) == "":
		var guard := 0
		var stuck := false
		while g.stack.size() > depth and not g.game_over and guard < 60:
			if g.pass_priority(g.priority_player) != "":
				stuck = true
				break
			guard += 1
		if not stuck and not g.game_over and g.stack.size() <= depth:
			result = read.call()
	g.unmake_to(mark)
	if not nested:
		g.end_search()
	return result


## The cast, when [param value] pays for the card and the reactive game's
## held mana allows it; "" otherwise.
static func _cast(g: MtgGame, pilot, inst: CardInstance, aim: CardInstance,
		value: float, verb: String) -> String:
	if inst == null or aim == null or value < Evaluator.card_value(inst.data):
		return ""
	var reserve: Dictionary = pilot._held_reserve(g)
	if not reserve.is_empty() and int(reserve.get("for", -1)) != inst.id \
			and value < float(reserve["value"]) * 1.5 \
			and pilot._plan_taps_from(pilot._spell_sources(g),
				pilot._combined_cost(inst.data.cost, reserve["cost"]),
				g.spell_surcharge(pilot.pid, inst.data)).is_empty():
		return ""
	return pilot._cast_response(g, inst, [TargetRef.card(aim)], 0,
		verb % [inst.data.card_name, aim.data.card_name])
