extends CardScript
## Game of Chaos — {R}{R}{R} — optional Pack 3 (ice).
## Trusted game code; the ZIP contains no scripts.
## The flips are not limited (campaign 2026-11-27; a resolution used to
## stop at thirty): see cards/sets/ice/_game_of_chaos.gd for the stakes,
## the life totals and the stop for two seats that never say no.

func build() -> CardData:
	var card := CardData.new("Game of Chaos", "{R}{R}{R}", Mtg.CardType.SORCERY)
	card.oracle("Flip a coin. If you win the flip, you gain 1 life and target opponent loses 1 life, and you decide whether to flip again. If you lose the flip, you lose 1 life and that opponent gains 1 life, and that player decides whether to flip again. Double the life stakes with each flip.")
	return load("res://cards/sets/ice/_rules.gd").apply(card)
