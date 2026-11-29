extends CardScript
## Word of Command — the printed card (Oracle; the 1997 game never had it).
## The controlled player's play is [PlayerCommand]: a spell is cast although
## another is resolving (CR 608.2g), a land only in that player's own turn
## with a land drop left (CR 305.2, 305.3).
## SIMPLIFIED (docs/simplified-cards.md, "Word of Command"): the engine's
## payment planner taps the controlled player's lands for the cost; the
## controller does not choose them one by one.


func build() -> CardData:
	return CardData.new("Word of Command", "{B}{B}", Mtg.CardType.INSTANT) \
		.spell(WordOfCommandEffect.new()) \
		.oracle("Look at target opponent's hand and choose a card from it. You "
			+ "control that player until Word of Command finishes resolving. "
			+ "The player plays that card if able. While doing so, the player "
			+ "can activate mana abilities only if they're from lands that "
			+ "player controls and only if mana they produce is spent to "
			+ "activate other mana abilities of lands the player controls "
			+ "and/or to play that card. If the chosen card is cast as a "
			+ "spell, you control the "
			+ "player while that spell is resolving.")
