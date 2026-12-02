extends CardScript
## The Tabernacle at Pendrell Vale — Legendary Land — (leg, rare)
## Oracle: All creatures have "At the beginning of your upkeep, destroy
##         this creature unless you pay {1}."
##
## Implementation: a layer-6 static that GRANTS the upkeep trigger to every
## creature (StaticAbility.granting_triggers — Pendrell Mists' and Energy
## Flux's shape), so each creature carries its own charge: its controller
## pays {1} for it at their upkeep or it is destroyed, one trigger per
## creature, ordered on the stack like any others. Being a granted ability
## it is ordered against "loses all abilities" by timestamp (CR 613.7): a
## Humility newer than the Tabernacle takes it away, an older one does not;
## and a creature that was none as the upkeep began (a Mishra's Factory
## animated in response) has no charge to pay. Until the bug campaign of
## 2026-12-02 (C3) the land carried one trigger that walked the active
## player's creatures as it resolved. Symmetric and land-cheap: the most
## feared prison land of the era.


func build() -> CardData:
	var rent := TriggeredAbility.new(Mtg.EventType.UPKEEP_START, _rent,
		"At the beginning of your upkeep, destroy this creature unless you pay {1}.",
		_your_upkeep).capturing(_rent_context)
	return CardData.new("The Tabernacle at Pendrell Vale", "", Mtg.CardType.LAND) \
		.with_supertypes(Mtg.Supertype.LEGENDARY) \
		.static_ability(StaticAbility.new(_grant.bind(rent),
			"All creatures have \"At the beginning of your upkeep, destroy this "
			+ "creature unless you pay {1}.\"") \
			.changing_abilities().granting_triggers([Mtg.EventType.UPKEEP_START])) \
		.oracle("All creatures have \"At the beginning of your upkeep, destroy this "
			+ "creature unless you pay {1}.\"")


## Every creature has the charge — one copy per Tabernacle (the cur_ lists
## are rebuilt from the printed ones each recalculation).
static func _grant(game: MtgGame, _source: CardInstance, rent: TriggeredAbility) -> void:
	for inst in game.all_battlefield():
		if inst.is_creature():
			inst.cur_triggered_abilities.append(rent)


static func _your_upkeep(_game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
	return int(event.data.get("player", -1)) == source.controller_id


## The creature as it triggered (CR 400.7) and the seat the charge is for.
static func _rent_context(game: MtgGame, source: CardInstance, _event: GameEvent) -> Dictionary:
	return {"timestamp": source.layer_timestamp,
		"controller": game.controller_acting_for(source)}


static func _rent(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
	var context := game.trigger_context(source)
	var pid := int(context.get("controller", source.controller_id))
	# "This creature" is the object that triggered, still here (a creature
	# that left, or phased out, is not destroyed and asks for nothing).
	if not game.is_present(source) \
			or source.layer_timestamp != int(context.get("timestamp", source.layer_timestamp)):
		return
	if EffectBase.unless_paid(game, pid, ManaCost.parse("{1}"),
			"Pay {1} to keep %s?" % source.data.card_name):
		return
	game.destroy(source)
