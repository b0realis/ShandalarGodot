class_name CombatState
extends RefCounted
## The combat phase's working state: who attacks (and in which BANDS), who
## blocks whom, and the legality rules for both. Damage resolution lives in
## MtgGame's damage-step machinery so all life/damage mutation stays in one
## file; this class owns DECLARATIONS and grouping.
##
## Combat rules implemented (CR anchors):
## - Attack legality (508.1): untapped creature, controlled since the turn
##   began (or haste), no DEFENDER; Sea Serpent-style "can't attack unless
##   defender controls X" clauses.
## - Attacking taps unless VIGILANCE (508.1f).
## - Block legality (509.1): untapped defender's creature; FLYING blocked
##   only by FLYING/REACH; protection's B of DEBT; landwalk (LIVE types —
##   Goblin King grants mountainwalk — minus any nullifier, Gosta Dirk);
##   blocker-subtype bans (Juggernaut); FEAR (702.36); SHADOW both ways
##   (702.28b, with the "as though it had shadow" blocker); power thresholds in
##   both directions (Ironclaw Orcs, Amrou Kithkin); and the open-ended
##   "can't be blocked except by …" predicates (Invisibility, Elven Riders),
##   which is also where until-EOT block restrictions (Tower of Coireall)
##   arrive from the continuous pipeline.
## - MULTI-BLOCK: any number of blockers per attacker, and — since
##   2026-09-02 — any number of ATTACKERS per blocker where an effect
##   allows it (CR 509.1b, [member extra_blocks],
##   [member CardInstance.cur_extra_blocks]: Two-Headed Giant of Foriys,
##   Blaze of Glory). The ATTACKING PLAYER
##   announces the damage assignment order as blockers are declared
##   (CR 509.2, [member damage_order], filled from
##   DecisionAgent.order_blockers) and divides the damage at the damage step
##   (CR 510.1c, MtgGame.assign_combat_damage). The 1997 ruleset had no
##   order at all — RulesOptions.free_damage_assignment.
## - BANDING (702.22, simplified but honest): creatures with banding may be
##   declared in bands (all members banding, or all-but-one). A blocker
##   that blocks ANY band member fights the WHOLE band: every striking
##   member's damage pools against the band's blockers, and the ATTACKING
##   player divides each blocker's damage among the band's members as they
##   like (702.22j; the 1997 `%s: Assign damage to attackers` pass) — the
##   engine's own answer for them is the sacrificial-lamb line real players
##   take, the whole packet on the member they mind losing least. DEFENSIVE
##   banding (the defending player dividing an attacker's damage among its
##   blockers, CR 702.22f-h) is the same `free_order` flag on a damage
##   request, credited to the other seat.
## - TRAMPLE (702.19): excess over the blockers' lethal carries to the
##   defending player.

## instance_id of each attacker → true (declared this combat).
var attackers: Dictionary = {}
## Who attacked or blocked THIS combat, retained after removal from combat.
## Values are battlefield timestamps, so a blinked object is not a participant.
var participant_stamps: Dictionary = {}

## Declared attack bands: Array of Arrays of attacker ids. Attackers not
## in any band fight as implicit solo bands.
var bands: Array = []

## instance_id of blocker → instance_id of the attacker it was declared
## against. Band expansion happens at damage time via [method band_of].
##
## ONE ENTRY PER BLOCKER, ALWAYS — a creature that blocks several
## attackers (see [member extra_blocks]) still has exactly one entry here,
## naming the FIRST attacker it was declared against. That is deliberate:
## `blocks.has(id)` is "is this creature blocking?", which two dozen cards
## ask and which must keep its meaning, and CR 509.1b describes a
## multi-block in the same shape — a creature blocks ONE attacker, and an
## effect may let it block ADDITIONAL ones. Ask [method is_blocking] rather
## than comparing this value when the question is "is X blocking Y".
var blocks: Dictionary = {}

## ONE-TO-MANY BLOCKS (CR 509.1b): blocker instance_id → the ADDITIONAL
## attacker ids it was declared against, beyond the one in [member blocks].
## Empty for every ordinary block, which is what keeps that map's shape.
##
## A creature may block only one attacker unless an effect says otherwise
## — [member CardInstance.cur_extra_blocks] is that permission, printed on
## Two-Headed Giant of Foriys (*"can block an additional creature each
## combat"*) and granted for the turn by Blaze of Glory (*"can block any
## number of creatures"*).
var extra_blocks: Dictionary = {}

## Attackers that BECAME BLOCKED this combat, whether or not a blocker is
## still there. CR 509.1h: once an attacker is blocked it stays blocked
## until it leaves combat or the phase ends — killing, bouncing or
## regenerating the blocker does not let it through (only trample does).
var blocked_attackers: Dictionary = {}

## THE DAMAGE ASSIGNMENT ORDER (CR 509.2): the attacking player announces,
## as blockers are declared, the order in which each attacker's blockers
## will be assigned damage. Keyed by the band's FIRST attacker id (a solo
## attacker is its own one-member band), value an Array of blocker ids.
## Absent = block-declaration order. Filled by MtgGame.declare_blockers
## from the attacking seat's DecisionAgent.order_blockers, and IGNORED
## outright under RulesOptions.free_damage_assignment — the 1997 ruleset
## had no such order (docs/duel-todo.md §1.4).
var damage_order: Dictionary = {}


## Forget every declaration. MtgGame calls this at the END of the combat
## phase (CR 506.4 — attacking status lasts the whole phase, so Desert's
## end-of-combat ping still sees its attacker) and again as the next
## declare-attackers step opens. All four collections must go together:
## leaving [member blocked_attackers] behind would make the next combat's
## attackers arrive pre-blocked and silently deal no damage.
func clear() -> void:
	attackers.clear()
	participant_stamps.clear()
	bands.clear()
	blocks.clear()
	extra_blocks.clear()
	blocked_attackers.clear()
	damage_order.clear()


## Did any member of [param band] become blocked this combat? The damage
## step asks this rather than "does it have a blocker right now", because a
## blocked attacker whose blockers all died still deals no damage to the
## player (CR 509.1h / 510.1c) — only trample punches through.
func was_blocked(band: Array) -> bool:
	for id in band:
		if blocked_attackers.has(id):
			return true
	return false


## Take [param attacker_id] out of every declared band (CR 506.4 — a
## creature removed from combat stops being an attacker, and [method
## all_bands] reads the band arrays directly, so leaving it there would keep
## it dealing and receiving band damage). Empty bands are dropped.
func remove_from_bands(attacker_id: int) -> void:
	for i in range(bands.size() - 1, -1, -1):
		var band: Array = bands[i]
		if band.has(attacker_id):
			band.erase(attacker_id)
			if band.is_empty():
				bands.remove_at(i)


## Take [param instance_id] out of EVERY combat collection: attacker,
## band member, blocked flag, blocker, and any announced damage order that
## still names it (CR 506.4 — a permanent removed from combat stops being
## an attacking, blocking, blocked or unblocked creature).
##
## MtgGame.remove_from_combat wraps this with the printed-card extra
## (False Orders' unblocking) and a recalculation; MtgGame calls it bare
## from the zone-change helpers, because an object that leaves — or
## arrives on — the battlefield is a NEW object (CR 400.7) that was never
## declared. Instance ids are never reused, but a card that leaves and
## comes straight back (Tawnos's Coffin releasing its prisoner mid-combat)
## keeps its id, and a stale entry would have it strike twice.
##
## DELIBERATELY LEFT STANDING: a BLOCKER's entry in [member blocks] whose
## value names the forgotten ATTACKER. A creature that blocked something
## which then left combat is still a blocking creature (CR 506.4 removes
## only the departing permanent; glossary, "Blocking Creature": until it
## is removed from combat or the phase ends) — `blocks.has(blocker)` is
## what Righteousness' "target blocking creature", Lady Caleria and the
## rest ask, and erasing the entry would make it wrong. It deals no
## combat damage either way (CR 510.1c: no creature it is blocking is
## still in combat; the damage step walks [method all_bands], which only
## knows current attackers). [method attackers_blocked_by] can therefore
## name an id that is no longer an attacker; every consumer looks the
## instance up and tolerates a miss.
##
## A BAND IS DIFFERENT (campaign fix-engine w3-1, CR 702.22h): a blocker
## declared against one member blocks EVERY member, so when that member
## leaves combat (phased out, bounced, removed) the blocker still blocks
## the rest of its band. Its entries are re-pointed to the band's next
## member — [method blockers_of_band] still finds it, the damage step
## still pairs them — and the remaining members keep the blocked status
## (CR 509.1h). The announced damage order, keyed by the band's first
## member, moves with the band.
func forget(instance_id: int) -> void:
	_keep_band_blocked(instance_id)
	attackers.erase(instance_id)
	remove_from_bands(instance_id)
	blocked_attackers.erase(instance_id)
	blocks.erase(instance_id)
	extra_blocks.erase(instance_id)
	damage_order.erase(instance_id)
	for key in damage_order:
		var order: Array = damage_order[key]
		order.erase(instance_id)
	# The departing object may also be an ATTACKER that somebody was
	# blocking as their second or third block — the same reason
	# [method remove_from_bands] exists.
	for key in extra_blocks:
		var also: Array = extra_blocks[key]
		also.erase(instance_id)


# --- Campaign fix-engine: a band stays blocked (w3-1) ---
## [method forget]'s band half, run BEFORE the departing attacker is taken
## out of its band: hand its blocks to the band's next member. A no-op for
## anything that is not a band member with someone left in the band.
func _keep_band_blocked(instance_id: int) -> void:
	if not attackers.has(instance_id):
		return
	var band := band_of(instance_id)
	var heir := -1
	for id in band:
		if int(id) != instance_id:
			heir = int(id)
			break
	if heir == -1:
		return
	if blocked_attackers.has(instance_id):
		for id in band:
			if int(id) != instance_id:
				blocked_attackers[int(id)] = true
	for blocker_id in blocks:
		var also: Array = extra_blocks.get(blocker_id, [])
		if int(blocks[blocker_id]) == instance_id:
			blocks[blocker_id] = heir
			also.erase(heir)          # one entry per blocked attacker
		elif also.has(instance_id) and not also.has(heir) \
				and int(blocks[blocker_id]) != heir:
			also[also.find(instance_id)] = heir
	if int(band[0]) == instance_id and damage_order.has(instance_id) \
			and not damage_order.has(heir):
		damage_order[heir] = damage_order[instance_id]
# --- end campaign fix-engine block ---


## The band containing [param attacker_id] — [id] alone when unbanded.
func band_of(attacker_id: int) -> Array:
	for band in bands:
		if band.has(attacker_id):
			return band
	return [attacker_id]


## Every declared band plus implicit solo bands, covering all attackers.
func all_bands() -> Array:
	var covered := {}
	var out := []
	for band in bands:
		out.append(band)
		for id in band:
			covered[id] = true
	for id in attackers:
		if not covered.has(id):
			out.append([id])
	return out


## Every attacker [param blocker_id] was declared against — its one entry
## in [member blocks] plus anything in [member extra_blocks]. Empty when it
## is not blocking at all.
func attackers_blocked_by(blocker_id: int) -> Array[int]:
	var out: Array[int] = []
	if not blocks.has(blocker_id):
		return out
	out.append(int(blocks[blocker_id]))
	for id in extra_blocks.get(blocker_id, []):
		if not out.has(int(id)):
			out.append(int(id))
	return out


## Is [param blocker_id] blocking [param attacker_id]? THE QUESTION TO ASK
## — comparing `blocks[blocker]` to an attacker id answers it wrongly for a
## creature blocking more than one (Two-Headed Giant of Foriys, a creature
## under Blaze of Glory).
func is_blocking(blocker_id: int, attacker_id: int) -> bool:
	if int(blocks.get(blocker_id, -1)) == attacker_id:
		return true
	return (extra_blocks.get(blocker_id, []) as Array).has(attacker_id)


## Every attacker [param blocker_id] is FIGHTING: each attacker it blocks,
## plus the rest of that attacker's band — blocking one band member is
## blocking the whole band (CR 702.22j), and this engine's banding pools
## damage that way. The question Lesser Werewolf, Spitting Slug and Sewers
## of Estark ask; one-to-many blocks are why it can no longer be written as
## `band_of(blocks[id])` at the call site.
func opposing_attackers(blocker_id: int) -> Array[int]:
	var out: Array[int] = []
	for attacker_id in attackers_blocked_by(blocker_id):
		for id in band_of(attacker_id):
			if not out.has(int(id)):
				out.append(int(id))
	return out


## Blocker ids assigned against ANY member of [param band], in declaration
## order (Dictionary preserves insertion order in Godot).
func blockers_of_band(band: Array) -> Array[int]:
	var out: Array[int] = []
	for blocker_id in blocks:
		for attacker_id in band:
			if is_blocking(int(blocker_id), int(attacker_id)):
				out.append(int(blocker_id))
				break
	return out


## The blockers of [param band] in their announced DAMAGE ASSIGNMENT ORDER
## (CR 509.2), falling back to declaration order. Anything the announced
## order does not mention keeps its declaration place at the end, so a
## stale or partial order can never lose a blocker.
func ordered_blockers_of_band(band: Array) -> Array[int]:
	var declared := blockers_of_band(band)
	if band.is_empty() or not damage_order.has(band[0]):
		return declared
	var out: Array[int] = []
	for id in damage_order[band[0]]:
		if declared.has(id) and not out.has(id):
			out.append(int(id))
	for id in declared:
		if not out.has(id):
			out.append(id)
	return out


## Blocker ids assigned directly to one attacker (UI/test convenience).
func blockers_of(attacker_id: int) -> Array[int]:
	var out: Array[int] = []
	for blocker_id in blocks:
		if is_blocking(int(blocker_id), attacker_id):
			out.append(int(blocker_id))
	return out


## "can't attack unless the defending player controls an Island" — the
## refusal of a land clause, printed (Sea Serpent) or granted (Veiled
## Serpent), naming the land [param land_type] (lowercase subtype) with its
## article (it read "a Island" until the rules campaign of 2026-12-09).
static func needs_land_refusal(land_type: String) -> String:
	var land := land_type.capitalize()
	var article := "an" if land != "" and "AEIOU".contains(land[0]) else "a"
	return "can't attack unless the defending player controls %s %s" % [article, land]


## Can [param inst] be declared as an attacker against [param defender_pid]?
## "" when legal, else a human-readable refusal.
static func attack_illegality(game: MtgGame, inst: CardInstance, defender_pid: int, check_group := true) -> String:
	if not inst.is_creature():
		return "not a creature"
	# CR 508.1a: an attacking creature is one the active player controls ON
	# THE BATTLEFIELD. [method MtgGame.declare_attackers] checks the zone
	# itself, so this is not what makes an illegal declaration illegal — it
	# makes the PREDICATE honest for the callers that ask "could this
	# attack?" BEFORE any declaration, which is the same hole
	# [method block_illegality] closed on the blocking side (2026-09-04):
	# a creature card in the active player's HAND answered "yes", and the
	# duel screen would put it in the Combat window's attack lane, where it
	# could only ever produce a declaration the engine refused as a whole —
	# taking the player's real attackers down with it.
	if inst.zone != Mtg.Zone.BATTLEFIELD or inst.phased_out:   # CR 702.26b
		return "%s is not on the battlefield" % inst.data.card_name
	# The turn-wide ban (Festival) is a creature's answer too (2026-09-16):
	# [method MtgGame.declare_attackers] refused the declaration as a
	# whole, and the seats that only ever ask this predicate — the
	# SGManalink client's "attackable" lane — offered attackers a Festival
	# turn could not have.
	if game.no_attacks_this_turn:
		return "creatures can't attack this turn"
	if inst.tapped:
		return "tapped creatures can't attack"
	# HASTE, or "can attack as though it had haste" (Instill Energy) — the
	# latter lifts only this gate, never the {T}-cost one (CR 302.6).
	if inst.summoning_sick and not inst.has_keyword(Mtg.Keyword.HASTE) \
			and not inst.cur_attacks_as_if_hasty:
		return "summoning sickness"
	if inst.has_keyword(Mtg.Keyword.DEFENDER) and not inst.cur_can_attack_with_defender:
		return "has defender"
	if inst.cur_cant_attack:
		# A GRANTED land clause (Veiled Serpent) names its land as the
		# printed one below does (rules campaign 2026-12-09).
		if inst.cur_cant_attack_needs_land != "":
			return needs_land_refusal(inst.cur_cant_attack_needs_land)
		return "can't attack"
	if inst.cant_attack_this_turn:
		return "can't attack this turn (Wall of Dust-style ban)"
	# Sea Serpent's clause is an ABILITY: a face-down Serpent (CR 708.2) or
	# one that lost its abilities has no such restriction (bug pass
	# 2026-10-03 — it was read off the printed data regardless).
	var needs := inst.data.attack_needs_defender_land
	if needs != "" and not inst.cur_abilities_silenced \
			and not _controls_land_of_type(game, defender_pid, needs):
		return needs_land_refusal(needs)
	if check_group and inst.cur_min_attack_group > 1:
		if inst.cur_attacks_alone or (game.max_attackers > 0 and game.max_attackers < inst.cur_min_attack_group): return "not enough permitted attackers"
		var possible := 0
		for other in game.players[inst.controller_id].battlefield:
			if not other.cur_attacks_alone and attack_illegality(game, other, defender_pid, false) == "": possible += 1
		if possible < inst.cur_min_attack_group: return "not enough other creatures can attack"
	# Pack 10 E6 — a PREDICATE COMPANION (Okk): could some OTHER creature of
	# its controller's attack beside it that the predicate accepts? The
	# declaration itself is judged by CombatDeclaration.attack_error.
	if check_group and not inst.cur_attack_companion.is_empty():
		if inst.cur_attacks_alone or (game.max_attackers > 0 and game.max_attackers < 2): return "not enough permitted attackers"
		var able: Array = []
		for other in game.players[inst.controller_id].battlefield:
			if other != inst and not other.cur_attacks_alone \
					and attack_illegality(game, other, defender_pid, false) == "":
				able.append(other)
		var lacking := companion_missing(inst, able, false)
		if lacking != "": return "needs %s attacking beside it" % lacking
	return ""


## Validate a band declaration (all ids already validated as attackers)
## against the two forms of CR 702.22c: "one or more attacking creatures
## with banding and up to one attacking creature without banding (even if
## it has 'bands with other')", or "one or more attacking [quality]
## creatures with 'bands with other [quality]' and any number of other
## attacking [quality] creatures". "" when legal.
static func band_illegality(game: MtgGame, band: Array) -> String:
	if band.size() < 2:
		return "a band needs at least two creatures"
	var members: Array = []
	var non_banding := 0
	for id in band:
		var inst := game.find_instance(id)
		if inst == null:
			return "unknown creature in band"
		# The same creature named twice is not a band of two (bug pass
		# 2026-10-03; MtgGame.declare_attackers also refuses a member
		# shared between two bands).
		if members.has(inst):
			return "a creature can be in only one band"
		members.append(inst)
		if not inst.has_keyword(Mtg.Keyword.BANDING):
			non_banding += 1
	if non_banding <= 1:
		return ""
	if shared_bands_with(members) != "":
		return ""
	var offered := bands_with_offered(members)
	if offered != "":
		return "at most one creature in a band can lack banding, and not every member is one of the %s the band's \"bands with other\" allows" % offered
	return "at most one creature in a band can lack banding"


## The "bands with other [quality]" that makes [param members] a band
## (CR 702.22c, second sentence): the description of a quality some member
## has "bands with other" for that EVERY member has — "" when there is
## none.
static func shared_bands_with(members: Array) -> String:
	for holder in members:
		for entry in holder.cur_bands_with:
			var filter: Callable = entry["filter"]
			var all := true
			for other in members:
				if not filter.call(other):
					all = false
					break
			if all:
				return String(entry["desc"])
	return ""


## The qualities any member of [param members] has "bands with other" for,
## joined for a refusal — "" when nobody has one.
static func bands_with_offered(members: Array) -> String:
	var descs: Array[String] = []
	for holder in members:
		for entry in holder.cur_bands_with:
			if not descs.has(String(entry["desc"])):
				descs.append(String(entry["desc"]))
	return " / ".join(descs)


## Do [param blockers] block "with" a "bands with other" (CR 702.22j-k:
## "both a [quality] creature with 'bands with other [quality]' and
## another [quality] creature")? The holder must have the quality itself
## and one OTHER blocker must too; the rest need not.
static func bands_with_among(blockers: Array) -> bool:
	for holder in blockers:
		for entry in holder.cur_bands_with:
			var filter: Callable = entry["filter"]
			if not filter.call(holder):
				continue
			for other in blockers:
				if other != holder and filter.call(other):
					return true
	return false


## Can [param blocker] block [param attacker]? "" when legal, else reason.
##
## [param viewer] (2026-09-16) — the seat asking, when it is not the
## defender: the blocking taxes below are then priced from the defender's
## PUBLIC mana alone, never a hidden Elvish Spirit Guide in their hand
## ([method ManaPlanner.sources], rule 8). The engine's own declaration
## check leaves it -1 and stays rules-exact — the defender may exile the
## Guide to pay. Every AI read of the OTHER seat's blocks passes its own
## seat here; its read of its own blocks is its own hand and passes none.
static func block_illegality(game: MtgGame, blocker: CardInstance,
		attacker: CardInstance, defender_pid: int, check_group := true,
		viewer := -1) -> String:
	if not blocker.is_creature():
		return "not a creature"
	# CR 509.1a: a blocking creature is one the defending player controls
	# ON THE BATTLEFIELD. [method MtgGame.declare_blockers] checks the zone
	# itself, so this is not what makes an illegal declaration illegal —
	# it makes the PREDICATE honest for the callers that ask "could this
	# block?" BEFORE any declaration: the AI's block planning and the duel
	# screen's pick-up gate. Without it a creature card in the defending
	# player's HAND answered "yes" (2026-09-04) and the screen would lift
	# it into the blocker lane, where it could only ever produce a
	# declaration the engine refused as a whole — taking the player's real
	# blocks down with it.
	if blocker.zone != Mtg.Zone.BATTLEFIELD or blocker.phased_out:   # CR 702.26b
		return "%s is not on the battlefield" % blocker.data.card_name
	# CR 506.4: a permanent that has LEFT the battlefield is no longer an
	# attacker. Its combat entry is deliberately left standing until its
	# own leave/dies trigger has resolved (Abu Ja'far destroys everything
	# blocking or blocked by it, and reads that state as it dies), so the
	# check belongs here — otherwise a blocker could be spent on a
	# creature that is already in the graveyard.
	if attacker.zone != Mtg.Zone.BATTLEFIELD or attacker.phased_out:   # CR 702.26b
		return "%s is no longer on the battlefield" % attacker.data.card_name
	if blocker.tapped:
		return "tapped creatures can't block"
	if blocker.cur_cant_block_filter.is_valid() and blocker.cur_cant_block_filter.call(attacker):
		return "this creature cannot block that attacker"
	if attacker.has_keyword(Mtg.Keyword.UNBLOCKABLE):
		return "can't be blocked"
	if attacker.has_keyword(Mtg.Keyword.FLYING) \
			and not (blocker.has_keyword(Mtg.Keyword.FLYING)
				or blocker.has_keyword(Mtg.Keyword.REACH)):
		return "can't block flying"
	# SHADOW (CR 702.28b, Pack 9): "can't be blocked by creatures without
	# shadow, and a creature without shadow can't be blocked by creatures
	# with shadow" — both directions, on LIVE keywords, so a grant or loss
	# before blockers counts and one after them changes nothing (the block
	# is checked only here, at the declaration; CR 506.4). "Can block
	# creatures with shadow as though it had shadow" (Heartwood Dryad)
	# lifts only the first direction: the creature does not have shadow.
	var attacker_shadow := attacker.has_keyword(Mtg.Keyword.SHADOW)
	if attacker_shadow and not blocker.has_keyword(Mtg.Keyword.SHADOW) \
			and not blocker.cur_blocks_shadow:
		return "shadow: can be blocked only by creatures with shadow"
	if not attacker_shadow and blocker.has_keyword(Mtg.Keyword.SHADOW):
		return "shadow: can block only creatures with shadow"
	# Protection's B of DEBT (CR 702.16): can't be Blocked by that color.
	if (attacker.cur_protection & blocker.cur_colors) != 0:
		return "protection: can't be blocked by that color"
	# Landwalk (CR 702.14) — LIVE types, so granted walks count. A
	# nullifier on the battlefield (Undertow, Gosta Dirk) makes one type
	# blockable "as though it didn't have it" WITHOUT removing the
	# ability, which is why this is a blocking-rule check and not a
	# characteristic change.
	for land_type in attacker.cur_landwalk:
		if game.nullified_landwalk.has(land_type):
			continue
		if _controls_land_of_type(game, defender_pid, land_type):
			return "%swalk: can't be blocked" % land_type
	# Explicit blocker-subtype bans (Juggernaut's "can't be blocked by
	# Walls"). LIVE, not printed: a face-down permanent has no abilities
	# (CR 708.2), and these three used to be read off `data` — the last
	# combat characteristics in the engine that were.
	for banned in attacker.cur_cant_be_blocked_by:
		if blocker.has_subtype(banned):
			return "can't be blocked by %ss" % banned
	# Power-threshold restrictions, both directions (live power values):
	# "can't block creatures with power N+" (Ironclaw Orcs) and "can't be
	# blocked by creatures with power N+" (Amrou Kithkin).
	if blocker.cur_cant_block_power_ge > 0 \
			and attacker.cur_power >= blocker.cur_cant_block_power_ge:
		return "can't block creatures with power %d or greater" % \
			blocker.cur_cant_block_power_ge
	if blocker.cur_cant_block_power_ge_toughness and attacker.cur_power >= blocker.cur_toughness:
		return "can't block creatures whose power is at least this creature's toughness"
	if attacker.cur_cant_be_blocked_by_power_ge > 0 \
			and blocker.cur_power >= attacker.cur_cant_be_blocked_by_power_ge:
		return "can't be blocked by creatures with power %d or greater" % \
			attacker.cur_cant_be_blocked_by_power_ge
	# FEAR (CR 702.36): only artifact creatures and/or black creatures may
	# block. Reads the LIVE colour mask, so a blocker that Touch of Darkness
	# or Deathlace just painted black really can block the Fear creature.
	if attacker.has_keyword(Mtg.Keyword.FEAR) \
			and not blocker.is_type(Mtg.CardType.ARTIFACT) \
			and (blocker.cur_colors & Mtg.ManaColor.B) == 0:
		return "fear: only artifact and/or black creatures may block"
	# Block restrictions ("can't be blocked except by …" — Invisibility,
	# Elven Riders, Seeker): every restriction's predicate must accept
	# the blocker (multiple restrictions intersect).
	for restriction in attacker.cur_block_restrictions:
		var cb: Callable = restriction["filter"]
		if not cb.call(blocker):
			return "can't be blocked except by: %s" % String(restriction["desc"])
	if blocker.cur_block_power_tax > 0 and attacker.cur_power >= blocker.cur_block_power_tax_threshold \
			and not game.can_afford_cost(defender_pid, ManaCost.parse("{%d}" % blocker.cur_block_power_tax), [], viewer):
		return "can't afford the blocking cost"
	if attacker.cur_blocked_by_tax > 0 and not game.can_afford_cost(defender_pid, ManaCost.parse("{%d}" % attacker.cur_blocked_by_tax), [], viewer):
		return "can't afford the cost to block this attacker"
	# A LIFE tax (Heat Wave): a player may pay life only while their life
	# total is at least the payment (CR 119.4). Life is public, so the
	# AI's read of the other seat needs no [param viewer] here.
	var life_owed := block_life_owed(blocker, [attacker])
	if life_owed > 0 and game.players[defender_pid].life < life_owed:
		return "can't pay the life to block this attacker"
	if check_group and blocker.cur_min_block_group > 1:
		if game.max_blockers > 0 and game.max_blockers < blocker.cur_min_block_group: return "not enough permitted blockers"
		var possible := 0
		for other in game.players[defender_pid].battlefield:
			for id in game.combat.attackers:
				var target := game.find_instance(id)
				if target != null and block_illegality(game, other, target, defender_pid, false, viewer) == "":
					possible += 1
					break
		if possible < blocker.cur_min_block_group: return "not enough other creatures can block"
	# Pack 10 E6 — the block twin of the companion (Okk): could some OTHER
	# creature of the defender's block beside it — an attacker in combat,
	# or this one when the question is asked before attackers are declared
	# (the AI's forecasts) — that the predicate accepts?
	if check_group and not blocker.cur_block_companion.is_empty():
		if game.max_blockers > 0 and game.max_blockers < 2: return "not enough permitted blockers"
		var against: Array = [attacker]
		for id in game.combat.attackers:
			var declared := game.find_instance(id)
			if declared != null and declared != attacker: against.append(declared)
		var able: Array = []
		for other in game.players[defender_pid].battlefield:
			if other == blocker: continue
			for target in against:
				if block_illegality(game, other, target, defender_pid, false, viewer) == "":
					able.append(other)
					break
		var lacking := companion_missing(blocker, able, true)
		if lacking != "": return "needs %s blocking beside it" % lacking
	return ""


## LIFE TO BLOCK (CR 509.1d — Heat Wave: "Nonblue creatures can't block
## creatures you control unless their controller pays 1 life for each
## blocking creature they control"). Called from a STATIC's apply callback,
## once per creature the restriction protects: [param attacker] is that
## creature, [param source] the permanent imposing the tax, [param life]
## what each blocking creature owes, and [param blocker_filter]
## `func(blocker: CardInstance) -> bool` says WHICH blockers owe it
## (Heat Wave: the nonblue ones). Rebuilt every recalculation
## ([member CardInstance.cur_blocked_by_life_taxes]).
static func add_block_life_tax(attacker: CardInstance, source: CardInstance,
		life: int, blocker_filter: Callable, desc := "") -> void:
	if attacker == null or source == null or life <= 0:
		return
	attacker.cur_blocked_by_life_taxes.append({
		"source": source.id, "life": life, "filter": blocker_filter,
		"desc": desc if desc != "" else "pay %d life" % life})


## The LIFE [param blocker] owes to block every attacker in
## [param attackers] (CardInstances; a null is skipped). Each imposing
## source is owed ONCE per blocking creature, however many of the
## creatures it protects that blocker blocks: "1 life for each blocking
## creature" counts creatures, not blocks (CR 509.1b lets one creature
## block several). Two Heat Waves are two restrictions and two payments.
static func block_life_owed(blocker: CardInstance, attackers: Array) -> int:
	if blocker == null:
		return 0
	var owed := {}
	for entry in attackers:
		var attacker := entry as CardInstance
		if attacker == null:
			continue
		for tax in attacker.cur_blocked_by_life_taxes:
			var source := int(tax["source"])
			if owed.has(source):
				continue
			var filter: Callable = tax["filter"]
			if filter.is_valid() and not bool(filter.call(blocker)):
				continue
			owed[source] = int(tax["life"])
	var total := 0
	for source in owed:
		total += int(owed[source])
	return total


## "If a creature you control attacks, this creature also attacks if able"
## (Ekundu Cyclops) as a printed STATIC: put it on the card with
## `CardData.static_ability(CombatState.attacks_with_others())`. It sets
## [member CardInstance.cur_attacks_if_others_attack] each recalculation,
## so a silenced or face-down creature has no such requirement; the
## declaration check (engine/core/combat_declaration.gd) enforces it under
## CR 508.1d.
static func attacks_with_others(text := "If a creature you control attacks, this creature also attacks if able.") -> StaticAbility:
	return StaticAbility.new(_attacks_with_others, text)


static func _attacks_with_others(_game: MtgGame, source: CardInstance) -> void:
	source.cur_attacks_if_others_attack = true


# --- Pack 9 E1: Shadow ---

## "This creature can block creatures with shadow as though it had shadow"
## (Heartwood Dryad, Wall of Diffusion; CR 702.28b) as a printed STATIC:
## `c.static_ability(CombatState.blocks_shadow())`. It sets
## [member CardInstance.cur_blocks_shadow] each recalculation (so a
## silenced or face-down creature has no such permission), which
## [method block_illegality] reads only when the ATTACKER has shadow — the
## creature still blocks creatures without shadow normally, and it does
## not count as "a creature with shadow" for anything else. A static that
## gives the permission to OTHER creatures sets the field on each of them.
static func blocks_shadow(text := "This creature can block creatures with shadow as though it had shadow.") -> StaticAbility:
	return StaticAbility.new(_blocks_shadow, text)


static func _blocks_shadow(_game: MtgGame, source: CardInstance) -> void:
	source.cur_blocks_shadow = true


# --- Pack 9 E4: Combat requirements ---

## "This creature blocks each combat if able" (Watchdog) as a printed
## STATIC: `c.static_ability(CombatState.blocks_each_combat())`. It sets
## [member CardInstance.cur_must_block] each recalculation; a static that
## orders OTHER creatures to block (Invasion Plans' "all creatures") sets
## that field on each of them instead. CR 509.1c: the defender's
## declaration must include the creature whenever it can block an attacker
## without paying a cost (509.1d) and without breaking a restriction —
## CombatDeclaration.must_block_error refuses one that does not, and
## CombatDeclaration.repair_blocks writes the forced block into the AI's.
static func blocks_each_combat(text := "This creature blocks each combat if able.") -> StaticAbility:
	return StaticAbility.new(_blocks_each_combat, text)


static func _blocks_each_combat(_game: MtgGame, source: CardInstance) -> void:
	source.cur_must_block = true


## A CONDITIONAL attack requirement keyed to a predicate (CR 508.1d):
## while [param condition] holds for a declaration, [param attacker] must
## be in it if able. Called from a STATIC's apply callback, once per
## creature the requirement binds (Magnetic Web: every creature with a
## magnet counter). [param condition] is `func(game: MtgGame, declared:
## Array) -> bool` over the CardInstances being declared; [param desc]
## names the condition in the refusal ("a creature with a magnet counter
## on it attacks"). Rebuilt every recalculation
## ([member CardInstance.cur_attack_requirements]), so a silenced source
## imposes nothing. Ekundu Cyclops' "if a creature you control attacks"
## is the boolean special case, [method attacks_with_others].
static func add_attack_requirement(attacker: CardInstance, source: CardInstance,
		condition: Callable, desc := "") -> void:
	if attacker == null or source == null or not condition.is_valid():
		return
	attacker.cur_attack_requirements.append({
		"source": source.id, "condition": condition,
		"desc": desc if desc != "" else "its condition is met"})


# --- Pack 10 E6: who assigns, companions, forced unblocked damage ---

const DEFENDER_ASSIGNS_TEXT := "Rather than the attacking player, you assign the combat damage of each creature attacking you. You can divide that creature's combat damage as you choose among any of the creatures blocking it."

## "Rather than the attacking player, you assign the combat damage of each
## creature attacking you. You can divide that creature's combat damage as
## you choose among any of the creatures blocking it" (Defensive
## Formation) as a printed STATIC:
## `c.static_ability(CombatState.defender_assigns_damage())`. It sets
## [member MtgPlayer.assigns_attackers_damage] for its controller each
## recalculation; [method MtgGame._collect_damage_requests] then hands each
## division of an attacker's damage against that player to that player,
## freely (`free_order`, the defensive-banding path of CR 702.22j). A
## trampler's excess is the assigning player's to place (CR 702.19c), so
## the defender may keep all of it on the blockers. The attacker's own
## "may assign as though it weren't blocked" (Thorn Elemental) stays the
## attacker's choice; declined, the division is the defender's.
static func defender_assigns_damage(text := DEFENDER_ASSIGNS_TEXT) -> StaticAbility:
	return StaticAbility.new(_defender_assigns, text)


static func _defender_assigns(game: MtgGame, source: CardInstance) -> void:
	game.players[source.controller_id].assigns_attackers_damage = true


## "This creature can't attack unless [a creature …] also attacks" as a
## printed STATIC (Okk: [method has_greater_power], "a creature with
## greater power") — a PREDICATE COMPANION restriction (CR 508.1c).
## [param filter] is `func(holder: CardInstance, other: CardInstance) ->
## bool`, asked of every OTHER declared attacker with the characteristics
## as they are when attackers are declared (the restriction is checked
## then and only then: a later pump or shrink changes nothing, CR 506.4).
## [param desc] names the companion in the refusal ("Okk can't attack
## unless a creature with greater power also attacks"). Rebuilt every
## recalculation ([member CardInstance.cur_attack_companion]), so a
## silenced creature (Humility) has none. Two entries are two
## restrictions; each needs a companion of its own kind.
static func attack_companion(filter: Callable, desc: String, text := "") -> StaticAbility:
	return StaticAbility.new(_attack_companion_rule.bind(filter, desc),
		text if text != "" else "This creature can't attack unless %s also attacks." % desc)


## The block twin of [method attack_companion]: "This creature can't block
## unless [a creature …] also blocks" (CR 509.1b), over the other declared
## BLOCKERS ([member CardInstance.cur_block_companion]).
static func block_companion(filter: Callable, desc: String, text := "") -> StaticAbility:
	return StaticAbility.new(_block_companion_rule.bind(filter, desc),
		text if text != "" else "This creature can't block unless %s also blocks." % desc)


static func _attack_companion_rule(_game: MtgGame, source: CardInstance, filter: Callable, desc: String) -> void:
	add_attack_companion(source, filter, desc)


static func _block_companion_rule(_game: MtgGame, source: CardInstance, filter: Callable, desc: String) -> void:
	add_block_companion(source, filter, desc)


## Bind [param inst] to an attack companion from a static's apply callback
## — for a static that restricts OTHER creatures (see [method
## attack_companion] for the arguments).
static func add_attack_companion(inst: CardInstance, filter: Callable, desc: String) -> void:
	if inst != null and filter.is_valid():
		inst.cur_attack_companion.append({"desc": desc, "filter": filter})


## The block twin of [method add_attack_companion].
static func add_block_companion(inst: CardInstance, filter: Callable, desc: String) -> void:
	if inst != null and filter.is_valid():
		inst.cur_block_companion.append({"desc": desc, "filter": filter})


## Okk's predicate: [param other] has GREATER power than [param holder] —
## live values, so Humility's 1/1s (were the ability left) or a pump read
## as they are at the declaration.
static func has_greater_power(holder: CardInstance, other: CardInstance) -> bool:
	return other.cur_power > holder.cur_power


## The first companion [param holder] lacks among [param others] (the
## CardInstances declared beside it — the holder itself never counts), as
## its `desc`; "" when every one of its entries has a creature to accept.
## [param blocking] picks the block entries over the attack ones.
static func companion_missing(holder: CardInstance, others: Array, blocking := false) -> String:
	var entries: Array[Dictionary] = holder.cur_block_companion if blocking else holder.cur_attack_companion
	for entry in entries:
		var filter: Callable = entry["filter"]
		var found := false
		for other in others:
			if other != null and other != holder and bool(filter.call(holder, other)):
				found = true
				break
		if not found:
			return String(entry["desc"])
	return ""


## "Target BLOCKED creature" (Outmaneuver) as a [method
## TargetSpec.with_game_filter] predicate: an attacking creature whose band
## was blocked this combat (CR 509.1h — it stays blocked when its blockers
## are gone).
static func is_blocked_attacker(game: MtgGame, inst: CardInstance) -> bool:
	return inst != null and game.combat.attackers.has(inst.id) \
		and game.combat.was_blocked(game.combat.band_of(inst.id))


## "It assigns its combat damage as though it weren't blocked" — the
## MANDATORY form, as a printed STATIC on the creature itself. (The
## optional "you may have it…" is [member CardInstance.cur_damage_as_unblocked],
## Thorn Elemental's and Lone Wolf's.)
static func damage_as_though_unblocked(text := "This creature assigns its combat damage as though it weren't blocked.") -> StaticAbility:
	return StaticAbility.new(_forced_unblocked_self, text)


static func _forced_unblocked_self(_game: MtgGame, source: CardInstance) -> void:
	source.cur_damage_as_unblocked_forced = true


## "[Target blocked creature] assigns its combat damage this turn as though
## it weren't blocked" (Outmaneuver, once per target): a floating static
## bound to [param target_id] until end of turn — gone with the creature
## if it leaves (a new object, CR 400.7) — that sets
## [member CardInstance.cur_damage_as_unblocked_forced]. MtgGame's damage
## step then sends all of that creature's combat damage to the defending
## player with no question asked; its blockers still deal theirs (CR
## 510.1a-c, 509.1h). Journaled with the floating statics.
static func assign_as_though_unblocked_this_turn(game: MtgGame, source: CardInstance, target_id: int) -> void:
	game.continuous.add_floating_static(source,
		StaticAbility.new(_forced_unblocked_on.bind(target_id),
			"Assigns its combat damage this turn as though it weren't blocked."),
		ContinuousEffects.Duration.END_OF_TURN, -1, false, target_id)
	game.recalculate()


static func _forced_unblocked_on(game: MtgGame, _source: CardInstance, id: int) -> void:
	var inst := game.find_instance(id)
	if inst != null and inst.zone == Mtg.Zone.BATTLEFIELD:
		inst.cur_damage_as_unblocked_forced = true


## Does [param pid] control a land of [param land_type]? The pseudo-type
## "legendary" matches any LEGENDARY land (Livonya Silone's legendary
## landwalk), which is a supertype rather than a subtype.
static func _controls_land_of_type(game: MtgGame, pid: int, land_type: String) -> bool:
	for inst in game.players[pid].battlefield:
		if not inst.is_land():
			continue
		if land_type == "legendary":
			if (inst.cur_supertypes & Mtg.Supertype.LEGENDARY) != 0:
				return true
		elif land_type.begins_with("snow "):
			if (inst.cur_supertypes & Mtg.Supertype.SNOW) != 0 \
					and inst.has_subtype(land_type.trim_prefix("snow ")):
				return true
		elif inst.has_subtype(land_type):
			return true
	return false
