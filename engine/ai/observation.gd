class_name AiObservation
extends RefCounted
## [QoL] The information boundary for planning and its cache keys.
## No game reference, opponent decklist, hidden hand identity, library
## order or random-generator state is returned. Records contain values only.


static func capture(game: MtgGame, seat: int, ignore_own: Array = [],
		ignore_own_resources := false) -> Dictionary:
	var out := {"seat": seat, "turn": game.turn_number, "step": game.current_step(),
		"active": game.active_player, "priority": game.priority_player,
		"attackers": game.awaiting_attackers, "blockers": game.awaiting_blockers,
		"damage_window": game.awaiting_damage_prevention,
		"regeneration_window": game.awaiting_regeneration,
		"over": game.game_over, "players": [], "stack": []}
	for player in game.players:
		var own: bool = player.id == seat
		var record := {"life": player.life, "hand_count": player.hand.size(),
			"library_count": player.library.size(), "battlefield": [],
			"graveyard": [], "exile": [], "ante": [], "known_hand": []}
		for card in player.hand:
			if own and ignore_own.has(card.id):
				record["hand_count"] -= 1
				continue
			if own or player.hand_revealed or card.revealed_in_hand:
				record["known_hand"].append(_card(card, true))
		for zone in ["battlefield", "graveyard", "exile", "ante"]:
			for card in player.get(zone):
				if own and zone == "battlefield" and ignore_own.has(card.id): continue
				# Face-down exile is not automatically visible to its owner
				# (Necropotence grants neither player permission to look).
				var entry := _card(card, (own and zone != "exile") or not card.face_down or (zone == "exile" and card.exile_visible_to == seat))
				if own and ignore_own_resources and zone == "battlefield" \
						and not card.cur_mana_abilities.is_empty():
					entry.erase("tapped")
				record[zone].append(entry)
		if not (own and ignore_own_resources):
			record["mana"] = _values(player.mana_pool)
		# Only the exposed top is observable, and only after the engine has
		# made it public. Never retain the rest of a library, including ours.
		if player.top_card_revealed and not player.library.is_empty():
			record["revealed_top"] = _card(player.library.back(), true)
		out["players"].append(record)
	for item in game.stack:
		var targets: Array = []
		for target in item.targets:
			targets.append([target.is_player, target.player_id, target.instance_id,
				target.is_damage, target.packet_id, target.amount])
		out["stack"].append({"id": item.id, "controller": item.controller,
			"card": item.card.id if item.card != null else -1,
			"x": item.x_value, "mode": item.mode, "targets": targets})
	return out


static func key(game: MtgGame, seat: int, ignore_own: Array = [],
		ignore_own_resources := false) -> String:
	return JSON.stringify(capture(game, seat, ignore_own, ignore_own_resources))


static func _card(card: CardInstance, known: bool) -> Dictionary:
	if not known:
		return {"id": card.id, "face_down": true, "controller": card.controller_id,
			"tapped": card.tapped, "damage": card.damage, "power": card.cur_power,
			"toughness": card.cur_toughness}
	var record := _values(card)
	record["name"] = card.data.card_name
	return record


static func _values(object: Object) -> Dictionary:
	var out: Dictionary = {}
	for property_name in _script_variables(object):
		var value: Variant = object.get(property_name)
		if _is_value(value):
			out[String(property_name)] = value.duplicate(true) \
				if value is Array or value is Dictionary else value
	return out


## [param object]'s script variables by name, in [method Object.get_property_list]'s
## order — listed once per script (smoothness campaign 2026-12-07): the
## list was asked of every visible card, 0.18 ms each for a card's 183
## properties, and a Sorcerer's or Wizard's cast plan keyed its cache with
## 15–41 ms of it ([method key]). The same names in the same order, so the
## key's text is what it was. An object without a script is listed afresh.
static func _script_variables(object: Object) -> Array:
	var script: Script = object.get_script()
	if script == null:
		return _listed(object)
	var id := script.get_instance_id()
	# The whole lookup under the lock (UndoLog.record_object's pattern):
	# the Deck Lab plays its games on several threads, and a Dictionary is
	# not safe to read while another thread writes it.
	_names_lock.lock()
	var names: Variant = _names_by_script.get(id)
	if names == null:
		names = _listed(object)
		names.make_read_only()   # shared by every thread that reads it
		_names_by_script[id] = names
	_names_lock.unlock()
	return names


static func _listed(object: Object) -> Array:
	var names: Array = []
	for property in object.get_property_list():
		if int(property["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			names.append(property["name"])
	return names


## Script instance id -> its variable names ([method _script_variables]).
## Names only, never an object (CONTRIBUTING.md: no static holds a card).
static var _names_by_script: Dictionary = {}
## Guards [member _names_by_script], reads included.
static var _names_lock := Mutex.new()


static func _is_value(value: Variant) -> bool:
	if value is Object or value is Callable or value is Signal: return false
	if value is Array:
		for entry in value:
			if not _is_value(entry): return false
	if value is Dictionary:
		for entry in value:
			if not _is_value(entry) or not _is_value(value[entry]): return false
	return true
