extends GutTest
## MPN 0.3, THE GAME'S READER (campaign 2026-12-22, mcore). The game writes
## MPN/0.3 and reads 0.1, 0.2 and 0.3, each by its own rules; an older
## record's states are brought to 0.3's shape as they are read, in one place
## ([method MpnCodec.normalize_patch]) — `zone: "phased_out"` is the
## battlefield with `phased_out: true`, `poison: n` is `counters` — so every
## reader of a parsed record (Past Games, the player, the table, the move
## list) sees one shape. docs/mpn-specification.md §9 and §11.

const HEAD := '[Notation "%s"]\n[Visibility "public"]\n[Coverage "public-observations"]\n[Started "2026-12-22T10:00:00Z"]\n[Match "m1"]\n[Player.P1 "Alice"]\n[Player.P2 "Bob"]\n\n'
const OLD_SEAT := {"life": 20, "poison": 0, "hand": 7, "library": 53, "mana": {}}
const SEAT := {"life": 20, "hand": 7, "library": 53, "mana": {}, "counters": {}}


static func _row(id: String, zone := "battlefield", extra := {}) -> Dictionary:
	var row := {"id": id, "name": "Sandbar Crocodile", "zone": zone, "owner": 0, "controller": 0, "power": 6,
		"toughness": 5, "damage": 0, "tapped": false, "face_down": false, "creature": true, "counters": {}}
	row.merge(extra, true)
	return row


## A record of [param version] whose first state holds [param seats] and
## [param rows], then [param more] as `[kind, data]` pairs.
static func _text(version: String, seats: Array, rows: Array, more: Array = []) -> String:
	var text := HEAD % version
	text += MpnCodec.record_text(1, "state", {"turn": 1, "step": "main1", "active": 0, "players": seats,
		"objects": rows, "stack": [], "combat": {"attackers": [], "blocks": []}})
	for i in more.size():
		text += MpnCodec.record_text(i + 2, String(more[i][0]), more[i][1])
	return text


func _old_seats(poison := 0) -> Array:
	var poisoned := OLD_SEAT.duplicate(true)
	poisoned["poison"] = poison
	return [poisoned, OLD_SEAT.duplicate(true)]


func test_the_game_writes_0_3_and_reads_the_three_versions() -> void:
	assert_eq(MpnCodec.VERSION, "MPN/0.3")
	assert_eq(Array(MpnCodec.READABLE), ["MPN/0.1", "MPN/0.2", "MPN/0.3"])
	assert_true("command" in MpnCodec.ZONES, "0.3's command zone")
	assert_false("phased_out" in MpnCodec.ZONES, "phasing is no zone in 0.3")
	assert_true("life" in MpnCodec.KINDS, "0.3's life event")


func test_an_unknown_version_is_refused_naming_the_three_it_reads() -> void:
	var parsed := MpnCodec.parse(_text("MPN/0.4", [SEAT, SEAT], []))
	assert_eq(String(parsed.error), "This record is MPN/0.4; this game reads MPN/0.1, MPN/0.2 and MPN/0.3. A newer version of the game may open it.")


func test_an_older_record_is_read_and_brought_to_0_3s_shape() -> void:
	for version: String in ["MPN/0.1", "MPN/0.2"]:
		var parsed := MpnCodec.parse(_text(version, _old_seats(3), [_row("o1", "phased_out"), _row("o2")],
			[["state", {"objects": [_row("o1")]}], ["state", {"players": _old_seats(4)}]]))
		assert_eq(String(parsed.error), "", version + " reads")
		assert_eq(String(parsed.version), version, "and is still said to be " + version)
		var first: Dictionary = parsed.records[0].data
		assert_eq(String(first.objects[0].zone), "battlefield", "a phased-out card is on the battlefield")
		assert_eq(first.objects[0].get("phased_out"), true, "with the status")
		assert_eq(String(first.objects[1].zone), "battlefield")
		assert_false(first.objects[1].has("phased_out"), "a card in phase carries no status")
		assert_eq(first.players[0].get("counters"), {"poison": 3}, "poison is a counter")
		assert_false(first.players[0].has("poison"), "and no field of its own")
		assert_eq(first.players[1].get("counters"), {}, "no poison: no counters")
		assert_false(parsed.records[1].data.objects[0].has("phased_out"), "it phased in: the status is gone")
		assert_eq(parsed.records[2].data.players[0].get("counters"), {"poison": 4})
		var state := MpnCodec.state_at(parsed.records, 2)
		assert_eq(String(state.objects.o1.zone), "battlefield")
		assert_eq(int(state.players[0].counters.poison), 4, "the fold is 0.3's")


func test_an_older_record_without_poison_has_no_counters() -> void:
	var bare := {"life": 20, "hand": 7, "library": 53, "mana": {}}
	var parsed := MpnCodec.parse(_text("MPN/0.2", [bare, bare], []))
	assert_eq(String(parsed.error), "")
	assert_eq(parsed.records[0].data.players[0].get("counters"), {}, "unreported poison: no counters")


func test_normalizing_is_one_function_and_changes_no_0_3_state() -> void:
	var patch := {"players": [SEAT.duplicate(true), SEAT.duplicate(true)], "objects": [_row("o1", "battlefield", {"phased_out": true})]}
	var before := patch.duplicate(true)
	MpnCodec.normalize_patch(patch)
	assert_eq(patch, before, "a 0.3 state is left as it is")
	var old := {"players": _old_seats(2), "objects": [_row("o1", "phased_out")], "removed": ["o7"]}
	MpnCodec.normalize_patch(old)
	MpnCodec.normalize_patch(old)
	assert_eq(old.players[0], {"life": 20, "hand": 7, "library": 53, "mana": {}, "counters": {"poison": 2}}, "twice is once")
	assert_eq(String(old.objects[0].zone), "battlefield")
	assert_eq(old.objects[0].phased_out, true)
	assert_eq(old.removed, ["o7"])


func test_a_0_3_record_reads_with_everything_0_3_defines() -> void:
	var seats := [{"life": 20, "hand": 7, "library": 53, "mana": {}, "counters": {"energy": 3, "poison": 1}}, SEAT]
	var rows := [_row("o1", "battlefield", {"phased_out": true}), _row("o2", "battlefield", {"attached_to": "P2"}),
		_row("o3", "command"), _row("o4", "graveyard", {"order": 0}), _row("o5", "graveyard", {"order": 4})]
	var parsed := MpnCodec.parse(_text("MPN/0.3", seats, rows, [
		["state", {"removed": ["o5"], "objects": [_row("o6", "exile", {"was": "o5"})]}],
		["life", {"player": "P1", "change": -2, "cause": "payment"}],
		["life", {"player": "P2", "change": 3}]]))
	assert_eq(String(parsed.error), "")
	assert_eq(String(parsed.version), "MPN/0.3")
	var state := MpnCodec.state_at(parsed.records, 3)
	assert_eq(state.objects.o1.phased_out, true)
	assert_eq(String(state.objects.o2.attached_to), "P2")
	assert_eq(String(state.objects.o3.zone), "command")
	assert_eq(String(state.objects.o6.was), "o5")
	assert_eq(int(state.players[0].counters.energy), 3)
	assert_eq(String(parsed.records[2].kind), "life")


func test_each_version_is_read_by_its_own_fields() -> void:
	var cases := [
		["0.3 with 0.2's poison", "MPN/0.3", _old_seats(), [], []],
		["0.3 without counters", "MPN/0.3", [{"life": 20, "hand": 7, "library": 53, "mana": {}}, SEAT], [], []],
		["0.3 with the phased_out zone", "MPN/0.3", [SEAT, SEAT], [_row("o1", "phased_out")], []],
		["0.2 with counters", "MPN/0.2", [SEAT, SEAT], [], []],
		["0.2 with a was", "MPN/0.2", _old_seats(), [_row("o1")], [["state", {"removed": ["o1"], "objects": [_row("o2", "graveyard", {"was": "o1"})]}]]],
		["0.2 with an order", "MPN/0.2", _old_seats(), [_row("o1", "graveyard", {"order": 0})], []],
		["0.2 with the phased_out status", "MPN/0.2", _old_seats(), [_row("o1", "battlefield", {"phased_out": true})], []],
		["0.2 with the command zone", "MPN/0.2", _old_seats(), [_row("o1", "command")], []],
		["0.2 with a life event", "MPN/0.2", _old_seats(), [], [["life", {"player": "P1", "change": 2}]]],
		["0.1 with a life event", "MPN/0.1", _old_seats(), [], [["life", {"player": "P1", "change": 2}]]],
	]
	for row: Array in cases:
		assert_ne(String(MpnCodec.parse(_text(String(row[1]), row[2], row[3], row[4])).error), "", String(row[0]) + " is refused")


func test_the_reader_keeps_the_rules_a_fold_rests_on() -> void:
	var cases := [
		["a was that is still on the table", [_row("o1")], [["state", {"objects": [_row("o2", "graveyard", {"was": "o1"})]}]]],
		["a was that names its own row", [_row("o1")], [["state", {"removed": ["o1"], "objects": [_row("o2", "graveyard", {"was": "o2"})]}]]],
		["a was that is no handle", [_row("o1")], [["state", {"removed": ["o1"], "objects": [_row("o2", "graveyard", {"was": "P1"})]}]]],
		["an order twice in one pile", [_row("o1", "graveyard", {"order": 2}), _row("o2", "graveyard", {"order": 2})], []],
		["an order that is no count", [_row("o1", "graveyard", {"order": -1})], []],
		["a phased_out that is no boolean", [_row("o1", "battlefield", {"phased_out": "yes"})], []],
		["a phased-out card off the battlefield", [_row("o1", "graveyard", {"phased_out": true})], []],
		["a life event without a change", [], [["life", {"player": "P1", "change": 0}]]],
		["a life event without its player", [], [["life", {"change": 2}]]],
	]
	for row: Array in cases:
		assert_ne(String(MpnCodec.parse(_text("MPN/0.3", [SEAT, SEAT], row[1], row[2])).error), "", String(row[0]) + " is refused")
	# The same order in the two players' graveyards is two piles; an order
	# is free again once its card has left.
	var theirs := _row("o2", "graveyard", {"order": 2})
	theirs["owner"] = 1
	theirs["controller"] = 1
	assert_eq(String(MpnCodec.parse(_text("MPN/0.3", [SEAT, SEAT], [_row("o1", "graveyard", {"order": 2}), theirs])).error), "")
	assert_eq(String(MpnCodec.parse(_text("MPN/0.3", [SEAT, SEAT], [_row("o1", "graveyard", {"order": 2})],
		[["state", {"removed": ["o1"], "objects": [_row("o2", "graveyard", {"order": 2})]}]])).error), "")


func test_the_older_examples_still_open_and_fold_to_0_3s_shape() -> void:
	var seen := {}
	for name: String in ["finished-game", "stopped-game", "knights-and-raiders", "mandurang-and-hydra", "goblins-and-treefolk"]:
		var bytes := FileAccess.get_file_as_bytes("res://docs/mpn-examples/%s.mpn" % name)
		var parsed := MpnCodec.parse_bytes(bytes)
		assert_eq(String(parsed.error), "", name)
		seen[String(parsed.version)] = true
		for record: Dictionary in parsed.records:
			if record.kind != "state": continue
			for seat: Dictionary in record.data.get("players", []):
				assert_false(seat.has("poison"), name + ": poison is a counter once read")
				assert_true(seat.get("counters") is Dictionary, name + ": every seat has counters once read")
			for row: Dictionary in record.data.get("objects", []):
				assert_ne(String(row.zone), "phased_out", name)
	assert_eq(seen.keys().size(), 2, "the 0.1 and the 0.2 examples")


## THE RECORDED 0.3 EXAMPLE: a whole duel between two computer players as
## the game records it now. It holds the case the MPN repository's issue 1
## asks about — two creatures of one name in play and spells aimed at one of
## them — and everything 0.3 writes: `was` chains, graveyards in their
## order, `life` events with their causes.
func test_the_recorded_0_3_example_holds_what_0_3_writes() -> void:
	var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/treefolk-and-raiders.mpn"))
	assert_eq(String(parsed.error), "")
	assert_eq(String(parsed.version), "MPN/0.3")
	assert_true(parsed.finished, "a finished game")
	var state := {}
	var history := {}
	var causes := {}
	var aimed_at_one_of_two := {}
	var longest_chain := 0
	for record: Dictionary in parsed.records:
		if record.kind == "life":
			causes[String(record.data.cause)] = true
			continue
		if record.kind != "state": continue
		MpnCodec.fold_patch(state, record.data)
		for row: Dictionary in record.data.get("objects", []):
			history[row.id] = row
			var length := 0
			var at: String = row.id
			while history.has(at) and history[at].has("was"):
				assert_eq(String(history[history[at].was].name), String(row.name), "a chain follows one card")
				at = history[at].was
				length += 1
			longest_chain = maxi(longest_chain, length)
		# Each graveyard is ordered whole, no order twice.
		var seen := {}
		for row: Dictionary in state.objects.values():
			if String(row.zone) != "graveyard": continue
			assert_true(row.has("order"), "every graveyard card has its place")
			var place := "%d/%d" % [int(row.owner), int(row.get("order", -1))]
			assert_false(seen.has(place), "no place twice")
			seen[place] = true
		# A spell aimed at one of two same-named creatures in play.
		for item: Dictionary in record.data.get("stack", []):
			for target: Dictionary in item.targets:
				var aimed: Variant = state.objects.get(target.get("object", ""))
				if aimed == null or String(aimed.zone) != "battlefield": continue
				for other: Dictionary in state.objects.values():
					if other.id != aimed.id and String(other.name) == String(aimed.name) and String(other.zone) == "battlefield":
						aimed_at_one_of_two["%s -> %s [%s]" % [item.name, aimed.name, aimed.id]] = true
	assert_gte(longest_chain, 2, "a card followed from the stack to play to its graveyard")
	assert_true(causes.has("gain") and causes.has("payment"), "life gained and life paid: " + str(causes.keys()))
	assert_true(aimed_at_one_of_two.has("Lightning Bolt -> Ironroot Treefolk [o29]"), str(aimed_at_one_of_two.keys()))
	assert_true(aimed_at_one_of_two.has("Disintegrate -> Ironroot Treefolk [o29]"), "two spells at the same one of two Treefolk")


## A 0.3 recording cut off in the middle of its last line is repaired as any
## other: every whole line kept, the end marked, never a result (§10).
func test_a_cut_0_3_recording_is_repaired_as_0_3() -> void:
	var whole := FileAccess.get_file_as_bytes("res://docs/mpn-examples/treefolk-and-raiders.mpn")
	var text := whole.get_string_from_utf8()
	var cut_at := text.find("\n400 ") + 40
	var cut := text.left(cut_at).to_utf8_buffer()
	assert_false(MpnValidator.validate_bytes(cut).ok, "control: the cut file is not valid")
	var fixed := MpnValidator.repair(cut)
	assert_eq(String(fixed.error), "")
	assert_true(fixed.cut, "only the unfinished last line was left out")
	assert_eq(int(fixed.kept_events), 399)
	var again := MpnValidator.validate_bytes(fixed.bytes)
	assert_true(again.ok, MpnValidator.describe(again, 5))
	assert_eq(String(again.version), "MPN/0.3")
	assert_false(again.finished, "a repair never invents a result")
	var parsed := MpnCodec.parse_bytes(fixed.bytes)
	assert_eq(String(parsed.error), "")
	assert_eq(String(parsed.records[-1].kind), "close")
	assert_eq(String(parsed.records[-1].data.reason), "recording-cut-off")
