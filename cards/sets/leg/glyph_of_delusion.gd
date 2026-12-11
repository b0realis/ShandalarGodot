extends CardScript
## Glyph of Delusion — {U} — Instant — (leg, common)
## Oracle: Put X glyph counters on target creature that target Wall blocked
##         this turn, where X is the power of that blocked creature. The
##         creature gains "This creature doesn't untap during your untap
##         step if it has a glyph counter on it" and "At the beginning of
##         your upkeep, remove a glyph counter from this creature."
##
## Implementation: TWO targets, as printed — the creature, then the Wall
## that blocked it. The Wall slot can target only Walls (so Wall of
## Shadows is immune to it, as to the rest of the Glyph cycle), and "that
## target Wall blocked this turn" is a requirement stated relative to the
## creature slot: a TargetSpec.sibling_filter reads the block history
## (CardInstance.blocked_ids_this_turn, wave 48) against the creature
## actually named, so a Wall that blocked something ELSE is refused with
## `Illegal target (blocked).` The creature slot carries the same history
## as a plain filter — a creature no Wall blocked can be part of no legal
## pair — which is what keeps the first prompt's candidates honest. Both
## are real targets, and the counters land only while both are legal: a
## Wall that has left makes "that target Wall blocked" untrue (CR 608.2b).
##
## X is the victim's live power, so a pumped attacker stays down longer.
## The untap lock is an engine-side rule keyed on the "glyph" counter kind
## (MtgGame's untap step). The upkeep removal is a TRIGGERED ability the
## creature gains (a floating layer-6 grant bound to it, at the Glyph's
## timestamp): it goes on the stack with the upkeep's other triggers and can
## be answered (the campaign of 2026-12-10 — it used to be a turn-based tick
## of the upkeep step). Both keep working after the Glyph is in the
## graveyard — unless the creature loses all its abilities after the grant
## (MtgGame.glyph_holds; the layer-6 strip for the trigger). Two Glyphs give
## it the ability twice: two triggers, two counters an upkeep. The grant
## ends as the creature's last glyph counter is removed (the owner's ruling
## of 2026-12-11: "Stop after last counter - card in graveyard, effect
## stopped!"; the Oracle text would go on triggering and remove nothing):
## [method ContinuousEffects.expire_on_event] on the removal that leaves
## none, [method _last_glyph_gone]. Nothing on the
## printed card says the Wall must be yours: any Wall that blocked it
## qualifies.


## Did any Wall block [param inst] this turn? (Necessary for a legal pair.)
static func _some_wall_blocked_it(game: MtgGame, inst: CardInstance) -> bool:
	for wall in game.all_battlefield():
		if wall.has_subtype("wall") and wall.blocked_ids_this_turn.has(inst.id):
			return true
	return false


static func _is_wall(inst: CardInstance) -> bool:
	return inst.has_subtype("wall")


## "… that TARGET WALL blocked this turn": [param earlier] holds the
## creature slot's ref.
static func _blocked_the_first(game: MtgGame, _source: CardInstance,
		candidate: TargetRef, earlier: Array) -> bool:
	var wall := game.find_instance(candidate.instance_id)
	return wall != null and wall.blocked_ids_this_turn.has(earlier[0].instance_id)


func build() -> CardData:
	var creature := TargetSpec.creature(
			"target creature that target Wall blocked this turn") \
		.with_game_filter(_some_wall_blocked_it).because(TargetSpec.WHY["blocked"])
	var wall := TargetSpec.creature("target Wall", _is_wall).only_walls() \
		.because(TargetSpec.WHY["subtype"]) \
		.with_sibling_filter(_blocked_the_first, TargetSpec.WHY["blocked"])
	return CardData.new("Glyph of Delusion", "{U}", Mtg.CardType.INSTANT) \
		.spell(GlyphOfDelusionEffect.new(creature, wall)) \
		.spell(WallSlotEffect.new(wall)) \
		.oracle("Put X glyph counters on target creature that target Wall blocked this turn, where X is the power of that blocked creature. The creature gains \"This creature doesn't untap during your untap step if it has a glyph counter on it\" and \"At the beginning of your upkeep, remove a glyph counter from this creature.\"")


## The creature slot — and the counters, which land only if the Wall slot
## is still a legal target too. The engine re-judges each effect's OWN
## ref (CR 608.2c); the Wall's is the second effect's, so it is re-judged
## here with the same spec and the creature's ref as its sibling.
class GlyphOfDelusionEffect extends EffectBase:
	var wall_spec: TargetSpec

	func _init(spec: TargetSpec, p_wall_spec: TargetSpec) -> void:
		target_spec = spec
		wall_spec = p_wall_spec

	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		var victim := game.find_instance(target.instance_id)
		if victim == null or victim.zone != Mtg.Zone.BATTLEFIELD:
			return
		var slots := game.current_targets()
		if slots.size() < 2 or not wall_spec.is_legal(game, slots[1], source, [target]):
			game.log_line("Glyph of Delusion: its Wall is no longer a legal target")
			return
		var x: int = maxi(victim.cur_power, 0)
		if x <= 0:
			return
		game.add_counters(victim, "glyph", x)
		# The grant's timestamp: a "loses all abilities" newer than it takes
		# both granted abilities, an older one does not (MtgGame.glyph_holds).
		game._rec(victim, &"memory")
		var stamp := game.continuous.next_timestamp()
		victim.memory["glyph_ts"] = stamp
		# "At the beginning of your upkeep, remove a glyph counter from this
		# creature": a TRIGGERED ability the creature gains, granted in
		# layer 6 at the same timestamp (CR 613.7) for as long as it is this
		# object (CR 400.7: the effect is bound to it and forgotten as it
		# leaves). It goes on the stack with the upkeep's other triggers and
		# can be answered (the campaign of 2026-12-10; until then the upkeep
		# step removed the counter itself, as a turn-based rule).
		var upkeep := TriggeredAbility.new(Mtg.EventType.UPKEEP_START, _glyph_upkeep,
			UPKEEP_TEXT, _your_upkeep).capturing(_creature_context)
		# Until its last glyph counter is removed (the owner's ruling of
		# 2026-12-11): no empty upkeep trigger once the counters are gone.
		var ends := {"event_type": Mtg.EventType.COUNTERS_REMOVED,
			"predicate": _last_glyph_gone.bind(victim.id)}
		game.continuous.add_floating_static(source, StaticAbility.new(
				_grant_upkeep.bind(victim.id, victim.layer_timestamp, upkeep),
				UPKEEP_TEXT).changing_abilities() \
				.granting_triggers([Mtg.EventType.UPKEEP_START]),
			ContinuousEffects.Duration.UNTIL_EVENT, -1, false, victim.id, ends, stamp)
		game.recalculate()

	func describe() -> String:
		return "puts glyph counters equal to its power on a creature the target Wall blocked"

	const UPKEEP_TEXT := "At the beginning of your upkeep, remove a glyph counter from this creature."

	## The grant, applied in layer 6 at the Glyph's timestamp: the creature
	## (still the object the Glyph named) has the upkeep ability. A "loses
	## all abilities" newer than the grant strips it again in the same pass.
	static func _grant_upkeep(game: MtgGame, _source: CardInstance, id: int,
			stamp: int, upkeep: TriggeredAbility) -> void:
		var inst := game.find_instance(id)
		if game.is_present(inst) and inst.layer_timestamp == stamp:
			inst.cur_triggered_abilities.append(upkeep)

	## The removal that leaves [param id] with no glyph counter: the grant
	## is over ([constant ContinuousEffects.Duration.UNTIL_EVENT]).
	static func _last_glyph_gone(_game: MtgGame, event: GameEvent, id: int) -> bool:
		var inst: CardInstance = event.data.get("instance", null)
		return inst != null and inst.id == id and String(event.data.get("kind", "")) == "glyph" \
			and int(event.data.get("remaining", 1)) <= 0

	## "Your upkeep": the upkeep of the creature's controller — the player
	## whose creature has the ability.
	static func _your_upkeep(_game: MtgGame, creature: CardInstance, event: GameEvent) -> bool:
		return int(event.data.get("player", -1)) == creature.controller_id

	static func _creature_context(_game: MtgGame, creature: CardInstance, _event: GameEvent) -> Dictionary:
		return {"timestamp": creature.layer_timestamp, "controller": creature.controller_id}

	## "Remove a glyph counter from this creature" — if it is still the
	## creature that triggered (CR 400.7) and phased in; the last one
	## removed ends the grant ([method _last_glyph_gone]).
	static func _glyph_upkeep(game: MtgGame, creature: CardInstance, _event: GameEvent) -> void:
		if not game.is_present(creature) or creature.layer_timestamp \
				!= int(game.trigger_context(creature).get("timestamp", -1)):
			return
		game.remove_counters(creature, "glyph", 1)


## The Wall slot: a target and nothing more — the work is in the creature
## slot's effect, which can see both.
class WallSlotEffect extends EffectBase:
	func _init(spec: TargetSpec) -> void:
		target_spec = spec

	func resolve(_game: MtgGame, _source: CardInstance, _controller: int,
			_target: TargetRef, _x_value: int = 0) -> void:
		pass

	func describe() -> String:
		return "the Wall that blocked it"
