class_name DamageOrderHold
extends RefCounted
## THE HOLD ON "WHICH APPLIES FIRST" OUTSIDE A RESOLUTION — the CR 616.1
## damage-order question ([method MtgGame._c2o_ask_player] /
## [method MtgGame._c2o_ask_creature]) put to a person's seat where no
## stack item is resolving (campaign 2026-12-09 r, fask R1; the ROADMAP row
## "The damage-order question during combat damage").
##
## Under the modern answer of `RulesOptions.damage_effects_fixed_order` the
## affected player, or the affected creature's controller, chooses which of
## two or more replacement or prevention effects applies first. Inside a
## resolution the pre-flight holds that question. Two moments deal damage
## with no resolution around them:
## - the combat damage steps, first strike and regular
##   ([method MtgGame._finish_combat_damage], pending action
##   `combat_damage`), and
## - the 1997 damage prevention step as it closes and its waiting packets
##   land ([method MtgGame._land_pending_damage], pending action
##   `damage_landing`) — under the 1997 prevention fork with the order fork
##   on its modern answer, a Custom table.
## Each is held the way [RegenerationHold] holds the shield question there
## (and the draw step its replacements): the part that deals the damage is
## run once over a [GameSnapshot] with the answers given so far parked on
## the seats, its questions noted, everything put back; the first one a
## person's seat has not answered holds the duel on
## [member MtgGame.awaiting_choice], and [method MtgGame.answer_choice]
## parks the answer and comes back. Once none is left the real run serves
## them and the damage is dealt exactly once. Several victims are asked one
## after another, in the order the step deals to them.
##
## THE SHIELD QUESTION RIDES THE SAME PROBE. A combat damage step may ask
## both — the order for its damage, then "Which regeneration shield?" for a
## creature it kills — and the counters of one question cycle pair the
## n-th question with the n-th answer, so when the order may be asked this
## one probe counts both families (and the modern legend rule's, which the
## sweep may ask too); when it may not, the step is [RegenerationHold]'s
## alone, exactly as before.
##
## Computer seats answer as they always did: nothing is probed unless a
## seat that wants to be asked could be ([method _gates_open]). No state of
## its own: the questions wear the damage source's name
## ([member MtgGame._turn_source]), the answers ride the seat's mailbox and
## the cost hold's counters.

## The words every damage-order question begins with
## ([method MtgGame._c2o_prompt]).
const HEAD := "Which applies first to the "


## Is [param choice] the CR 616.1 damage-order question?
static func is_question(choice: PlayerChoice) -> bool:
	return choice != null and choice.kind == PlayerChoice.Kind.OPTION \
		and choice.prompt.begins_with(HEAD) and choice.prompt.ends_with("?")


## Could a damage-order question reach a person's seat right now at all?
## The modern answer of the fork, interactive questions, no probe or held
## question, and a seat that wants to be asked.
static func _gates_open(game: MtgGame) -> bool:
	if game.rules.damage_effects_fixed_order or not game.interactive_choices \
			or game.is_probing() or game.awaiting_choice != null:
		return false
	for agent in game.agents:
		if agent != null and agent.wants_to_be_asked():
			return true
	return false


## Could the combat damage step about to land ask the order of a person?
## Cheap: a replacement or prevention effect on a target of one of the
## step's packets ([method MtgGame._has_damage_gates] /
## [method MtgGame._has_creature_damage_gates]) — a redirection is such an
## effect on the first target, so damage that would be sent on is covered.
## Nearly every combat has none, and is never probed.
static func combat_may_ask(game: MtgGame) -> bool:
	if not _gates_open(game):
		return false
	for i in game._damage_requests.size():
		var request: Dictionary = game._damage_requests[i]
		var source: CardInstance = request.get("source")
		if source == null:
			continue
		var packet := DamagePacket.new()
		packet.source = source
		packet.is_combat = true
		var defender := int(request.get("defender", -1))
		if defender >= 0 and defender < game.players.size() \
				and game._has_damage_gates(game.players[defender], source, packet):
			return true
		var ids: Array = (request.get("targets", []) as Array).duplicate()
		if i < game._damage_splits.size() and game._damage_splits[i] is Dictionary:
			ids.append_array((game._damage_splits[i] as Dictionary).keys())
		for id in ids:
			if int(id) == MtgGame.DAMAGE_TO_PLAYER:
				continue
			var victim := game.find_instance(int(id))
			if victim != null and victim.zone == Mtg.Zone.BATTLEFIELD \
					and game._has_creature_damage_gates(victim, source, packet):
				return true
	return false


## Could the prevention step's waiting packets ask the order of a person as
## they land? The same test over [member MtgGame.damage_pending].
static func landing_may_ask(game: MtgGame) -> bool:
	if not _gates_open(game):
		return false
	for packet in game.damage_pending:
		if packet == null or packet.source == null or packet.target == null:
			continue
		if packet.target.is_player:
			var pid := packet.target.player_id
			if pid >= 0 and pid < game.players.size() \
					and game._has_damage_gates(game.players[pid], packet.source, packet):
				return true
		else:
			var victim := game.find_instance(packet.target.instance_id)
			if victim != null and victim.zone == Mtg.Zone.BATTLEFIELD \
					and game._has_creature_damage_gates(victim, packet.source, packet):
				return true
	return false


## HOLD the game on the next unanswered damage-order (or shield, or legend)
## question [param run] would ask — true when it did, and the caller then
## does nothing more: [param action] is the pending action answer_choice
## re-issues. False when nothing is asked, every question is answered (the
## real run serves them), or — the liveness check — an answer the player
## gave was not served (asking again could never consume it; the default
## answers and is ledgered). [RegenerationHold.hold]'s shape, counting the
## order questions as well.
static func hold(game: MtgGame, run: Callable, action: Dictionary) -> bool:
	if not game.interactive_choices or game.is_probing() or game.awaiting_choice != null:
		return false
	var snapshot := GameSnapshot.take(game)
	var outer_choices := game._resolving_choices
	game._probing = true
	game._probe_information = []
	game._resolving_choices = []
	run.call()
	var asked: Array = game._resolving_choices.duplicate()
	game._probing = false
	game._probe_information = []
	snapshot.restore()
	game._resolving_choices = outer_choices
	var answered := 0
	var open_question: PlayerChoice = null
	for entry in asked:
		var choice: PlayerChoice = entry
		if not is_question(choice) and choice.prompt != RegenerationHold.PROMPT \
				and not LegendRule.is_question(choice) and not DyingReplacements.is_question(choice):
			continue
		if choice.answered_by_player:
			answered += 1
		elif open_question == null and choice.pid >= 0 and choice.pid < game.agents.size() \
				and game.agents[choice.pid].wants_to_be_asked() \
				and game.agents[choice.pid].can_answer(choice):
			open_question = choice
	if open_question == null or answered < game._cost_answers:
		return false
	game.awaiting_choice = open_question
	game._pending_action = action
	game._emit_state()
	return true


## The names the combat damage step's order questions wear: the sources of
## the damage about to land. Taken before the real run, for [method settle].
static func source_names(game: MtgGame) -> Array[String]:
	var out: Array[String] = []
	for request in game._damage_requests:
		var source: CardInstance = (request as Dictionary).get("source")
		if source != null and not out.has(source.data.card_name):
			out.append(source.data.card_name)
	return out


## The same for the prevention step's [param packets] as they land.
static func packet_names(packets: Array) -> Array[String]:
	var out: Array[String] = []
	for entry in packets:
		var packet := entry as DamagePacket
		if packet != null and packet.source != null \
				and not out.has(packet.source.data.card_name):
			out.append(packet.source.data.card_name)
	return out


## The real run is over: an answer it did not take must not wait in a
## mailbox for another question of the same name ([param names] is what
## [method source_names] returned before the run). The counters are the
## caller's to settle ([RegenerationHold.settle] does, after this).
static func settle(game: MtgGame, names: Array[String]) -> void:
	if game._cost_answers <= 0:
		return
	for agent in game.agents:
		for card_name in names:
			agent.end_resolution(card_name)
