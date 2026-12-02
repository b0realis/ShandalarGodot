extends CardScript
## The Abyss — {3}{B} — World Enchantment — (leg, rare)
## Oracle: At the beginning of each player's upkeep, destroy target
##         nonartifact creature that player controls of their choice. It
##         can't be regenerated.
##
## Implementation: an UPKEEP_START trigger that TARGETS (CR 603.3d): the
## victim is named as the trigger goes on the stack, by THAT PLAYER (the
## printed "of their choice" — TriggeredAbility.chosen_by, the Oaths'
## hook), so an answer to the trigger — a bounce, a sacrifice — saves the
## named creature and the trigger does nothing (CR 608.2b); before the bug
## campaign of 2026-12-02 (C2) the victim was picked on resolution. The
## candidates come ranked for that player, least valuable first (the
## public Evaluator.permanent_value — the reading AiPlayer._upkeep_meals
## makes of the same board), so the AI and the default highlight feed the
## Abyss its worst creature; the destruction is marked can_regenerate =
## false. Artifact creatures are immune — the reason every Abyss deck of
## the era ran Su-Chi and friends. A WORLD permanent.
##
## The clause says "destroy TARGET nonartifact creature", so the choice is
## made from LEGAL TARGETS only: protection from black (CR 702.16b) and
## shroud take a creature out of the running entirely. The Abyss's own
## TargetSpec decides, exactly as it would for a spell; "that player
## controls" is the active player's, whose upkeep it is while the trigger
## is put on the stack and as it resolves (CR 503.1).
##
## The trigger DECLARES its appetite (TriggeredAbility.killing_each_upkeep,
## the same spec without "that player controls") so the AI can read, without knowing this card, that a
## creature of theirs the Abyss will take at their upkeep is not one it
## needs a Disk for (AiPlayer._upkeep_meals, 2026-09-08).


static func _is_nonartifact_creature(inst: CardInstance) -> bool:
	return not inst.is_type(Mtg.CardType.ARTIFACT)


## "target nonartifact creature" — the spec the victim is a legal target
## of, so every targeting ban the engine knows about applies without this
## card restating any of them.
static func _abyss_spec() -> TargetSpec:
	return TargetSpec.creature("target nonartifact creature",
		_is_nonartifact_creature)


## The trigger's own target: [method _abyss_spec] narrowed to "that player
## controls" — the upkeep's player, the active one. Kept apart from the
## appetite the AI reads ([method TriggeredAbility.killing_each_upkeep]),
## which it asks about any player's creatures on any turn.
static func _target_spec() -> TargetSpec:
	return _abyss_spec().with_game_filter(_upkeep_players)


static func _upkeep_players(game: MtgGame, inst: CardInstance) -> bool:
	return inst.controller_id == game.active_player


## "Of their choice": the player whose upkeep it is chooses the target.
static func _upkeep_player(_game: MtgGame, _source: CardInstance, event: GameEvent) -> int:
	return int(event.data.get("player", -1))


## The chooser's preference: the least valuable creature first (public
## characteristics only).
static func _worst_first(game: MtgGame, _source: CardInstance, a: TargetRef,
		b: TargetRef) -> bool:
	var x := game.find_instance(a.instance_id)
	var y := game.find_instance(b.instance_id)
	if x == null or y == null:
		return x != null
	return Evaluator.permanent_value(x) < Evaluator.permanent_value(y)


func build() -> CardData:
	return CardData.new("The Abyss", "{3}{B}", Mtg.CardType.ENCHANTMENT) \
		.with_supertypes(Mtg.Supertype.WORLD) \
		.triggered(TriggeredAbility.new(
			Mtg.EventType.UPKEEP_START, _devour,
			"At the beginning of each player's upkeep, destroy target nonartifact "
			+ "creature that player controls of their choice. It can't be regenerated.")
			.targeting(_target_spec(), _worst_first,
				"The Abyss: choose a nonartifact creature to be destroyed.")
			.chosen_by(_upkeep_player)
			.killing_each_upkeep(_abyss_spec())) \
		.oracle("At the beginning of each player's upkeep, destroy target nonartifact "
			+ "creature that player controls of their choice. It can't be regenerated.")


static func _devour(game: MtgGame, _source: CardInstance, _event: GameEvent) -> void:
	# The engine has already checked the target (CR 608.2b): on_resolve runs
	# only while it is still legal.
	var ref := game.current_trigger_target(0)
	if ref == null:
		return
	var victim := game.find_instance(ref.instance_id)
	if victim != null and victim.zone == Mtg.Zone.BATTLEFIELD:
		game.destroy(victim, false)
