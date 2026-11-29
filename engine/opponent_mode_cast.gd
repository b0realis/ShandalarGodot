class_name OpponentModeCast
extends RefCounted
## THE CASTER'S TARGETS AFTER AN OPPONENT'S MODE — "An opponent chooses
## one — … • You destroy up to two target creatures that player controls"
## (Fatal Lore).
##
## The mode of such a spell is the opponent's, chosen as the spell is cast
## ([member CardData.opponent_modes], CR 601.2b). A mode may then have
## targets, and those are the CASTER's, chosen next in the same
## announcement (CR 601.2c) — after the mode, so they cannot be handed to
## [method MtgGame.cast_spell] up front. A card that needs this gives the
## effects of each mode in [member CardData.opponent_mode_effects]; once the
## mode is known cast_spell asks the caster for the targets of that mode's
## effects here, as held questions of the cast (the cost hold: nothing is
## paid or moved while they are open, and [method MtgGame.cancel_choice]
## withdraws the cast), and the stack item carries the mode's effects and
## the picks as its real targets — announced, pinned, judged again on
## resolution, copied with the spell.
##
## The card's own [member CardData.spell_effects] stay untargeted: that is
## what a front end and the computer read before the cast (no target is
## theirs to supply), and what resolves for a spell that was never cast.
## A computer caster answers through [method DecisionAgent.choose_card].
##
## Limits, by design: a mode's targets are cards ("up to N", so no mode
## makes the cast illegal once the opponent has chosen), and such a card
## has no targets outside its modes.

## The effects a spell of [param data] resolves with under the opponent's
## [param mode], or [] when the card gives none (every other card).
static func effects_for(data: CardData, mode: int) -> Array:
	if mode < 0 or data == null or data.opponent_mode_effects.is_empty():
		return []
	var effects: Array = data.opponent_mode_effects.get(mode, [])
	return effects


## The same for a spell on the stack, read off its item (a copy has the
## original's cost record, CR 707.10).
static func item_effects(item: StackItem) -> Array:
	if item == null or item.card == null or item.kind != Mtg.StackKind.SPELL:
		return []
	return effects_for(item.card.data, int(item.cost_paid.get("_opponent_mode", -1)))


## The target specs of [param effects], one per targeting effect.
static func specs_of(effects: Array) -> Array[TargetSpec]:
	var specs: Array[TargetSpec] = []
	for effect in effects:
		if effect.target_spec != null:
			specs.append(effect.target_spec)
	return specs


## The target specs of the spell [param item] as it stands on the stack:
## its opponent-chosen mode's when it has one, else [param printed].
static func item_specs(item: StackItem, printed: Array[TargetSpec]) -> Array[TargetSpec]:
	var effects := item_effects(item)
	return printed if effects.is_empty() else specs_of(effects)


## Ask [param pid], who is casting [param inst], for the targets of
## [param effects]. Returns one group of refs per targeting effect — or
## null when the cast is now HELD on one of the questions
## ([param action] is the cast, re-issued with each answer). A pick past
## an effect's minimum may be declined ("up to").
static func choose_targets(game: MtgGame, pid: int, inst: CardInstance,
		effects: Array, x_value: int, action: Dictionary) -> Variant:
	var groups: Array = []
	var earlier: Array = []
	var card_name := inst.data.card_name
	for effect in effects:
		var spec: TargetSpec = effect.target_spec
		if spec == null:
			continue
		var span: Vector2i = effect.target_range(x_value)
		var group: Array = []
		while span.y < 0 or group.size() < span.y:
			# Judged from the caster's seat (CR 110.2, as cast_spell does
			# for an opponent's own target).
			var owner_seat := game._propose_caster(inst, pid)
			var refs: Array[TargetRef] = spec.legal_targets(game, inst, earlier)
			game._withdraw_caster(inst, owner_seat)
			var cards: Array[CardInstance] = []
			for ref in refs:
				if ref.is_player or ref.is_damage or ref.is_ability:
					continue
				var taken := false
				for chosen in group:
					if chosen.same_object(ref):
						taken = true
						break
				var card := game.find_instance(ref.instance_id)
				if not taken and card != null:
					cards.append(card)
			if cards.is_empty():
				break
			var optional := group.size() >= span.x
			var prompt := "%s: Select %s (%d%s%s)." % [card_name, spec.description,
				group.size() + 1,
				" of up to %d" % span.y if span.y >= 0 and span.y != span.x else "",
				", optional" if optional else ""]
			var question := game._turn_question(pid, card_name,
				PlayerChoice.Kind.CARD, prompt)
			question.candidates = cards
			question.optional = optional
			question.hint = cards[0]
			# Only a seat that can be held is counted by the cost hold
			# (as for the opponent's mode in cast_spell).
			if game.agents[pid].wants_to_be_asked() and game.agents[pid].can_answer(question) \
					and game._hold_cost_choice(question, action):
				return null
			var outer := game._turn_source
			game._turn_source = card_name
			var picked := game.agents[pid].choose_card(game, pid, cards, prompt, optional)
			game._turn_source = outer
			if picked == null or not cards.has(picked):
				if optional:
					break
				picked = cards[0]
			group.append(TargetRef.card(picked))
		groups.append(group)
		earlier.append_array(group)
	return groups
