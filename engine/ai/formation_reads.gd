extends RefCounted
## DEFENSIVE FORMATION, READ BY THE COMBAT MODELS (campaign 2026-12-18, oai;
## Feature Ledger duel-104; [member AiProfile.reads_formations]). "Rather
## than the attacking player, you assign the combat damage of each creature
## attacking you. You can divide that creature's combat damage as you choose
## among any of the creatures blocking it." The engine already hands every
## such division to the defending seat ([method
## MtgGame._collect_damage_requests], `free_order`), and the computer as
## that seat already divides to lose the least ([method
## AiPlayer.assign_combat_damage]). What no model read was WHO divides: every
## gang reading had the attacker spend its power down the blockers
## lethal-first, so a double block cost the defender a body it would never
## lose, and a trampler spilled over blockers its controller no longer
## assigns past.
##
## Now, with the Formation on the defending side and the switch for that side
## on ([member AiProfile.reads_formations] for ours, [member
## AiProfile.reads_their_formations] for theirs):
##  * the crack-back search and the combat study resolve a gang by the
##    defender's division ([method CombatSearch.set_divides], [method
##    CombatSearch._divided_dead]) — on
##    our blocks and on our attack's forecast of their blocks alike;
##  * the block ladder ([method AiPlayer._best_block_for]) takes a gang that
##    kills the attacker and loses nobody before any single block that only
##    soaks ([method safe_gang]), prices a gang by the body the division
##    actually gives up ([method gang_price]) — its reinforcement too — and
##    blocks a trampler as any other attacker, since nothing tramples over;
##  * the forecasts of damage through blocks count no trample spill over a
##    blocker of the Formation's side.
## Off, or with no Formation on the defending side, every reading is the
## one it was. Public board only: the Formation is a permanent in play.


const GAZE_READS := preload("res://engine/ai/gaze_reads.gd")   # campaign 2026-12-19, hgaze (counts_the_gaze)


## Does [param defender] divide the damage of the creatures attacking it, as
## [param pilot] reads it — a Formation of that seat live, and the switch
## for that side on ([member AiProfile.reads_formations] for our own seat,
## [member AiProfile.reads_their_formations] for theirs)?
static func divides(g: MtgGame, pilot, defender: int) -> bool:
	if defender < 0 or defender >= g.players.size():
		return false
	var reads: bool = pilot.profile.reads_formations if defender == pilot.pid \
		else pilot.profile.reads_their_formations
	return reads and g.players[defender].assigns_attackers_damage


## Do WE divide the damage of their attackers?
static func ours(g: MtgGame, pilot) -> bool:
	return divides(g, pilot, pilot.pid)


## The bodies of [param band] (ours, blocking [param attacker]) that our
## division of its damage gives up, the way [method
## AiPlayer.assign_combat_damage] divides it: none when a body it cannot
## finish takes it all (indestructible, a shield up or in reach, the damage
## prevented, already dying), none when every body's room below lethal holds
## it, else the one we mind least. [param grown] is the size the attacker
## swings at (its rampage and growth for this many blockers, its pumps).
##
## WHAT NO DIVISION SAVES (bug campaign 2026-12-18, hai-1) is lost besides:
## a body its FLANKING shrinks to nothing before any damage (CR 704.5f;
## [method AiPlayer._flank_pair], read where the pilot reads flanking) —
## and the rest are measured at their shrunk size, as the division meets
## them; and a body its GAZE destroys at end of combat whatever the damage
## (a Thicket Basilisk, a Cockatrice: [method AiPlayer._gaze_kills]; not
## an indestructible body, nor one a shield in reach regenerates). Our
## Formation's gang read "kill it, lose nobody" into a Basilisk and lost
## both blockers.
static func gang_dead(g: MtgGame, pilot, attacker: CardInstance, band: Array[CardInstance],
		grown := Vector2i.ZERO) -> Array[CardInstance]:
	var out: Array[CardInstance] = []
	var standing: Array[CardInstance] = []
	var shrink := {}
	for body in band:
		var n: int = pilot._flank_pair(g, attacker, body).y
		if n > 0:
			var left: int = body.cur_toughness - n
			if left <= 0 or (left <= body.damage and not body.cur_indestructible):
				out.append(body)   # gone before any damage, striking nothing
				continue
			shrink[body.id] = n
		standing.append(body)
	var gazed: Array[CardInstance] = []
	for body in standing:
		# (With [member AiProfile.counts_the_gaze] on, the gaze's kin too: a
		# Venom on the attacker, a Venomous Breath's mark — gaze_reads.gd.)
		if GAZE_READS.gazes(g, pilot, attacker, body) and not body.cur_indestructible \
				and not pilot._shieldable(g, body):
			gazed.append(body)
	var victim := _division_victim(g, pilot, attacker, standing, shrink, grown)
	out.append_array(gazed)
	if victim != null and not gazed.has(victim):
		out.append(victim)
	return out


## The one body of [param standing] our division gives up (null for none):
## its damage on a body it cannot finish, else spread below lethal, else on
## the body we mind least. [param shrink] is flanking's toll per id.
static func _division_victim(g: MtgGame, pilot, attacker: CardInstance,
		standing: Array[CardInstance], shrink: Dictionary, grown: Vector2i) -> CardInstance:
	var power := maxi(attacker.cur_power + grown.x, 0)
	if power <= 0 or standing.is_empty():
		return null
	var room := 0
	for body in standing:
		var left: int = body.cur_toughness - int(shrink.get(body.id, 0)) - body.damage
		if left <= 0 or body.cur_indestructible or body.regeneration_shields > 0 \
				or pilot._shieldable(g, body) \
				or pilot._damage_after_prevention(attacker, body, grown) <= 0:
			return null
		room += left - 1
	if room >= power:
		return null
	var cheapest: CardInstance = null
	for body in standing:
		if cheapest == null or float(pilot._own_value(g, body)) < float(pilot._own_value(g, cheapest)):
			cheapest = body
	return cheapest


## What [param band] loses under our division: the worth of [method
## gang_dead]'s bodies, if any.
static func gang_price(g: MtgGame, pilot, attacker: CardInstance, band: Array[CardInstance],
		grown := Vector2i.ZERO) -> float:
	var price := 0.0
	for body in gang_dead(g, pilot, attacker, band, grown):
		price += Evaluator.permanent_value(body, pilot.profile)
	return price


## THE FORMATION'S GANG (the ladder's rung 1.1): two of [param legal] that
## kill [param attacker] together ([method AiPlayer._band_kills], each blow
## less flanking's toll) and that our division leaves both alive — nor a
## gaze takes ([method gang_dead]) — the cheapest such pair by worth, ids;
## [] for none, against a body that cannot die, or with the switch off.
static func safe_gang(g: MtgGame, pilot, attacker: CardInstance,
		legal: Array[CardInstance]) -> Array[int]:
	var out: Array[int] = []
	if not ours(g, pilot) or legal.size() < 2 or attacker.cur_indestructible \
			or pilot._shieldable(g, attacker):
		return out
	var grows: Vector2i = pilot._pump_reach(g, attacker)
	# Flanking's toll on each body's blow, as the ladder's gang rung reads it
	# (hai-1): a blocker shrunk to nothing strikes nothing.
	var tolls := {}
	for body in legal:
		var n: int = pilot._flank_pair(g, attacker, body).y
		if n > 0:
			tolls[body.id] = Vector2i(-n, -n)
	var best_worth := INF
	for i in legal.size():
		for j in range(i + 1, legal.size()):
			var band: Array[CardInstance] = [legal[i], legal[j]]
			if not pilot._band_kills(g, attacker, band, tolls):
				continue
			var grown: Vector2i = pilot._rampage_vector(attacker, 2, g) + grows
			if not gang_dead(g, pilot, attacker, band, grown).is_empty():
				continue
			var worth := Evaluator.permanent_value(legal[i], pilot.profile) \
				+ Evaluator.permanent_value(legal[j], pilot.profile)
			if worth < best_worth:
				best_worth = worth
				out = [legal[i].id, legal[j].id]
	return out
