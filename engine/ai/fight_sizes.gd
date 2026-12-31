extends RefCounted
## THE SIZE A CREATURE FIGHTS AT (GitHub issues #40 and #43, 2026-12-31;
## [member AiProfile.forecasts_tactics]).
##
## The combat maths read a creature as it stands on the table while the
## declaration is being weighed, and for some creatures that is not the
## creature that will fight:
##
##  * ONCE IT ATTACKS it is tapped and attacking. A Giant Tortoise is a 1/4
##    at home and a 1/1 in the attack; so is every body under a Castle or an
##    Arcades Sabboth two points of toughness short; an Orcish Oriflamme or
##    a Mightstone makes it bigger, a Weakstone smaller; a Soltari Lancer
##    strikes first. A player reported the Tortoise: it walked into a
##    Yavimaya Granger at five life and died for nothing.
##  * ONCE IT BLOCKS, or IS BLOCKED, a trigger changes it before any damage.
##    A Giant Badger blocks as a 4/4; Town Sentry, Chub Toad, Root Spider,
##    Razorclaw Bear, Goblin Elite Infantry and two dozen more do the same
##    sort of thing. The same player: "I don't count how much time the
##    badger would kill such an attacker".
##
## Neither is read off a list of names. THE TABLE IS ASKED: the attack, or
## the one block, is put on the board under the search journal, the statics
## are derived again (and the block's own pump triggers run), the sizes are
## read, and everything is unmade. So a card nobody listed answers for
## itself, with its own conditions (Rashka's black creatures, Woolly
## Spider's fliers).

## The events a creature hears as blocks are made.
const BLOCK_EVENTS: Array[int] = [Mtg.EventType.BLOCKED, Mtg.EventType.BECOMES_BLOCKER,
	Mtg.EventType.BECOMES_BLOCKED, Mtg.EventType.BLOCKERS_DECLARED]
## Candidates asked one at a time up to this many; above it, all at once.
const ONE_BY_ONE := 16
const NONE: Array = []

## A static whose line turns on being tapped or attacking.
static var _turns_on_attack := RegEx.create_from_string(
	"(?i)\\b(as long as|while|if)\\b[^.\\n]*\\b(untapped|tapped|attacking)\\b"
	+ "|\\b(untapped|attacking) creatures?\\b[^.\\n]*\\b(gets?|have|has)\\b")
## A line that changes a size, or gives first strike.
static var _changes_size := RegEx.create_from_string(
	"(?i)[+-]\\d+/[+-]\\d+|first strike|blocking bonus|gets a bonus")
## ...and what takes it out of this reading: a choice or a price, and the
## two keywords the pilot reads by number ([method AiPlayer._flank_pair],
## [method AiPlayer._rampage_bonus]).
static var _not_ours := RegEx.create_from_string(
	"(?i)\\bmay\\b|\\bpays?\\b|beyond the first|flanking")


# ------------------------------------------------------------ the attack --

## What attacking does to each of [param candidates], for those it changes:
## `{instance id: Vector3i(power, toughness, 1 when it gains first strike)}`.
static func attack_shifts(g: MtgGame, pilot, candidates: Array[CardInstance]) -> Dictionary:
	var out := {}
	if not pilot.profile.forecasts_tactics or candidates.is_empty() or not _attack_matters(g):
		return out
	var groups: Array = []
	if candidates.size() <= ONE_BY_ONE:
		for inst in candidates:
			groups.append([inst])
	else:
		groups.append(candidates)
	var owned := g.undo_log == null
	for group in groups:
		var mark := g.make_mark()
		g.undo_log.record_object(g.combat)
		var before := {}
		for inst in group:
			before[inst.id] = _read(inst)
			g.combat.attackers[inst.id] = true
			if not inst.has_keyword(Mtg.Keyword.VIGILANCE) and not inst.tapped \
					and not g._attacks_without_tapping_now(pilot.pid):
				g.undo_log.record(inst, &"tapped", inst.tapped)
				inst.tapped = true
		g.recalculate()
		for inst in group:
			var shift := _read(inst) - (before[inst.id] as Vector3i)
			if shift != Vector3i.ZERO:
				out[inst.id] = shift
		g.unmake_to(mark)
	if owned:
		g.end_search()
	return out


static func _attack_matters(g: MtgGame) -> bool:
	for perm in g.all_battlefield():
		if not perm.face_down and not perm.phased_out \
				and _turns_on_attack.search(perm.data.oracle_text) != null:
			return true
	return false


## [param shifts] on the board, for the length of a declaration being
## weighed; the caller unmakes them.
static func hang(g: MtgGame, shifts: Dictionary) -> void:
	for id in shifts:
		var shift: Vector3i = shifts[id]
		var gained: Array[int] = []
		if shift.z > 0:
			gained.append(Mtg.Keyword.FIRST_STRIKE)
		g.continuous.add_until_eot_pump(int(id), shift.x, shift.y, gained)
	g.recalculate()


static func _read(inst: CardInstance) -> Vector3i:
	return Vector3i(inst.cur_power, inst.cur_toughness,
		1 if inst.has_keyword(Mtg.Keyword.FIRST_STRIKE) else 0)


# ------------------------------------------------------------- the block --

## What [param blocker] blocking [param attacker] does to the two of them
## before any damage: `[on the attacker, once per blocker?, on the blocker]`,
## the changes as [method attack_shifts] writes them; [constant NONE] when
## nothing changes, when the block is already made (its triggers have
## fired), or with the gate off. Kept on the pilot for the step.
static func pair(g: MtgGame, pilot, attacker: CardInstance, blocker: CardInstance) -> Array:
	if not pilot.profile.forecasts_tactics or attacker == null or blocker == null \
			or g.combat.blocks.has(blocker.id):
		return NONE
	var hears := false
	for type in BLOCK_EVENTS:
		if g.has_trigger_listener(type):
			hears = true
			break
	if not hears:
		return NONE
	var when := hash([g.get_instance_id(), g.turn_number, g.current_step(),
		g.all_battlefield().size()])
	if pilot._fight_when != when:
		pilot._fight_when = when
		pilot._fight_memo = {}
		pilot._fight_rows = _pump_triggers(g)
	if pilot._fight_rows.is_empty():
		return NONE
	var key := Vector3i(attacker.id, blocker.id, 1 if g.combat.attackers.has(attacker.id) else 0)
	var known: Variant = pilot._fight_memo.get(key)
	if known == null:
		known = _fought(g, pilot._fight_rows, attacker, blocker)
		pilot._fight_memo[key] = known
	return known


## Every trigger on the battlefield that changes a creature's size as it
## blocks or is blocked: `[source, trigger, once per blocker?]`.
static func _pump_triggers(g: MtgGame) -> Array:
	var out: Array = []
	for source in g.all_battlefield():
		if source.phased_out:
			continue
		for trig in source.cur_triggered_abilities:
			var kind := _shape(trig, source)
			if kind > 0:
				out.append([source, trig, kind == 2])
	return out


## 0 for a trigger this reading leaves alone, 1 for a change made once, 2
## for one made for each blocker.
static func _shape(trig: TriggeredAbility, source: CardInstance) -> int:
	var hears := false
	for type in BLOCK_EVENTS:
		if trig.listens(type):
			hears = true
	if not hears or trig.target_spec != null or not trig.modes.is_empty() \
			or trig.is_mana_trigger or _not_ours.search(trig.text) != null:
		return 0
	# The trigger's own words where they say it, else the card's line.
	var lines := PackedStringArray([trig.text])
	if _changes_size.search(trig.text) == null:
		lines = source.data.oracle_text.split("\n")
	for line in lines:
		var lower := line.to_lower()
		if lines.size() > 1 and not lower.contains("block"):
			continue
		if _changes_size.search(line) == null or _not_ours.search(line) != null:
			continue
		return 2 if lower.contains("blocked by a creature") \
			or lower.contains("for each creature blocking it") else 1
	return 0


static func _fought(g: MtgGame, rows: Array, attacker: CardInstance,
		blocker: CardInstance) -> Array:
	var owned := g.undo_log == null
	var mark := g.make_mark()
	g.undo_log.record_object(g.combat)
	var declared := g.combat.attackers.has(attacker.id)
	g.combat.attackers[attacker.id] = true
	g.combat.blocks[blocker.id] = attacker.id
	g.combat.blocked_attackers[attacker.id] = true
	g.recalculate()
	var was_a := _read(attacker)
	var was_b := _read(blocker)
	var events: Array[GameEvent] = [
		GameEvent.new(Mtg.EventType.BLOCKED, {"attacker": attacker, "blocker": blocker}),
		GameEvent.new(Mtg.EventType.BECOMES_BLOCKER,
			{"instance": blocker, "controller": blocker.controller_id}),
		GameEvent.new(Mtg.EventType.BECOMES_BLOCKED,
			{"instance": attacker, "controller": attacker.controller_id}),
		GameEvent.new(Mtg.EventType.BLOCKERS_DECLARED, {})]
	var each := false
	for row in rows:
		var source: CardInstance = row[0]
		var trig: TriggeredAbility = row[1]
		if not g.is_present(source):
			continue
		# A declared attacker's growth per blocker is the pilot's own reading
		# ([method AiPlayer._blocked_growth]).
		if declared and EffectIntent.growth_per_blocker(trig.text) > 0:
			continue
		for event in events:
			if trig.matches(g, source, event):
				trig.on_resolve.call(g, source, event)
				each = each or bool(row[2])
	g.recalculate()
	var on_a := _read(attacker) - was_a
	var on_b := _read(blocker) - was_b
	g.unmake_to(mark)
	if owned:
		g.end_search()
	return NONE if on_a == Vector3i.ZERO and on_b == Vector3i.ZERO else [on_a, each, on_b]


## [method pair] as [method AiPlayer._dies_to] asks it, knowing only the two
## bodies: `[on the victim, on the hitter, first-strike bits]` — 1 the
## hitter, 2 the victim. The attacker is the declared one, else the active
## player's.
static func of_fight(g: MtgGame, pilot, victim: CardInstance, hitter: CardInstance) -> Array:
	var attacker := attacker_of(g, victim, hitter)
	if attacker == null:
		return NONE
	var fight := pair(g, pilot, attacker, hitter if attacker == victim else victim)
	if fight.is_empty():
		return NONE
	var on_a: Vector3i = fight[0]
	var on_b: Vector3i = fight[2]
	var on_victim := on_a if attacker == victim else on_b
	var on_hitter := on_b if attacker == victim else on_a
	return [Vector2i(on_victim.x, on_victim.y), Vector2i(on_hitter.x, on_hitter.y),
		(1 if on_hitter.z > 0 else 0) | (2 if on_victim.z > 0 else 0)]


static func attacker_of(g: MtgGame, a: CardInstance, b: CardInstance) -> CardInstance:
	if a == null or b == null or a.controller_id == b.controller_id:
		return null
	if g.combat.attackers.has(a.id):
		return a
	if g.combat.attackers.has(b.id):
		return b
	return a if a.controller_id == g.active_player else b


## The change to [param blocker]'s own size as it blocks [param attacker]:
## what the gang's arithmetic adds to each body's blow.
static func on_blocker(g: MtgGame, pilot, attacker: CardInstance, blocker: CardInstance) -> Vector2i:
	var fight := pair(g, pilot, attacker, blocker)
	return Vector2i.ZERO if fight.is_empty() else Vector2i(fight[2].x, fight[2].y)


## ...and to [param attacker] once all of [param band] block it.
static func on_attacker(g: MtgGame, pilot, attacker: CardInstance, band: Array) -> Vector2i:
	var out := Vector2i.ZERO
	var once := Vector2i.ZERO
	for body in band:
		var fight := pair(g, pilot, attacker, body)
		if fight.is_empty():
			continue
		var on_a := Vector2i(fight[0].x, fight[0].y)
		if bool(fight[1]):
			out += on_a
		elif once == Vector2i.ZERO:
			once = on_a
	return out + once


# ------------------------------------------------------- the search model --

## The fights of [param search]'s pairs that change a size, both ways round
## ([member CombatSearch.grow_ours]: our attack; `grow_theirs`: theirs), and
## the size our bodies have back at home when the attack's own is hung on
## the board ([member AiPlayer._attack_sizes]).
static func dress(g: MtgGame, pilot, search: CombatSearch, mine: Array[CardInstance],
		theirs: Array[CardInstance]) -> void:
	for i in mine.size():
		var shift: Vector3i = pilot._attack_sizes.get(mine[i].id, Vector3i.ZERO)
		if shift != Vector3i.ZERO:
			search.a_home[i] = -shift
	if not pilot.profile.forecasts_tactics:
		return
	for i in mine.size():
		for j in theirs.size():
			var cell := i * theirs.size() + j
			if search.block_ours[cell] != 0:
				var fight := pair(g, pilot, mine[i], theirs[j])
				if not fight.is_empty():
					search.grow_ours[cell] = fight
				elif pilot._fight_rows.is_empty():
					return
			if search.block_theirs[cell] != 0:
				var fight := pair(g, pilot, theirs[j], mine[i])
				if not fight.is_empty():
					search.grow_theirs[cell] = fight
