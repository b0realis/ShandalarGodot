class_name WordOfCommandEffect
extends ChosenDiscardEffect
## Word of Command: the controller looks at the target opponent's hand,
## chooses a card, and controls that player while they play it if able
## (and while the spell it becomes resolves) — [PlayerCommand].
##
## A [ChosenDiscardEffect] by inheritance only so that the computer reads
## it as it read the adaptation: one chosen card out of a hand it has not
## seen, worth casting at a hand that holds any.


func _init() -> void:
	super(1)


func resolve(game: MtgGame, _source: CardInstance, controller: int,
		target: TargetRef, _x_value: int = 0) -> void:
	if target == null or not target.is_player:
		return
	PlayerCommand.run(game, controller, target.player_id)


func describe() -> String:
	return "you control target opponent while they play a card you choose from their hand"
