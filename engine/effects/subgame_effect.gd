class_name SubgameEffect
extends CoinFlipLifeLossEffect
## "Players play a Magic subgame, using their libraries as their decks.
## Each player who doesn't win the subgame loses half their life, rounded
## up." — Shahrazad (CR 726; the machinery and the rules chosen are in
## [Subgame]).
##
## It IS a [CoinFlipLifeLossEffect] for two reasons: while
## [member Subgame.enabled] is off it resolves as that coin flip, exactly
## as before, and the computer's reading of the wager (the same stake: one
## seat loses half) holds for both.
##
## THE SUBGAME STARTS ONLY IN THE REAL RESOLUTION. In a pre-flight probe
## ([method MtgGame.is_probing]) and in a search ([member MtgGame.undo_log])
## this does nothing at all — no child game, no draw from the rng — so the
## rewind has nothing to undo and the real run plays the one subgame.


func resolve(game: MtgGame, source: CardInstance, controller: int,
		target: TargetRef, x_value: int = 0) -> void:
	if not Subgame.enabled:
		super(game, source, controller, target, x_value)
		return
	if game.is_probing() or game.undo_log != null:
		return
	var sub := Subgame.begin(game, controller)
	if sub == null:
		game.log_line("No subgame can be played: a library card is not available")
		super(game, source, controller, target, x_value)
		return
	game.log_line("A subgame begins: the libraries are the decks", source)
	sub.play_out()
	var child := sub.child
	var losers := sub.finish()
	if child.winner >= 0:
		game.log_line("%s wins the subgame" % game.players[child.winner].player_name)
	else:
		game.log_line("The subgame is a draw")
	for pid in losers:
		game.adjust_life(pid, -loss_at(game.players[pid].life))


func describe() -> String:
	if not Subgame.enabled:
		return super()
	return "players play a subgame; each player who doesn't win loses %d/%d of their life, rounded up" % [
		numerator, denominator]
