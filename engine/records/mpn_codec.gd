class_name MpnCodec
extends RefCounted
## [QoL] MPN 0.3: public observations, never executable game commands.
## See docs/mpn-specification.md. JSON values keep quoting portable and unambiguous.

## The version this game writes. 0.1 was the draft; 0.2 (the MPN bug pass,
## 2026-12-04) fixed which handle `leave`/`die` name and wrote a stack
## entry's `x`/`mode` only for a spell or ability that has one; 0.3
## (2026-12-22, the MPN repository's issue 1) sets the aim — the public
## state at any serial from the record alone — and adds what it lacked: an
## object's `was` (the handle the same card had before), `order` (its place
## in a pile) and `phased_out` (phasing is a status, no longer a zone), an
## attachment to a player, the `command` zone, a player's `counters` (where
## poison now is) and the `life` event.
const VERSION := "MPN/0.3"
## Every version this game reads, each by its own fields: a player's
## archive of 0.1 and 0.2 records keeps opening.
const READABLE := ["MPN/0.1", "MPN/0.2", "MPN/0.3"]
## The versions before 0.3. Their states are brought to 0.3's shape as they
## are read ([method normalize_patch]), so every reader sees one shape.
const OLDER := ["MPN/0.1", "MPN/0.2"]
const COVERAGE := "public-observations"
const MAX_BYTES := 32 * 1024 * 1024
const MAX_LINE := 1024 * 1024
const MAX_RECORDS := 100000
## The most public objects a record may hold at once (the MPN bug pass,
## 2026-12-04): every reader keeps the live table, and a viewer copies it.
const MAX_LIVE_OBJECTS := 8192
const KINDS := ["state", "land", "cast", "activate", "draw", "discard", "enter",
	"leave", "die", "mana", "attack", "block", "damage", "tap", "untap",
	"regenerate", "reveal", "mana_burn", "life", "result", "close", "comment"]
## The event kinds only MPN/0.3 has.
const NEW_KINDS := ["life"]
const ZONES := ["battlefield", "graveyard", "stack", "exile", "ante", "hand", "library", "command"]
## The zones of MPN/0.1 and MPN/0.2: no command zone, and phasing was one.
const OLD_ZONES := ["battlefield", "graveyard", "stack", "exile", "ante", "hand", "library", "phased_out"]
const PLAYER_KEYS := ["life", "hand", "library", "mana", "counters"]
const OLD_PLAYER_KEYS := ["life", "poison", "hand", "library", "mana"]
## An object row's fields in MPN/0.1 and MPN/0.2, and what MPN/0.3 adds.
const OLD_OBJECT_KEYS := ["id", "name", "zone", "owner", "controller", "power", "toughness", "damage",
	"tapped", "face_down", "creature", "counters", "attached_to", "token", "definition_set",
	"printing", "rules_text", "types", "subtypes", "keywords"]
const NEW_OBJECT_KEYS := ["phased_out", "order", "was"]

static func header_text(headers: Dictionary) -> String:
	var out := ""
	for key in headers:
		out += "[%s %s]\n" % [key, JSON.stringify(headers[key])]
	return out + "\n"

static func record_text(serial: int, kind: String, data: Dictionary) -> String:
	return "%d %s %s\n" % [serial, kind, JSON.stringify(data)]

## A file's or a download's BYTES, decoded strictly (hunt 2026-10-21): the
## specification makes invalid UTF-8 an error (§2, §9), and Godot's decoder
## replaces it with U+FFFD instead — a damaged record opened as if whole.
## A decode that does not encode back to the same bytes replaced something.
## A leading byte-order mark is passed over, as the decoder always did.
static func parse_bytes(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() > MAX_BYTES: return _error("Record exceeds the 32 MiB prototype limit.")
	var body := bytes
	if bytes.size() >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF: body = bytes.slice(3)
	var text := body.get_string_from_utf8()
	if text.to_utf8_buffer() != body: return _error("This file is not valid UTF-8 text.")
	return parse(text)

static func parse(text: String) -> Dictionary:
	if text.to_utf8_buffer().size() > MAX_BYTES: return _error("Record exceeds the 32 MiB prototype limit.")
	var headers := {}
	var records: Array = []
	var number := 0
	# The handles alive after each state patch (the MPN bug pass, 2026-12-04),
	# each with its place in an ordered pile ("" for none), and the places
	# taken (MPN/0.3: [method _fold_checks]).
	var live := {}
	var piles := {}
	var version := ""
	var older := false
	for raw in text.split("\n"):
		number += 1
		var line := raw.strip_edges()
		if line.is_empty() or line.begins_with("#"): continue
		if line.to_utf8_buffer().size() > MAX_LINE: return _error("Line %d is too long." % number)
		if line.begins_with("["):
			if not records.is_empty() or not line.ends_with("]"): return _error("Misplaced header at line %d." % number)
			var split := line.find(" ")
			if split < 2: return _error("Invalid header at line %d." % number)
			var key := line.substr(1, split - 1)
			if headers.has(key): return _error("Duplicate header: " + key)
			var json := JSON.new()
			if json.parse(line.substr(split + 1, line.length() - split - 2)) != OK:
				return _error("Invalid header value at line %d." % number)
			headers[key] = json.data
			continue
		# The version is known before the first event is read: a newer
		# record's events are not judged by this version's rules.
		if records.is_empty():
			var refused := _version_error(headers.get("Notation"))
			if refused != "": return _error(refused)
			version = String(headers.Notation)
			older = version in OLDER
		var parts := line.split(" ", false, 2)
		# The digits are counted BEFORE int() (the bug campaign c12, h5-3):
		# a 20-digit serial made the engine print "Cannot represent … as a
		# 64-bit signed integer" before the file was refused. No serial
		# needs more digits than the last one a record may hold.
		if parts.size() != 3 or not parts[0].is_valid_int() \
				or _digits(parts[0]) > str(MAX_RECORDS + 1).length() \
				or int(parts[0]) != records.size() + 1:
			return _error("Broken event sequence at line %d." % number)
		if parts[1] not in KINDS or (older and parts[1] in NEW_KINDS): return _error("Unsupported event: " + parts[1])
		var json := JSON.new()
		if json.parse(parts[2]) != OK or not json.data is Dictionary:
			return _error("Invalid event payload at line %d." % number)
		var payload: Dictionary = json.data
		if not _bounded(payload): return _error("Invalid or excessive event data at line %d." % number)
		if parts[1] == "state":
			if not valid_patch(payload, version): return _error("Invalid public state at line %d." % number)
			if older: normalize_patch(payload)
			if not _fold_checks(payload, live, piles): return _error("Invalid public state at line %d." % number)
			if live.size() > MAX_LIVE_OBJECTS:
				return _error("This record holds more than 8,192 public objects at once (line %d)." % number)
		if parts[1] == "result" and payload.get("result", "") not in ["1-0", "0-1", "1/2-1/2"]:
			return _error("Invalid result at line %d." % number)
		if parts[1] == "life" and not _valid_life(payload):
			return _error("Invalid life event at line %d." % number)
		records.append({"kind": parts[1], "data": payload})
		if records.size() > MAX_RECORDS: return _error("Too many events.")
	var refused := _version_error(headers.get("Notation"))
	if refused != "": return _error(refused)
	if not _literal(headers.get("Visibility"), "public") or not _literal(headers.get("Coverage"), COVERAGE):
		return _error("This viewer supports public-observation records only.")
	for key in ["Started", "Match", "Player.P1", "Player.P2"]:
		if not headers.get(key) is String or String(headers[key]).is_empty(): return _error("Missing header: " + key)
	if not _bounded(headers): return _error("Invalid metadata.")
	if records.is_empty() or records[0].kind != "state": return _error("Missing initial public state.")
	for key in ["turn", "step", "active", "players", "objects", "stack", "combat"]:
		if not records[0].data.has(key): return _error("Incomplete initial state: " + key)
	var finished := false
	var closed := false
	for record in records:
		if closed or (finished and record.kind not in ["close", "comment"]): return _error("Events follow the end of the game.")
		if record.kind == "result": finished = true
		if record.kind == "close": closed = true
	return {"headers": headers, "records": records, "finished": finished, "error": "",
		"version": String(headers.Notation)}

static func _error(message: String) -> Dictionary:
	return {"error": message, "headers": {}, "records": [], "finished": false, "version": ""}

## Why a record's `Notation` is not one this game reads, for the player; ""
## when it is. A version named back is clipped and kept to one line.
static func _version_error(notation: Variant) -> String:
	if not notation is String or String(notation).strip_edges().is_empty():
		return "Not an MPN record: the Notation header is missing."
	if notation in READABLE: return ""
	var named := ""
	for i in mini(String(notation).length(), 40):
		named += " " if String(notation).unicode_at(i) < 32 else String(notation)[i]
	if String(notation).length() > 40: named += "…"
	return "This record is %s; this game reads %s. A newer version of the game may open it." % [named, readable_words()]

## The versions this game reads, in words: "MPN/0.1, MPN/0.2 and MPN/0.3".
static func readable_words() -> String:
	var names := PackedStringArray(READABLE)
	var last := names[names.size() - 1]
	names.remove_at(names.size() - 1)
	return ", ".join(names) + " and " + last

## A `life` event (MPN/0.3 §6): whose life, and a change that is one.
static func _valid_life(data: Dictionary) -> bool:
	return data.get("player") in ["P1", "P2"] and _integer(data.get("change"), -(1 << 53), 1 << 53) and int(data.change) != 0

## [param patch]'s rows folded into the table of live handles — [param live]:
## handle -> its place in an ordered pile, "" for none; [param piles]: the
## places taken — with the two rules of MPN/0.3 a fold rests on (§5, §4):
## no two cards of one owner's pile in one zone share an `order`, and a
## row's `was` names neither itself nor an object still on the table. The
## strict validator has the rest ([MpnValidator]). False when one is broken.
static func _fold_checks(patch: Dictionary, live: Dictionary, piles: Dictionary) -> bool:
	for id in patch.get("removed", []):
		if String(live.get(id, "")) != "": piles.erase(live[id])
		live.erase(id)
	var rows: Array = patch.get("objects", [])
	for card in rows:
		if String(live.get(card.id, "")) != "": piles.erase(live[card.id])
	for card in rows:
		var place := ""
		if card.has("order"):
			place = "%s/%d/%d" % [card.zone, int(card.owner), int(card.order)]
			if piles.has(place): return false
			piles[place] = card.id
		live[card.id] = place
	for card in rows:
		if card.has("was") and (card.was == card.id or live.has(card.was)): return false
	return true

## AN OLDER RECORD'S STATE, BROUGHT TO MPN/0.3'S SHAPE, IN PLACE — the one
## place that knows what MPN/0.1 and MPN/0.2 wrote differently (spec §11):
## a row in zone `phased_out` is a `battlefield` row with `phased_out: true`
## (phasing is a status), and a player's `poison: n` is `counters:
## {"poison": n}` (no poison, or none reported: `{}`). [method parse] calls
## it for every state of an older record, so Past Games, the player, the
## table and the move list read one shape whatever the version; the
## record's own version stays in the parsed `version`. A 0.3 state is left
## as it is, and normalizing twice is normalizing once. A record once read
## is therefore in 0.3's shape: the game never writes one back (a file is
## copied byte for byte), and whoever did would write it as MPN/0.3.
static func normalize_patch(patch: Dictionary) -> void:
	var players: Variant = patch.get("players")
	if players is Array:
		for row: Variant in players:
			if not row is Dictionary or (row.get("counters") is Dictionary and not row.has("poison")): continue
			var counters: Dictionary = row.get("counters") if row.get("counters") is Dictionary else {}
			if _integer(row.get("poison"), 1, 1000000): counters["poison"] = int(row.poison)
			row["counters"] = counters
			row.erase("poison")
	var objects: Variant = patch.get("objects")
	if objects is Array:
		for row: Variant in objects:
			if row is Dictionary and row.get("zone") is String and row.zone == "phased_out":
				row["zone"] = "battlefield"
				row["phased_out"] = true

static func _literal(value: Variant, expected: String) -> bool:
	return value is String and value == expected

static func _bounded(value: Variant, depth := 0) -> bool:
	if depth > 12: return false
	if value is String: return value.length() <= 8192
	if value is Array or value is Dictionary:
		if value.size() > 4096: return false
		for key in value:
			if value is Dictionary:
				if not key is String or key.length() > 128 or not _bounded(value[key], depth + 1): return false
			elif not _bounded(key, depth + 1): return false
		return true
	return value == null or value is bool or value is int or (value is float and is_finite(value))

## Whether [param data] is a state patch of [param version] the game can
## show: its sections and rows of that version's fields (an MPN/0.3 row has
## no `poison` and no `phased_out` zone; an older one nothing 0.3 added, an
## attachment to a player included).
static func valid_patch(data: Dictionary, version := VERSION) -> bool:
	var older := version in OLDER
	for key in data:
		if key not in ["turn", "step", "active", "players", "objects", "removed", "stack", "combat"]: return false
	for key in ["turn", "active"]:
		if data.has(key) and not _integer(data[key], 0, 1000000): return false
	if data.has("active") and int(data.active) > 1: return false
	if data.has("step") and not data.step is String: return false
	if data.has("players"):
		if not data.players is Array or data.players.size() != 2: return false
		for player in data.players:
			if not player is Dictionary: return false
			for key in player:
				if key not in (OLD_PLAYER_KEYS if older else PLAYER_KEYS): return false
			if player.has("poison") and not _integer(player.poison, 0, 1000000): return false
			if not older:
				if not player.get("counters") is Dictionary: return false
				for label in player.counters:
					if not _integer(player.counters[label], 0, 1000000): return false
			for key in ["life", "hand", "library"]:
				if not player.has(key) or not _integer(player[key], -1000000 if key == "life" else 0, 1000000): return false
			if not player.get("mana") is Dictionary: return false
			for key in player.mana:
				if key not in ["W", "U", "B", "R", "G", "C"] or not _integer(player.mana[key], 0, 1000000): return false
	if data.has("objects"):
		if not data.objects is Array: return false
		var ids := {}
		for card in data.objects:
			if not card is Dictionary or not _id(card.get("id", ""), "o") or ids.has(card.id): return false
			for key in card:
				if key not in OLD_OBJECT_KEYS and (older or key not in NEW_OBJECT_KEYS): return false
			ids[card.id] = true
			if not card.get("name") is String or card.get("zone") not in (OLD_ZONES if older else ZONES): return false
			if card.has("phased_out") and (not card.phased_out is bool or (card.phased_out and card.zone != "battlefield")): return false
			if card.has("order") and not _integer(card.order, 0, 1000000): return false
			if card.has("was") and not _id(card.was, "o"): return false
			# An attachment to a player is MPN/0.3's (§11; campaign 2026-12-22b,
			# bmpn-5: an older record with one read, and Past Games said
			# "Attached: …" for a version that never had it).
			if older and card.get("attached_to") is String and card.attached_to in ["P1", "P2"]: return false
			for key in ["owner", "controller"]:
				if not _integer(card.get(key), 0, 1): return false
			for key in ["power", "toughness", "damage"]:
				if not _integer(card.get(key), -1000000, 1000000): return false
			for key in ["tapped", "face_down", "creature"]:
				if not card.get(key) is bool: return false
			if not card.get("counters") is Dictionary: return false
			if card.face_down:
				if card.name != "Face-down card": return false
				for key in ["definition_set", "printing", "rules_text", "types", "subtypes", "keywords"]:
					if card.has(key): return false
	if data.has("removed"):
		if not data.removed is Array: return false
		for id in data.removed:
			if not _id(id, "o"): return false
	if data.has("stack"):
		if not data.stack is Array: return false
		for item in data.stack:
			if not item is Dictionary or not _id(item.get("id", ""), "s") or not item.get("name") is String: return false
			if not item.get("targets") is Array: return false
	if data.has("combat"):
		if not data.combat is Dictionary: return false
		if not data.combat.get("attackers") is Array or not data.combat.get("blocks") is Array: return false
		for id in data.combat.attackers:
			if not _id(id, "o"): return false
		for pair in data.combat.blocks:
			if not pair is Array or pair.size() != 2 or not _id(pair[0], "o") or not _id(pair[1], "o"): return false
	return true

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and float(value) == floor(float(value)) and value >= low and value <= high

## A handle: the prefix, then a positive number in plain digits (no sign,
## no leading zero) up to 2^63-1. int() is never called: on 19 digits past
## the largest it prints an engine ERROR (the bug campaign c12, h5-3), so a
## 19-digit number is compared as text with the largest (the MPN bug pass,
## 2026-12-04: 18 digits had been the limit).
static func _id(value: Variant, prefix: String) -> bool:
	if not value is String or not value.begins_with(prefix): return false
	var number: String = value.substr(prefix.length())
	if number.is_empty() or number.length() > 19 or not number.is_valid_int() or number[0] in ["+", "-", "0"]: return false
	return number.length() < 19 or number <= "9223372036854775807"

## The significant digits of an integer token is_valid_int() passed.
static func _digits(token: String) -> int:
	return token.trim_prefix("+").trim_prefix("-").lstrip("0").length()

## [param state] with [param patch] folded in, as a NEW state; [param state]
## itself is never changed. COPY ON WRITE (the MPN bug pass, 2026-12-04): it
## deep-copied the whole state for every patch, and a record of 4,096
## objects and 100,000 empty patches froze Past Games for minutes. The new
## state shares with [param state] every row and value the patch leaves
## alone, and copies the table of objects only when the patch changes it.
## Nothing shared is ever written, as a row is replaced whole (MPN §7): a
## caller treats a state it did not make as read-only, or deep-copies it.
## A table still costs its size to copy (about 1.5 ms for 8,192 rows):
## a caller folding many patches into a state of its own uses
## [method fold_patch].
static func apply_patch(state: Dictionary, patch: Dictionary) -> Dictionary:
	var out := state.duplicate()
	var objects: Dictionary = state.objects if state.get("objects") is Dictionary else {}
	if _changes_objects(objects, patch): objects = objects.duplicate()
	out.objects = objects
	fold_patch(out, patch)
	return out

## Folds [param patch] into [param state] IN PLACE, in time of the patch's
## size: for a caller that owns [param state] outright, no row or value of
## it shared with another state (one built from {} by this function, or a
## deep copy). The patch's rows and values are copied, never shared.
static func fold_patch(state: Dictionary, patch: Dictionary) -> void:
	if not state.get("objects") is Dictionary: state.objects = {}
	for key in patch:
		if key not in ["objects", "removed"]: state[key] = patch[key].duplicate(true) if patch[key] is Array or patch[key] is Dictionary else patch[key]
	for id in patch.get("removed", []): state.objects.erase(id)
	for card in patch.get("objects", []): state.objects[card.id] = card.duplicate(true)

## Whether [param patch] adds, replaces or removes a row of [param objects].
static func _changes_objects(objects: Dictionary, patch: Dictionary) -> bool:
	var rows: Variant = patch.get("objects", [])
	if rows is Array and not rows.is_empty(): return true
	var removed: Variant = patch.get("removed", [])
	if removed is Array:
		for id in removed:
			if objects.has(id): return true
	return false

## The state after record [param index]: one state of its own, folded in
## place from nothing.
static func state_at(records: Array, index: int) -> Dictionary:
	var state := {}
	for i in mini(index + 1, records.size()):
		if records[i].kind == "state": fold_patch(state, records[i].data)
	return state

static func summary(record: Dictionary) -> String:
	return String(record.kind).capitalize() + "  " + JSON.stringify(record.data)
