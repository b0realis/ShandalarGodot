extends CardScript
## Veteran Bodyguard — {3}{W}{W} — Creature — Human — 2/5 — (2ed, rare)
## Oracle: As long as this creature is untapped, all damage that would be
##         dealt to you by unblocked creatures is dealt to this creature
##         instead.
##
## Implementation: a redirection registered on its controller
## (MtgPlayer.all_damage_redirect, rebuilt each recalculation like
## Martyrs of Korlis' artifact redirect; its own slot, so an activated
## Kjeldoran Royal Guard beside it no longer takes its place — campaign
## 2026-12-02, CR 616.1 lets the player pick between the two).
## MtgGame.deal_damage checks that the source really is an UNBLOCKED attacker before sending the blow this
## way, so a blocked creature's trample damage still gets through. ALL
## damage, combat or not, once blockers are declared (CR 509.1h: before
## that no creature is "unblocked").


func build() -> CardData:
	return CardData.new("Veteran Bodyguard", "{3}{W}{W}", Mtg.CardType.CREATURE) \
		.pt(2, 5) \
		.with_subtypes(["human"]) \
		.static_ability(StaticAbility.new(_stand_guard,
			"As long as this creature is untapped, all damage that would be dealt to you by unblocked creatures is dealt to this creature instead.")) \
		.oracle("As long as this creature is untapped, all damage that would be dealt to you by unblocked creatures is dealt to this creature instead.")


static func _stand_guard(game: MtgGame, source: CardInstance) -> void:
	if source.tapped:
		return
	# "ALL damage" — an unblocked Ifh-Bíff Efreet's ability too, not only
	# combat damage (campaign 2026-12-01; Kjeldoran Royal Guard is the
	# combat-only one, MtgPlayer.combat_damage_redirect).
	game.players[source.controller_id].all_damage_redirect = source.id
