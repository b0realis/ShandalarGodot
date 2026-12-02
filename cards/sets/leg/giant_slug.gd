extends CardScript
## Giant Slug — {1}{B} — Creature — Slug — 1/1 — (leg, common)
## Oracle: {5}: At the beginning of your next upkeep, choose a basic land
##         type. This creature gains landwalk of the chosen type until the
##         end of that turn. (It can't be blocked as long as defending
##         player controls a land of that type.)
##
## Implementation: the activation only ARMS the Slug — the landwalk itself
## arrives a whole turn later, which is the printed card's famous drawback
## and the reason it costs {5} for a 1/1's evasion. The arming is card-local
## memory (`armed_on_turn`, and `armed_count` for how many activations wait),
## read by an upkeep trigger. Each activation is its own delayed trigger
## (CR 603.7), so two activations before that upkeep are two choices and
## two landwalks; until the bug campaign of 2026-12-02 (C8) a second one
## re-armed the same grant.
##
## The type is chosen AT THAT UPKEEP, not at activation (DecisionAgent.
## choose_option, inside the trigger's resolution, so the pre-flight reaches
## it), and the heuristic names the type the defending player actually has
## most of — the only choice that does anything — and, for a further
## activation, the most common type not already chosen.
##
## The grant is until end of THAT turn, which is exactly
## GrantLandwalkEffect's until-EOT floating grant.


const BASIC_TYPES := ["plains", "island", "swamp", "mountain", "forest"]


func build() -> CardData:
	return CardData.new("Giant Slug", "{1}{B}", Mtg.CardType.CREATURE) \
		.pt(1, 1) \
		.with_subtypes(["slug"]) \
		.activated(ActivatedAbility.new("{5}", false, [ArmEffect.new()],
			"{5}: At the beginning of your next upkeep, this creature gains landwalk of a basic land type of your choice until end of turn.")) \
		.triggered(TriggeredAbility.new(
			Mtg.EventType.UPKEEP_START, _slither,
			"At the beginning of your next upkeep, choose a basic land type. This creature gains landwalk of the chosen type until the end of that turn.",
			_armed_and_yours)) \
		.oracle("{5}: At the beginning of your next upkeep, choose a basic land "
			+ "type. This creature gains landwalk of the chosen type until the end "
			+ "of that turn. (It can't be blocked as long as defending player "
			+ "controls a land of that type.)")


static func _armed_and_yours(game: MtgGame, source: CardInstance,
		event: GameEvent) -> bool:
	if int(event.data["player"]) != source.controller_id:
		return false
	var armed := int(source.memory.get("armed_on_turn", -1))
	# "Your NEXT upkeep": the arming turn's own upkeep has already gone by.
	return armed >= 0 and game.turn_number > armed


static func _slither(game: MtgGame, source: CardInstance, _event: GameEvent) -> void:
	var arms := maxi(1, int(source.memory.get("armed_count", 1)))
	game._rec(source, &"memory")
	source.memory.erase("armed_on_turn")
	source.memory.erase("armed_count")
	if not game.is_present(source):   # gone, or phased out (CR 702.26e)
		return
	var pid := source.controller_id
	var them := game.opponent_of(pid)
	var labels: Array[String] = []
	for t in BASIC_TYPES:
		labels.append(t.capitalize())
	var chosen_types: Array[String] = []
	for _arm in arms:
		# The heuristic names the type the DEFENDER actually has — the only
		# choice that makes the Slug unblockable — not one already chosen.
		var best := 0
		var most := -1
		for i in BASIC_TYPES.size():
			if chosen_types.has(BASIC_TYPES[i]):
				continue
			var count := 0
			for inst in game.players[them].battlefield:
				if inst.has_subtype(BASIC_TYPES[i]):
					count += 1
			if count > most:
				most = count
				best = i
		var picked := game.agents[pid].choose_option(game, pid, labels,
			"Choose a basic land type for Giant Slug", best)
		var chosen: String = BASIC_TYPES[clampi(picked, 0, BASIC_TYPES.size() - 1)]
		chosen_types.append(chosen)
		game.continuous.add_until_eot_landwalk(source.id, [chosen], false)
		game.recalculate()
		game.log_line("Giant Slug gains %swalk" % chosen)


class ArmEffect extends EffectBase:
	func resolve(game: MtgGame, source: CardInstance, _controller: int,
			_target: TargetRef, _x_value: int = 0) -> void:
		if source == null or source.zone != Mtg.Zone.BATTLEFIELD:
			return
		game._rec(source, &"memory")
		# A second activation before that upkeep is a second delayed
		# trigger: count it, and keep the first arming's turn.
		if source.memory.has("armed_on_turn"):
			source.memory["armed_count"] = maxi(1, int(source.memory.get("armed_count", 1))) + 1
		else:
			source.memory["armed_on_turn"] = game.turn_number
			source.memory["armed_count"] = 1

	func describe() -> String:
		return "arms the Slug's landwalk for your next upkeep"
