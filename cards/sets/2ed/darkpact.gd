extends CardScript
## Darkpact — {B}{B}{B} — Sorcery — (2ed, rare)
## Oracle: Remove this card from your deck before playing if you're not
##         playing for ante.
##         You own target card in the ante. Exchange that card with the top
##         card of your library.
##
## Implementation: both sentences, in order. The targeted ante card becomes
## YOURS (a permanent change of ownership — the thing that outlives the
## duel), then it swaps places with your library's top card: the ante card
## goes on top of your library, and that card goes into the ante WHERE THE
## OTHER LAY. Casting it with an empty library does nothing but the
## ownership grab.
##
## A SWAP, BOTH WAYS (a player, 2026-12-23: *"When I swap a card with my
## opponent's ante, it adds it to my ante instead."*). Until then the top
## card stayed yours and so lay in YOUR ante (a pile is its owner's),
## leaving the opponent's empty. The 1997 program put it into the ante of
## the player chosen (`card_darkpact`, 0x41F310), and the 1993-94 printings
## say *"swap top card of your library with either card of the ante; this
## swap is permanent"*: so the card given becomes the owner's of the card
## taken. The winner takes both piles whichever side a card lies on; only
## a duel drawn, each side its own pile back, can tell the two apart.
##
## Not played for ante, it does nothing: the first line is enforced by the
## engine (the owner's ruling of 2026-10-21).
## `MtgGame.not_for_ante_refusal` refuses the cast: "Ante must be on for
## Darkpact: this duel is not played for ante".


func build() -> CardData:
	return CardData.new("Darkpact", "{B}{B}{B}", Mtg.CardType.SORCERY) \
		.spell(DarkpactEffect.new(TargetSpec.new(TargetSpec.Kind.CARD_IN_ANTE))) \
		.oracle("Remove this card from your deck before playing if you're not playing for ante.\nYou own target card in the ante. Exchange that card with the top card of your library.")


class DarkpactEffect extends EffectBase:
	func _init(spec: TargetSpec) -> void:
		target_spec = spec

	func resolve(game: MtgGame, _source: CardInstance, controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		var staked := game.find_instance(target.instance_id)
		if staked == null or staked.zone != Mtg.Zone.ANTE:
			return
		var side := staked.owner_id   # whose pile it lies in
		game.change_owner(staked, controller)
		if game.players[controller].library.is_empty():
			return
		var top: CardInstance = game.players[controller].library.back()
		if game.move_to_ante(top):
			game.change_owner(top, side)
		game.remove_from_ante(staked, Mtg.Zone.LIBRARY)

	func describe() -> String:
		return "you own target card in the ante; exchange it with the top card of your library"
