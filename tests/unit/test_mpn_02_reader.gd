extends GutTest
## MPN 0.2 AND ITS READER (the MPN bug pass, 2026-12-04): the game writes
## MPN/0.2 and reads 0.1 and 0.2 alike; the codec's handles, live-object cap
## and copy-on-write states; and the move list's findings — names clipped
## (R1), no quadratic path (R3), line breaks and direction controls cleaned
## (R5), a sourceless cast (R6), the phase column (R8), clamped numbers (R9),
## the reading rules D7-D11 — and 0.2's `leave`/`die` naming the handle a
## card had in play.


# ------------------------------------------------------------ the codec --

const PLAYER := {"life": 20, "hand": 7, "library": 33, "mana": {}}


## A public record of [param notation] (null: no Notation header) holding
## [param states] after its initial state.
func _record_text(notation: Variant, states: Array = []) -> String:
	var headers := {"Visibility": "public", "Coverage": MpnCodec.COVERAGE,
		"Started": "2026-12-04T00:00:00Z", "Match": "m1", "Player.P1": "One", "Player.P2": "Two"}
	if notation != null:
		headers = {"Notation": notation}.merged(headers)
	var first := {"turn": 1, "step": "main1", "active": 0, "players": [PLAYER, PLAYER],
		"objects": [], "stack": [], "combat": {"attackers": [], "blocks": []}}
	var text := MpnCodec.header_text(headers) + MpnCodec.record_text(1, "state", first)
	for i in states.size():
		text += MpnCodec.record_text(i + 2, "state", states[i])
	return text


func _row(id: String, card_name := "c", zone := "battlefield") -> Dictionary:
	return {"id": id, "name": card_name, "zone": zone, "owner": 0, "controller": 0, "power": 0,
		"toughness": 0, "damage": 0, "tapped": false, "face_down": false, "creature": false, "counters": {}}


## Since MPN/0.3 (2026-12-22) the game writes 0.3; 0.1 and 0.2 still read.
func test_the_game_writes_0_2_and_reads_0_1_and_0_2() -> void:
	assert_eq(MpnCodec.VERSION, "MPN/0.3")
	assert_eq(MpnCodec.READABLE, ["MPN/0.1", "MPN/0.2", "MPN/0.3"])
	for version in ["MPN/0.1", "MPN/0.2"]:
		var parsed := MpnCodec.parse(_record_text(version))
		assert_eq(parsed.error, "", version + " reads")
		assert_eq(parsed.version, version, "the record's version returned")
	var example := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/finished-game.mpn"))
	assert_eq(example.error, "", "a 0.1 example keeps opening")
	assert_eq(example.version, "MPN/0.1")


func test_a_newer_version_is_refused_by_its_name_and_a_missing_one_said() -> void:
	var newer := MpnCodec.parse(_record_text("MPN/0.4"))
	assert_eq(newer.error, "This record is MPN/0.4; this game reads MPN/0.1, MPN/0.2 and MPN/0.3. A newer version of the game may open it.")
	assert_eq(newer.version, "", "a refusal names no version read")
	# A newer record's events are not judged by this version's rules first.
	var unknown_event := _record_text("MPN/0.4") + "2 phase {}\n"
	assert_string_contains(MpnCodec.parse(unknown_event).error, "This record is MPN/0.4;")
	for notation: Variant in [null, 2, "", " ", ["MPN/0.2"]]:
		assert_eq(MpnCodec.parse(_record_text(notation)).error, "Not an MPN record: the Notation header is missing.",
			str(notation))
	var long := MpnCodec.parse(_record_text("MPN/" + "9".repeat(100)))
	assert_eq(long.error, "This record is MPN/%s…; this game reads MPN/0.1, MPN/0.2 and MPN/0.3. A newer version of the game may open it." % "9".repeat(36),
		"a long version named back clipped")


func test_handles_take_up_to_nineteen_digits_without_an_engine_error() -> void:
	assert_true(MpnCodec._id("o9223372036854775807", "o"), "2^63-1: the largest handle")
	assert_true(MpnCodec._id("s1000000000000000000", "s"), "nineteen digits")
	assert_true(MpnCodec._id("o123456789012345678", "o"), "eighteen digits")
	assert_true(MpnCodec._id("o7", "o"))
	for refused in ["o9223372036854775808", "o9999999999999999999", "o12345678901234567890", "o0", "o01",
			"o+1", "o-1", "o", "o1.5", "x1", "o 1"]:
		assert_false(MpnCodec._id(refused, "o"), refused)
	assert_false(MpnCodec._id(7, "o"))
	assert_true(MpnCodec.valid_patch({"objects": [_row("o9223372036854775807")], "removed": ["o9223372036854775806"]}))
	assert_eq(MpnCodec.parse(_record_text("MPN/0.2", [{"objects": [_row("o9223372036854775807")]}])).error, "")


## 4,096 rows to a patch (the codec's bound on one array).
func _rows(from: int, count: int) -> Array:
	var rows: Array = []
	for i in count:
		rows.append(_row("o%d" % (from + i)))
	return rows


func test_a_record_holding_more_than_8192_objects_at_once_is_refused() -> void:
	assert_eq(MpnCodec.MAX_LIVE_OBJECTS, 8192)
	var full := [{"objects": _rows(1, 4096)}, {"objects": _rows(4097, 4096)}]
	assert_eq(MpnCodec.parse(_record_text("MPN/0.2", full)).error, "", "8,192 at once: read")
	var swapped := full + [{"removed": ["o1"], "objects": [_row("o9000")]}]
	assert_eq(MpnCodec.parse(_record_text("MPN/0.2", swapped)).error, "", "one removed, one added: still 8,192")
	var again := full + [{"objects": [_row("o5")]}]
	assert_eq(MpnCodec.parse(_record_text("MPN/0.2", again)).error, "", "a row replaced is no new object")
	var over := full + [{"objects": [_row("o9000")]}]
	assert_eq(MpnCodec.parse(_record_text("MPN/0.2", over)).error,
		"This record holds more than 8,192 public objects at once (line 12).")


func test_apply_patch_never_changes_its_state_and_shares_no_replaced_row() -> void:
	var state := MpnCodec.apply_patch({}, {"turn": 1, "players": [PLAYER, PLAYER], "stack": [],
		"objects": [_row("o1", "Bear"), _row("o2", "Wall")]})
	var before := state.duplicate(true)
	var row := _row("o1", "Bear", "graveyard")
	var patch := {"objects": [row], "removed": ["o2"], "stack": [{"id": "s1", "name": "Bolt", "targets": []}]}
	var after := MpnCodec.apply_patch(state, patch)
	assert_eq(state, before, "the state it was given is unchanged")
	assert_eq(after.objects.keys(), ["o1"])
	assert_eq(after.objects.o1.zone, "graveyard")
	row.zone = "exile"
	patch.stack[0].name = "Changed"
	assert_eq(after.objects.o1.zone, "graveyard", "the patch's row is copied, not shared")
	assert_eq(after.stack[0].name, "Bolt", "the patch's values are copied")
	assert_false(is_same(after.objects, state.objects), "a changed table is a new table")
	var quiet := MpnCodec.apply_patch(after, {"step": "end"})
	assert_true(is_same(quiet.objects, after.objects), "a patch that leaves the table alone shares it")
	assert_eq(after.get("step"), null, "and the state it was given still has no step")
	var missing := MpnCodec.apply_patch(after, {"removed": ["o99"]})
	assert_true(is_same(missing.objects, after.objects), "removing a handle it does not hold changes nothing")


func test_state_at_folds_in_place_to_the_same_state() -> void:
	var records: Array = []
	for patch in [{"turn": 1, "objects": [_row("o1")], "players": [PLAYER, PLAYER]},
			{"objects": [_row("o2")]}, {"removed": ["o1"], "step": "end"}]:
		records.append({"kind": "state", "data": patch})
	var folded := {}
	for record in records:
		folded = MpnCodec.apply_patch(folded, record.data)
	assert_eq(MpnCodec.state_at(records, 2), folded)
	var own := {}
	MpnCodec.fold_patch(own, records[0].data)
	records[0].data.objects[0].name = "Changed"
	assert_eq(own.objects.o1.name, "c", "fold_patch copies the patch's rows")


## A hostile record: 4,096 objects, then 20,000 patches that change nothing
## (it deep-copied the whole state for each: minutes in Past Games).
func test_empty_patches_over_a_full_table_cost_nothing() -> void:
	var state := MpnCodec.apply_patch({}, {"objects": _rows(1, 4096), "players": [PLAYER, PLAYER]})
	var started := Time.get_ticks_msec()
	for i in 20000:
		state = MpnCodec.apply_patch(state, {})
	var spent := Time.get_ticks_msec() - started
	gut.p("20,000 empty patches over 4,096 objects: %d ms" % spent)
	assert_lt(spent, 3000, "copy on write: an empty patch copies no row")
	assert_eq(state.objects.size(), 4096)


# ------------------------------------------------------------ the move list --

func _document(records: Array, p1 := "White Wizard", p2 := "Black Wizard") -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": p1, "Player.P2": p2, "Started": "2026-12-04T12:00:00Z"},
		"records": out, "finished": true}


func _object(id: String, card_name: String, zone: String, owner := 0, types := ["creature"]) -> Dictionary:
	return {"id": id, "name": card_name, "zone": zone, "owner": owner, "controller": owner, "types": types}


const START := {"turn": 1, "active": 0, "step": "main1", "objects": [], "stack": [],
	"players": [{"life": 20}, {"life": 20}]}


func _lines(records: Array, index := 0) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][index]["lines"]


func test_a_name_is_clipped_to_64_characters_and_a_list_to_32_entries() -> void:
	var long := "N".repeat(100)
	assert_eq(MpnMoveList.name_of(long), "N".repeat(63) + "…")
	assert_eq(MpnMoveList.name_of("N".repeat(64)), "N".repeat(64), "64 characters stay whole")
	var objects: Array = [_object("o1", long, "battlefield")]
	var attackers: Array = []
	for i in 40:
		objects.append(_object("o%d" % (i + 10), "Goblin %d" % i, "battlefield"))
		attackers.append("o%d" % (i + 10))
	attackers.append("o10")
	var records := [["state", START], ["state", {"step": "declare_attackers", "objects": objects}],
		["attack", {"player": "P1", "objects": attackers}]]
	var expected: PackedStringArray = []
	for i in 32:
		expected.append("Goblin %d" % i)
	assert_eq(_lines(records)[0][1], "⚔ " + ", ".join(expected) + ", … +9",
		"32 entries, then the names left out")
	var same: Array = []
	for i in 4096:
		same.append("o1")
	records = [["state", START], ["state", {"objects": [_object("o1", "x".repeat(8192), "battlefield")]}],
		["attack", {"player": "P1", "objects": same}]]
	assert_eq(_lines(records)[0][1], "⚔ %s… ×4096" % "x".repeat(63), "one long name 4,096 times: one entry")
	var read := MpnMoveList.read_game(_document([["state", START]], long, "Black Wizard"))
	assert_eq(read["tags"][0], ["N", "N".repeat(63) + "…"], "a player's name clipped in its tag")
	assert_eq(read["turns"][0]["heading"], "Turn 1 · %s…" % "N".repeat(63))


func test_targets_reveals_marks_and_blockers_are_lists_of_32() -> void:
	var objects: Array = []
	var aims: Array = []
	for i in 40:
		objects.append(_object("o%d" % (i + 10), "Elf %d" % i, "battlefield", 1))
		aims.append({"object": "o%d" % (i + 10)})
	var cards: Array = []
	for i in 34:
		cards.append("Card %d" % i)
	var records := [["state", START],
		["state", {"objects": objects + [_object("o1", "Pestilence", "stack", 0, ["enchantment"])],
			"stack": [{"source": "o1", "name": "Pestilence", "targets": aims}]}],
		["cast", {"player": "P1", "object": "o1"}],
		["reveal", {"player": "P1", "cards": cards + [7, null]}]]
	var lines := _lines(records)
	assert_string_ends_with(lines[0][1], ", Elf 31, … +8")
	assert_string_ends_with(lines[1][1], ", Card 31, … +2", "a non-string left out of the count")
	var blocks := [["state", START], ["state", {"step": "declare_blockers",
		"objects": objects + [_object("o1", "Craw Wurm", "battlefield")]}]]
	for i in 40:
		blocks.append(["block", {"attacker": "o1", "blocker": "o%d" % (i + 10)}])
	assert_string_ends_with(_lines(blocks)[0][1], ", Elf 31, … +8 block Craw Wurm")


func test_clean_turns_every_line_break_into_a_space_and_drops_direction_controls() -> void:
	for code in [0x85, 0x9F, 0x80, 0x2028, 0x2029, 0x0A, 0x0D, 0x7F]:
		assert_eq(MpnMoveList.clean("a" + char(code) + "b"), "a b", "U+%04X a space" % code)
	for code in [0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2066, 0x2067, 0x2068, 0x2069]:
		assert_eq(MpnMoveList.clean("a" + char(code) + "b"), "ab", "U+%04X dropped" % code)
	assert_eq(MpnMoveList.clean(char(0x2028) + " x " + char(0x85)), "x", "trimmed after mapping")
	assert_eq(MpnMoveList.clean(char(0xA0) + "x"), char(0xA0) + "x", "a no-break space is text")
	assert_eq(MpnMoveList.clean("Éowyn — 🐉"), "Éowyn — 🐉")
	var forged := "ok" + char(0x2028) + "Turn 9 · Black" + char(0x85) + "  main 1   Black Lotus" + char(0x202E) + "x"
	var said := MpnMoveList.text(_document([["state", START], ["comment", {"text": forged}]]))
	for code in [0x2028, 0x85, 0x202E]:
		assert_false(said.contains(char(code)), "U+%04X never written" % code)
	assert_string_contains(said, "{ok Turn 9 · Black   main 1   Black Lotusx}")


func test_numbers_are_written_as_whole_numbers() -> void:
	assert_eq(MpnMoveList.clean(5.0), "5", "str(5.0) is 5.0: not written")
	assert_eq(MpnMoveList.clean(-3.0), "-3")
	assert_eq(MpnMoveList.clean(5), "5")
	assert_eq(MpnMoveList.clean(2.5), "", "a fraction counts as missing")
	assert_eq(MpnMoveList.clean(1e300), "", "past fifteen digits counts as missing")
	assert_eq(MpnMoveList.clean(999999999999999.0), "999999999999999", "fifteen digits")
	assert_eq(MpnMoveList.clean(-999999999999999.0), "-999999999999999")
	assert_eq(MpnMoveList.clean(1e15), "")
	assert_eq(MpnMoveList.clean(1000000000000000), "", "an int past fifteen digits too")
	assert_eq(_lines([["state", START], ["comment", {"text": 12.0}]])[0][1], "{12}")


func test_a_cast_or_activation_naming_no_object_is_told_as_unknown() -> void:
	var records := [["state", START],
		["state", {"objects": [_object("o1", "Prodigal Sorcerer", "battlefield")],
			"stack": [{"source": "", "name": "Stale Trigger", "targets": [{"player": "P2"}]},
				{"source": "o1", "name": "Prodigal Sorcerer", "targets": [{"player": "P2"}]}]}],
		["cast", {"player": "P1"}],
		["activate", {}],
		["activate", {"object": "o1"}]]
	assert_eq(_lines(records), [["main 1", "?"], ["", "uses ?"], ["", "uses Prodigal Sorcerer → B"]],
		"no stale entry's name or targets")


func test_a_long_unknown_step_keeps_a_space_before_the_action() -> void:
	var records := [["state", START], ["state", {"step": "beginning_of_combat",
		"objects": [_object("o1", "Plains", "battlefield", 0, ["land"])]}], ["land", {"player": "P1", "object": "o1"}],
		["state", {"step": "precombat"}], ["comment", {"text": "x"}]]
	var said := MpnMoveList.text(_document(records))
	assert_string_contains(said, "\n  beginning_of_combat Plains\n")
	assert_string_contains(said, "\n  precombat {x}\n", "nine characters: one space")
	assert_string_contains(MpnMoveList.text(_document([["state", START], ["comment", {"text": "y"}]])),
		"\n  main 1   {y}\n", "a known phase padded as before")


func test_huge_numbers_are_clamped_never_cast_out_of_range() -> void:
	var records := [["state", {"turn": 1e300, "active": 1e300, "step": "main1", "objects": [
			_object("o1", "Rod", "battlefield", 1, ["artifact"]), _object("o2", "Fireball", "stack")],
			"stack": [{"source": "o2", "name": "Fireball", "x": 1e300, "targets": []}],
			"players": [{"life": 20}, {"life": 20}]}],
		["draw", {"player": "P2", "count": 1e300}],
		["cast", {"player": "P2", "object": "o2"}],
		["state", {"players": [{"life": -1e300}, {"life": 20}]}],
		["damage", {"source": "o1", "target": "P1", "amount": 1e300}],
		["state", {"players": [{"life": 1e300}, {"life": 20}]}],
		["mana_burn", {"player": "P1", "amount": -1e300}]]
	var read := MpnMoveList.read_game(_document(records))
	assert_eq(read["turns"][0]["heading"], "Turn 1000000 · Black Wizard")
	assert_eq(read["turns"][0]["lines"], [["main 1", "draws 1000000"], ["", "Fireball X=1000000"],
		["", "Rod deals 1000000 → W -1000000"], ["", "[W] burns 0 → W 1000000"]])


func test_a_block_tells_its_player_and_only_causes_own_damage() -> void:
	var records := [["state", START],
		["state", {"step": "declare_blockers", "objects": [_object("o1", "Knight", "battlefield"),
			_object("o2", "Wall", "battlefield", 1)]}],
		["block", {"player": "P2", "attacker": "o1", "blocker": "o2"}],
		["state", {"step": "main2", "objects": [_object("o3", "Prodigal Sorcerer", "battlefield")],
			"stack": [{"source": "o3", "name": "Prodigal Sorcerer", "targets": [{"player": "P2"}]}]}],
		["activate", {"player": "P1", "object": "o3"}],
		["regenerate", {"player": "P1", "object": "o3"}],
		["discard", {"player": "P1", "object": "o3"}],
		["state", {"players": [{"life": 20}, {"life": 19}]}],
		["damage", {"source": "o3", "target": "P2", "amount": 1}]]
	assert_eq(_lines(records), [["block", "[B] Wall blocks Knight"], ["main 2", "uses Prodigal Sorcerer → B 19"],
		["", "Prodigal Sorcerer regenerates"], ["", "discards Prodigal Sorcerer"]],
		"a regeneration or a discard names a card but deals no damage")


func test_life_changes_in_the_order_they_began_and_none_for_a_net_zero() -> void:
	var records := [["state", START],
		["state", {"players": [{"life": 20}, {"life": 18}]}],
		["state", {"players": [{"life": 23}, {"life": 17}]}],
		["comment", {"text": "x"}],
		["state", {"players": [{"life": 21}, {"life": 17}]}],
		["state", {"players": [{"life": 23}, {"life": 17}]}],
		["comment", {"text": "y"}]]
	assert_eq(_lines(records), [["main 1", "B −3 → 17"], ["", "W +3 → 23"], ["", "{x}"], ["", "{y}"]],
		"B first: its change began first; W back where it began: no −0")


func test_a_draw_is_written_one_half_each_in_its_tag_and_result() -> void:
	var said := MpnMoveList.text(_document([["state", START], ["result", {"result": "1/2-1/2"}]]))
	assert_string_contains(said, '[Result "½-½"]')
	assert_string_ends_with(said, "\n½-½\n")


func test_leaving_to_a_zone_without_a_mark_is_told_out_of_sight() -> void:
	var records := [["state", START], ["state", {"objects": [_object("o1", "Bear", "battlefield")]}],
		["comment", {"text": "x"}],
		["state", {"objects": [_object("o1", "Bear", "ante")]}], ["leave", {"object": "o1"}]]
	assert_eq(_lines(records)[0][1], "{x}; ⇥ Bear", "ante has no mark of its own")


# ------------------------------------------ MPN 0.2: the handle it had in play --

## A card's leave and die naming the battlefield handle the state before
## removed (MPN 0.2), where it went found by the row of its name that state
## added.
func test_a_0_2_leave_names_the_handle_the_card_had_in_play() -> void:
	var start := [["state", START], ["state", {"objects": [_object("o1", "Grizzly Bears", "battlefield"),
		_object("o2", "Holy Strength", "battlefield", 0, ["enchantment"]), _object("o3", "Scimitar", "battlefield"),
		_object("o4", "Elf", "battlefield"), _object("o5", "Wall", "battlefield")]}],
		["comment", {"text": "x"}]]
	var records := start + [
		["state", {"removed": ["o1", "o2"], "objects": [_object("o11", "Grizzly Bears", "graveyard"),
			_object("o12", "Holy Strength", "graveyard", 0, ["enchantment"])]}],
		["leave", {"object": "o1"}], ["die", {"object": "o1"}], ["leave", {"object": "o2"}],
		["state", {"removed": ["o3"], "objects": [_object("o13", "Scimitar", "exile")]}], ["leave", {"object": "o3"}],
		["state", {"removed": ["o4"]}], ["leave", {"object": "o4"}],
		["state", {"removed": ["o5"], "objects": [_object("o15", "Wall", "battlefield")]}], ["leave", {"object": "o5"}]]
	assert_eq(_lines(records)[0][1], "{x}; † Grizzly Bears, Holy Strength; ✕ Scimitar; ⇥ Elf",
		"graveyard, exile, out of sight; back in play untold; a death after its leave told once")


func test_two_cards_of_one_name_go_where_their_rows_went() -> void:
	var records := [["state", START], ["state", {"objects": [_object("o1", "Bear", "battlefield"),
		_object("o2", "Bear", "battlefield"), _object("o3", "Bear", "graveyard")]}],
		["comment", {"text": "x"}],
		# A Living Death: one Bear back in play, the two in play to the
		# graveyard (and one of them exiled instead).
		["state", {"removed": ["o1", "o2", "o3"], "objects": [_object("o20", "Bear", "battlefield"),
			_object("o21", "Bear", "graveyard"), _object("o22", "Bear", "exile")]}],
		["leave", {"object": "o1"}], ["die", {"object": "o1"}], ["leave", {"object": "o2"}]]
	assert_eq(_lines(records)[0][1], "{x}; † Bear [o1]; ✕ Bear [o2]",
		"off the battlefield first, each row had once; which of the two Bears each was (MPN 0.3)")


func test_a_0_1_leave_naming_the_new_handle_reads_as_before() -> void:
	var records := [["state", START], ["state", {"objects": [_object("o1", "Bear", "battlefield")]}],
		["comment", {"text": "x"}],
		["state", {"removed": ["o1"], "objects": [_object("o2", "Bear", "exile")]}], ["leave", {"object": "o2"}],
		["state", {"objects": [_object("o3", "Elf", "battlefield")]}],
		["state", {"removed": ["o3"]}], ["leave", {"object": "o3"}]]
	assert_eq(_lines(records)[0][1], "{x}; ✕ Bear; ⇥ Elf")


func test_an_unreported_x_or_mode_is_not_told() -> void:
	var records := [["state", START], ["state", {"objects": [_object("o1", "Fireball", "stack"),
		_object("o2", "Blaze", "stack"), _object("o3", "Rod", "stack")],
		"stack": [{"source": "o1", "name": "Fireball", "targets": []},
			{"source": "o2", "name": "Blaze", "x": 0, "mode": 0, "targets": []},
			{"source": "o3", "name": "Rod", "x": 3, "mode": 2, "targets": []}]}],
		["cast", {"player": "P1", "object": "o1"}], ["cast", {"player": "P1", "object": "o2"}],
		["cast", {"player": "P1", "object": "o3"}]]
	assert_eq(_lines(records), [["main 1", "Fireball"], ["", "Blaze"], ["", "Rod X=3"]])


## The two conformance records rewritten as a 0.2 writer writes them: each
## leave and die names the handle the card had in play, and a stack entry
## carries no x or mode it did not report. They read to the same move list.
func test_the_examples_written_as_0_2_render_to_the_same_move_lists() -> void:
	for example in ["knights-and-raiders", "mandurang-and-hydra"]:
		var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/%s.mpn" % example))
		var expected := FileAccess.get_file_as_string("res://docs/mpn-examples/%s.txt" % example)
		var rewritten := _as_0_2(parsed)
		assert_gt(rewritten.renamed, 0, "%s: some leave or die renamed" % example)
		assert_eq(MpnMoveList.text(rewritten.document), expected, "%s as 0.2" % example)


func _as_0_2(parsed: Dictionary) -> Dictionary:
	var document: Dictionary = parsed.duplicate(true)
	document.headers.Notation = "MPN/0.2"
	var names := {}
	var left := {}       # a handle added by the latest removing patch -> the handle it replaced
	var renamed := 0
	for record in document.records:
		if record.kind == "state":
			var gone: Array = []
			for id in record.data.get("removed", []):
				gone.append(id)
			if not gone.is_empty():
				left.clear()
			for row in record.data.get("objects", []):
				if not gone.is_empty() and not names.has(row.id):
					for id in gone:
						if names.get(id) == row.name and not left.values().has(id):
							left[row.id] = id
							break
				names[row.id] = row.name
			for entry in record.data.get("stack", []):
				for key in ["x", "mode"]:
					if entry.get(key) == 0:
						entry.erase(key)
		elif record.kind in ["leave", "die"] and left.has(record.data.get("object")):
			record.data.object = left[record.data.object]
			renamed += 1
	return {"document": document, "renamed": renamed}


# ------------------------------------------------------------ R3: no quadratic path --

func test_long_combats_and_many_deaths_read_in_linear_time() -> void:
	var objects: Array = [_object("o1", "Craw Wurm", "battlefield"), _object("o2", "Wall A", "battlefield", 1),
		_object("o3", "Wall B", "battlefield", 1), _object("o4", "Hydra", "battlefield")]
	var records: Array = [["state", START], ["state", {"step": "declare_attackers", "objects": objects}],
		["attack", {"player": "P1", "objects": ["o1", "o4"]}]]
	# 20,000 blocks of one attacker by two names in turn: one item.
	for i in 20000:
		records.append(["block", {"attacker": "o1", "blocker": "o2" if i % 2 == 0 else "o3"}])
	# 10,000 blocks of two attackers in turn, then 10,000 of the first
	# attacker's damage, each after a life change.
	for i in 10000:
		records.append(["block", {"attacker": "o4" if i % 2 == 0 else "o1", "blocker": "o2"}])
	for i in 10000:
		records.append(["state", {"players": [{"life": 20}, {"life": 19 - i % 2}]}])
		records.append(["damage", {"source": "o1", "target": "P2", "amount": 1}])
	# 20,000 cards gone on one item, each by a handle out of sight, and their
	# deaths after.
	records.append(["state", {"step": "main2"}])
	records.append(["comment", {"text": "x"}])
	for i in 20000:
		records.append(["leave", {"object": "o%d" % (100 + i)}])
	for i in 20000:
		records.append(["die", {"object": "o%d" % (100 + i)}])
	# 20,000 spells cast, then their permanents entering.
	var stack: Array = []
	var rows: Array = []
	for i in 20000:
		stack.append({"source": "s%d" % i, "name": "Spell %d" % i, "targets": []})
		rows.append(_object("p%d" % i, "Spell %d" % i, "battlefield"))
	records.append(["state", {"turn": 2, "active": 1, "stack": stack, "objects": rows}])
	for i in 20000:
		records.append(["cast", {"player": "P2", "object": "s%d" % i}])
	for i in 20000:
		records.append(["enter", {"player": "P2", "object": "p%d" % i}])
	var started := Time.get_ticks_msec()
	var read := MpnMoveList.read_game(_document(records))
	var spent := Time.get_ticks_msec() - started
	gut.p("150,000 hostile events read in %d ms" % spent)
	assert_lt(spent, 8000, "linear: it took minutes")
	var lines: Array = read["turns"][0]["lines"]
	assert_string_starts_with(lines[1][1], "Wall A, Wall B, Wall A")
	assert_string_ends_with(lines[1][1], ", … +19968 block Craw Wurm")
	assert_string_ends_with(lines[-1][1], ", … +19968", "the deaths replaced their ⇥ marks")
	assert_string_starts_with(lines[-1][1], "{x}; † o100, o101")
	assert_eq(read["turns"][1]["lines"].size(), 20000, "each permanent crossed its cast off, none told twice")


func test_a_move_list_past_four_million_characters_stops_and_says_so() -> void:
	# One stack entry naming 32 long targets, then cast and activate in turn
	# so no two lines are the same: about 2,100 characters a line.
	var objects: Array = [_object("o1", "Source", "battlefield")]
	var aims: Array = []
	for i in 32:
		objects.append(_object("o%d" % (i + 2), "T%02d" % i + "x".repeat(70), "battlefield"))
		aims.append({"object": "o%d" % (i + 2)})
	var records := [["state", START], ["state", {"objects": objects,
		"stack": [{"source": "o1", "name": "Source", "targets": aims}]}]]
	for i in 2500:
		records.append(["cast" if i % 2 == 0 else "activate", {"object": "o1"}])
	var turns: Array = MpnMoveList.read_game(_document(records))["turns"]
	var lines: Array = turns[-1]["lines"]
	assert_eq(lines[-1], ["", MpnMoveList.STOPPED], "the last line says the list stops")
	var told := 0
	for turn in turns:
		for line in turn["lines"]:
			told += String(line[1]).length()
	assert_lt(told, MpnMoveList.TEXT_LIMIT + 200, "and no more than the limit was told")
	assert_lt(lines.size(), 2500, "lines past the limit are not written")
	var text := MpnMoveList.text(_document(records))
	assert_string_contains(text, MpnMoveList.STOPPED)
	assert_true(text.ends_with("* (unfinished)\n") or text.contains("\n\n"), "the result still closes it")
