extends RefCounted
## THE WORD A SPELL CHANGES (issues #71 and #74, and the owner's word of
## 2027-01-02; [member AiProfile.names_land_types], [member
## AiProfile.names_color_words]): Magical Hack's basic land type, Sleight of
## Mind's color word, Mind Bend's either.
##
## The land words are [code]land_types.gd[/code]'s reading. THE COLOR WORDS are
## the protection a card's text names (the only ones this engine models,
## docs/simplified-cards.md "Text changes"), and protection is worth, to the
## creature's controller:
##  * an attack nobody can block, where every creature that could block is of
##    that color;
##  * the other side's creatures of that color that cannot hurt it;
##  * the other side's removal of that color in hand (our own hand only), and
##    the colors that side has shown it plays;
##  * the Auras of that color on it, which fall off: a Pacifism on our White
##    Knight is a reason to name white, its controller's own Auras a reason not
##    to (and the other way round on a creature of theirs).
## So their Black Knight's "white" is turned to a color we do not play before
## our Swords to Plowshares, and ours onto the color of what stops it. A change
## worth less than the card keeps it in hand.
##
## Public board, and our own hand. Nothing is kept: no static state.

const LAND_TYPES := preload("res://engine/ai/land_types.gd")
## A word changed is worth its card from here on.
const WORD_BAR := 1.0
## Each creature that could no longer hurt it, and the most they count for.
const PER_FOE := 0.5
const FOES_MOST := 1.5


## The kinds of word [param effect] rewrites that [param profile] reads:
## "land_type", "color_word", both (Mind Bend) or none.
static func kinds(effect: EffectBase, profile: AiProfile) -> Array[String]:
	var out: Array[String] = []
	if effect == null:
		return out
	var line := effect.describe().to_lower()
	if not line.contains("with another"):
		return out
	if profile.names_land_types and line.contains("basic land type"):
		out.append("land_type")
	if profile.names_color_words and line.contains("color word"):
		out.append("color_word")
	return out


## The best change of a word on [param inst] among [param of_kinds]:
## [code]{"kind", "from", "to", "worth"}[/code], `from` and `to` in the words
## the question shows, lowercase; "worth" -INF where there is none. [param
## only_from]: that word alone.
static func best(g: MtgGame, pilot, inst: CardInstance, of_kinds: Array, only_from := "") -> Dictionary:
	var out := {"kind": "", "from": "", "to": "", "worth": -INF}
	if of_kinds.has("land_type"):
		var land: Array = LAND_TYPES.best_word(g, pilot, inst, only_from)
		if float(land[2]) > float(out.worth):
			out = {"kind": "land_type", "from": land[0], "to": land[1], "worth": land[2]}
	if of_kinds.has("color_word") and inst.is_creature():
		var words := inst.text_protection()
		var side := 1.0 if inst.controller_id == pilot.pid else -1.0
		var now := protection(g, pilot, inst, inst.cur_protection) if words != 0 else 0.0
		for from in Mtg.WUBRG:
			if (words & from) == 0 or (only_from != "" and _color(from) != only_from):
				continue
			for to in Mtg.WUBRG:
				if to == from:
					continue
				var value := side * (protection(g, pilot, inst, (inst.cur_protection & ~from) | to) - now)
				if value > float(out.worth):
					out = {"kind": "color_word", "from": _color(from), "to": _color(to), "worth": value}
	return out


static func _color(bit: int) -> String:
	return String(Mtg.COLOR_NAMES[bit]).to_lower()


## What protection from the colors of [param mask] is worth to [param inst]'s
## controller (the class doc's four readings).
static func protection(g: MtgGame, pilot, inst: CardInstance, mask: int) -> float:
	var foe := g.opponent_of(inst.controller_id)
	var total := 0.0
	var blockers := 0
	var stopped := 0
	var harmless := 0.0
	var flies := inst.has_keyword(Mtg.Keyword.FLYING)
	for other in g.players[foe].creatures():
		if other.phased_out:
			continue
		var of_it := (other.cur_colors & mask) != 0
		if of_it and other.cur_power > 0:
			harmless += PER_FOE
		if not flies or other.has_keyword(Mtg.Keyword.FLYING) or other.has_keyword(Mtg.Keyword.REACH):
			blockers += 1
			stopped += 1 if of_it else 0
	total += minf(harmless, FOES_MOST)
	if blockers > 0 and stopped == blockers and inst.cur_power > 0 and not inst.cur_cant_attack \
			and not inst.has_keyword(Mtg.Keyword.DEFENDER):
		total += inst.cur_power * LAND_TYPES.PER_POWER * (1.0 - LAND_TYPES.BLOCKED_SHARE)
	if foe == pilot.pid:
		for card in g.players[foe].hand:
			if (card.data.color_mask() & mask) != 0 and _removes(card.data):
				total += 0.5 * Evaluator.permanent_value(inst)
				break
	# And what each color the other side plays will bring yet.
	for color in LAND_TYPES._colors_used(g, foe):
		if (int(color) & mask) != 0:
			total += PER_FOE
	for id in inst.attachments:
		var aura := g.find_instance(int(id))
		if aura != null and aura.zone == Mtg.Zone.BATTLEFIELD and not aura.phased_out \
				and (aura.cur_colors & mask) != 0:
			# One that holds the creature is worth the creature it gives back.
			if aura.controller_id == inst.controller_id:
				total -= Evaluator.permanent_value(aura)
			else:
				total += maxf(Evaluator.permanent_value(aura), 0.5 * Evaluator.permanent_value(inst))
	return total


## Does [param data] take a creature off the table, or hold it, by targeting it?
static func _removes(data: CardData) -> bool:
	if data.is_aura():
		return EffectIntent.aura_aim(data) == EffectIntent.Aim.HOSTILE and not LAND_TYPES.is_type_aura(data)
	return not data.spell_effects.is_empty() \
		and data.spell_effects.any(func(e: EffectBase) -> bool: return e.target_spec != null) \
		and EffectIntent.read(data.spell_effects, data.card_name).answers_creatures()


## The permanent for a spell that rewrites a word of [param of_kinds], the most
## valuable change first; null when none is worth the card.
static func pick(g: MtgGame, pilot, source: CardInstance, spec: TargetSpec, x_value: int,
		earlier: Array, of_kinds: Array) -> TargetRef:
	var found: CardInstance = null
	var most := WORD_BAR
	for inst in g.all_battlefield():
		if not g.target_legal_at(spec, TargetRef.card(inst), source, x_value, earlier):
			continue
		var value := float(best(g, pilot, inst, of_kinds).worth)
		if value > most:
			found = inst
			most = value
	return null if found == null else TargetRef.card(found)


## The answer to the two questions such a spell puts as it resolves — the word
## to change, then what it becomes — as an index into [param options]; -1 for
## any other question and where there is nothing to say.
static func answer(g: MtgGame, pilot, prompt: String, options: Array) -> int:
	var line := prompt.to_lower()
	var second := line.contains(" becomes which ")
	if not second and not (line.ends_with("which land type?") or line.ends_with("which word?")
			or line.ends_with("which color word?")):
		return -1
	var target := LAND_TYPES.target_of(g)
	if target == null:
		return -1
	var names: Array = options.map(func(o: Variant) -> String: return String(o).to_lower())
	var colors: Array = Mtg.WUBRG.map(_color)
	var offered := func(words: Array) -> Array: return words.filter(func(w: String) -> bool: return names.has(w))
	var profile: AiProfile = pilot.profile
	var of_kinds: Array[String] = []
	if profile.names_land_types and not offered.call(LAND_TYPES.TYPES).is_empty():
		of_kinds.append("land_type")
	if profile.names_color_words and not offered.call(colors).is_empty():
		of_kinds.append("color_word")
	if of_kinds.is_empty():
		return -1
	if not second:
		return names.find(String(best(g, pilot, target, of_kinds).from))
	# The word being changed is the one its kind's list leaves out.
	var all: Array = LAND_TYPES.TYPES if of_kinds.has("land_type") else colors
	for word: String in all:
		if not names.has(word):
			return names.find(String(best(g, pilot, target, of_kinds, word).to))
	return -1
