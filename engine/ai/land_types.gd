extends RefCounted
## WHICH BASIC LAND TYPE, AND ON WHICH LAND (issues #71 and #74, 2027-01-02;
## [member AiProfile.names_land_types]).
##
## The computer held a Phantasmal Terrain with an islandwalking Segovian
## Leviathan and an Island Fish Jasconius that "can't attack unless defending
## player controls an Island" on its side, and named Plains: the card's own
## hint is the type the other side has fewest of. In another duel it changed
## one land twice, a Magical Hack on a land its own Terrain had already set
## (which then does nothing: a text change is layer 3, the Aura's type layer
## 4) and a Terrain on a land it had hacked. Nothing read what the change
## would DO.
##
## [method worth] is that reading, for one land of theirs and the types it
## would have:
##  * the attacks it opens or shuts: our landwalkers, and our bodies that may
##    attack only a player with such a land, in play and (at half) in hand;
##  * their permanents it puts an end to ("when you control no Islands,
##    sacrifice this");
##  * the colors it takes from them, as far as their cards use them, less a
##    color it would hand them, and what a nonbasic land did besides;
##  * a permanent of ours that waits for such a land of theirs (Lifetap).
## A change worth nothing is not made and the card stays in hand.
##
## Asked by [method AiPlayer._pick_for_spec] for the Auras that set a land's
## type and the spells that rewrite a basic land type's word, and by [method
## AiPlayer.choose_option] for the questions those put. Found by shape, no card
## is listed. Public board, and our own hand. Nothing is kept: no static state.

const TYPES: Array[String] = ["plains", "island", "swamp", "mountain", "forest"]
## A point of power that gets through every turn from now on, against the land
## and color scale of [method Evaluator.land_value].
const PER_POWER := 1.5
## The part of an attacker that gets through a board that could block it.
const BLOCKED_SHARE := 0.4
## A spell that only rewrites a word is worth its card from here on.
const WORD_BAR := 1.0


# ============================================================== the change --

## The types the Aura [param data] may make its land: one for an Evil
## Presence, all five for "the chosen type", none for a card that is no such
## Aura.
static func aura_types(data: CardData) -> Array[String]:
	var none: Array[String] = []
	if data == null or not data.is_aura():
		return none
	for ability in data.static_abilities:
		if not ability.changes_land_types:
			continue
		var line := ability.text.to_lower()
		if line.contains("chosen"):
			return TYPES
		for type in TYPES:
			if line.contains(type):
				return [type]
	return none


## Does [param effect] replace a basic land type's word with another (Magical
## Hack, Mind Bend)?
static func rewrites(effect: EffectBase) -> bool:
	return effect != null and effect.describe().to_lower().contains("basic land type with another")


## Is [param land]'s type set by something a text change cannot reach: an Aura
## on it, a Blood Moon, a Conversion?
static func is_set(g: MtgGame, land: CardInstance) -> bool:
	for id in land.attachments:
		var aura := g.find_instance(int(id))
		if aura != null and aura.zone == Mtg.Zone.BATTLEFIELD and not aura.phased_out \
				and not aura_types(aura.data).is_empty():
			return true
	var words: Array = []
	for type in land.data.subtypes:
		words.append(String(type).to_lower())
	for change in land.text_changes:
		if String(change["kind"]) == "land_type":
			words = words.map(func(w: String) -> String:
				return String(change["to"]) if w == String(change["from"]) else w)
	for type in TYPES:
		if words.has(type) != land.has_subtype(type):
			return true
	return false


# =============================================================== the worth --

## What it is worth to [param pilot] that [param land], the opponent's, has the
## basic types [param after]. [param sets]: it becomes that type and loses what
## else it does (CR 305.7); off, a word alone is rewritten. 0.0 and less: not
## worth doing. -INF: nothing would change.
static func worth(g: MtgGame, pilot, land: CardInstance, after: Array, sets := true) -> float:
	var foe: int = g.opponent_of(pilot.pid)
	var before: Array = TYPES.filter(func(t: String) -> bool: return land.has_subtype(t))
	if before.size() == after.size() and before.all(func(t: String) -> bool: return after.has(t)) \
			and (not sets or land.cur_activated_abilities.is_empty()):
		return -INF
	var others := _types_of(g, foe, land)
	var had := _with(others, before)
	var has := _with(others, after)
	return _attacks(g, pilot, had, has) + _falls(g, foe, had, has) \
		+ _colors(g, foe, land, after, sets) + _waits(g, pilot.pid, land, before, after)


## The best of [param types] for [param land], as [code][type, worth][/code].
static func best_type(g: MtgGame, pilot, land: CardInstance, types: Array = TYPES) -> Array:
	var best := ["", -INF]
	for type: String in types:
		var value := worth(g, pilot, land, [type])
		if value > float(best[1]):
			best = [type, value]
	return best


## The best rewriting of [param inst]'s words, as [code][from, to,
## worth][/code] with "" for none: a land of theirs as [method worth] reads it,
## a landwalk of ours made to match a land of theirs, one of theirs made to
## match none of ours. [param only_from]: that word alone.
static func best_word(g: MtgGame, pilot, inst: CardInstance, only_from := "") -> Array:
	var best := ["", "", -INF]
	var ours: bool = inst.controller_id == pilot.pid
	if inst.is_land() and (ours or is_set(g, inst)):
		return best
	var defender: int = g.opponent_of(inst.controller_id)
	var lands := _types_of(g, defender)
	for from in TYPES:
		if (only_from != "" and from != only_from) \
				or not (inst.has_subtype(from) or inst.cur_landwalk.has(from)):
			continue
		for to in TYPES:
			if to == from:
				continue
			var value := -INF
			if inst.is_land():
				var after: Array = []
				for type in TYPES:
					var source := from if type == to else type
					if type != from and (inst.has_subtype(type) or inst.has_subtype(source)):
						after.append(type)
				value = worth(g, pilot, inst, after, false)
			elif inst.is_creature():
				var walks: Array = inst.cur_landwalk.map(
					func(w: Variant) -> String: return to if String(w) == from else String(w))
				value = _reach(g, inst, inst.cur_power, walks, lands) \
					- _reach(g, inst, inst.cur_power, inst.cur_landwalk, lands)
				if not ours:
					value = -value
			if value > float(best[2]):
				best = [from, to, value]
	return best


# =============================================================== the cards --

## The land for an Aura that sets its type ([method aura_types]), or the
## permanent for a spell that rewrites a word ([method rewrites]), the most
## valuable change first; null when none is worth the card.
static func pick(g: MtgGame, pilot, source: CardInstance, spec: TargetSpec, x_value: int,
		earlier: Array) -> TargetRef:
	var types := aura_types(source.data)
	var best: CardInstance = null
	var most := 0.0 if not types.is_empty() else WORD_BAR
	for inst in g.all_battlefield():
		if not types.is_empty() and (not inst.is_land() or inst.controller_id == pilot.pid):
			continue
		if not g.target_legal_at(spec, TargetRef.card(inst), source, x_value, earlier):
			continue
		var value := float(best_type(g, pilot, inst, types)[1]) if not types.is_empty() \
			else float(best_word(g, pilot, inst)[2])
		if value > most:
			best = inst
			most = value
	return null if best == null else TargetRef.card(best)


## The answer to a question [param prompt] these cards put, as an index into
## [param options]; -1 for any other question, or a land of our own.
static func answer(g: MtgGame, pilot, prompt: String, options: Array) -> int:
	var line := prompt.to_lower()
	var names: Array = options.map(func(o: Variant) -> String: return String(o).to_lower())
	if line.contains("choose a basic land type"):
		if names.size() != TYPES.size() or not TYPES.all(func(t: String) -> bool: return names.has(t)):
			return -1
		var land := _named_host(g, pilot.pid, prompt)
		if land == null or not land.is_land() or land.controller_id == pilot.pid:
			return -1
		return names.find(String(best_type(g, pilot, land, names)[0]))
	var second := line.contains(" becomes which land type") or line.contains(" becomes which word")
	if not second and not line.ends_with("which land type?") and not line.ends_with("which word?"):
		return -1
	var target := _target(g)
	if target == null or not names.any(func(n: String) -> bool: return TYPES.has(n)):
		return -1
	if not second:
		return names.find(String(best_word(g, pilot, target)[0]))
	var from := ""
	for type in TYPES:
		if not names.has(type):
			from = type
	return names.find(String(best_word(g, pilot, target, from)[1]))


## The land the question is about: our Aura of that name that has just come in
## and not yet been told its type wears it, or the spell or ability points at it.
static func _named_host(g: MtgGame, pid: int, prompt: String) -> CardInstance:
	for inst in g.players[pid].battlefield:
		if inst.data.is_aura() and inst.attached_to != -1 and not inst.memory.has("type") \
				and prompt.contains(inst.data.card_name):
			return g.find_instance(inst.attached_to)
	return _target(g)


static func _target(g: MtgGame) -> CardInstance:
	for ref in g.current_targets():
		if ref is TargetRef and not ref.is_player:
			return g.find_instance(ref.instance_id)
	return null


# ================================================================ the parts --

## The basic land types [param pid] controls, [param but] left out.
static func _types_of(g: MtgGame, pid: int, but: CardInstance = null) -> Array:
	var out: Array = []
	for land in g.players[pid].battlefield:
		if land == but or not land.is_land() or land.phased_out:
			continue
		for type in TYPES:
			if land.has_subtype(type) and not out.has(type):
				out.append(type)
	return out


static func _with(types: Array, more: Array) -> Array:
	return types + more.filter(func(t: String) -> bool: return not types.has(t))


## What our attackers put through at [param has] beyond [param had].
static func _attacks(g: MtgGame, pilot, had: Array, has: Array) -> float:
	var total := 0.0
	for body in g.players[pilot.pid].battlefield:
		if body.is_creature():
			total += _reach(g, body, body.cur_power, body.cur_landwalk, has) \
				- _reach(g, body, body.cur_power, body.cur_landwalk, had)
	for card in g.players[pilot.pid].hand:
		if card.data.is_creature():
			total += 0.5 * (_reach(g, card, card.data.power, card.data.landwalk, has)
				- _reach(g, card, card.data.power, card.data.landwalk, had))
	return total


## What [param body] with [param power] and the landwalks [param walks] puts
## through each turn against a player whose lands have [param types].
static func _reach(g: MtgGame, body: CardInstance, power: int, walks: Array, types: Array) -> float:
	if power <= 0 or body.cur_cant_attack or body.has_keyword(Mtg.Keyword.DEFENDER):
		return 0.0
	var needs: String = "" if body.face_down else body.data.attack_needs_defender_land
	if needs != "" and not types.has(needs):
		return 0.0
	for type in walks:
		if types.has(type) and not g.nullified_landwalk.has(type):
			return power * PER_POWER
	var flies := body.has_keyword(Mtg.Keyword.FLYING)
	for other in g.players[g.opponent_of(body.controller_id)].battlefield:
		if other.is_creature() and not other.phased_out and (not flies
				or other.has_keyword(Mtg.Keyword.FLYING) or other.has_keyword(Mtg.Keyword.REACH)):
			return power * PER_POWER * BLOCKED_SHARE
	return power * PER_POWER


## Their permanents that are sacrificed when the last such land goes.
static func _falls(g: MtgGame, foe: int, had: Array, has: Array) -> float:
	var total := 0.0
	for inst in g.players[foe].battlefield:
		var lives_by: String = "" if inst.face_down else inst.data.sacrifice_if_no_land_type
		if lives_by != "" and had.has(lives_by) and not has.has(lives_by):
			total += Evaluator.permanent_value(inst)
	return total


## The colors [param land] no longer makes for [param foe], each worth more the
## fewer other sources it has and nothing where no card of theirs asks for it;
## less a color it makes now that they do ask for.
static func _colors(g: MtgGame, foe: int, land: CardInstance, after: Array, sets: bool) -> float:
	var wanted := _colors_used(g, foe)
	var made: Array = Evaluator._colors_of(land)
	var makes: Array = after.map(func(t: String) -> int: return int(Mtg.BASIC_LAND_COLORS[t]))
	var sources: Dictionary = Evaluator._color_sources(g, foe)
	var total := 0.0
	for color in made:
		if not makes.has(color) and wanted.has(color):
			total += 0.5 + 2.0 / maxf(float(sources.get(color, 1)), 1.0)
	for color in makes:
		if not made.has(color) and wanted.has(color):
			total -= 0.5 + 2.0 / (1.0 + float(sources.get(color, 0)))
	if sets:
		if not land.cur_activated_abilities.is_empty():
			total += 1.5
		var most := 1
		for ability in land.cur_mana_abilities:
			most = maxi(most, ability.amount_for(g, land, foe))
		total += float(most - 1)
	return total


## The colors [param foe]'s cards ask for, off the table and the graveyard: the
## colored mana in their costs, and the colors of the lands it chose to play
## (one or two; a City of Brass says nothing).
static func _colors_used(g: MtgGame, foe: int) -> Dictionary:
	var out := {}
	for card: CardInstance in g.players[foe].battlefield + g.players[foe].graveyard:
		if card.face_down:
			continue
		if not card.data.is_land():
			if card.data.cost != null:
				for color in card.data.cost.colored:
					out[int(color)] = true
			continue
		var makes := {}
		for ability in card.data.mana_abilities:
			for pair in ability.produces:
				makes[int(pair[0])] = true
		makes.erase(Mtg.ManaColor.C)
		if makes.size() <= 2:
			out.merge(makes)
	return out


## A permanent of ours that waits for a land of theirs of a type ("Whenever a
## Forest an opponent controls becomes tapped, …").
static func _waits(g: MtgGame, pid: int, land: CardInstance, before: Array, after: Array) -> float:
	var total := 0.0
	for inst in g.players[pid].battlefield:
		for trigger in inst.cur_triggered_abilities:
			var line := trigger.text.to_lower()
			if not line.contains("opponent controls"):
				continue
			for type in TYPES:
				if line.contains(" %s " % type):
					total += float(after.has(type)) - float(before.has(type))
	return total
