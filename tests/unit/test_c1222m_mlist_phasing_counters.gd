extends GutTest
## THE MOVE LIST TELLS PHASING AND A PLAYER'S COUNTERS (MPN 0.3; issue 1 of
## the MPN repository asked the record for phasing as a status and for any
## counters on a player). docs/mpn-move-list.md §8: from the states alone, a
## permanent whose phased-out status changes is told — "Sandbar Crocodile
## phases out", "… phases in" — and a player's counters after they changed,
## "B poison 3" (the kinds one state changed on one line: bmpn-1, the bug
## campaign of 2026-12-22). An MPN 0.2 record's zone `phased_out` and its
## `poison` read the same.


func _document(records: Array, p1 := "White Wizard", p2 := "Black Wizard") -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": p1, "Player.P2": p2, "Started": "2026-12-22T12:00:00Z"},
		"records": out, "finished": true}


func _object(id: String, card_name: String, zone: String, owner := 0, types := ["creature"]) -> Dictionary:
	return {"id": id, "name": card_name, "zone": zone, "owner": owner, "controller": owner, "types": types}


func _lines(records: Array, index := 0) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][index]["lines"]


func _start(objects: Array = [], players: Array = [{"life": 20}, {"life": 20}]) -> Array:
	return ["state", {"turn": 1, "active": 0, "step": "untap", "objects": objects, "stack": [], "players": players}]


## [param card] phased out, as MPN [param version] writes it.
func _out(card: Dictionary, version: String) -> Dictionary:
	var row := card.duplicate()
	if version == "0.3":
		row["phased_out"] = true
	else:
		row["zone"] = "phased_out"
	return row


func test_a_permanent_phasing_out_and_in_is_told_from_the_states() -> void:
	for version in ["0.2", "0.3"]:
		var crocodile := _object("o3", "Sandbar Crocodile", "battlefield")
		var aura := _object("o4", "Unholy Strength", "battlefield", 0, ["enchantment"])
		var other := _object("o5", "Sandbar Crocodile", "battlefield", 1)
		var records := [_start([crocodile, aura, other, _out(_object("o6", "Teferi's Imp", "battlefield", 1), version)]),
			["state", {"objects": [_out(crocodile, version), _out(aura, version)]}],
			["state", {"step": "main1", "objects": [_out(other, version)]}],
			["state", {"turn": 2, "active": 1, "step": "untap", "objects": [crocodile, aura]}],
			["state", {"objects": [other, _object("o6", "Teferi's Imp", "battlefield", 1)]}],
			["state", {"removed": ["o3"], "objects": [_object("o9", "Sandbar Crocodile", "graveyard")]}],
			["leave", {"object": "o3"}], ["die", {"object": "o3"}]]
		assert_eq(_lines(records), [["untap", "Sandbar Crocodile [o3], Unholy Strength phase out"],
			["main 1", "Sandbar Crocodile [o5] phases out"]], "MPN %s: which Crocodile, and its Aura with it" % version)
		assert_eq(_lines(records, 1), [["untap", "Sandbar Crocodile [o3], Unholy Strength phase in"],
			["", "Sandbar Crocodile [o5], Teferi's Imp phase in"], ["", "† Sandbar Crocodile [o3]"]],
			"MPN %s: back in; a card first seen phased out was never told going; a death is not a phasing's" % version)


func test_a_player_s_counters_are_told_when_they_change() -> void:
	var records := [_start([], [{"life": 20, "counters": {}}, {"life": 20, "counters": {"energy": 2}}]),
		["state", {"step": "main1", "players": [{"life": 20, "counters": {"poison": 1}}, {"life": 20, "counters": {"energy": 2}}]}],
		["state", {"players": [{"life": 20, "counters": {"poison": 3, "experience": 1}}, {"life": 20, "counters": {}}]}],
		["state", {"players": [{"life": 20}, {"life": 20}]}],
		["state", {"players": [{"life": 18, "counters": {"poison": 3, "experience": 1}}, {"life": 20, "counters": {"energy": 0}}]}],
		["comment", {"text": "x"}]]
	# One line a player a state since the bug campaign of 2026-12-22 (bmpn-1:
	# a line a kind was unbounded); it pinned "W experience 1" and "W poison 3"
	# apart.
	assert_eq(_lines(records), [["main 1", "W poison 1"], ["", "W experience 1, poison 3"], ["", "B energy 0"],
		["", "W −2 → 18"], ["", "{x}"]],
		"the kinds a state changed on one line, in code-point order, P1 before P2; a row that reports none changes none")


func test_an_older_record_s_poison_reads_as_a_counter() -> void:
	var records := [_start([], [{"life": 20, "poison": 0}, {"life": 20, "poison": 0}]),
		["state", {"step": "combat_damage", "players": [{"life": 20, "poison": 0}, {"life": 20, "poison": 2}]}],
		["state", {"players": [{"life": 20, "poison": 0}, {"life": 20, "poison": 10}]}],
		["result", {"result": "1-0"}]]
	assert_eq(_lines(records), [["damage", "B poison 2"], ["", "B poison 10"]], "MPN 0.1 and 0.2: `poison`")


func test_odd_counters_and_statuses_read_as_missing() -> void:
	var long := "e".repeat(100)
	var records := [_start([_object("o1", "Bear", "battlefield")], [{"life": 20, "counters": {}}, {"life": 20, "counters": []}]),
		["state", {"step": "main1", "objects": [{"id": "o1", "name": "Bear", "zone": "battlefield", "phased_out": "yes"}],
			"players": [{"life": 20, "counters": {long: 2, "a\nb": 1.0, "odd": "x", "big": 1e300}}, {"life": 20, "counters": 7}]}],
		["comment", {"text": "x"}]]
	assert_eq(_lines(records), [["main 1", "W a b 1, big 1000000, %s… 2" % "e".repeat(63)], ["", "{x}"]],
		"a label is written as a name; a count is clamped; a status that is no boolean is none (one line: bmpn-1)")


func test_the_symbols_explain_them() -> void:
	var explained := {}
	for entry in MpnMoveList.LEGEND:
		explained[String(entry[0])] = String(entry[1])
	assert_true(explained.has("phases out"), "phases out explained")
	assert_string_contains(String(explained.get("phases out", "")), "phases in")
	assert_true(explained.has("B poison 3"), "a player's counters explained")
	assert_false(MpnMoveList.NOT_TOLD.contains("phasing"), "phasing is told")
