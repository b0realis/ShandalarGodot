class_name DyingReplacements
extends RefCounted
## TWO REPLACEMENTS FOR ONE DEATH (CR 616.1) — "Which replacement applies to
## Firestorm Phoenix first?"
##
## A creature's OWN "if this creature would die, ... instead" (Firestorm
## Phoenix: its owner's hand; Gravebane Zombie: the top of its owner's
## library — [member CardData.dies_returns_to_hand],
## [member CardData.dies_to_library_top]) can meet an EXILE replacement for
## the same death: Disintegrate's or Runesword's "if it would die this
## turn, exile it instead" ([member CardInstance.exile_instead_of_dying])
## or Forbidden Crypt's / Yawgmoth's Will's "if a card would be put into
## your graveyard, exile it instead" (the owner's
## [member MtgPlayer.graveyard_becomes_exile]). Whichever applies first
## decides where the card goes — once it is in a hand or a library it no
## longer dies, and once it is exiled it no longer would — so CR 616.1 lets
## the affected object's CONTROLLER choose: *"the affected object's
## controller (or its owner if it has no controller) or the affected player
## chooses one to apply"*. The dying creature is the affected object and it
## has a controller, so its controller chooses — also when the exile is the
## Crypt's, which names its owner's graveyard: a stolen Phoenix dying under
## its owner's Crypt is the thief's question. (A card with no controller — a
## discard, a mill — meets only the Crypt in this pool, so no question.)
##
## Pairs that need no question, because both orders end the same: two exile
## replacements (Disintegrate and the Crypt), and anything with "if it would
## leave the battlefield, exile it instead" (Dreams of the Dead; it applies
## to the new event too, CR 616.1f — [method MtgGame._exile_departure_instead]
## runs before everything). A token is no card: the Crypt never applies to it.
##
## THE ANSWER: an OPTION question to the creature's controller, the own
## replacement first and "Exile it" second; the hint — what the computer and
## every heuristic seat take — is the own replacement, the one that keeps
## the card (the engine's fixed order before this question existed, except
## that Disintegrate used to beat Gravebane Zombie's library).
##
## HELD for a person where the death happens: inside a resolution by the
## pre-flight; the combat damage step, the 1997 damage deaths, the 1997
## end of combat and end step by [RegenerationHold] / [DamageOrderHold]
## (gated on [method asked_names]); the state-based sweep as a player would
## receive priority by [method RegenerationHold.hold_sweep]. Outside a
## resolution the question wears the dying creature's name, so a held answer
## is parked under it and [method RegenerationHold.settle] drops what the
## real run did not take. A death anywhere else (a sacrifice paid as a cost)
## answers with the hint and is put on the unanswered ledger, as every
## unheld question is. No state of its own.

## The question, with the dying creature's name.
const PROMPT := "Which replacement applies to %s first?"
const _HEAD := "Which replacement applies to "
const _TAIL := " first?"

## The lines, in the order they are offered.
const TO_HAND := "Return it to its owner's hand"
const TO_LIBRARY := "Put it on top of its owner's library"
const TO_EXILE := "Exile it"


## Is [param choice] this question?
static func is_question(choice: PlayerChoice) -> bool:
	return choice != null and choice.kind == PlayerChoice.Kind.OPTION \
		and choice.prompt.begins_with(_HEAD) and choice.prompt.ends_with(_TAIL) \
		and choice.options.size() == 2 and String(choice.options[1]) == TO_EXILE \
		and (String(choice.options[0]) == TO_HAND or String(choice.options[0]) == TO_LIBRARY)


## The line of [param inst]'s own "if this would die" replacement, or ""
## when it has none (or lost it: face down, CR 708.2; silenced).
static func own_line(inst: CardInstance) -> String:
	if inst == null or inst.face_down or inst.cur_abilities_silenced:
		return ""
	if inst.data.dies_returns_to_hand:
		return TO_HAND
	if inst.data.dies_to_library_top:
		return TO_LIBRARY
	return ""


## Would an exile replacement apply to [param inst]'s death too?
static func exile_applies(game: MtgGame, inst: CardInstance) -> bool:
	return inst.exile_instead_of_dying or game._graveyard_becomes_exile(inst)


## THE CHOICE, as [param inst] would die (CR 616.1): true when its own
## replacement applies — it has one, and either nothing else applies or its
## controller chose it — false when it has none or the exile was chosen.
## Asks only when both apply.
static func keeps_card(game: MtgGame, inst: CardInstance) -> bool:
	var own := own_line(inst)
	if own == "":
		return false
	if not exile_applies(game, inst):
		return true
	var pid := inst.controller_id
	if pid < 0 or pid >= game.agents.size():
		return true
	var labels: Array[String] = [own, TO_EXILE]
	# Outside a resolution the question wears the creature's own name: a
	# held moment parks the answer under it ([RegenerationHold]).
	var outer_turn := game._turn_source
	if game.current_resolution_source() == "":
		game._turn_source = inst.data.card_name
	var pick: int = game.agents[pid].choose_option(game, pid, labels,
		PROMPT % inst.data.card_name, 0)
	game._turn_source = outer_turn
	return pick != 1


## The names of the creatures whose death right now would put the question
## to a seat that wants to be asked — the holds' cheap gate. With
## [param lethal_only], only a creature a state-based sweep can kill (damage
## marked, or toughness 0 or less). Empty on nearly every board.
static func asked_names(game: MtgGame, lethal_only := false) -> Array[String]:
	var out: Array[String] = []
	if not game.interactive_choices or game.is_probing():
		return out
	for inst in game.all_battlefield():
		if own_line(inst) == "" or not exile_applies(game, inst):
			continue
		if lethal_only and inst.damage <= 0 and inst.cur_toughness > 0:
			continue
		var pid := inst.controller_id
		if pid < 0 or pid >= game.agents.size() or not game.agents[pid].wants_to_be_asked():
			continue
		if not out.has(inst.data.card_name):
			out.append(inst.data.card_name)
	return out
