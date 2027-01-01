extends RefCounted
## WHAT A HIT COSTS BEYOND THE DAMAGE (issue #58, 2027-01-01; [member
## AiProfile.counts_hits]).
##
## A player's 1/1 Wood Elves under a Destructive Urge took a land from the
## computer on each of six turns, while its 2/2 Fungusaur swung for two at
## 28 life every turn and was tapped every time the Elves came back. Every
## combat reading priced that hit at the one point of damage it deals: the
## crack-back search is opened only by a swing that threatens our life, the
## study's counterattack by the same line, and the block ladder lets a hit
## of one through as not worth stopping. What the hit TAKES was read in one
## place alone, the counter's bar (counter_threat.gd).
##
## [method worth] is that price, on the scale creatures and life points
## share, and it is added wherever a reading prices an attacker that gets
## through: the crack-back search and the combat study (both sides of the
## table, [member CombatSearch.a_hit] / [member CombatSearch.d_hit]), the
## cohort, the block ladder, and what taking the creature (or the Aura that
## arms it) off their board is worth ([method AiPlayer._victim_value]).
##
## THE SHAPES, found in the pool (base and Packs 1-10) by the line the card
## prints and never by name, on the creature itself or on an Aura it wears:
##  * "whenever this / enchanted creature deals (combat) damage to a player
##    / an opponent / defending player, ..." (Hypnotic Specter, Thieving
##    Magpie, Pit Scorpion; Curiosity, Sigil of Sleep, Destructive Urge);
##  * "whenever this / enchanted creature attacks and isn't blocked, ..."
##    (Ophidian, Crypt Cobra, Abyssal Nightstalker; Cloak of Confusion) —
##    less the damage it gives up ("assigns no combat damage") and the body
##    it costs ("you may sacrifice it").
## What follows the comma is priced by [method _price]; a line it cannot
## read is worth nothing extra, as before.
##
## Public board only: permanents in play, the number of cards in a hand,
## poison counters. Nothing is kept: no static state, no cache.

## A land taken is the mana of every turn after it, not of one: a point on
## top of what the cheapest land is worth ([method Evaluator.land_value]).
const LAND_FOR_GOOD := 1.0
## Ten poison counters end the game as twenty life does.
const POISON_POINT := 2.0
## A permanent destroyed or taken, one bounced, one held tapped.
const TAKEN := 2.5
const BOUNCED := 1.5
const HELD := 2.0
## A card put onto the battlefield from hand or library.
const PUT := 1.5

const NUMBERS := {"a ": 1, "an ": 1, "two ": 2, "three ": 3, "1 ": 1, "2 ": 2, "3 ": 3, "4 ": 4, "5 ": 5}


## What one hit of [param body]'s on the player [param victim] costs that
## player beyond the damage, as [param pilot] reads it. 0.0 with [member
## AiProfile.counts_hits] off, for a body with no power, and for nearly
## every creature.
static func worth(g: MtgGame, pilot, body: CardInstance, victim: int) -> float:
	if not pilot.profile.counts_hits or body == null or not body.is_creature() \
			or body.cur_power <= 0 or body.controller_id == victim:
		return 0.0
	var total := _lines_of(g, pilot, body, body, victim)
	for id in body.attachments:
		var aura := g.find_instance(int(id))
		if aura != null and aura.zone == Mtg.Zone.BATTLEFIELD and not aura.phased_out:
			total += _lines_of(g, pilot, aura, body, victim)
	return total


## The same of the one Aura [param aura]: what the creature it is on takes
## with each hit for wearing it. 0.0 off a creature, or on [param victim]'s
## own.
static func armed_by(g: MtgGame, pilot, aura: CardInstance, victim: int) -> float:
	if not pilot.profile.counts_hits or aura == null or aura.attached_to < 0:
		return 0.0
	var body := g.find_instance(aura.attached_to)
	if body == null or body.zone != Mtg.Zone.BATTLEFIELD or not body.is_creature() \
			or body.cur_power <= 0 or body.controller_id == victim:
		return 0.0
	return _lines_of(g, pilot, aura, body, victim)


static func _lines_of(g: MtgGame, pilot, from: CardInstance, body: CardInstance,
		victim: int) -> float:
	var total := 0.0
	for trigger in from.cur_triggered_abilities:
		if not trigger.listens(Mtg.EventType.DAMAGE_DEALT) \
				and not trigger.listens(Mtg.EventType.UNBLOCKED_ATTACKER):
			continue
		var told := effect_of(trigger.text)
		if told.is_empty():
			continue
		# An Aura of the victim's own on their creature: "an opponent" is
		# not the victim, and what "you" gain is the victim's.
		if from.controller_id == victim and (told["opponent"] or not told["theirs"]):
			continue
		total += maxf(_price(g, pilot, String(told["effect"]), body, victim), 0.0)
	return total


## The trigger line [param text] as `{effect, opponent, theirs}` when it is
## one of a hit on a player: what it does (lower case), whether it names
## "an opponent", and whether the damaged player is the one it is done to.
## `{}` for every other line.
static func effect_of(text: String) -> Dictionary:
	var line := text.to_lower()
	var opponent := false
	var at := -1
	for host in ["whenever this creature ", "whenever enchanted creature "]:
		if line.begins_with(host):
			at = host.length()
	if at < 0:
		return {}
	var rest := line.substr(at)
	var found := false
	for opening in ["deals damage to ", "deals combat damage to "]:
		for who in ["a player", "an opponent", "defending player"]:
			if rest.begins_with(opening + who + ","):
				rest = rest.substr((opening + who + ",").length())
				opponent = who == "an opponent"
				found = true
				break
		if found:
			break
	if not found:
		const UNBLOCKED := "attacks and isn't blocked,"
		if not rest.begins_with(UNBLOCKED):
			return {}
		rest = rest.substr(UNBLOCKED.length())
	rest = rest.strip_edges()
	return {"effect": rest, "opponent": opponent,
		"theirs": rest.contains("that player") or rest.contains("defending player")}


## What the effect [param told] costs [param victim], less what it costs the
## attacker to have it.
static func _price(g: MtgGame, pilot, told: String, body: CardInstance, victim: int) -> float:
	var seat := g.players[victim]
	var value := 0.0
	if told.contains("sacrifices a land"):
		value = _land_lost(g, pilot, victim)
	elif told.contains("discards all the cards"):
		value = 0.0   # a hand for a hand (Shocker)
	elif told.contains("player discards "):
		value = float(mini(_count_after(told, "player discards "), seat.hand.size())) * pilot.profile.w_hand
	elif told.contains("poison counter"):
		var more := _count_after(told, "gets ")
		var left := maxi(10 - seat.poison, 1)
		value = POISON_POINT * float(more) * (1.0 + float(more) / float(left))
		if more >= left:
			value = CombatSearch.LOSS
	elif told.contains("gain control of target "):
		value = TAKEN + 0.5 if _has_such(g, victim, told) else 0.0
	elif told.contains("destroy target ") or told.contains("destroy target"):
		value = TAKEN if _has_such(g, victim, told) else 0.0
	elif told.contains("return target creature"):
		value = BOUNCED if _has_such(g, victim, told) else 0.0
	elif told.contains("tap target creature"):
		value = HELD if _has_such(g, victim, told) else 0.0
	elif told.contains("damage to target creature") or told.contains("damage equal to its power"):
		value = TAKEN if _has_such(g, victim, "target creature") else 0.0
	elif told.contains("draw a card"):
		value = pilot.profile.w_hand
	elif told.contains("onto the battlefield"):
		value = PUT
	elif told.contains("loses "):
		value = float(_count_after(told, "loses "))
	if value <= 0.0:
		return 0.0
	# THE PRICE OF IT: the damage given up, the body given up.
	if told.contains("assigns no combat damage"):
		value -= CombatSearch._fdv(body.cur_power, seat.life)
	if told.contains("sacrifice it"):
		value -= Evaluator.permanent_value(body, pilot.profile)
	return value


## What a land of [param victim]'s choice is worth to them: the cheapest
## one they have, for good.
static func _land_lost(g: MtgGame, pilot, victim: int) -> float:
	var least := INF
	for land in g.players[victim].battlefield:
		if land.is_land() and not land.phased_out:
			least = minf(least, Evaluator.land_value(g, land)
				+ (Evaluator.land_dressing(g, land) if pilot.profile.counts_land_auras else 0.0))
	return 0.0 if is_inf(least) else maxf(least, 0.0) + LAND_FOR_GOOD


## Has [param victim] a permanent of a kind [param told] takes?
static func _has_such(g: MtgGame, victim: int, told: String) -> bool:
	var kinds := 0
	for row in [["target creature", Mtg.CardType.CREATURE], ["target artifact", Mtg.CardType.ARTIFACT],
			["target enchantment", Mtg.CardType.ENCHANTMENT], ["target land", Mtg.CardType.LAND]]:
		if told.contains(String(row[0])):
			kinds |= int(row[1])
	for inst in g.players[victim].battlefield:
		if not inst.phased_out and (kinds == 0 or inst.is_type(kinds)):
			return true
	return false


## The number [param told] names right after [param words]; 1 when it names
## none we know.
static func _count_after(told: String, words: String) -> int:
	var at := told.find(words)
	if at < 0:
		return 1
	var rest := told.substr(at + words.length())
	for word in NUMBERS:
		if rest.begins_with(word):
			return NUMBERS[word]
	return 1
