extends RefCounted
## WHAT A FIGHT KILLS WHATEVER THE DAMAGE (campaign 2026-12-19, hgaze;
## Feature Ledger duel-121; [member AiProfile.counts_the_gaze]).
##
## A Thicket Basilisk destroys every non-Wall creature that blocks it at end
## of combat, whatever the damage says. [member AiProfile.reads_gaze] taught
## [method AiPlayer._dies_to] that much about ONE pair; the gangs never asked
## it. The block ladder's two-blocker rung put two Grizzly Bears in front of
## the Basilisk on "two and two is four" and priced the pair as if one Bear
## might die, and the crack-back model's own resolution of a gang ([method
## CombatSearch.resolve_block]) spent the Basilisk's two points on one Bear
## and left the other standing. Both die. Found by the bug campaign of
## 2026-12-18 (hai-5); at every difficulty, with or without a Defensive
## Formation.
##
## THE SHAPES, found by effect in the pool (base and Packs 1-10), never by
## name — each is the card's own line, its own condition put to a probe
## event where it has one (the "non-Wall", "nonblack", "green or white",
## "toughness 3 or less" riders answer for themselves, CR 603.4):
##  * [constant GAZE] — destroyed for meeting it in combat, at end of combat,
##    whatever happens to either body after the blocks: a BLOCKED trigger of
##    the creature's own ([method AiPlayer._gaze_kills]: Thicket Basilisk,
##    Cockatrice, Rock Basilisk, Abomination, Dread Specter, Infernal
##    Medusa), the same trigger on an Aura it wears ("destroy the other
##    creature at end of combat": Venom, Infinite Authority), and a resolved
##    Venomous Breath's mark on it this turn ("destroy all creatures that
##    blocked or were blocked by it": the pool's Gaze of the Gorgon);
##  * [constant VENOM] — destroyed by ANY damage it lands, one point or ten:
##    "whenever this creature deals damage to a creature, destroy that
##    creature" (Lowland Basilisk), the same on an Aura (Venomous Fangs);
##  * [constant SWEEP] — destroyed at end of combat if IT is still there:
##    "at end of combat, destroy all creatures blocking or blocked by this
##    creature" (Kjeldoran Frostbeast; its trigger is its own, so a
##    Frostbeast the fight kills sweeps nothing).
## Not read here, and said so: Abu Ja'far ("when it dies, destroy all
## creatures blocking or blocked by it"), Alaborn Zealot ("when it blocks,
## destroy both"), Heat Stroke and No Quarter (rules of the whole table, not
## of a creature), Glyph of Doom and Winter's Chill (cast after the blocks,
## or before them for a cost the payer chooses).
##
## Public board only: the printed lines of permanents in play, the Auras on
## them, a resolved spell's mark (`MtgGame.delayed_triggers`). Nothing here
## is kept: no static state, no cache, so a reading made inside the search
## journal is the board's own.

const GAZE := 1
const VENOM := 2
const SWEEP := 4


## The ways [param killer]'s fight with [param victim] destroys [param victim]
## whatever the damage — [constant GAZE] | [constant VENOM] | [constant
## SWEEP] — as [param pilot] reads it: 0 with [member
## AiProfile.counts_the_gaze] off. Immunity (indestructible, a shield in
## reach) and whether the damage lands are the caller's: this is the line.
static func kills(g: MtgGame, pilot, killer: CardInstance, victim: CardInstance) -> int:
	if not pilot.profile.counts_the_gaze:
		return 0
	return read(g, pilot, killer, victim)


## [method kills] whatever the switch says.
static func read(g: MtgGame, pilot, killer: CardInstance, victim: CardInstance) -> int:
	if killer == null or victim == null or killer == victim:
		return 0
	if killer.zone != Mtg.Zone.BATTLEFIELD or victim.zone != Mtg.Zone.BATTLEFIELD:
		return 0
	if not killer.is_creature() or not victim.is_creature():
		return 0
	var out := 0
	if not killer.cur_triggered_abilities.is_empty():
		if pilot._gaze_kills(g, killer, victim):
			out |= GAZE
		for trig in killer.cur_triggered_abilities:
			if trig.is_mana_trigger:
				continue
			if trig.listens(Mtg.EventType.DAMAGE_DEALT) and _venom_line(trig.text) \
					and _probe_damage(g, killer, killer, victim, trig):
				out |= VENOM
			elif trig.listens(Mtg.EventType.END_OF_COMBAT) and _sweeps(killer):
				out |= SWEEP
	for id in killer.attachments:
		var aura := g.find_instance(id)
		if aura == null or aura.zone != Mtg.Zone.BATTLEFIELD or aura.attached_to != killer.id:
			continue
		for trig in aura.cur_triggered_abilities:
			if trig.is_mana_trigger:
				continue
			if trig.event_type == Mtg.EventType.BLOCKED and _aura_gaze_line(trig.text) \
					and _probe_blocked(g, aura, killer, victim, trig):
				out |= GAZE
			elif trig.listens(Mtg.EventType.DAMAGE_DEALT) and _venom_line(trig.text) \
					and _probe_damage(g, aura, killer, victim, trig):
				out |= VENOM
	if _marked(g, killer):
		out |= GAZE
	return out


## Does [param killer]'s fight destroy [param victim] by its gaze, as
## [param pilot] reads it: its own printed gaze (the reading
## [member AiProfile.reads_formations]' gang has made since hai-1), and with
## [member AiProfile.counts_the_gaze] on the rest of the [constant GAZE]
## shapes. Immunity is the caller's.
static func gazes(g: MtgGame, pilot, killer: CardInstance, victim: CardInstance) -> bool:
	if pilot._gaze_kills(g, killer, victim):
		return true
	return (kills(g, pilot, killer, victim) & GAZE) != 0


## Does [param body] live through [param foe]'s combat damage — the
## question a [constant SWEEP] asks of its own creature? Indestructible, a
## shield in reach, or the damage short of its toughness ([method
## AiPlayer._damage_from], first strike honoured); [param foe_bonus] is the
## size [param foe] swings at. A gaze on it is not asked: both happen at end
## of combat.
static func outlives(g: MtgGame, pilot, body: CardInstance, foe: CardInstance,
		foe_bonus := Vector2i.ZERO) -> bool:
	if body.cur_indestructible or pilot._shieldable(g, body):
		return true
	var hit: int = pilot._damage_from(foe, body, foe_bonus)
	return hit <= 0 or hit < body.cur_toughness - body.damage


## Can damage, a gaze or a shield not save [param body] from a destruction?
## The two clauses [method AiPlayer._dies_to]'s gaze reading ends on.
static func destroyable(g: MtgGame, pilot, body: CardInstance) -> bool:
	return not body.cur_indestructible and not pilot._shieldable(g, body)


## Does [param band] (ours, blocking [param attacker]) kill it whatever the
## sum of their damage — a body whose gaze takes it, one whose venom lands,
## a sweeper that lives through it? [param grows] is the size their open
## mana can put on it, [param extra] each body's planned breath ([method
## AiPlayer._band_kills]'s own two). Immunity is the caller's.
static func band_touch_kills(g: MtgGame, pilot, attacker: CardInstance,
		band: Array[CardInstance], grows: Vector2i, extra: Dictionary) -> bool:
	for body in band:
		if body == null or body.zone != Mtg.Zone.BATTLEFIELD:
			continue
		var kinds := kills(g, pilot, body, attacker)
		if kinds == 0:
			continue
		if (kinds & GAZE) != 0:
			return true
		var bonus: Vector2i = extra.get(body.id, Vector2i.ZERO)
		if (kinds & VENOM) != 0 and pilot._damage_from(body, attacker, bonus, grows) > 0:
			return true
		if (kinds & SWEEP) != 0 and outlives(g, pilot, body, attacker, grows):
			return true
	return false


## THE GANG'S CERTAIN LOSS (the ladder's rung 3, [method
## AiPlayer._best_block_for]): the worth of the bodies of [param band] that
## [param attacker]'s fight destroys, the attacker dividing its damage — -1.0
## when its fight destroys none of them whatever the damage, which leaves the
## rung's own price as it was. Every body its [constant GAZE] touches (not an
## indestructible one, nor one a shield in reach saves), then of the rest
## what its damage reaches at [param grown]: lethal damage down them, the
## dearest first (the attacking player's own order, [method
## AiPlayer.order_blockers]), and with [constant VENOM] every body a point of
## it lands on. A band whose first strikers kill it before it strikes loses
## only what its gaze takes.
static func gang_losses(g: MtgGame, pilot, attacker: CardInstance,
		band: Array[CardInstance], grown: Vector2i) -> float:
	var touched := false
	var venom := false
	var lost := 0.0
	var rest: Array[CardInstance] = []
	for body in band:
		var kinds := kills(g, pilot, attacker, body)
		if (kinds & VENOM) != 0:
			venom = true
		if (kinds & GAZE) != 0:
			touched = true
			if destroyable(g, pilot, body):
				lost += Evaluator.permanent_value(body, pilot.profile)
				continue
		elif (kinds & VENOM) != 0 and destroyable(g, pilot, body) \
				and pilot._damage_after_prevention(attacker, body, grown) > 0:
			touched = true
		rest.append(body)
	if not touched:
		return -1.0
	# First strike that it does not share: the band's first blows before it
	# deals any (CR 510.4).
	var power := maxi(attacker.cur_power + grown.x, 0)
	if not attacker.has_keyword(Mtg.Keyword.FIRST_STRIKE) and not attacker.cur_indestructible:
		var first := 0
		for body in band:
			if body.has_keyword(Mtg.Keyword.FIRST_STRIKE):
				first += pilot._damage_after_prevention(body, attacker)
		if first > 0 and first >= attacker.cur_toughness + grown.y - attacker.damage:
			power = 0
	rest.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var av := Evaluator.permanent_value(a, pilot.profile)
		var bv := Evaluator.permanent_value(b, pilot.profile)
		if absf(av - bv) > 1e-6:
			return av > bv
		return a.id < b.id)
	for body in rest:
		if power <= 0:
			break
		if pilot._damage_after_prevention(attacker, body, grown) <= 0:
			continue
		var need := maxi(body.cur_toughness - body.damage, 1)
		if venom and (kills(g, pilot, attacker, body) & VENOM) != 0:
			# Any point kills: the lethal it is owed is still assigned first.
			if destroyable(g, pilot, body):
				lost += Evaluator.permanent_value(body, pilot.profile)
			power -= need
			continue
		if need > power:
			continue
		power -= need
		if destroyable(g, pilot, body):
			lost += Evaluator.permanent_value(body, pilot.profile)
	return lost


## Would [param attacker]'s fight destroy any body of [param band] whatever
## the damage — the gang rung's question before it reads [method
## gang_losses]? [constant GAZE] on a body it can destroy, or [constant
## VENOM] that lands at [param grown].
static func touches(g: MtgGame, pilot, attacker: CardInstance, band: Array[CardInstance],
		grown: Vector2i) -> bool:
	return gang_losses(g, pilot, attacker, band, grown) >= 0.0


# ------------------------------------------------------------- the lines --

## A creature's own or an Aura's "deals damage to a creature ... destroy".
static func _venom_line(text: String) -> bool:
	var lower := text.to_lower()
	return lower.contains("deals damage to a creature") and lower.contains("destroy")


## An Aura's gaze: "blocks or becomes blocked ... destroy the other creature
## at end of combat" (the creature's own is [method EffectIntent.is_gaze]).
static func _aura_gaze_line(text: String) -> bool:
	var lower := text.to_lower()
	return (lower.contains("destroy the other creature") or lower.contains("destroy that creature")) \
		and lower.contains("end of combat")


## Kjeldoran Frostbeast's line, read off its printed text: its trigger's
## own words are shared with Dread Wight's paralysis.
static func _sweeps(killer: CardInstance) -> bool:
	if killer.data == null:
		return false
	return killer.data.oracle_text.to_lower().contains("destroy all creatures blocking or blocked by")


## A resolved Venomous Breath's mark on [param killer] this turn (CR 603.7:
## a delayed trigger of the spell; ice/_more.gd `combat_destruction`).
static func _marked(g: MtgGame, killer: CardInstance) -> bool:
	for entry in g.delayed_triggers:
		var mark: Variant = entry.get("combat_destruction")
		if not (mark is Dictionary):
			continue
		if int(entry.get("expires_turn", -1)) != g.turn_number:
			continue
		if int(mark.get("id", -1)) == killer.id \
				and int(mark.get("stamp", -1)) == killer.layer_timestamp:
			return true
	return false


## [param trig] of [param source] (the creature or its Aura) put to the
## block between [param killer] and [param victim], either way round.
static func _probe_blocked(g: MtgGame, source: CardInstance, killer: CardInstance,
		victim: CardInstance, trig: TriggeredAbility) -> bool:
	if not trig.condition.is_valid():
		return true
	var as_blocker := GameEvent.new(Mtg.EventType.BLOCKED, {"attacker": victim, "blocker": killer})
	if trig.condition.call(g, source, as_blocker):
		return true
	var as_attacker := GameEvent.new(Mtg.EventType.BLOCKED, {"attacker": killer, "blocker": victim})
	return bool(trig.condition.call(g, source, as_attacker))


## [param trig] of [param source] put to a point of [param killer]'s damage
## on [param victim].
static func _probe_damage(g: MtgGame, source: CardInstance, killer: CardInstance,
		victim: CardInstance, trig: TriggeredAbility) -> bool:
	if not trig.condition.is_valid():
		return true
	var hit := GameEvent.new(Mtg.EventType.DAMAGE_DEALT,
		{"source": killer, "amount": 1, "to_instance": victim})
	return bool(trig.condition.call(g, source, hit))
