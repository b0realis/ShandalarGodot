extends RefCounted
## THE ANSWER THEY HAVE SHOWN, BEHIND THE MANA THEY HAVE OPEN (AI campaign
## 2026-12-11, fread R1; [member AiProfile.reads_shown_answers] and
## [member AiProfile.holds_for_shown_answers]; ledger duel-039;
## `docs/forge/casting.md` P8's second clause, "a held-instant guess of one
## Bolt when they have {R} open").
##
## THE LEAD'S FAIR-PLAY RULING, and the whole design: the computer may hedge
## against what open mana COULD be, read only from public information; it
## never reads the hand (docs/fair-play.md: "Open mana is a public threat;
## it is not proof that you hold a particular counterspell or combat
## trick"). So the read is two public facts and nothing else:
##
##  * WHAT THEY HAVE SHOWN: the instant-speed spells that answer a creature
##    (damage to a target creature, or its destruction or exile) the
##    opponent has CAST in this duel — the seat's own per-duel memory
##    ([member AiPlayer.shown_answers], kept from the game's public event
##    stream, reset with each game) — and, in a match, in its earlier duels
##    ([AiMatchMemory] `seen`, the sideboarder's record).
##  * WHAT THEIR OPEN MANA PAYS: each shown answer's own cost, colors
##    included, against their untapped sources ([method
##    AiPlayer._their_payable], read through our seat).
##
## A creature card of ours is FRAGILE ([method fragile]) when a shown answer
## their open mana pays would take it as it arrives: the damage reaches its
## arrival toughness, or the removal's filter admits it, and it has no
## protection from the answer's color. Nothing shown means no hedge.
##
## THE TWO HEDGES, both cheap and neither a veto (the casting note's own
## risk paragraph: "a pessimistic projection that never casts into open red
## mana" is the failure to avoid):
##  * PREFER THE CAST THAT SURVIVES ([method exposure], reads_shown_answers):
##    a fragile creature's cast is priced down by half of what it would lose
##    in the trade (its worth less the answer's), never by more than half of
##    the cast's value — so a survivor of the same worth goes first, and a
##    fragile creature with nothing to compete with is still cast.
##  * HOLD IT ONE TURN WHEN CASTING NOW BUYS NOTHING ([method holds],
##    holds_for_shown_answers): no haste (it cannot attack this turn), no
##    arrival trigger, and we are not in danger (no block is needed of it).
##    Once per creature card: a card held once is cast the next time.

const EXPOSURE_SHARE := 0.5
const EXPOSURE_CAP := 0.5


## Is [param data] an instant-speed answer to a creature: an instant (or a
## card with flash) whose effect deals fixed damage to a target creature or
## any target, or destroys or exiles a target creature?
static func is_answer(data: CardData) -> bool:
	if data == null or data.spell_effects.is_empty():
		return false
	if not (data.is_type(Mtg.CardType.INSTANT) or data.has_keyword(Mtg.Keyword.FLASH)):
		return false
	if data.is_creature() or data.is_modal():
		return false
	var intent := EffectIntent.read(data.spell_effects, data.card_name)
	if intent.unknown or intent.target_spec == null:
		return false
	var spec := intent.target_spec
	if spec.kind != TargetSpec.Kind.CREATURE and spec.kind != TargetSpec.Kind.ANY:
		return false
	return intent.removes or (intent.damage > 0 and not intent.damage_uses_x)


## Note one spell [param inst] cast by a seat other than [param pid] into
## [param memory] (name -> true) when it is an answer. Called from the game's
## public event stream ([method AiPlayer._note_shown]).
static func note(memory: Dictionary, pid: int, inst: CardInstance, caster: int) -> void:
	if inst == null or caster == pid or caster < 0:
		return
	if inst.face_down:
		return   # a face-down card has no name at this table (rule 8)
	var data := inst.data
	if memory.has(data.card_name) or not is_answer(data):
		return
	memory[data.card_name] = true


## Every answer the opponent of [param pilot] has shown: this duel's memory
## and, in a match, the earlier duels' record.
static func shown(pilot) -> Array[CardData]:
	var out: Array[CardData] = []
	var names: Dictionary = (pilot.shown_answers as Dictionary).duplicate()
	var memory: AiMatchMemory = pilot.match_memory
	if memory != null:
		for card_name in memory.seen:
			names[String(card_name)] = true
	var sorted: Array = names.keys()
	sorted.sort()   # one order, whatever order they were seen in
	for card_name in sorted:
		var data := CardRegistry.get_card(String(card_name))
		if data != null and is_answer(data):
			out.append(data)
	return out


## The shown answer their open mana pays for right now that would take
## [param inst] (a creature card of ours, not yet on the battlefield) as it
## arrives; null when there is none.
static func answer_for(g: MtgGame, pilot, inst: CardInstance) -> CardData:
	if inst == null or not inst.data.is_creature():
		return null
	var them := g.opponent_of(pilot.pid)
	for answer in shown(pilot):
		if (inst.data.protection_from & answer.color_mask()) != 0:
			continue
		if not _takes(answer, inst):
			continue
		if not pilot._their_payable(g, them, answer.cost,
				g.spell_surcharge(them, answer), {}, true):   # a spell: priced rows (fopp)
			continue
		return answer
	return null


## Would [param answer] take [param inst] as it arrives? Damage against its
## arrival toughness (a creature of ours with a regeneration ability of its
## own is not counted as taken by damage); removal through its target
## filter, asked of the card itself (a Terror's "nonblack"); a filter that
## reads the game ("target attacking creature") is no answer on arrival.
static func _takes(answer: CardData, inst: CardInstance) -> bool:
	var intent := EffectIntent.read(answer.spell_effects, answer.card_name)
	var spec := intent.target_spec
	if spec == null or spec.game_filter.is_valid() or spec.source_filter.is_valid():
		return false
	if spec.filter.is_valid() and not bool(spec.filter.call(inst)):
		return false
	if intent.removes:
		return true
	if intent.damage < Evaluator.arrival_toughness(inst.data):
		return false
	for ability in inst.data.activated_abilities:
		if EffectIntent.read(ability.effects, inst.data.card_name).regenerates:
			return false
	return true


## Is [param inst] fragile to a shown answer behind their open mana?
static func fragile(g: MtgGame, pilot, inst: CardInstance) -> bool:
	return answer_for(g, pilot, inst) != null


## What the cast of [param inst] at [param value] is priced down by
## (reads_shown_answers): half of what the trade would lose — the creature's
## worth less the answer's — and never more than half of the cast's value.
## 0.0 when the switch is off or nothing shown answers it.
static func exposure(g: MtgGame, pilot, inst: CardInstance, value: float) -> float:
	if not pilot.profile.reads_shown_answers or value <= 0.0:
		return 0.0
	var answer := answer_for(g, pilot, inst)
	if answer == null:
		return 0.0
	var lost: float = pilot._card_value(inst.data) - Evaluator.card_value(answer)
	if lost <= 0.0:
		return 0.0
	return minf(lost * EXPOSURE_SHARE, value * EXPOSURE_CAP)


## Does the pilot hold [param inst] this turn (holds_for_shown_answers)? A
## fragile creature whose cast buys nothing now — no haste, no arrival
## trigger, not in danger — on our own turn, once per card.
static func holds(g: MtgGame, pilot, inst: CardInstance) -> bool:
	if not pilot.profile.holds_for_shown_answers or not inst.data.is_creature():
		return false
	if g.active_player != pilot.pid:
		return false
	var held: Dictionary = pilot.shown_holds
	if held.has(inst.id) and int(held[inst.id]) != g.turn_number:
		return false   # held once already: cast it now
	if inst.data.has_keyword(Mtg.Keyword.HASTE) or not inst.data.triggered_abilities.is_empty():
		return false
	if not fragile(g, pilot, inst):
		return false
	if pilot._in_danger(g):
		return false
	held[inst.id] = g.turn_number
	return true
