class_name Subgame
extends RefCounted
## A MAGIC SUBGAME (CR 726) — Shahrazad: "Players play a Magic subgame,
## using their libraries as their decks. Each player who doesn't win the
## subgame loses half their life, rounded up."
##
## A SECOND [MtgGame], NOT A PUSHED STATE. The main game (the PARENT) is
## left exactly as it stands, in the middle of the resolution that started
## the subgame; the subgame (the CHILD) is a new game of its own: new
## zones, 20 life, its own turn count, stack, log and signals. Nothing
## listens to the child's [signal MtgGame.game_ended] unless a host
## connects it, so its end is no duel's end: no ante, no result, no
## statistics. The child holds no reference to its parent, so a rewind
## point taken inside the subgame ([GameSnapshot]) walks the subgame only;
## this object is not game state and is never walked.
##
## WHAT MOVES (CR 726.1): each seat's main-game LIBRARY and nothing else.
## The parent's own [CardInstance]s are PARKED here and the child is dealt
## fresh instances of the same cards, so nothing the subgame does to a
## card — counters, a changed owner, a token, a copy — can reach the main
## game. WHAT COMES BACK (CR 726.4): every card that went in, wherever the
## subgame left it, exile included — the parked instances are put back and
## each library is shuffled. (Before 2007 a card removed from the game in
## a subgame stayed removed; that rule is not followed: the engine has no
## 1997 fork for exile, and a subgame that cost a seat cards would touch
## the ante and ownership accounts of the main game.)
##
## HOW IT STARTS (CR 726.1b, 103): the child's seed is drawn from the
## parent's rng, so one duel seed gives one subgame; libraries shuffled;
## seven cards each; the mulligan the main game plays, answered by the
## child's agents; a seat chosen at random (the child's rng) plays first
## and skips its first draw, as in every duel here. A library of fewer
## than seven cards draws from an empty library in the deal and LOSES at
## the first state-based check (CR 726.1c) — both, and the subgame is a
## draw. No ante is staked in a subgame. The parent's rule forks apply.
##
## HOW IT ENDS: [method finish] names the seats that did not win — one
## after a win, both after a draw (CR 104.4) — and the caller takes the
## life ([SubgameEffect]). Conceding the child concedes the subgame only.
##
## TWO WAYS TO PLAY IT. [method play_out] plays the child to its end
## inside the call, the two seats taken by fresh [AiPlayer]s (the parent
## seat's own profile; an apprentice stands in for a seat that is no
## computer) — what a headless duel, the Deck Lab and the tests use. A
## screen instead takes [member child] after [method begin], plays it at
## its own pace and calls [method finish]; nothing in the game does that
## yet, which is why [member enabled] is off.

## THE SWITCH. Off: Shahrazad is the coin flip it has been
## (docs/simplified-cards.md). On: it plays the subgame. Off in the game
## until the duel screen and the LAN referee can host one.
static var enabled := false

## Tallies for the tests, read by nothing in the game: subgames begun, and
## the turn the last one played out ended on.
static var started := 0
static var last_turns := 0

## The actions one played-out subgame may take before it is called a draw.
const MAX_STEPS := 20000

var parent: MtgGame
var child: MtgGame
## Who controls the spell that started it (the main game's seat).
var controller := 0
## Per seat, the main-game library as it was lifted out, bottom first.
var _parked: Array = [[], []]
var _finished := false


## Can [param game]'s two libraries be dealt again card for card? False
## when a library card's name no longer answers in the registry (its pack
## was switched off under the duel).
static func can_begin(game: MtgGame) -> bool:
	if game == null or game.players.size() != 2 or game.game_over:
		return false
	for p in game.players:
		for inst: CardInstance in p.library:
			if CardRegistry.get_card(_name_of(inst)) == null:
				return false
	return true


## Start a subgame of [param game]: lift the libraries out, build and deal
## the child, settle the opening hands and begin its turn 1. Null when
## [method can_begin] says no — nothing has been touched then.
## [param agents] seats the child (two [DecisionAgent]s); left empty, the
## stand-ins of [method play_out] are seated.
static func begin(game: MtgGame, p_controller: int, agents: Array = []) -> Subgame:
	if not can_begin(game):
		return null
	var sub := Subgame.new()
	sub.parent = game
	sub.controller = p_controller
	started += 1
	var decks: Array = [[], []]
	for pid in 2:
		var p := game.players[pid]
		for inst: CardInstance in p.library:
			(decks[pid] as Array).append(_name_of(inst))
		sub._parked[pid] = p.library.duplicate()
		p.library.clear()
	var child_seed := int(game.rng.randi())
	var made := MtgGame.new()
	sub.child = made
	made.setup(decks[0], decks[1], game.players[0].player_name,
		game.players[1].player_name, 20, 20, child_seed)
	for fork in RulesOptions.FORKS:
		made.rules.set_fork(fork["key"], game.rules.get_fork(fork["key"]))
	made.mulligan_rule = game.mulligan_rule
	made.ante_enabled = false
	for pid in 2:
		var agent: DecisionAgent = agents[pid] if pid < agents.size() \
			and agents[pid] is DecisionAgent else _stand_in(game, pid)
		made.set_agent(pid, agent)
	var first := made.rng.randi_range(0, 1)
	# Both hands are dealt AT ONCE: two libraries short of seven lose
	# together, and that is a draw (CR 104.4a), not the second seat's win.
	made.begin_simultaneous()
	made.deal_opening_hands(7)
	made.end_simultaneous()
	if made.game_over:
		made.mulligan_open = false
		return sub
	for pid: int in [first, 1 - first]:
		while made.may_mulligan(pid) and made.agents[pid].choose_mulligan(made, pid):
			made.take_mulligan(pid)
		made.decline_mulligan(pid)
	made.start_duel(first)
	return sub


## Play the child to its end with the seats it has. A subgame that does
## not end in [constant MAX_STEPS] actions, or whose seats are not
## computer players, is a draw.
func play_out() -> void:
	if child.game_over:
		last_turns = child.turn_number
		return
	var a0 := child.agents[0] as AiPlayer
	var a1 := child.agents[1] as AiPlayer
	if a0 != null and a1 != null:
		for _i in MAX_STEPS:
			if child.game_over:
				break
			if a0.act(child) == "" and a1.act(child) == "" and not child.game_over:
				break   # neither seat can act: called a draw below
	if not child.game_over:
		child.draw_game("the subgame did not end")
	last_turns = child.turn_number


## End the subgame: put every card that went in back into its owner's
## main-game library, shuffle both (active player's first), and return the
## seats that did NOT win, in that order. A child still running is a draw.
## One shot.
func finish() -> Array[int]:
	var losers: Array[int] = []
	if _finished:
		return losers
	_finished = true
	if not child.game_over:
		child.draw_game("the subgame was left")
	var order: Array[int] = [parent.active_player, parent.opponent_of(parent.active_player)]
	for pid in order:
		var p := parent.players[pid]
		# Whatever reached the library while the main game stood still
		# (nothing does today) stays under the cards that come back.
		for inst: CardInstance in _parked[pid]:
			p.library.append(inst)
		(_parked[pid] as Array).clear()
		parent.shuffle_library(pid)
		if child.winner != pid:
			losers.append(pid)
	return losers


## The seat's player for a played-out subgame: a computer seat's own
## profile on a fresh pilot (the parent's pilot keeps its reading of the
## main game), an apprentice for any other seat.
static func _stand_in(game: MtgGame, pid: int) -> AiPlayer:
	var mine := game.agents[pid] as AiPlayer if pid < game.agents.size() else null
	return AiPlayer.new(pid, mine.profile if mine != null else AiProfile.apprentice())


static func _name_of(inst: CardInstance) -> String:
	var data := inst.printed_data if inst.printed_data != null else inst.data
	return data.card_name
