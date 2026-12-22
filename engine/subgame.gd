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
## NO SUB-BATTLE INSIDE A SUB-BATTLE (the owner, 2026-11-29: "no
## Shahrazad battle nesting"). The child is marked ([constant CHILD_META]);
## a Shahrazad cannot be cast in it ([method cast_gate], [constant NESTED]),
## and one that resolves there all the same — a copy (Fork, Twincast) —
## does nothing but say so ([SubgameEffect]).
##
## TWO WAYS TO PLAY IT.
## UNHOSTED: [method play_out] plays the child to its end inside the call,
## the two seats taken by fresh [AiPlayer]s (the parent seat's own
## profile) — what a headless duel, the Deck Lab and the tests use, where
## both seats are computer players. Never with a seat that wants to be
## asked: nobody plays a person's sub-battle for them ([SubgameEffect]).
## HOSTED: a front end that can show a second duel calls [method host] on
## its game. The engine then asks [method hold] before it resolves the
## spell ([member MtgGame.resolution_gate]): the sub-battle is begun, the
## main game is HELD on a question nobody but the host answers
## ([member question]; every action is refused meanwhile, as under any
## held question), the host plays [member child] at its own pace — the
## duel screen puts a second table over the first ([SubgameTable]) — and
## answers the question when the child has ended. Only then does the spell
## resolve, and [SubgameEffect] takes the result from here. A network
## table hosts none: the card cannot be cast there ([LanUnsupported]).

## The key the held sub-battle is kept under on the main game (its meta:
## not game state, never walked by a rewind point).
const META := &"subgame"
## The mark on a sub-battle's own game.
const CHILD_META := &"subgame_child"
## What a Shahrazad cast inside a sub-battle is refused with (the owner's
## words), and what one that resolves there logs.
const NESTED := "Shahrazad magical sub-battle will not be nested. Finish this sub-duel first!"
## The words of the question the main game is held on.
const HOLD_PROMPT := "A sub-battle is being played"

## Tallies for the tests, read by nothing in the game: subgames begun, and
## the turn the last one played out ended on.
static var started := 0
static var last_turns := 0

## The actions one played-out subgame may take before it is called a draw.
const MAX_STEPS := 20000

## WHO IS TOLD a sub-battle begins and ends: the main game's public record
## ([MpnRecorder], MPN 0.2 and later), which writes a comment for each — the main
## game's own events say nothing of the libraries lifted out and brought
## back, nor why a life is halved. Each is called with (parent: MtgGame,
## sub: Subgame, begun: bool): as a sub-battle begins, before the libraries
## are lifted out, and as it ends ([method finish]), its result settled
## and before they come back. Read by nothing in the rules, never in a
## probe or a search (neither begins a sub-battle), not game state.
static var watchers: Array[Callable] = []

var parent: MtgGame
var child: MtgGame
## Who controls the spell that started it (the main game's seat).
var controller := 0
## The seat that takes the first turn (drawn from the child's rng).
var first := 0
## The question the main game is held on while a host plays the child.
var question: PlayerChoice = null
## The host's own note of how far it is: 0 not shown yet, 1 on a table,
## 2 its result announced. Read by nothing in the engine.
var stage := 0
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
## stand-ins of [method play_out] are seated. With [param open_only] the
## child is left with its opening hands dealt and its mulligans open: the
## host seats its own agents, asks the mulligans its own way and starts
## turn 1 ([method start_play]).
static func begin(game: MtgGame, p_controller: int, agents: Array = [],
		open_only := false) -> Subgame:
	if not can_begin(game):
		return null
	var sub := Subgame.new()
	sub.parent = game
	sub.controller = p_controller
	started += 1
	_tell(game, sub, true)
	var decks: Array = [[], []]
	for pid in 2:
		var p := game.players[pid]
		for inst: CardInstance in p.library:
			(decks[pid] as Array).append(_name_of(inst))
		sub._parked[pid] = p.library.duplicate()
		p.library.clear()
	var child_seed := int(game.rng.randi())
	var made := MtgGame.new()
	made.set_meta(CHILD_META, true)
	sub.child = made
	made.setup(decks[0], decks[1], game.players[0].player_name,
		game.players[1].player_name, 20, 20, child_seed)
	for fork in RulesOptions.FORKS:
		made.rules.set_fork(fork["key"], game.rules.get_fork(fork["key"]))
	made.mulligan_rule = game.mulligan_rule
	# A seat that may take no mulligan takes none in the sub-game either (an
	# adventurer's "No mulligans" handicap; the bug campaign of 2026-12-06).
	made.mulligans_barred = game.mulligans_barred.duplicate()
	made.ante_enabled = false
	for pid in 2:
		var agent: DecisionAgent = agents[pid] if pid < agents.size() \
			and agents[pid] is DecisionAgent else _stand_in(game, pid)
		made.set_agent(pid, agent)
	var first := made.rng.randi_range(0, 1)
	sub.first = first
	# Both hands are dealt AT ONCE: two libraries short of seven lose
	# together, and that is a draw (CR 104.4a), not the second seat's win.
	made.begin_simultaneous()
	made.deal_opening_hands(7)
	made.end_simultaneous()
	if made.game_over:
		made.mulligan_open = false
		return sub
	if open_only:
		return sub
	for pid: int in [first, 1 - first]:
		while made.may_mulligan(pid) and made.agents[pid].choose_mulligan(made, pid):
			made.take_mulligan(pid)
		made.decline_mulligan(pid)
	made.start_duel(first)
	return sub


## Begin turn 1 of a child [method begin] left open — for a host that
## asks no mulligan (the duel screen headless, as in every duel there).
func start_play() -> void:
	if not child.game_over and child.mulligan_open:
		child.start_duel(first)


# ------------------------------------------------------------- hosted play --

## [param game]'s front end can show a sub-battle: hold the spell for it.
static func host(game: MtgGame) -> void:
	if game != null:
		game.resolution_gate = func(held_game: MtgGame, item: StackItem) -> PlayerChoice:
			return Subgame.hold(held_game, item)


static func hosted(game: MtgGame) -> bool:
	return game != null and game.resolution_gate.is_valid()


## The sub-battle [param game] has begun and not yet taken the result of.
static func held(game: MtgGame) -> Subgame:
	if game == null or not game.has_meta(META):
		return null
	return game.get_meta(META) as Subgame


## The sub-battle [param game] is HELD on right now, null when it is held
## on nothing or on an ordinary question.
static func holding(game: MtgGame) -> Subgame:
	var sub := held(game)
	if sub == null or game.awaiting_choice == null \
			or game.awaiting_choice.prompt != HOLD_PROMPT:
		return null
	return sub


## Take the held sub-battle off [param game] (the effect, as it resolves).
static func take(game: MtgGame) -> Subgame:
	var sub := held(game)
	if sub != null:
		game.remove_meta(META)
	return sub


## Forget a sub-battle that will never be finished (the screen is going):
## the main game and its sub-battle hold each other otherwise.
static func drop(game: MtgGame) -> void:
	var sub := held(game)
	if sub == null:
		return
	game.remove_meta(META)
	sub.parent = null


## Is [param game] a sub-battle's own game?
static func is_child(game: MtgGame) -> bool:
	return game != null and game.has_meta(CHILD_META)


## [constant NESTED] inside a sub-battle, "" anywhere else.
static func nesting_refusal(game: MtgGame) -> String:
	return NESTED if is_child(game) else ""


## SHAHRAZAD'S CAST RIDER (a `CardData.castable_only_when`, which the cast,
## the playable mark and the computer's own check all read): refused inside
## a sub-battle ([constant NESTED]) and at a network table
## ([method LanUnsupported.refusal]).
static func cast_gate(card_name: String) -> Callable:
	return func(game: MtgGame, _pid: int) -> String:
		var nested := nesting_refusal(game)
		return nested if nested != "" else LanUnsupported.refusal(game, card_name)


## Does resolving [param item] start a sub-battle?
static func starts_one(item: StackItem) -> bool:
	if item == null or item.kind != Mtg.StackKind.SPELL:
		return false
	for effect in item.effects:
		if effect is SubgameEffect:
			return true
	return false


## THE GATE ([member MtgGame.resolution_gate]): asked before [param item],
## the top of the stack, resolves for real. For a spell that starts a
## sub-battle: begin it (once), and return the question the main game is
## held on until the child has ended; null then, and for everything else.
## A sub-battle lost in its own deal (a library under seven cards) is held
## ONCE all the same, so the host can say who lost it before the spell
## resolves. Null when no sub-battle can be dealt ([method can_begin]) —
## the spell resolves and says so ([SubgameEffect]).
static func hold(game: MtgGame, item: StackItem) -> PlayerChoice:
	if game == null or is_child(game) or not starts_one(item):
		return null
	var sub := held(game)
	var fresh := sub == null
	if fresh:
		sub = begin(game, item.controller, [], true)
		if sub == null:
			return null
		game.set_meta(META, sub)
		sub.question = PlayerChoice.new(PlayerChoice.Kind.OPTION, item.controller,
			HOLD_PROMPT, 0)
		sub.question.source = item.card.data.card_name if item.card != null else ""
		sub.question.options = ["Continue"]
		game.log_line(BEGIN_LINE, item.card)
	if sub.child.game_over and not fresh:
		return null
	return sub.question


## The log's line as a sub-battle begins.
const BEGIN_LINE := "A sub-battle begins: the libraries are the decks"


## What a player who did not win is told, and the log's line for it.
static func loss_line(player_name: String) -> String:
	return "%s lost the sub-battle and their life is halved, rounded up." % player_name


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
	_tell(parent, self, false)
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


## Tell [member watchers] (pruned of any whose object is gone).
static func _tell(game: MtgGame, sub: Subgame, begun: bool) -> void:
	for watcher: Callable in watchers.duplicate():
		if watcher.is_valid():
			watcher.call(game, sub, begun)
		else:
			watchers.erase(watcher)


## The seat's player for a played-out subgame: a computer seat's own
## profile on a fresh pilot (the parent's pilot keeps its reading of the
## main game), an apprentice for any other seat.
static func _stand_in(game: MtgGame, pid: int) -> AiPlayer:
	var mine := game.agents[pid] as AiPlayer if pid < game.agents.size() else null
	return AiPlayer.new(pid, mine.profile if mine != null else AiProfile.apprentice())


static func _name_of(inst: CardInstance) -> String:
	var data := inst.printed_data if inst.printed_data != null else inst.data
	return data.card_name
