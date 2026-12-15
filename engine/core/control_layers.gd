extends RefCounted
## Timestamp-ordered control effects, separate from ownership. Durations
## expire even while a newer effect overrides them (CR 611.2, 613.1b).
## All storage belongs to the game so held choices/search can rewind it.

## [param while_fn] (Pack 9 E8): `func(game, victim) -> bool` — the effect
## lasts "for as long as" it holds of the VICTIM (CR 611.2b; Rootwater
## Matriarch's "for as long as that creature is enchanted"), checked in
## [method _live] before anything about a source. [param origin]: the card
## that created it, kept for display only — it ends nothing.
static func add(g: MtgGame, victim: CardInstance, pid: int, kind := "permanent",
		source: CardInstance = null, tapped := false, power_cap := false,
		control_bound := true, while_fn := Callable(), origin: CardInstance = null) -> void:
	# CR 702.26e: a control change made while the permanent is phased out
	# never includes it — not even once it has phased back in.
	if not g.is_present(victim): return
	if victim.controller_id != pid and victim.cur_cant_change_control: return
	g._rec(g, &"_control_layers")
	var row: Dictionary = g._control_layers.get(victim.id, {})
	if row.is_empty() or int(row.stamp) != victim.layer_timestamp:
		row = {"stamp": victim.layer_timestamp, "base": victim.controller_id, "effects": []}
	var effect := {"pid": pid, "kind": kind, "turn": g.turn_number}
	if while_fn.is_valid():
		effect["while"] = while_fn
	if origin != null:
		effect["origin"] = origin.id
	if source != null:
		effect.merge({"source": source.id, "stamp": source.layer_timestamp,
			"control": source.control_sequence, "untap": source.untap_sequence,
			"tapped": tapped, "power": power_cap, "control_bound": control_bound})
	row.effects.append(effect)
	g._control_layers[victim.id] = row

static func _live(g: MtgGame, victim: CardInstance, e: Dictionary) -> bool:
	if e.has("while"):
		# "For as long as <the victim> …" TRACKS THE VICTIM: it ends when
		# the condition fails, and when the victim phases out (702.26f) —
		# and a broken duration never revives ([method refresh] drops it).
		if victim.phased_out: return false
		var holds: Callable = e["while"]
		if not holds.is_valid() or not bool(holds.call(g, victim)): return false
	if not e.has("source"): return true
	var s := g.find_instance(int(e.source))
	if s == null or s.zone != Mtg.Zone.BATTLEFIELD or s.layer_timestamp != int(e.stamp): return false
	# An Aura's control is its STATIC ability, not a duration: while the
	# Aura is phased out (riding its phased-out host, 702.26g, or on its
	# own) it applies to nothing ([method _applies]) but it is not over.
	# Phasing changes neither zone nor control and keeps every timestamp
	# (CR 702.26d, 613.7d), so it comes back where it was in the CR 613.7
	# order — not re-registered as the newest control effect.
	# And only while it still says so: a later copy or text change (a licid
	# Aura that becomes Savannah Lions, Pack 9) takes the steal away with it.
	if e.kind == "aura": return s.attached_to == victim.id and s.data.aura_steals
	if s.phased_out: return false   # a duration tracking it ends (702.26f)
	if bool(e.control_bound) and s.control_sequence != int(e.control): return false
	if bool(e.tapped) and (not s.tapped or s.untap_sequence != int(e.untap)): return false
	# "...and that creature's power remains <= this one's" (Old Man of the
	# Sea) TRACKS THE VICTIM: it ends when the victim phases out (702.26f) —
	# and a broken duration never revives (refresh drops it).
	if bool(e.power) and victim.phased_out: return false
	return not bool(e.power) or victim.cur_power <= s.cur_power

## Whether a LIVE effect decides control right now: a phased-out Aura's
## does not (CR 702.26b), though it keeps its place (see [method _live]).
static func _applies(g: MtgGame, e: Dictionary) -> bool:
	if e.get("kind") != "aura": return true
	var s := g.find_instance(int(e.source))
	return s != null and not s.phased_out

static func refresh(g: MtgGame, cleanup := false) -> bool:
	if g._refreshing_control: return false
	g._refreshing_control = true
	var changed := false
	# A control change can end another duration. A broken duration never
	# revives, so this reaches a fixed point even for mutually held sources.
	var repeat := true
	while repeat:
		repeat = false
		# Auras are continuous effects, including those attached without
		# casting and those moved by Crown of the Ages. Register each new
		# attachment once, after all previously registered control effects.
		for aura in g.all_battlefield():
			if not aura.data.aura_steals or aura.attached_to == -1: continue
			var host := g.find_instance(aura.attached_to)
			if host == null or host.zone != Mtg.Zone.BATTLEFIELD: continue
			var present := false
			for e in g._control_layers.get(host.id, {}).get("effects", []):
				if e.get("kind") == "aura" and e.get("source") == aura.id and e.get("stamp") == aura.layer_timestamp:
					present = true
			if not present: add(g, host, aura.controller_id, "aura", aura)
		for id in g._control_layers.keys():
			var row: Dictionary = g._control_layers[id]
			var victim := g.find_instance(int(id))
			if victim == null or victim.zone != Mtg.Zone.BATTLEFIELD or victim.layer_timestamp != int(row.stamp):
				g._rec(g, &"_control_layers")
				g._control_layers.erase(id)
				continue
			var effects: Array = []
			for e in row.effects:
				if not _live(g, victim, e) or (cleanup and e.kind == "eot"): continue
				effects.append(e)
			if effects.size() != row.effects.size():
				g._rec(g, &"_control_layers")
				row.effects = effects
			var pid := int(row.base)
			var leash := -1
			var tapped := false
			var capped := false
			var held := false   # some control effect applies (else it goes back)
			for e in effects:
				if not _applies(g, e): continue
				held = true
				pid = int(e.pid)
				if e.kind == "aura": pid = g.find_instance(int(e.source)).controller_id
				if e.kind == "leash":
					leash = int(e.source)
					tapped = bool(e.tapped)
					capped = bool(e.power)
			for field in [&"controlled_via", &"leash_needs_tapped", &"leash_power_capped"]: g._rec(victim, field)
			victim.controlled_via = leash
			victim.leash_needs_tapped = tapped
			victim.leash_power_capped = capped
			if not victim.phased_out and victim.controller_id != pid and not victim.cur_cant_change_control:
				g._set_controller(victim, pid, not held)
				changed = true
				repeat = true
			if effects.is_empty() and victim.controller_id == pid:
				g._rec(g, &"_control_layers")
				g._control_layers.erase(id)
	g._refreshing_control = false
	return changed
