extends RefCounted
## A BAND FOR THE BODY A BLOCK COULD KILL (issue #68, 2027-01-01; CR
## 702.22c, 702.22j; [member AiProfile.bands_to_shield]). "AI attacked with
## Savannah Lions, Timber Wolves and Colossus of Sardia separately": a
## Verdant Force and two tokens traded with the Colossus, which the Wolves
## could have walked beside. We divide the damage dealt to our band, so a
## band loses one body at most, and it is the one we pick ([method
## AiPlayer.assign_combat_damage]).
##
## The old rule wanted two creatures with banding before it drew a band. One
## is enough, with at most one body that has none. So, of the declared
## attackers, the dearest body the defender's blocks could kill takes the
## cheapest body it may band with:
##  * never one that brings it a blocker it would not meet alone — a band is
##    blocked as one (CR 702.22h), and a Serra Angel keeps out of the reach
##    of a Wall of Wood;
##  * never where a gaze waits among those blockers: no division helps, and
##    the Basilisk would take both;
##  * only where the body saved is worth more than the one given up and the
##    damage a single blocker then stops besides;
##  * never where the attack wins unbanded and would not banded.
## Further creatures with banding that a block could kill join the first
## band, which still loses one body at most. Nothing found: the old rule.
##
## Public board only: their untapped creatures, and what they can block.

const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")


## The bands [param pilot] attacks [param defender] with, as
## [method MtgGame.declare_attackers] takes them; [] for none of these.
static func bands(g: MtgGame, pilot, attackers: Array, defender: int) -> Array:
	var bodies: Array[CardInstance] = []
	var can_band := false
	for id in attackers:
		var body := g.find_instance(int(id))
		if body == null or bodies.has(body):
			continue
		bodies.append(body)
		can_band = can_band or body.has_keyword(Mtg.Keyword.BANDING) or not body.cur_bands_with.is_empty()
	if not can_band or bodies.size() < 2:
		return []
	var meets := {}     # attacker id -> the untapped bodies that can block it
	var worth := {}
	var in_danger: Array[CardInstance] = []
	for body in bodies:
		meets[body.id] = _blockers_of(g, pilot, body, defender)
		worth[body.id] = Evaluator.permanent_value(body, pilot.profile)
		if _blocks_could_kill(g, pilot, body, meets[body.id]):
			in_danger.append(body)
	var dearer := func(a: CardInstance, b: CardInstance) -> bool:
		if not is_equal_approx(worth[a.id], worth[b.id]):
			return worth[a.id] > worth[b.id]
		return a.id < b.id
	in_danger.sort_custom(dearer)
	bodies.sort_custom(dearer)
	bodies.reverse()     # the cheapest shield first
	var out: Array = []
	var taken := {}
	for saved in in_danger:
		if taken.has(saved.id):
			continue
		for shield in bodies:
			if shield == saved or taken.has(shield.id) \
					or worth[saved.id] <= worth[shield.id] + float(maxi(shield.cur_power, 0)) \
					or not _may_join(g, pilot, [saved], shield, meets):
				continue
			out.append([saved.id, shield.id])
			taken[saved.id] = true
			taken[shield.id] = true
			break
	if out.is_empty():
		return []
	for body in in_danger:
		if taken.has(body.id) or not body.has_keyword(Mtg.Keyword.BANDING):
			continue
		var first: Array = []
		for id in out[0]:
			first.append(g.find_instance(int(id)))
		if _may_join(g, pilot, first, body, meets):
			out[0].append(body.id)
			taken[body.id] = true
	var wins: int = pilot._life_to_deal(g, defender)
	if _through(g, pilot, bodies, [], meets, defender) >= wins \
			and _through(g, pilot, bodies, out, meets, defender) < wins:
		return []
	return out


## May [param body] walk in the band of [param members]: a legal band, no
## blocker for the first of them (the body it is drawn for) that it would
## not meet alone, and no gaze waiting for it there?
static func _may_join(g: MtgGame, pilot, members: Array, body: CardInstance, meets: Dictionary) -> bool:
	var ids: Array = []
	for member in members:
		ids.append(member.id)
	ids.append(body.id)
	if CombatState.band_illegality(g, ids) != "":
		return false
	var saved: CardInstance = members[0]
	for blocker in meets[body.id]:
		if not meets[saved.id].has(blocker):
			return false
	for blocker in meets[saved.id]:
		if GAZE_READS.gazes(g, pilot, blocker, saved):
			return false
	return true


static func _blockers_of(g: MtgGame, pilot, body: CardInstance, defender: int) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	for blocker in g.players[defender].battlefield:
		if blocker.is_creature() and not blocker.tapped \
				and CombatState.block_illegality(g, blocker, body, defender, true, pilot.pid) == "":
			out.append(blocker)
	return out


## Could one of [param blockers], or all of them together, kill [param body]?
static func _blocks_could_kill(g: MtgGame, pilot, body: CardInstance, blockers: Array[CardInstance]) -> bool:
	for blocker in blockers:
		var alone: Array[CardInstance] = [blocker]
		if pilot._band_kills(g, body, alone):
			return true
	return blockers.size() > 1 and pilot._band_kills(g, body, blockers)


## The damage [param bodies] land through the defender's best single blocks
## with [param grouped] walking as bands, each band stopped by one blocker.
static func _through(g: MtgGame, pilot, bodies: Array[CardInstance], grouped: Array,
		meets: Dictionary, defender: int) -> int:
	var groups: Array = []
	var banded := {}
	for band in grouped:
		var members: Array = []
		for id in band:
			banded[int(id)] = true
			members.append(g.find_instance(int(id)))
		groups.append(members)
	for body in bodies:
		if not banded.has(body.id):
			groups.append([body])
	var total := 0
	var stopped: Array = []
	for members in groups:
		var flat := 0
		var trample := 0
		for body in members:
			var power := maxi(body.cur_power, 0)
			total += power
			if body.has_keyword(Mtg.Keyword.TRAMPLE):
				trample += power
			else:
				flat += power
		var row: Array[int] = []
		for blocker in g.players[defender].battlefield:
			var meets_it := false
			for body in members:
				meets_it = meets_it or meets[body.id].has(blocker)
			# The others' damage fills the blocker before the trampler's.
			row.append(flat + mini(trample, maxi(blocker.cur_toughness - blocker.damage - flat, 0)) \
				if meets_it else 0)
		stopped.append(row)
	return total - int(pilot._max_weight_matching(stopped))


## The damage [param inst], an attacker of ours in a band of two or more,
## takes as we will divide it: every live blocker of the band in turn, the
## way the damage step asks us ([method AiPlayer.assign_combat_damage]). -1
## for a body this reading is not about, and with the switch off.
static func share_of(g: MtgGame, pilot, inst: CardInstance) -> int:
	if not pilot.profile.bands_to_shield or inst.controller_id != pilot.pid \
			or not g.combat.attackers.has(inst.id):
		return -1
	var band: Array = g.combat.band_of(inst.id)
	if band.size() < 2:
		return -1
	var members: Array = []
	for id in band:
		var member := g.find_instance(int(id))
		if member != null and member.zone == Mtg.Zone.BATTLEFIELD:
			members.append(member.id)
	if members.size() < 2:
		return -1
	var already := {}
	for blocker_id in g.combat.ordered_blockers_of_band(band):
		var blocker := g.find_instance(int(blocker_id))
		if blocker == null or blocker.zone != Mtg.Zone.BATTLEFIELD or g.blocker_sits_out(blocker):
			continue
		var power: int = pilot._damage_from(blocker, inst)
		if power <= 0:
			continue
		var split: Dictionary = pilot.assign_combat_damage(g, blocker, members, power, false, already, true)
		for key in split:
			already[int(key)] = int(already.get(int(key), 0)) + int(split[key])
	return int(already.get(inst.id, 0))


## What the blockers of our band will deal to [param bodies], its members, in
## the damage step being divided: [param source]'s share and every one not
## divided yet ([param already] is what has been). 0 for any other division,
## and with the switch off.
static func still_coming(g: MtgGame, pilot, source: CardInstance, bodies: Array[CardInstance],
		already: Dictionary) -> int:
	if not pilot.profile.bands_to_shield or source == null or bodies.is_empty() \
			or bodies[0].controller_id != pilot.pid or not g.combat.attackers.has(bodies[0].id):
		return 0
	var first := source.has_keyword(Mtg.Keyword.FIRST_STRIKE)
	var total := 0
	for blocker_id in g.combat.blockers_of_band(g.combat.band_of(bodies[0].id)):
		var blocker := g.find_instance(int(blocker_id))
		if blocker != null and blocker.zone == Mtg.Zone.BATTLEFIELD and not g.blocker_sits_out(blocker) \
				and blocker.has_keyword(Mtg.Keyword.FIRST_STRIKE) == first:
			total += maxi(blocker.cur_power, 0)
	for body in bodies:
		total -= int(already.get(body.id, 0))
	return total
