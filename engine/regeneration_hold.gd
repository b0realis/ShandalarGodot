class_name RegenerationHold
extends RefCounted
## THE HOLD ON DESTRUCTIONS NO RESOLUTION MAKES — "Which regeneration
## shield?" (CR 616.1) for a human seat when no stack item is resolving.
##
## [method MtgGame.destroy] asks the creature's controller which shield a
## destruction uses when the shields differ (Soldevi Sentry's draw, a
## "regenerates this way" rider: Matopi Golem, Debt of Loyalty, Skeleton
## Scavengers). Inside a stack resolution the pre-flight holds that
## question for a human seat. The moments below are no resolution: a
## turn-based action or a state-based sweep destroys in one synchronous
## call. So each is held the way the draw step is
## ([method MtgGame._hold_draw_step]): the part of it that destroys is run
## once over a [GameSnapshot] with the answers given so far parked on the
## seat, its questions noted, everything put back. The first shield
## question the seat has not answered is held on
## [member MtgGame.awaiting_choice] with a pending action that
## [method MtgGame.answer_choice] re-issues; once none is left the real run
## serves the answers, and the moment happens exactly once.
##
## Where it is used ([method hold]):
## - the combat damage step ([method MtgGame._finish_combat_damage]) and,
##   under the 1997 damage prevention fork, the two moments its deferred
##   deaths happen ([method MtgGame._finish_damage_deaths]);
## - under the 1997 answer of RulesOptions.delayed_effects_at_once, the
##   end-of-combat step's pools — Cockatrice's gaze and what ends with the
##   combat ([method MtgGame._end_of_combat_turn_action], pending action
##   `end_of_combat`);
## - and, under the same answer, the end step's pools — "destroy it at the
##   beginning of the next end step", then the delayed tokens and actions
##   ([method MtgGame._end_step_turn_action], pending action `end_step`).
##   Under the modern answer those pools are delayed triggers that RESOLVE
##   ([method MtgGame._stack_end_step_pools]), so the pre-flight holds the
##   question like any resolution's.
## And [method hold_sweep], the state-based sweep as a player would
## receive priority (CR 704.3; pending action `sweep`): lethal damage a
## cost left (Spike Feeder's counter, swept by
## [method MtgGame._resume_priority]), a mana ability's cost (Workhorse's
## counter, [method MtgGame.tap_for_mana]) or a toughness that ended
## (an "until end of combat" bonus, [method MtgGame._open_priority]).
## The same sweep holds THE MODERN LEGEND RULE's question (CR 704.5j,
## "Keep which Tolarian Academy?" — [LegendRule], under
## RulesOptions.modern_legend_rule): at those three moments and at the end
## of a land play ([method MtgGame._after_land_drop], `{"at": "land"}`).
## Every moment here also holds a dying creature's CR 616.1 question, its
## own replacement or an exile ("Which replacement applies to Firestorm
## Phoenix first?" — [DyingReplacements], campaign 2026-12-10): its names
## join the gate and its question the probe's count.
##
## NOT held: a cost whose own helper sweeps HALFWAY through the payment —
## a counter put with [method MtgGame.add_counters] (Wall of Roots' -0/-1),
## life paid with [method MtgGame.adjust_life] (Serra Avatar's toughness),
## a permanent returned or exiled as a cost — and the mana burn at a step
## boundary. No moment there can be re-issued without re-paying; the
## seat's default answers, on the ledger, as before.
##
## No state of its own: the questions wear the dying creature's name
## ([method MtgGame.destroy] scopes them), the answers ride the seat's
## mailbox and the cost hold's counters, as a land's entry payment's do.

## The question [method MtgGame.destroy] asks.
const PROMPT := "Which regeneration shield?"


## The names of the creatures whose destruction right now would put the
## question to a seat that wants to be asked: two or more shields that
## differ. Empty on nearly every board, and then nothing is probed.
static func names(game: MtgGame) -> Array[String]:
	return _shielded(game, false)


## [method names], narrowed to the creatures with damage marked
## ([param damaged_only]) — the only ones a state-based sweep can destroy
## (CR 704.5g; the sweep deals no damage itself).
static func _shielded(game: MtgGame, damaged_only: bool) -> Array[String]:
	var out: Array[String] = []
	if not game.interactive_choices or game.is_probing():
		return out
	for inst in game.all_battlefield():
		if inst.regeneration_shields < 2 or inst.regeneration_draws.is_empty():
			continue
		if damaged_only and inst.damage <= 0:
			continue
		var pid := inst.controller_id
		if pid < 0 or pid >= game.agents.size() or not game.agents[pid].wants_to_be_asked():
			continue
		if game._regeneration_shields_alike(inst):
			continue
		if not out.has(inst.data.card_name):
			out.append(inst.data.card_name)
	# The same moments hold a dying creature's CR 616.1 question — its own
	# replacement or an exile ([DyingReplacements], campaign 2026-12-10).
	for card_name in DyingReplacements.asked_names(game, damaged_only):
		if not out.has(card_name):
			out.append(card_name)
	return out


## HOLD the game on the next unanswered shield question [param run] would
## ask — true when it did, and the caller then does nothing more:
## [param action] is the pending action answer_choice re-issues. False
## when nothing is asked, every question is answered (the real run serves
## them), or — the liveness check — an answer the player gave was not
## served (asking again could never consume it; the default answers and is
## ledgered).
static func hold(game: MtgGame, run: Callable, action: Dictionary) -> bool:
	if not game.interactive_choices or game._probing or game.awaiting_choice != null:
		return false
	var found := _probe(game, run)
	var open_question: PlayerChoice = found["open"]
	if open_question == null or int(found["answered"]) < game._cost_answers:
		return false
	_hold_on(game, open_question, action)
	return true


## THE SWEEP AS A PLAYER WOULD RECEIVE PRIORITY (CR 704.3): HOLD it when it
## would destroy a human seat's damaged creature whose shields differ —
## true when it did, and the caller does nothing more ([param action] is
## re-issued, `{"kind": "sweep", "at": ...}`). False otherwise, and the
## caller sweeps as before.
##
## Unlike [method hold] it starts no question cycle of its own until it
## finds a question: the sweep sits in front of the trigger-target hold
## ([method MtgGame._hold_trigger_targets]), whose replay comes through the
## same door with its own answers counted, and a sweep that asks nothing
## must leave those counters as they are. Never while an engine payment, a
## resolution or a frozen stack is in progress (their sweeps belong to the
## action around them), nor while the check is deferred.
static func hold_sweep(game: MtgGame, action: Dictionary) -> bool:
	if not game.interactive_choices or game._probing or game.awaiting_choice != null \
			or game.game_over or game._engine_paying > 0 or game._resolving_item != null \
			or game._stack_frozen or game._defer_state_based_actions \
			or game._resolution_sba_hold > 0 or game._depart_hold > 0:
		return false
	var shielded := _shielded(game, true)
	# The modern legend rule's names ([LegendRule]): a human seat that
	# controls two or more legends of one name is asked which to keep.
	shielded.append_array(LegendRule.asked_names(game))
	if shielded.is_empty():
		return false
	var found := _probe(game, game.check_state_based_actions)
	var answered := int(found["answered"])
	var open_question: PlayerChoice = found["open"]
	if answered == 0:
		if open_question == null:
			return false   # the sweep asks nothing: nothing is touched
		if game._replaying_cost and game._cost_answers > 0:
			return false   # another action's answers are mid-replay: never disturbed
		# A fresh cycle: counters still standing belong to an action that is
		# complete (the answers to the cost of the ability just activated).
		game._cost_answers = 0
		game._cost_values.clear()
		_hold_on(game, open_question, action)
		return true
	if open_question != null and answered >= game._cost_answers:
		_hold_on(game, open_question, action)
		return true
	# Every answer is in hand (or one went unserved — the liveness check):
	# the real sweep serves them now, and what it did not take leaves the
	# mailbox. The caller's own sweep then finds nothing left to do.
	game.check_state_based_actions()
	settle(game, shielded)
	return false


## Run [param run] once over a snapshot as a probe, put everything back,
## and tell what it asked: `answered` (shield questions the seat's parked
## answers served) and `open` (the first one a seat that wants to be asked
## could answer and has not, or null). Every other question is answered as
## it always was.
static func _probe(game: MtgGame, run: Callable) -> Dictionary:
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
		if choice.prompt != PROMPT and not LegendRule.is_question(choice) \
				and not DyingReplacements.is_question(choice):
			continue
		if choice.answered_by_player:
			answered += 1
		elif open_question == null and choice.pid >= 0 and choice.pid < game.agents.size() \
				and game.agents[choice.pid].wants_to_be_asked() \
				and game.agents[choice.pid].can_answer(choice):
			open_question = choice
	return {"answered": answered, "open": open_question}


static func _hold_on(game: MtgGame, question: PlayerChoice, action: Dictionary) -> void:
	game.awaiting_choice = question
	game._pending_action = action
	game._emit_state()


## The real run is over: an answer it did not take must not wait in a
## mailbox for another creature of the same name ([param shielded] is
## what [method names] returned before the run).
static func settle(game: MtgGame, shielded: Array[String]) -> void:
	if game._cost_answers <= 0:
		return
	for agent in game.agents:
		for card_name in shielded:
			agent.end_resolution(card_name)
	game._cost_answers = 0
	game._cost_values.clear()
