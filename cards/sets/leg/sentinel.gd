extends CardScript
## Sentinel — {4} — Artifact Creature — Shapeshifter — 1/1 — (leg, rare)
## Oracle: {0}: Change this creature's base toughness to 1 plus the power of
##         target creature blocking or blocked by this creature. (This
##         effect lasts indefinitely.)
##
## Implementation: the new base toughness is a floating CR 613 layer-7b set
## with no duration ([method ContinuousEffects.add_until_eot_base_pt],
## Duration.INDEFINITE) — counters and pumps still layer on top of it, the
## number lasts until the Sentinel leaves the battlefield, as the printed
## parenthetical asks, and it is stamped as the ability resolves (CR
## 613.7b): it beats a Sorceress Queen set made before it and loses to one
## made after it. Until the layer-system campaign (2026-12-18) it was a
## static at the Sentinel's own timestamp, so an older Queen's 0/2 won.
##
## The power is read once, when the ability resolves (CR 608.2h): the
## Sentinel keeps the number, not a link to the creature, so killing the
## attacker afterwards does not shrink it back.
##
## Free to activate and usable at instant speed, so the real line is to
## activate it AFTER blockers are declared, against the biggest thing facing
## it — a 1/1 that is suddenly a 1/8 wall.


func build() -> CardData:
	return CardData.new("Sentinel", "{4}", Mtg.CardType.ARTIFACT
			| Mtg.CardType.CREATURE) \
		.pt(1, 1) \
		.with_subtypes(["shapeshifter"]) \
		.activated(ActivatedAbility.new("", false, [MeasureEffect.new()],
			"{0}: Change this creature's base toughness to 1 plus the power of target creature blocking or blocked by this creature.")) \
		.oracle("{0}: Change this creature's base toughness to 1 plus the power of "
			+ "target creature blocking or blocked by this creature. (This effect "
			+ "lasts indefinitely.)")


class MeasureEffect extends EffectBase:
	func _init() -> void:
		target_spec = TargetSpec.creature(
			"target creature blocking or blocked by this creature") \
			.with_source_filter(MeasureEffect._in_combat_with_me)

	## "Blocking or blocked by this creature" — either side of the same
	## block, read off the live combat declarations.
	static func _in_combat_with_me(game: MtgGame, source: CardInstance,
			inst: CardInstance) -> bool:
		if source == null:
			return false
		if game.combat.is_blocking(inst.id, source.id):
			return true
		return game.combat.is_blocking(source.id, inst.id)

	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		# Phased out in response: the change doesn't include it, not even
		# once it is back (CR 702.26e) — the number would last for good.
		if not game.is_present(source):
			return
		var other := game.find_instance(target.instance_id)
		if other == null:
			return
		# LAST KNOWN INFORMATION (CR 608.2h): the number, not the link —
		# an effect made now (CR 613.7b) that lasts indefinitely.
		game.continuous.add_until_eot_base_pt(source.id, -1, other.cur_power + 1,
			false, ContinuousEffects.Duration.INDEFINITE, -1, -1, false, {}, true)
		game.recalculate()
		game.check_state_based_actions()

	func describe() -> String:
		return "sets this creature's base toughness from the creature it faces"
