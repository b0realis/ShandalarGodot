class_name RegenerationHold
extends RefCounted
## THE HOLD ON DEATHS BY LETHAL DAMAGE — "Which regeneration shield?"
## (CR 616.1) for a human seat when no stack item is resolving.
##
## [method MtgGame.destroy] asks the creature's controller which shield a
## destruction uses when the shields differ (Soldevi Sentry's draw, a
## "regenerates this way" rider: Matopi Golem, Debt of Loyalty, Skeleton
## Scavengers). Inside a stack resolution the pre-flight holds that
## question for a human seat. Lethal COMBAT damage is no resolution: the
## damage step deals its damage and the state-based check destroys, in one
## synchronous call. So the step is held the way the draw step is
## ([method MtgGame._hold_draw_step]): the part of it that deals the damage
## and sweeps is run once over a [GameSnapshot] with the answers given so
## far parked on the seat, its questions noted, everything put back. The
## first shield question the seat has not answered is held on
## [member MtgGame.awaiting_choice] with a pending action that
## [method MtgGame.answer_choice] re-issues; once none is left the real run
## serves the answers, and the step's damage is dealt exactly once.
##
## Three places use it: the combat damage step
## ([method MtgGame._finish_combat_damage]) and, under the 1997 damage
## prevention fork, the two moments its deferred deaths happen
## ([method MtgGame._finish_damage_deaths]).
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
	var out: Array[String] = []
	if not game.interactive_choices or game.is_probing():
		return out
	for inst in game.all_battlefield():
		if inst.regeneration_shields < 2 or inst.regeneration_draws.is_empty():
			continue
		var pid := inst.controller_id
		if pid < 0 or pid >= game.agents.size() or not game.agents[pid].wants_to_be_asked():
			continue
		if game._regeneration_shields_alike(inst):
			continue
		if not out.has(inst.data.card_name):
			out.append(inst.data.card_name)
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
		if choice.prompt != PROMPT:
			continue   # every other question is answered as it always was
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
