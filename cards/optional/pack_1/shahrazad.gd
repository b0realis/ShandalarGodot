extends CardScript
## Shahrazad — a bounded digital adaptation of the printed subgame.
## SIMPLIFIED: the complete Magic subgame becomes one coin flip; see
## docs/simplified-cards.md. The subgame itself exists (engine/subgame.gd,
## SubgameEffect) and is played only while Subgame.enabled is on: it stays
## off, and this card a coin flip, until the duel screen can host one.


func build() -> CardData:
	return CardData.new("Shahrazad", "{W}{W}", Mtg.CardType.SORCERY) \
		.spell(SubgameEffect.new()) \
		.oracle("Digital adaptation — Flip a coin. The loser loses half their "
			+ "life, rounded up.")
