class_name SubgameEffect
extends CoinFlipLifeLossEffect
## "Players play a Magic subgame, using their libraries as their decks.
## Each player who doesn't win the subgame loses half their life, rounded
## up." — Shahrazad (CR 726; the machinery and the rules chosen are in
## [Subgame]).
##
## It IS a [CoinFlipLifeLossEffect] because the computer's reading of the
## wager (the same stake: one seat loses half) holds for it, and because
## the coin is what is left when no sub-battle can be played at all: a
## library card whose pack was switched off under the duel, or a table
## with a person at it and nothing to show them a second duel on (no
## front end of the game is such a table: the duel screen hosts the
## sub-battle, and a network table refuses the cast — [LanUnsupported]).
##
## HOSTED ([method Subgame.host]): the sub-battle was begun and played
## BEFORE this runs — the engine held the spell for it
## ([method Subgame.hold]) — and this takes its result. UNHOSTED, with two
## computer seats: it is played here, inside the call
## ([method Subgame.play_out]).
##
## THE SUB-BATTLE STARTS ONLY FOR THE REAL RESOLUTION. In a pre-flight
## probe ([method MtgGame.is_probing]) and in a search
## ([member MtgGame.undo_log]) this does nothing at all — no child game,
## no draw from the rng — so the rewind has nothing to undo.


func resolve(game: MtgGame, source: CardInstance, controller: int,
		target: TargetRef, x_value: int = 0) -> void:
	if game.is_probing() or game.undo_log != null:
		return
	if Subgame.is_child(game):
		# No sub-battle inside a sub-battle: a copy that got here does
		# nothing ([constant Subgame.NESTED]; the cast itself is refused).
		game.log_line(Subgame.NESTED, source)
		return
	var sub := Subgame.take(game)
	if sub == null:
		if Subgame.hosted(game) or _someone_is_asked(game):
			game.log_line("No sub-battle can be played here: a coin is flipped instead")
			super(game, source, controller, target, x_value)
			return
		sub = Subgame.begin(game, controller)
		if sub == null:
			game.log_line("No sub-battle can be played: a library card is not available")
			super(game, source, controller, target, x_value)
			return
		game.log_line(Subgame.BEGIN_LINE, source)
		sub.play_out()
	var losers := sub.finish()
	for pid in losers:
		game.log_line(Subgame.loss_line(game.players[pid].player_name))
		game.adjust_life(pid, -loss_at(game.players[pid].life))


## Is a seat of [param game] a person's (it wants to be asked)? Nobody
## plays a person's sub-battle for them.
static func _someone_is_asked(game: MtgGame) -> bool:
	for agent in game.agents:
		if agent != null and agent.wants_to_be_asked():
			return true
	return false


func describe() -> String:
	return "players play a subgame; each player who doesn't win loses %d/%d of their life, rounded up" % [
		numerator, denominator]
