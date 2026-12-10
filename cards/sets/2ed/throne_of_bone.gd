extends CardScript
## Throne of Bone — {1} — Artifact — (2ed, uncommon)
## Oracle: Whenever a player casts a black spell, you may pay {1}. If you
##         do, you gain 1 life.
##
## Implementation: the lucky-charm cycle (see ivory_cup.gd) — black flavor.


func build() -> CardData:
	return CardData.new("Throne of Bone", "{1}", Mtg.CardType.ARTIFACT) \
		.triggered(TriggeredAbility.new(
			Mtg.EventType.SPELL_CAST, _offer,
			"Whenever a player casts a black spell, you may pay {1}. If you do, you gain 1 life.",
			_black_spell)) \
		.oracle("Whenever a player casts a black spell, you may pay {1}. If you do, you gain 1 life.")


static func _black_spell(_game: MtgGame, _source: CardInstance, event: GameEvent) -> bool:
	var inst: CardInstance = event.data["instance"]
	return (inst.cur_colors & Mtg.ManaColor.B) != 0


static func _offer(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
	var pid := source.controller_id
	if EffectBase.unless_paid(game, pid, ManaCost.parse("{1}"),
			"Pay {1} for %s to gain 1 life?" % source.data.card_name, true):
		game.adjust_life(pid, 1)
