extends RefCounted
## THE DOOM ON THE STACK (AI campaign 2026-12-10, fdoom;
## [member AiProfile.answers_dooms]). Under the modern answer of
## RulesOptions.delayed_effects_at_once, "destroy that creature at end of
## combat" (Cockatrice, Thicket Basilisk), "destroy it at the beginning of
## the next end step" (Berserk, Stone Giant, Siren's Call) and "sacrifice it
## at the beginning of the next end step" (Dragon Whelp, Sneak Attack) are
## delayed triggers on the stack (CR 603.7) — and the response code read a
## stack item only through its effects and its targets, of which such a
## trigger has neither. So the computer never raised the shield its own
## combat maths had counted on ([method AiPlayer._dies_to] reads a
## regenerator as living through the gaze) and let the Drudge Skeletons die
## with the Swamp untapped.
##
## THE READING, NOT A PLANNER. [method read] turns the trigger into what
## [method AiPlayer._save_from_the_stack] already answers a Terror with: an
## [EffectIntent] that removes — one a regeneration shield answers when the
## trigger destroys (CR 701.15), none when it sacrifices (CR 701.17) — and
## the objects it names as the "targets". The shield, the regeneration
## instant and the bounce are that function's own. What is left for a
## permanent nothing saves is f-sac's (campaign 2026-10-13): its last use
## ([method AiPlayer._try_activate] at the sink, on the doomed permanent's
## own abilities) and the outlet that eats it ([method spend]), with the
## doomed body priced at nothing ([method lost_anyway], read by [method
## AiPlayer._own_value]) so the cost's pick and the scorer's price agree.
##
## THE 1997 ANSWER. There the pools run at once as their step begins and
## nobody receives priority first (Duel.hlp, Combat: "Any effects that
## happen at end of combat take place. Neither player can do anything
## during this step"), and no regeneration window opens for a doom: the
## shield must already be up. So [method shield_ahead], in the combat
## damage step — the last priority before the end of combat, and a shield
## lasts until the turn's cleanup, past the end step too — raises it on
## each creature of ours a pool will destroy ([method
## MtgGame.pool_doom_of]). The combat maths had counted on exactly that
## shield ([method AiPlayer._dies_to]'s gaze reads [method
## AiPlayer._shieldable]). Under the closed combat window
## (RulesOptions.no_window_after_combat_damage, the bug campaign of
## 2026-12-16) that step has no priority either: the shield comes in the
## declare blockers step, blocks made, under either answer, and a body the
## combat damage destroys too gets a second one.
##
## Public information only: the stack, the objects its line names, the
## pools' announced dooms, our own board and hand.


## [param item] as a doom: `{intent, refs, victims, sacrifice}` — the
## intent a destroy (or a sacrifice) reads as, the objects it names as
## [TargetRef]s and as instances, and whether it sacrifices — or `{}` when
## the item is no doom trigger ([method MtgGame.delayed_doom]).
static func read(g: MtgGame, item: StackItem) -> Dictionary:
	var doom: Dictionary = g.delayed_doom(item)
	if doom.is_empty():
		return {}
	var intent := EffectIntent.new()
	intent.removes = true
	intent.removal_ignores_regeneration = bool(doom["sacrifice"])
	var refs: Array[TargetRef] = []
	for victim: CardInstance in doom["victims"]:
		refs.append(TargetRef.card(victim))
	return {"intent": intent, "refs": refs, "victims": doom["victims"],
		"sacrifice": bool(doom["sacrifice"])}


## Is [param inst] (ours) taken by a doom trigger waiting on the stack
## whatever we do — a sacrifice, a destruction it cannot be regenerated
## from, or one no shield of ours and no bounce in hand can reach? Then it
## is worth nothing to keep ([method AiPlayer._own_value]), the way f-sac's
## permanent under its waiting sacrifice clause is. Only the STRUCTURE of a
## shield is asked here (an effect that would shield it), never its mana:
## the price reader must not plan a payment it is itself part of.
static func lost_anyway(g: MtgGame, pilot, inst: CardInstance) -> bool:
	if g.stack.is_empty() or inst == null or inst.controller_id != pilot.pid:
		return false
	for item in g.stack:
		if item.kind != Mtg.StackKind.TRIGGER or not item.delayed.has("doom"):
			continue
		var doom: Dictionary = g.delayed_doom(item)
		if doom.is_empty() or not (doom["victims"] as Array).has(inst):
			continue
		if not bool(doom["sacrifice"]) and _shield_reaches(g, pilot, inst):
			continue
		if _bounce_reaches(g, pilot, inst):
			continue
		return true
	return false


## THE CURSE IT WEARS (found in the Lab, Troll Shaman v Centaur Shaman,
## seed 1906): a save keeps THEIR Auras on the creature too, and Wanderlust
## or Warp Artifact deals its damage to us at every one of our upkeeps; let
## the doom take the creature and they go with it (CR 704.5m). Saved at
## five life, a Dancing Scimitar kept two such Auras and lost the game it
## won without the save. So no shield is raised while the damage their
## Auras on it deal us at our NEXT upkeep — the one beat that is certain —
## priced at the reaper's rate for a point of our life ([method
## AiPlayer._life_price]), is worth the creature or more ([method
## Evaluator.permanent_value]). A bounce still answers: it sheds the Auras.
static func curse_outweighs(g: MtgGame, pilot, victim: CardInstance) -> bool:
	var toll := _curse_toll(g, pilot, victim)
	if toll <= 0:
		return false
	return float(toll) * float(pilot._life_price(g.players[pilot.pid].life)) \
		>= Evaluator.permanent_value(victim, pilot.profile)


## The damage the opponents' Auras on [param victim] deal us at our next
## upkeep, read off each Aura's own upkeep line ("…deals N damage to that
## player", the enchanted permanent's controller) with the line's own
## condition put to a probe of our upkeep. 0 for nearly every creature.
static func _curse_toll(g: MtgGame, pilot, victim: CardInstance) -> int:
	var total := 0
	var rx: RegEx = null
	for id in victim.attachments:
		var aura := g.find_instance(id)
		if aura == null or aura.zone != Mtg.Zone.BATTLEFIELD or aura.controller_id == pilot.pid:
			continue
		for trig: TriggeredAbility in aura.cur_triggered_abilities:
			if trig.event_type != Mtg.EventType.UPKEEP_START:
				continue
			if trig.condition.is_valid() and not trig.condition.call(g, aura,
					GameEvent.new(trig.event_type, {"player": pilot.pid})):
				continue
			if rx == null:   # compiled per call: no lazy static shared by Lab threads
				rx = RegEx.new()
				rx.compile("deals (\\d+) damage to (that player|you|its controller|enchanted \\w+'s controller)")
			var m := rx.search(trig.text.to_lower())
			if m != null:
				total += int(m.get_string(1))
	return total


## Could a regeneration shield take [param inst] out of a destruction: one
## already up or on its way, or an ability of ours or an instant in hand
## whose effect would shield it.
static func _shield_reaches(g: MtgGame, pilot, inst: CardInstance) -> bool:
	if inst.regeneration_banned_this_turn or curse_outweighs(g, pilot, inst):
		return false
	if inst.regeneration_shields > 0 or pilot._shield_pending(g, inst):
		return true
	for source in g.players[pilot.pid].battlefield:
		for ability: ActivatedAbility in source.cur_activated_abilities:
			if pilot._effects_regenerate(g, ability.effects, inst, source):
				return true
	for card in g.players[pilot.pid].hand:
		if card.is_type(Mtg.CardType.INSTANT) \
				and pilot._effects_regenerate(g, card.data.spell_effects, inst, card):
			return true
	return false


## Would [method AiPlayer._save_from_the_stack]'s bounce take [param inst]
## home: a creature worth a bounce card, a bounce in hand that reaches it.
static func _bounce_reaches(g: MtgGame, pilot, inst: CardInstance) -> bool:
	return inst.is_creature() and not inst.is_token \
		and Evaluator.permanent_value(inst, pilot.profile) >= 5.0 \
		and pilot._find_bounce_for(g, inst) != null


## What is left to do for [param victims] (the doom's objects) once
## nothing saved them: per permanent of ours that is lost anyway, most
## valuable first, its own last use (f-sac's [method
## AiPlayer._c2s_last_use] reading: an activation whose effect outlasts it)
## and then an outlet of ours whose sacrifice cost may eat it (the outlet's
## price reads the doomed body at nothing). "" when there is none.
static func spend(g: MtgGame, pilot, victims: Array) -> String:
	var mine: Array[CardInstance] = []
	for victim: CardInstance in victims:
		if victim.controller_id == pilot.pid and g.is_present(victim) \
				and lost_anyway(g, pilot, victim):
			mine.append(victim)
	mine.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var va := Evaluator.permanent_value(a, pilot.profile)
		var vb := Evaluator.permanent_value(b, pilot.profile)
		return a.id < b.id if is_equal_approx(va, vb) else va > vb)
	for victim in mine:
		var last: String = pilot._try_activate(g, AiPlayer.Moment.SINK, victim)
		if last != "":
			return last
		for outlet in g.players[pilot.pid].battlefield:
			if outlet == victim or not _eats(outlet, victim):
				continue
			var fed: String = pilot._try_activate(g, AiPlayer.Moment.SINK, outlet)
			if fed != "":
				return fed
	return ""


## Under the 1997 answer, in the combat damage step: a regeneration shield
## on the most valuable creature of ours a doom pool will destroy as its
## step begins ([method AiPlayer._shield], an ability), one a call; "" when
## none needs one or none can be paid for. Under the closed combat window,
## in the declare blockers step (see the class doc).
static func shield_ahead(g: MtgGame, pilot) -> String:
	if not g.stack.is_empty():
		return ""
	# THE CLOSED WINDOW (the bug campaign of 2026-12-16, hai-3): with
	# RulesOptions.no_window_after_combat_damage on, nobody receives priority
	# in the combat damage step nor at end of combat (MtgGame.
	# _combat_window_closed), so the last priority before the pool is the
	# declare blockers step, blocks made — under the modern answer too, whose
	# end-of-combat trigger then resolves unanswered. The window open, the
	# 1997 answer's combat damage step, as it always was.
	var closed: bool = g.rules.no_window_after_combat_damage
	if closed:
		if g.current_step() != Mtg.Step.DECLARE_BLOCKERS or g.awaiting_blockers:
			return ""
	elif not g.rules.delayed_effects_at_once or g.current_step() != Mtg.Step.COMBAT_DAMAGE:
		return ""
	var doomed: Array[CardInstance] = []
	for inst in g.players[pilot.pid].battlefield:
		if not inst.is_creature() or inst.regeneration_banned_this_turn \
				or pilot._shield_pending(g, inst):
			continue
		# Ahead of the combat damage, a body that damage destroys as well
		# needs a second shield: the first goes to that destruction.
		var needed := 1
		if closed and pilot._dies_in_combat(g, inst):
			needed = 2
		if inst.regeneration_shields >= needed:
			continue
		var doom: Dictionary = g.pool_doom_of(inst)
		if doom.is_empty() or bool(doom["sacrifice"]) or curse_outweighs(g, pilot, inst):
			continue
		# The modern answer's end-step doom is a trigger of the end step,
		# which has its priority (AiPlayer._save_from_the_stack answers it).
		if not g.rules.delayed_effects_at_once and String(doom["at"]) != "combat":
			continue
		doomed.append(inst)
	doomed.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var va := Evaluator.permanent_value(a, pilot.profile)
		var vb := Evaluator.permanent_value(b, pilot.profile)
		return a.id < b.id if is_equal_approx(va, vb) else va > vb)
	for inst in doomed:
		var shielded: String = pilot._shield(g, inst)
		if shielded != "":
			return shielded
	return ""


## Does one of [param outlet]'s abilities sacrifice a permanent [param
## victim] may be ("Sacrifice a creature:", "Sacrifice an artifact:")?
static func _eats(outlet: CardInstance, victim: CardInstance) -> bool:
	for ability: ActivatedAbility in outlet.cur_activated_abilities:
		if ability.sacrifice_filter.is_valid() and ability.sacrifice_filter.call(victim):
			return true
	return false
