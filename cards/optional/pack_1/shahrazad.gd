extends CardScript
## Shahrazad — {W}{W} — Sorcery — (Arabian Nights; Pack 1)
## The printed card: the players play a sub-battle with their libraries as
## their decks (engine/subgame.gd, SubgameEffect) — on the duel screen as a
## second table over the first (game/duel/subgame_table.gd), between two
## computer seats inside the resolution.
## No sub-battle inside a sub-battle (the owner, 2026-11-29): it cannot be
## cast in one, and a copy that resolves there does nothing (Subgame.NESTED).
## SIMPLIFIED: not supported in LAN play — it cannot be cast at a network
## table, which cannot host a sub-battle (LanUnsupported, the list the LAN
## page shows); see docs/simplified-cards.md.


func build() -> CardData:
	return CardData.new("Shahrazad", "{W}{W}", Mtg.CardType.SORCERY) \
		.spell(SubgameEffect.new()) \
		.castable_only_when(Subgame.cast_gate("Shahrazad")) \
		.oracle("Players play a Magic subgame, using their libraries as "
			+ "their decks. Each player who doesn't win the subgame loses "
			+ "half their life, rounded up.")
