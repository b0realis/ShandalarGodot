extends GutTest
## MPN 0.3, THE AIM AND THE PROOF THAT RECORDING CHANGES NOTHING (campaign
## 2026-12-22, mcore). docs/mpn-specification.md §1: from the records
## through serial N alone, with no rules engine, a reader reconstructs what
## a neutral observer could see at that point.
##
## Whole seeded duels between two computer players are recorded. As each
## record is written the test folds it into a state of its own — the codec's
## fold, no engine — and at every twentieth record compares that state with
## the public table read straight from the engine by this test's own code:
## each seat's life, counters, hand and library counts and mana; every
## public card with its zone, controller, status, counters, marked damage
## and attachment; each graveyard in its order; the stack; the combat; the
## turn and the step. Then the whole record must read and be strictly valid.
##
## And the same duels are played with and without a recorder: the game's
## state at every turn (hands, libraries in their order, the table, the
## random number generator) and its whole log are the same.

const GREEN := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest",
	"Mountain", "Mountain", "Mountain", "Mountain", "Mountain",
	"Channel", "Channel", "Fireball", "Fireball", "Fireball",
	"Stream of Life", "Stream of Life", "Stream of Life", "Stream of Life",
	"Llanowar Elves", "Llanowar Elves", "Llanowar Elves", "Llanowar Elves",
	"Grizzly Bears", "Grizzly Bears", "Grizzly Bears", "Grizzly Bears",
	"Giant Growth", "Giant Growth", "Giant Growth", "Craw Wurm", "Craw Wurm",
	"Ironroot Treefolk", "Ironroot Treefolk", "Ironroot Treefolk", "Ironroot Treefolk"]
const BLACK := ["Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp", "Swamp",
	"Plains", "Plains", "Plains", "Plains",
	"Drain Life", "Drain Life", "Drain Life", "Drain Life", "Healing Salve", "Healing Salve", "Healing Salve",
	"Swords to Plowshares", "Swords to Plowshares", "Swords to Plowshares", "Greed", "Greed",
	"Soul Net", "Soul Net", "Holy Strength", "Holy Strength", "Unholy Strength",
	"Erg Raiders", "Erg Raiders", "Erg Raiders", "Erg Raiders", "Hypnotic Specter", "Hypnotic Specter",
	"Hypnotic Specter", "Sengir Vampire", "Sengir Vampire", "Dark Ritual"]

var _compared := 0
var _records := 0
var _kinds := {}
var _linked := 0


## One seeded duel: `{log, digests, text}`. [param watched]: recorded, and
## the fold compared with the engine as it goes.
func _duel(seed_value: int, deck_a: Array, deck_b: Array, watched: bool) -> Dictionary:
	var game := MtgGame.new()
	game.setup(deck_a, deck_b, "Alice", "Bob", 20, 20, seed_value)
	game.rules.set_fork("mana_burn", true)
	var ai0 := AiPlayer.new(0, AiProfile.magician())
	var ai1 := AiPlayer.new(1, AiProfile.magician())
	game.set_agent(0, ai0)
	game.set_agent(1, ai1)
	var recorder: MpnRecorder = null
	var lines: Array = []
	var names := {}
	var folded := {}
	if watched:
		lines.append(MpnCodec.header_text(MpnArchive.metadata(game, "test", "fold-%d" % seed_value, 1)))
		recorder = MpnRecorder.new(game)
		recorder.recorded.connect(func(kind: String, data: Dictionary) -> void:
			lines.append(MpnCodec.record_text(lines.size(), kind, data))
			_records += 1
			_kinds[kind] = int(_kinds.get(kind, 0)) + 1
			if kind == "state":
				MpnCodec.fold_patch(folded, data)
				for row: Dictionary in data.get("objects", []):
					names[row.id] = row.name
					if not row.has("was"): continue
					_linked += 1
					# A link joins two objects of one card: the same name, unless
					# one of them was a face-down permanent or spell.
					if String(row.name) != "Face-down card" and String(names.get(row.was, "")) != "Face-down card":
						assert_eq(String(names.get(row.was, "")), String(row.name), "%s was %s: one card" % [row.id, row.was])
				if lines.size() % 20 == 0 or data.has("combat"):
					_check_fold(folded, game, lines.size() - 1))
		recorder.observe()
	game.deal_opening_hands(7)
	game.start_duel(0)
	var digests := PackedStringArray()
	var turn := -1
	for step in 20000:
		if game.game_over: break
		if game.turn_number != turn:
			turn = game.turn_number
			digests.append(_digest(game))
		if ai0.act(game) == "" and ai1.act(game) == "" and not game.game_over: break
	digests.append(_digest(game))
	if recorder != null: recorder.detach()
	return {"log": "\n".join(game.log_lines), "digests": digests, "text": "".join(PackedStringArray(lines)),
		"over": game.game_over, "turns": game.turn_number}


## The whole game state as one string: hidden cards and their order, the
## table, the random number generator.
static func _digest(game: MtgGame) -> String:
	var parts := PackedStringArray(["t%d s%d a%d rng%d stack%d" % [game.turn_number, game.current_step(),
		game.active_player, game.rng.state, game.stack.size()]])
	for player in game.players:
		var mana := PackedStringArray()
		for color: String in Mtg.ManaColor: mana.append(str(player.mana_pool.total_of(Mtg.ManaColor[color])))
		parts.append("life%d poison%d mana%s" % [player.life, player.poison, ",".join(mana)])
		for zone: Array in [player.hand, player.library, player.battlefield, player.graveyard, player.exile, player.phased_out]:
			var names := PackedStringArray()
			for card: CardInstance in zone:
				names.append("%s/%d/%s/%d/%s/%d" % [card.data.card_name, card.id, "T" if card.tapped else "u",
					card.damage, str(card.counters), card.controller_id])
			parts.append("|".join(names))
	return "\n".join(parts).md5_text()


# ------------------------------------------------- the public view, here ----

## The public card rows the engine shows now, as sorted lines, by this
## test's own reading of the engine (no recorder code).
static func _engine_rows(game: MtgGame) -> Array:
	var rows: Array = []
	for player in game.players:
		for card: CardInstance in player.battlefield + player.phased_out:
			rows.append(_engine_row(game, card, "battlefield"))
		for card: CardInstance in player.graveyard: rows.append(_engine_row(game, card, "graveyard"))
		for card: CardInstance in player.exile: rows.append(_engine_row(game, card, "exile"))
		for card: CardInstance in player.ante: rows.append(_engine_row(game, card, "ante"))
		for card: CardInstance in player.hand:
			if card.revealed_in_hand or player.hand_revealed: rows.append(_engine_row(game, card, "hand"))
		var top := game.revealed_top_card(player.id)
		if top != null: rows.append(_engine_row(game, top, "library"))
	for item in game.stack:
		if item.kind == Mtg.StackKind.SPELL and item.card != null:
			rows.append(_engine_row(game, item.card, "stack"))
	rows.sort()
	return rows


static func _engine_row(game: MtgGame, card: CardInstance, zone: String) -> String:
	var masked := card.face_down and zone not in ["battlefield", "stack"]
	var host := ""
	if card.attached_to >= 0:
		var on := game.find_instance(card.attached_to)
		host = on.data.card_name if on != null else ""
	return "%s|%s|o%d|c%d|%s|%s|%s|%d/%d|d%d|%s|on:%s" % ["Face-down card" if card.face_down else card.data.card_name,
		zone, card.owner_id, card.controller_id, "T" if card.tapped and not masked else "u",
		"out" if card.phased_out else "in", "creature" if card.is_creature() and not masked else "-",
		0 if masked else card.cur_power, 0 if masked else card.cur_toughness, 0 if masked else card.damage,
		_counters({} if masked else card.counters), host]


static func _folded_rows(state: Dictionary) -> Array:
	var rows: Array = []
	for row: Dictionary in state.objects.values():
		var host := ""
		var on: Variant = row.get("attached_to", "")
		if on is String and state.objects.has(on): host = String(state.objects[on].name)
		rows.append("%s|%s|o%d|c%d|%s|%s|%s|%d/%d|d%d|%s|on:%s" % [row.name, row.zone, int(row.owner), int(row.controller),
			"T" if row.tapped else "u", "out" if row.get("phased_out", false) else "in",
			"creature" if row.creature else "-", int(row.power), int(row.toughness), int(row.damage),
			_counters(row.counters), host])
	rows.sort()
	return rows


static func _counters(counters: Dictionary) -> String:
	var keys := counters.keys()
	keys.sort()
	var out := PackedStringArray()
	for key: Variant in keys:
		if int(counters[key]) != 0: out.append("%s=%d" % [key, int(counters[key])])
	return ",".join(out)


func _check_fold(state: Dictionary, game: MtgGame, serial: int) -> void:
	_compared += 1
	var at := "record %d (turn %d)" % [serial, game.turn_number]
	assert_eq(int(state.turn), game.turn_number, at + ": the turn")
	assert_eq(int(state.active), game.active_player, at + ": the active player")
	assert_eq(String(state.step), "pregame" if game.turn_number == 0 else String(Mtg.Step.keys()[game.current_step()]).to_lower(), at + ": the step")
	for pid in 2:
		var seat: Dictionary = state.players[pid]
		var player: MtgPlayer = game.players[pid]
		assert_eq(int(seat.life), player.life, "%s: P%d's life" % [at, pid + 1])
		assert_eq(int(seat.hand), player.hand.size(), "%s: P%d's hand" % [at, pid + 1])
		assert_eq(int(seat.library), player.library.size(), "%s: P%d's library" % [at, pid + 1])
		assert_eq(int(seat.counters.get("poison", 0)), player.poison, "%s: P%d's poison" % [at, pid + 1])
		for color: String in Mtg.ManaColor:
			assert_eq(int(seat.mana.get(color, 0)), player.mana_pool.total_of(Mtg.ManaColor[color]), "%s: P%d's %s mana" % [at, pid + 1, color])
		# The graveyard in its order, bottom to top.
		var pile: Array = []
		for row: Dictionary in state.objects.values():
			if String(row.zone) == "graveyard" and int(row.owner) == pid: pile.append(row)
		pile.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.order) < int(b.order))
		var said: Array = []
		for row: Dictionary in pile: said.append(String(row.name))
		var lies: Array = []
		for card: CardInstance in player.graveyard: lies.append(card.data.card_name)
		assert_eq(said, lies, "%s: P%d's graveyard, bottom to top" % [at, pid + 1])
	assert_eq(_folded_rows(state), _engine_rows(game), at + ": every public card")
	assert_eq((state.stack as Array).size(), game.stack.size(), at + ": the stack's height")
	for i in game.stack.size():
		var item: StackItem = game.stack[i]
		assert_eq(int(state.stack[i].controller), item.controller, at + ": a stack item's controller")
		if item.kind == Mtg.StackKind.SPELL and item.card != null and not item.card.face_down:
			assert_eq(String(state.stack[i].name), item.card.data.card_name, at + ": a spell on the stack, bottom first")
	# The combat: who attacks, who blocks whom (creatures still in play).
	var attackers: Array = []
	for id: Variant in game.combat.attackers:
		var card := game.find_instance(int(id))
		if card != null and card.zone == Mtg.Zone.BATTLEFIELD and not card.phased_out: attackers.append(card.data.card_name)
	var told: Array = []
	for handle: String in state.combat.attackers: told.append(String(state.objects[handle].name))
	attackers.sort()
	told.sort()
	assert_eq(told, attackers, at + ": the attackers")
	for pair: Array in state.combat.blocks:
		assert_true(state.objects.has(pair[0]) and state.objects.has(pair[1]), at + ": a block names cards in play")


# ------------------------------------------------------------ the tests ----

func test_the_fold_alone_reconstructs_the_public_table_of_whole_duels() -> void:
	for seed_value: int in [11, 12]:
		var played := _duel(seed_value, GREEN, BLACK, true)
		assert_gt(int(played.turns), 3, "control: a real game (seed %d)" % seed_value)
		var parsed := MpnCodec.parse(String(played.text))
		assert_eq(String(parsed.error), "", "seed %d: the record reads" % seed_value)
		assert_eq(String(parsed.version), "MPN/0.3")
		var strict := MpnValidator.validate_bytes(String(played.text).to_utf8_buffer())
		assert_true(strict.ok, "seed %d: strictly valid: %s" % [seed_value, MpnValidator.describe(strict, 5)])
		assert_eq(strict.warnings, [], "seed %d: no warning" % seed_value)
	assert_gt(_compared, 20, "the fold was compared at many records (%d of %d)" % [_compared, _records])
	assert_gt(_linked, 10, "cards were followed by `was` (%d rows)" % _linked)
	assert_gt(int(_kinds.get("life", 0)), 0, "life changes outside damage were told (%s)" % str(_kinds))
	assert_gt(int(_kinds.get("damage", 0)), 0, "control: damage was dealt")


func test_recording_changes_no_game() -> void:
	var once := ""
	for seed_value: int in [11, 23]:
		var plain := _duel(seed_value, GREEN, BLACK, false)
		var recorded := _duel(seed_value, GREEN, BLACK, true)
		assert_eq(String(recorded.log).md5_text(), String(plain.log).md5_text(), "seed %d: the same log, line for line" % seed_value)
		assert_eq(Array(recorded.digests), Array(plain.digests), "seed %d: the same state at every turn" % seed_value)
		assert_gt((plain.digests as PackedStringArray).size(), 4, "control: several turns compared")
		if seed_value == 11: once = String(recorded.text)
	# And the same record twice: the writer is deterministic.
	var again := _duel(11, GREEN, BLACK, true)
	assert_eq(_body(once), _body(String(again.text)), "the same game, the same record")


## A record without its headers (their times and match ids differ).
static func _body(text: String) -> String:
	return text.substr(text.find("\n\n"))
