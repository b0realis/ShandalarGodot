class_name MpnRecorder
extends RefCounted
## [QoL] Neutral observer. No raw logs, RNG, deck lists, private choices,
## CardInstance.memory or engine IDs leave this boundary. Value copies only.
## This is an observational prototype, NOT a complete rules replay.

signal recorded(kind: String, data: Dictionary)
var game: MtgGame
var finished := false
var _last := {}
var _handles := {}
## Card id -> {id, zone} of the handle its last public life ended with, for
## a leave or a die told after the state that retired it ([method _event]).
var _retired := {}
## Card id -> {id, zone} of the handle a card had before its newest one: a
## card that left play for a PUBLIC zone has a new handle there before its
## leave or die is told, and MPN 0.2 names it by the handle it had in play
## ([method _left_handle]).
var _previous := {}
var _stack_handles := {}
var _next_object := 0
var _next_stack := 0
## The seats' public names, as the record's `Player.P1`/`Player.P2` headers
## say them ([method MpnArchive.start]); the game's own when empty. Only a
## sub-battle's comment reads them ([method _subgame_told]).
var seat_names: Array = []

func _init(source: MtgGame) -> void:
	game = source
	game.state_changed.connect(observe)
	game.event_occurred.connect(_event)
	game.information_revealed.connect(_reveal)
	game.game_ended.connect(_ended)
	Subgame.watchers.append(_subgame_told)

func detach() -> void:
	if game == null: return
	for pair in [[game.state_changed, observe], [game.event_occurred, _event],
		[game.information_revealed, _reveal], [game.game_ended, _ended]]:
		if pair[0].is_connected(pair[1]): pair[0].disconnect(pair[1])
	Subgame.watchers.erase(_subgame_told)
	game = null

func _emit(kind: String, data: Dictionary) -> void:
	if not finished: recorded.emit(kind, data.duplicate(true))

func _public_cards() -> Array:
	var out: Array = []
	for player in game.players:
		out.append_array(player.battlefield)
		out.append_array(player.graveyard)
		out.append_array(player.exile)
		out.append_array(player.ante)
		out.append_array(player.phased_out)
		out.append_array(_shown_hand(player))
		var top := game.revealed_top_card(player.id)
		if top != null: out.append(top)
	for item in game.stack:
		if item.kind == Mtg.StackKind.SPELL and item.card != null and not out.has(item.card): out.append(item.card)
	return out

## THE SHOWN CARDS OF A HAND IN A PUBLIC ORDER (MPN 0.2; spec §4: "Array
## order MUST NOT disclose secret library/hand ordering"). A hand keeps its
## cards in the order they arrived, so a hand made public (Telepathy,
## Revelation) listed — and numbered — in that order told which card was
## drawn or fetched when. By name, then printing and set, then a handle a
## card already had (a card shown before keeps its place), then the
## engine's id: that last only orders cards no one can tell apart.
func _shown_hand(player: MtgPlayer) -> Array:
	var shown: Array = []
	for card in player.hand:
		if card.revealed_in_hand or player.hand_revealed: shown.append(card)
	shown.sort_custom(func(a: CardInstance, b: CardInstance) -> bool:
		var left := _hand_key(a)
		var right := _hand_key(b)
		for i in left.size():
			if left[i] != right[i]: return left[i] < right[i]
		return false)
	return shown

func _hand_key(card: CardInstance) -> Array:
	var handle := _ref(card)
	return [card.data.card_name, String(card.get_meta(&"card_printing", "")), card.data.set_code,
		int(handle.substr(1)) if handle != "" else 1 << 62, card.id]

## The stamp a handle lives as long as ([method _sync_handles]): the zone
## and the battlefield timestamp; for a library's shown top card the
## library's top count too, so a top card that went through a shuffle, or
## left the top and came back, is a new object (MPN 0.2) — a hidden shuffle
## that left the same card on top must not say so.
func _stamp(card: CardInstance) -> Vector3i:
	var epoch := 0
	if card.zone == Mtg.Zone.LIBRARY and card.owner_id in [0, 1]:
		epoch = game.players[card.owner_id].library_top_epoch
	return Vector3i(card.zone, card.layer_timestamp, epoch)

func _sync_handles(cards: Array) -> void:
	var live := {}
	for card: CardInstance in cards:
		live[card.id] = true
		# A public-to-public move is a new object too. Battlefield stamps
		# distinguish a blink even if no intermediate state was observed.
		var stamp := _stamp(card)
		if not _handles.has(card.id) or _handles[card.id].stamp != stamp:
			# The handle it had in the zone it left, for its leave or die
			# ([method _left_handle]); one retired earlier is stale now.
			if _handles.has(card.id):
				_previous[card.id] = {"id": String(_handles[card.id].id), "zone": int(_handles[card.id].zone)}
			else:
				_previous.erase(card.id)
			_retired.erase(card.id)
			_next_object += 1
			_handles[card.id] = {"id": "o%d" % _next_object, "stamp": stamp, "zone": card.zone}
	for id in _handles.keys():
		if not live.has(id):
			_retired[id] = {"id": String(_handles[id].id), "zone": int(_handles[id].zone)}
			_previous.erase(id)
			_handles.erase(id)
			_rows.erase(id)
	var stack_live := {}
	for item in game.stack:
		stack_live[item.id] = true
		if not _stack_handles.has(item.id):
			_next_stack += 1
			_stack_handles[item.id] = "s%d" % _next_stack
	for id in _stack_handles.keys():
		if not stack_live.has(id): _stack_handles.erase(id)

## THE ENUMS' NAMES, built once (the recorder's performance pass,
## 2026-12-04): `Mtg.Zone.keys()` and its kind made a new array for every
## card of every observation, and the type names were looked up bit by bit.
## Positional, as `keys()[value]` read them.
##
## BUILT AS THE SCRIPT LOADS, READ-ONLY AFTER (2026-12-16). They were filled
## on the first observation and the type names on the first sight of each
## combination of types. Since the LAN host's computer seat decides on a
## thread of its own, the referee's record observes there, and two tables
## thinking at once would fill them together: the Deck Lab's crash of
## 2026-12-06 was such a static, filled on a first ask by two threads
## (`card_combos.gd`). Every combination of types is named here, once.
static var _zone_names: PackedStringArray = _lowered(Mtg.Zone.keys())
static var _keyword_names: PackedStringArray = _lowered(Mtg.Keyword.keys())
static var _stack_kind_names: PackedStringArray = _lowered(Mtg.StackKind.keys())
static var _step_names: PackedStringArray = _lowered(Mtg.Step.keys())
## [key, value] of Mtg.ManaColor and of Mtg.CardType, in their order.
static var _mana_keys: Array = _pairs_of(Mtg.ManaColor, false)
static var _type_bits: Array = _pairs_of(Mtg.CardType, true)
## cur_types -> its names, for every combination of the type bits (shared,
## never edited: a row is compared and copied on its way out, never changed
## in place).
static var _types_by_bits: Dictionary = _every_type_name()

static func _lowered(keys: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for key in keys: out.append(String(key).to_lower())
	return out

static func _pairs_of(names: Dictionary, lowered: bool) -> Array:
	var out: Array = []
	for key in names: out.append([String(key).to_lower() if lowered else key, names[key]])
	return out

static func _every_type_name() -> Dictionary:
	var pairs := _pairs_of(Mtg.CardType, true)
	var every := 0
	for pair in pairs: every |= int(pair[1])
	var out := {}
	for bits in every + 1:
		if bits & ~every: continue
		var names: Array = []
		for pair in pairs:
			if bits & int(pair[1]): names.append(pair[0])
		out[bits] = names
	return out

static func _types_of(bits: int) -> Array:
	var names: Variant = _types_by_bits.get(bits)
	if names != null:
		return names
	# A bit no CardType names: worked out each time, never kept.
	var out: Array = []
	for pair in _type_bits:
		if bits & int(pair[1]): out.append(pair[0])
	return out

func _ref(card: CardInstance) -> String:
	return "" if card == null else String(_handles.get(card.id, {}).get("id", ""))

## Card id -> [what its row was built from, the row]: an unchanged card's
## row is the same row again (the recorder's performance pass, 2026-12-04:
## every card of the table was built anew on every observation, a few
## microseconds each, thousands of times a duel). The kept row is never
## edited; a changed card gets a new one.
var _rows := {}

func _row_of(card: CardInstance) -> Dictionary:
	var key := _row_key(card)
	var kept: Variant = _rows.get(card.id)
	if kept != null and kept[0] == key: return kept[1]
	var row := _card(card)
	_rows[card.id] = [key, row]
	return row

## EVERYTHING [method _card] reads from [param card], as values: when none of
## it changed, neither did the row. KEEP THE TWO IN STEP — a field [method
## _card] starts to read must be added here, or its changes go unrecorded
## (tests/unit/test_mpn_02_writer.gd changes each one and looks).
func _row_key(card: CardInstance) -> Array:
	var attached := ""
	if card.attached_to >= 0: attached = _ref(game.find_instance(card.attached_to))
	return [_ref(card), card.zone, card.phased_out, card.face_down, card.owner_id, card.controller_id,
		card.tapped, card.is_creature(), card.cur_power, card.cur_toughness, card.damage, card.is_token,
		attached, card.data, String(card.get_meta(&"card_printing", "")), card.cur_types,
		card.cur_subtypes.duplicate(), card.cur_keywords.duplicate(), card.counters.duplicate()]

func _card(card: CardInstance) -> Dictionary:
	var zone: String = _zone_names[card.zone]
	if card.phased_out: zone = "phased_out"
	# A face-down exiled card still carries its printed characteristics in
	# the engine. Even its type or power would disclose hidden information.
	var masked := card.face_down and zone not in ["battlefield", "phased_out", "stack"]
	var row := {"id": _ref(card), "name": "Face-down card" if card.face_down else card.data.card_name,
		"owner": card.owner_id, "controller": card.controller_id, "zone": zone,
		"face_down": card.face_down, "tapped": false if masked else card.tapped, "creature": false if masked else card.is_creature(),
		"power": 0 if masked else card.cur_power, "toughness": 0 if masked else card.cur_toughness, "damage": 0 if masked else card.damage,
		"counters": {} if masked else card.counters.duplicate(), "attached_to": "", "token": false if masked else card.is_token}
	if card.attached_to >= 0: row.attached_to = _ref(game.find_instance(card.attached_to))
	if not card.face_down:
		row["definition_set"] = card.data.set_code
		row["printing"] = String(card.get_meta(&"card_printing", ""))
		row["rules_text"] = card.data.oracle_text
		row["types"] = _types_of(card.cur_types)
		# A copy: Array(x) is x itself, and the last state is kept as built
		# ([method observe]) — the engine's own array would change under it.
		var subtypes: Array = []
		subtypes.append_array(card.cur_subtypes)
		row["subtypes"] = subtypes
		var keywords: Array = []
		for key in card.cur_keywords: keywords.append(_keyword_names[key])
		row["keywords"] = keywords
	return row

func _target(target: TargetRef) -> Dictionary:
	if target.is_player: return {"player": "P%d" % (target.player_id + 1), "amount": target.amount}
	if target.is_ability: return {"stack": String(_stack_handles.get(target.ability_id, "")), "amount": target.amount}
	if target.is_damage: return {"damage": "pending", "amount": target.amount}
	return {"object": _ref(game.find_instance(target.instance_id)), "amount": target.amount}

func snapshot() -> Dictionary:
	var cards := _public_cards()
	_sync_handles(cards)
	var objects := {}
	for card: CardInstance in cards: objects[_ref(card)] = _row_of(card)
	var players: Array = []
	for player in game.players:
		var mana := {}
		for pair in _mana_keys: mana[pair[0]] = player.mana_pool.total_of(pair[1])
		players.append({"life": player.life, "poison": player.poison, "hand": player.hand.size(), "library": player.library.size(), "mana": mana})
	var stack: Array = []
	for item in game.stack:
		var row := {"id": _stack_handles[item.id], "kind": _stack_kind_names[item.kind],
			"controller": item.controller, "source": _ref(item.card), "targets": [],
			"name": "Ability" if item.card == null or _ref(item.card).is_empty() else ("Face-down card" if item.card.face_down else item.card.data.card_name)}
		# Provisional targets/modes are not announced until the choice is made.
		# X and a mode only for an item that announces one (MPN 0.2: absent
		# is unreported, and a 0 on every item read as "X = 0").
		if not item.target_held:
			if announces_x(item): row["x"] = item.x_value
			var mode := announced_mode(item)
			if mode >= 0: row["mode"] = mode
			for target in item.targets: row.targets.append(_target(target))
		stack.append(row)
	return {"turn": game.turn_number, "active": game.active_player,
		"step": "pregame" if game.turn_number == 0 else _step_names[game.current_step()],
		"players": players, "objects": objects, "stack": stack,
		"combat": _combat()}

## WHO FIGHTS WHOM (campaign 1217m, the MPN findings mpn-1..3 of
## 2026-12-16). The engine keeps a creature that died in its combat until
## the phase ends (a rules matter of its own), keeps a creature's second
## and later blocks apart ([member CombatState.extra_blocks]), and lets a
## blocker declared against one member of a band block the whole band
## (CR 702.22h). The record said all three wrongly: a dead creature stayed
## attacking or blocking as a graveyard object, Two-Headed Giant of Foriys
## blocked only its first attacker, a band was blocked only where the block
## was declared. Now only creatures in play are named (spec §5, CR 506.4),
## and a blocker has one pair for every live attacker it blocks — the pairs
## the engine's own BLOCKED events and the record's `block` events give, in
## their order ([method MtgGame.declare_blockers]). A combat with none of
## these is written as before, byte for byte.
func _combat() -> Dictionary:
	var attackers: Array = []
	for id in game.combat.attackers:
		var card := game.find_instance(id)
		if _fighting(card): attackers.append(_ref(card))
	var blocks: Array = []
	for id in game.combat.blocks:
		var blocker := game.find_instance(id)
		if not _fighting(blocker): continue
		var told := {}
		for attacker_id in game.combat.attackers_blocked_by(id):
			for member_id in game.combat.band_of(attacker_id):
				if told.has(int(member_id)) or not game.combat.attackers.has(int(member_id)): continue
				var attacker := game.find_instance(int(member_id))
				if not _fighting(attacker): continue
				told[int(member_id)] = true
				blocks.append([_ref(blocker), _ref(attacker)])
	return {"attackers": attackers, "blocks": blocks}

## In play and public, with a handle: the only creatures a record's combat
## names (a phased-out one is out of combat, CR 702.26b).
func _fighting(card: CardInstance) -> bool:
	return card != null and card.zone == Mtg.Zone.BATTLEFIELD and not card.phased_out and _ref(card) != ""

## Does [param item] announce an X (CR 107.3, 601.2b)? The engine's own
## readings: a spell whose mana cost has {X} ([member ManaCost.has_x]),
## whose additional life payment is X (Hatred), or whose additional object
## cost counts X (Infernal Harvest); an activated ability whose cost has
## {X} or counts X. A repeated additional cost is no X (Taste of Paradise:
## [member CardData.repeated_additional_cost]), a trigger announces none.
static func announces_x(item: StackItem) -> bool:
	if item.card == null: return false
	if item.kind == Mtg.StackKind.SPELL:
		var data := item.card.data
		return data.cost.has_x or data.additional_life_is_x or MtgGame.OBJECT_COSTS.uses_x(data.object_costs)
	if item.kind == Mtg.StackKind.ABILITY:
		var ability := _activated(item)
		return ability != null and ((ability.cost != null and ability.cost.has_x) \
			or MtgGame.OBJECT_COSTS.uses_x(ability.object_costs))
	return false

## The ability [param item] was activated from: its effects are the
## ability's own list ([method MtgGame.activate_ability]). Null when the
## source no longer has it.
static func _activated(item: StackItem) -> ActivatedAbility:
	for list in [item.card.cur_activated_abilities, item.card.data.activated_abilities]:
		for ability in list:
			if ability is ActivatedAbility and is_same(ability.effects, item.effects): return ability
	return null

## The mode [param item] announced, -1 when it is not modal: a modal spell
## its printed row ([member StackItem.mode]), a spell whose OPPONENT chose
## the mode (Fatal Lore, [member CardData.opponent_modes]) that choice, a
## modal trigger ([member TriggeredAbility.modes]) its mode.
static func announced_mode(item: StackItem) -> int:
	if item.kind == Mtg.StackKind.SPELL and item.card != null:
		if chooses_a_mode(item.card.data): return item.mode
		if not item.card.data.opponent_modes.is_empty() and item.cost_paid.has("_opponent_mode"):
			return int(item.cost_paid["_opponent_mode"])
	elif item.kind == Mtg.StackKind.TRIGGER and item.trigger != null and not item.trigger.modes.is_empty():
		return item.mode
	return -1

## Is [param data] a "Choose one —" spell? [member CardData.modes] holds
## the PAYMENT ROWS of one spell as well — an alternative cost (Fireblast),
## a pitch, buyback — each with the effects of the row it pays for; a card
## whose rows are only those is no modal spell. The computer's own reading
## ([method AiPlayer._payment_rows_only]), kept here word for word.
static func chooses_a_mode(data: CardData) -> bool:
	if not data.is_modal(): return false
	var payments := 0
	for row in data.modes:
		if row["effects"] != data.modes[0]["effects"]: return true
		if not Dictionary(row).get("payment", {}).is_empty(): payments += 1
	return payments == 0

func observe() -> void:
	if game == null or finished or game.is_probing() or game.players.size() != 2: return
	var state := snapshot()
	var patch := {}
	for key in state:
		if key != "objects" and _last.get(key) != state[key]: patch[key] = state[key]
	var changed: Array = []
	var removed: Array = []
	var old: Dictionary = _last.get("objects", {})
	for id in state.objects:
		if old.get(id) != state.objects[id]: changed.append(state.objects[id])
	for id in old:
		if not state.objects.has(id): removed.append(id)
	if not changed.is_empty() or _last.is_empty(): patch["objects"] = changed
	if not removed.is_empty(): patch["removed"] = removed
	# Kept as built, not copied (the recorder's performance pass, 2026-12-04:
	# a deep copy of the whole board on every observation): a snapshot is
	# made of fresh containers, nothing edits it, and what leaves goes out
	# as a copy ([method _emit]).
	_last = state
	if not patch.is_empty(): _emit("state", patch)

func _event(event: GameEvent) -> void:
	if finished or game.is_probing(): return
	observe()
	var data := event.data
	var body := {}
	var kind := ""
	var pid := int(data.get("player", data.get("controller", -1)))
	if pid in [0, 1]: body["player"] = "P%d" % (pid + 1)
	var card: CardInstance = data.get("instance")
	if card != null and event.type in [Mtg.EventType.LEAVES_BATTLEFIELD, Mtg.EventType.DIES]:
		var left := _left_handle(card)
		if left != "": body["object"] = left
	elif card != null and _ref(card) != "": body["object"] = _ref(card)
	match event.type:
		Mtg.EventType.LAND_PLAYED: kind = "land"
		Mtg.EventType.SPELL_CAST: kind = "cast"
		Mtg.EventType.ABILITY_ACTIVATED: kind = "activate"
		Mtg.EventType.CARD_DRAWN:
			kind = "draw"
			body["count"] = 1
		Mtg.EventType.CARD_DISCARDED: kind = "discard"
		Mtg.EventType.ENTERS_BATTLEFIELD: kind = "enter"
		Mtg.EventType.LEAVES_BATTLEFIELD: kind = "leave"
		Mtg.EventType.DIES: kind = "die"
		Mtg.EventType.TAPPED_FOR_MANA: kind = "mana"
		Mtg.EventType.MANA_BURN:
			kind = "mana_burn"
			body["amount"] = int(data.amount)
		Mtg.EventType.BECAME_TAPPED: kind = "tap"
		Mtg.EventType.BECAME_UNTAPPED: kind = "untap"
		Mtg.EventType.REGENERATED: kind = "regenerate"
		Mtg.EventType.DECLARED_ATTACKERS:
			kind = "attack"
			body["player"] = "P%d" % (game.active_player + 1)
			body["objects"] = _last.combat.attackers.duplicate()
		Mtg.EventType.BLOCKED:
			kind = "block"
			body["attacker"] = _ref(data.attacker)
			body["blocker"] = _ref(data.blocker)
			# Who blocks: the blocker's controller (mpn-4, spec §6 permits
			# `player` on a `block`), so the move list tags a defender's block.
			var blocker: CardInstance = data.get("blocker")
			if blocker != null and blocker.controller_id in [0, 1]:
				body["player"] = "P%d" % (blocker.controller_id + 1)
		Mtg.EventType.DAMAGE_DEALT:
			kind = "damage"
			body["amount"] = int(data.amount)
			body["source"] = _ref(data.get("source"))
			body["target"] = "P%d" % (int(data.to_player) + 1) if data.has("to_player") else _ref(data.get("to_instance"))
	if kind != "": _emit(kind, body)
	if event.type == Mtg.EventType.DECLARED_ATTACKERS: _tell_bands()

## A BAND, TOLD (campaign 1217m, mpn-3). MPN 0.2 has no field for a band
## (CR 702.22), and spec §11 lets a `comment` describe a public action the
## format has none for: one comment for each band of two or more, right
## after the `attack`, naming its members as their rows name them, in the
## band's order — "Benalish Hero and Grizzly Bears attack as a band.", a
## band of three "A, B and C attack as a band.".
func _tell_bands() -> void:
	for band in game.combat.bands:
		var names := PackedStringArray()
		for id in band:
			var card := game.find_instance(int(id))
			if game.combat.attackers.has(int(id)) and _fighting(card):
				names.append("Face-down card" if card.face_down else card.data.card_name)
		if names.size() < 2: continue
		var last := names[names.size() - 1]
		names.remove_at(names.size() - 1)
		_emit("comment", {"text": "%s and %s attack as a band." % [", ".join(names), last]})

## THE HANDLE A `leave` OR A `die` NAMES (MPN 0.2): the one [param card] had
## in the zone it LEFT — the battlefield. The engine tells a departure after
## the move, and the state observed first has already given a card that
## went to a graveyard or exile its new handle there; Lightning Bolt on
## Grizzly Bears read `leave o7`, the graveyard's Bears, while a token that
## ceased was named by its handle in play. Gone where no one sees it (a
## token ceased, a card to a hand or a library) the state before the event
## retired that handle: the event still names it (spec §4, "Historical
## records retain their old handles and names"), not by none. A card never
## seen in play has no such handle: the event names no object rather than
## the wrong one.
func _left_handle(card: CardInstance) -> String:
	for known: Dictionary in [_handles, _previous, _retired]:
		if known.has(card.id) and int(known[card.id].zone) == Mtg.Zone.BATTLEFIELD:
			return String(known[card.id].id)
	return ""

## A SUB-BATTLE OF THIS GAME ([member Subgame.watchers]; MPN 0.2). While a
## person plays a Shahrazad sub-battle the main game waits with both
## libraries lifted out, and when it ends the libraries come back and a
## life is halved — nothing in the main game's own events says so, and the
## sub-battle itself is not recorded. A comment says it in plain words:
## told as it begins (before the libraries go, so the state that shows
## them empty follows the comment) and as it ends (before they come back).
func _subgame_told(parent: MtgGame, sub: Subgame, begun: bool) -> void:
	if parent != game or game == null or finished or game.is_probing(): return
	observe()
	var text := "A sub-battle begins, played with both libraries as decks; the main game waits."
	if not begun:
		var child := sub.child
		if child == null or child.is_draw or child.winner not in [0, 1]:
			text = "The sub-battle is over: a draw. Both players lose half their life, rounded up; the main game resumes."
		else:
			text = "The sub-battle is over: %s won. %s loses half their life, rounded up; the main game resumes." % [
				_seat_name(child.winner), _seat_name(1 - child.winner)]
	_emit("comment", {"text": text})

func _seat_name(pid: int) -> String:
	if pid < seat_names.size() and seat_names[pid] is String and not String(seat_names[pid]).is_empty():
		return seat_names[pid]
	return game.players[pid].player_name

func _reveal(viewer: int, _title: String, names: Array) -> void:
	if finished or game.is_probing() or viewer != -1: return
	# Titles can contain effect-authored prose; only the explicitly public
	# card names cross this boundary. Do not invent persistent hidden IDs.
	_emit("reveal", {"cards": names.duplicate()})
	observe()

func _ended(_winner: int) -> void:
	if finished or game.is_probing(): return
	observe()
	_emit("result", {"result": "1/2-1/2" if game.is_draw else ("1-0" if game.winner == 0 else "0-1")})
	finished = true
