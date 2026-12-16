extends CardScript
## Subdue — {G} — Instant — (leg, common)
## Oracle: Prevent all combat damage that would be dealt by target
##         creature this turn. That creature gets +0/+X until end of turn,
##         where X is its mana value.
##
## Implementation: ONE card-local effect doing both halves, because the
## printed card has a single target that both sentences share (the engine
## gives one target slot per targeting effect, so two effects would ask
## for two creatures). Green's Fog for one creature: it stops attacking
## AND becomes very hard to kill in the process.


func build() -> CardData:
	return CardData.new("Subdue", "{G}", Mtg.CardType.INSTANT) \
		.spell(SubdueEffect.new()) \
		.oracle("Prevent all combat damage that would be dealt by target creature "
			+ "this turn. That creature gets +0/+X until end of turn, where X is its "
			+ "mana value.")


class SubdueEffect extends EffectBase:
	func _init() -> void:
		target_spec = TargetSpec.creature()

	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		var inst := game.find_instance(target.instance_id)
		if inst == null or inst.zone != Mtg.Zone.BATTLEFIELD:
			return
		# Its mana value as the rules read it: a face-down one's is 0 (CR
		# 708.2), not the printed cost under the mask.
		var x := game.mana_value_of(inst)
		game.continuous.add_until_eot_combat_prevention(inst.id, true, false)
		game.continuous.add_until_eot_pump(inst.id, 0, x)
		game.recalculate()
		game.log_line("%s subdues %s (+0/+%d, no combat damage)" % [
			game.log_name(source), game.log_name(inst), x])

	func describe() -> String:
		return "prevents target creature's combat damage and gives it +0/+X"
