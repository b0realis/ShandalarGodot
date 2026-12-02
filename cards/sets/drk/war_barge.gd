extends CardScript
## War Barge — {4} — Artifact — (drk, uncommon)
## Oracle: {3}: Target creature gains islandwalk until end of turn. When
##         this artifact leaves the battlefield this turn, destroy that
##         creature. A creature destroyed this way can't be regenerated.
##
## Implementation: the grant is the engine's floating landwalk (the same
## one Scarwood Hag uses), and the Barge remembers every passenger it has
## ferried — stamped with the TURN it ferried them, because the printed
## delayed trigger only lasts "this turn" (CR 603.7a: the delayed ability
## is created by the resolving ability and expires with its duration). A
## Barge sunk on a later turn drowns nobody; the passengers of the current
## turn all go down with it, without regeneration. A passenger is
## remembered as the OBJECT it was ([id, layer_timestamp], Goblin Kites'
## shape): one that left and came back is a new object (CR 400.7) and is
## not "that creature" (bug campaign 2026-12-02, C6). A manifest of bare
## ids (written before that) still matches by id.


func build() -> CardData:
	return CardData.new("War Barge", "{4}", Mtg.CardType.ARTIFACT) \
		.activated(ActivatedAbility.new("{3}", false, [BoardTheBargeEffect.new()],
			"{3}: Target creature gains islandwalk until end of turn.")) \
		.triggered(TriggeredAbility.new(
			Mtg.EventType.LEAVES_BATTLEFIELD, _sink,
			"When this artifact leaves the battlefield this turn, destroy the creatures it ferried. They can't be regenerated.",
			_is_self_leaving)) \
		.oracle("{3}: Target creature gains islandwalk until end of turn. When this artifact leaves the battlefield this turn, destroy that creature. A creature destroyed this way can't be regenerated. (A creature with islandwalk can't be blocked as long as defending player controls an Island.)")


static func _is_self_leaving(game: MtgGame, source: CardInstance, event: GameEvent) -> bool:
	var parting: Dictionary = event.data.get("memory", {})
	return event.data.get("instance") == source \
		and int(parting.get("passenger_turn", -1)) == game.turn_number \
		and not Array(parting.get("passengers", [])).is_empty()


static func _sink(game: MtgGame, _source: CardInstance, event: GameEvent) -> void:
	var parting: Dictionary = event.data.get("memory", {})
	if int(parting.get("passenger_turn", -1)) != game.turn_number:
		return   # "leaves the battlefield THIS TURN" — an older ferry expired
	# ONE RESOLUTION, ONE BRACKET (CR 704.3, 2026-09-10): every passenger of
	# this turn goes down with the Barge in ONE delayed trigger, so nothing
	# is swept between two of them. Nothing may return between the two
	# calls — a deferral left open freezes state-based actions for the rest
	# of the game.
	game.begin_simultaneous()
	for row in Array(parting.get("passengers", [])):
		var passenger := _passenger(game, row)
		if passenger != null and passenger.zone == Mtg.Zone.BATTLEFIELD:
			game.destroy(passenger, false)
	game.end_simultaneous()


## The creature a manifest row names, while it is still that object: a row
## is [id, layer_timestamp], or a bare id from an older manifest.
static func _passenger(game: MtgGame, row: Variant) -> CardInstance:
	if row is Array:
		var pair: Array = row
		if pair.size() < 2:
			return null
		var inst := game.find_instance(int(pair[0]))
		return inst if inst != null and inst.layer_timestamp == int(pair[1]) else null
	if row is int or row is float:
		return game.find_instance(int(row))
	return null


class BoardTheBargeEffect extends EffectBase:
	func _init() -> void:
		target_spec = TargetSpec.creature()

	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			target: TargetRef, _x_value: int = 0) -> void:
		var passenger := game.find_instance(target.instance_id)
		if passenger == null or passenger.zone != Mtg.Zone.BATTLEFIELD:
			return
		game.continuous.add_until_eot_landwalk(passenger.id, ["island"])
		# The manifest belongs to THIS turn only (see the header): a new
		# turn starts a fresh one.
		var manifest: Array = []
		if int(source.memory.get("passenger_turn", -1)) == game.turn_number:
			manifest = Array(source.memory.get("passengers", [])).duplicate(true)
		var row := [passenger.id, passenger.layer_timestamp]
		if not manifest.has(row):
			manifest.append(row)
		game._rec(source, &"memory")
		source.memory["passengers"] = manifest
		source.memory["passenger_turn"] = game.turn_number
		game.recalculate()

	func describe() -> String:
		return "target creature gains islandwalk until end of turn"
