extends GutTest
## THE MOVE LIST TELLS A PLAYER'S COUNTERS ON ONE LINE A STATE (campaign
## 2026-12-22b, bmpn-1). docs/mpn-move-list.md §8 made one line for every
## kind of counter a state changed, and a record may give a player 4,096
## kinds and change them all in every state: a record the strict validator
## calls valid made millions of lines' worth of items — about five seconds
## and two gigabytes for 3 MB of it, ten times that at the 32 MiB a record
## may be. The kinds one state changes for one player are now ONE line, a
## list as every other list of the move list (32 entries, then "… +n"):
## "B poison 3" as before for one kind, "W experience 1, poison 3" for two.
## At most two such lines a state, so the reading stays within the record's
## 100,000 events.


func _document(records: Array) -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": "White Wizard", "Player.P2": "Black Wizard", "Started": "2026-12-22T12:00:00Z"},
		"records": out, "finished": true}


func _lines(records: Array) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][0]["lines"]


func _start(first: Dictionary, second: Dictionary) -> Array:
	return ["state", {"turn": 1, "active": 0, "step": "main1", "objects": [], "stack": [],
		"players": [{"life": 20, "counters": first}, {"life": 20, "counters": second}]}]


func _seats(first: Dictionary, second: Dictionary) -> Array:
	return ["state", {"players": [{"life": 20, "counters": first}, {"life": 20, "counters": second}]}]


func test_one_kind_reads_as_it_always_did() -> void:
	var records := [_start({}, {"poison": 2}), _seats({}, {"poison": 3}), _seats({"energy": 1}, {"poison": 3}),
		_seats({"energy": 1}, {})]
	assert_eq(_lines(records), [["main 1", "B poison 3"], ["", "W energy 1"], ["", "B poison 0"]],
		"control: one kind a state, one line, the new count")


func test_the_kinds_one_state_changes_are_one_line() -> void:
	var records := [_start({"poison": 1}, {"energy": 2}),
		_seats({"poison": 3, "experience": 1}, {"energy": 2}),
		_seats({"poison": 3}, {"energy": 0, "rad": 4})]
	assert_eq(_lines(records), [["main 1", "W experience 1, poison 3"], ["", "W experience 0"], ["", "B energy 0, rad 4"]],
		"the kinds in code-point order, each with its new count, joined as a list")


func test_both_players_have_a_line_each_p1_first() -> void:
	var records := [_start({}, {}), _seats({"b": 1, "a": 2}, {"d": 1, "c": 2})]
	assert_eq(_lines(records), [["main 1", "W a 2, b 1"], ["", "B c 2, d 1"]])


func test_the_list_stops_at_32_kinds_and_counts_the_rest() -> void:
	var held := {}
	for i in 40:
		held["k%02d" % i] = 1
	var said := PackedStringArray()
	for i in 32:
		said.append("k%02d 1" % i)
	said.append("… +8")
	assert_eq(_lines([_start({}, {}), _seats(held, {})]), [["main 1", "W " + ", ".join(said)]],
		"the first 32 kinds by code point, then the number left out")


func test_a_label_is_written_as_a_name_and_a_count_is_clamped() -> void:
	var long := "e".repeat(100)
	var records := [_start({}, {}), _seats({long: 2, "a\nb": 1.0, "odd": "x", "big": 1e300, "\u202e": 5}, {})]
	assert_eq(_lines(records), [["main 1", "W a b 1, big 1000000, %s… 2, ? 5" % "e".repeat(63)]],
		"cleaned and clipped; a label that cleans to nothing is ?; a count that is no number is no counter")


func test_a_counter_line_takes_no_card_leaving_play_and_no_life() -> void:
	var bear := {"id": "o1", "name": "Bear", "zone": "battlefield", "owner": 0, "controller": 0}
	var records := [["state", {"turn": 1, "active": 0, "step": "main1", "objects": [bear], "stack": [],
			"players": [{"life": 20, "counters": {}}, {"life": 20, "counters": {}}]}],
		["state", {"removed": ["o1"], "players": [{"life": 20, "counters": {"a": 1, "b": 1}}, {"life": 17, "counters": {}}]}],
		["die", {"object": "o1"}], ["damage", {"amount": 3, "source": "", "target": "P2"}]]
	assert_eq(_lines(records), [["main 1", "W a 1, b 1"], ["", "† Bear → B 17"]],
		"the death and the damage's life have a line of their own, after the counters' line")


## 4,096 kinds for each player, every state changing them all: two lines a
## state — it was 8,192 — and the lines only as long as a list may be.
func test_a_record_of_thousands_of_kinds_makes_two_lines_a_state() -> void:
	var states := 12
	var records: Array = []
	for i in states + 1:
		var held := {}
		for k in 4096:
			held["k%d" % k] = 1 + (i % 2)
		records.append(_start(held, held) if i == 0 else _seats(held, held.duplicate()))
	var began := Time.get_ticks_msec()
	var lines := _lines(records)
	var took := Time.get_ticks_msec() - began
	assert_eq(lines.size(), 2 * states, "two lines a state (%d lines, %d ms)" % [lines.size(), took])
	for line: Array in lines:
		assert_lt(String(line[1]).length(), 400, "a line is a list of 32 and a count")
	assert_string_ends_with(String(lines[0][1]), "… +4064")
	# Labels that differ only in what is cleaned away read the same: still one line a state for each player.
	var twins := {}
	var other := {}
	for k in 64:
		twins["a" + "\u202a".repeat(k)] = 1
		other["a" + "\u202a".repeat(k)] = 2
	assert_eq(_lines([_start(twins, {}), _seats(other, {})]).size(), 1)


func test_the_document_says_one_line_a_state() -> void:
	var page := FileAccess.get_file_as_string("res://docs/mpn-move-list.md")
	assert_string_contains(page, "W experience 1, poison 3", "the document shows two kinds on one line")
	assert_string_contains(page, "the kinds of a player's counters one patch changed", "and names the list among the lists")
