class_name RegenerateEffect
extends EffectBase
## "Regenerate [this]." — builds a regeneration shield on the effect's
## source (CR 701.15). Typically the payload of an activated ability like
## Drudge Skeletons' "{B}: Regenerate Drudge Skeletons."
##
## The shield is consumed by MtgGame.destroy: instead of dying, the
## creature taps, its damage clears, and it is removed from combat. Shields
## expire at cleanup. Destruction marked "can't be regenerated" (Terror,
## Wrath of God) ignores shields entirely.


func _init() -> void:
	# The SECOND 1997 window's only legal action (§6.8). `Duel.hlp`, topic
	# **Regeneration**: *"You can use regeneration only at the time when a
	# creature is about to go to the graveyard."*
	is_regeneration = true


## Fluent: shield a TARGET creature instead of the source ("Regenerate
## target creature" — Death Ward).
func target_creature(desc: String = "", filter: Callable = Callable()) -> RegenerateEffect:
	target_spec = TargetSpec.creature(desc, filter)
	return self


## One more regeneration shield on the affected permanent, through
## [method MtgGame.add_regeneration_shield] (journaled, and the card that
## raised it remembered by name for the effect cards). A shield is inert
## bookkeeping — nothing triggers on gaining one, and the rules consequence
## happens later, inside MtgGame.destroy. Note this is the classic
## pre-emptive shield: it must resolve BEFORE the lethal damage, so a
## creature that already died cannot be saved retroactively.
func resolve(game: MtgGame, source: CardInstance, _controller: int, target: TargetRef,
		_x_value: int = 0) -> void:
	var affected := source
	if target_spec != null:
		affected = game.find_instance(target.instance_id)
	if not game.is_present(affected):
		return   # died (or phased out, CR 702.26e) before the shield resolved
	if target_spec == null and source.layer_timestamp != int(game.cost_paid("_source_timestamp", source.layer_timestamp)):
		return
	game.add_regeneration_shield(affected)
	game.log_line("%s gains a regeneration shield (%d)" % [
		game.log_name(affected), affected.regeneration_shields])


## One-line log/UI text.
func describe() -> String:
	if target_spec != null:
		return "regenerates %s" % target_spec.description
	return "regenerates this permanent"
