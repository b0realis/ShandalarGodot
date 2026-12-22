extends GutTest
## THE MOVE LIST SAYS WHEN, AND TELLS EVERY LIFE CHANGE (MPN 0.3; issue 1 of
## the MPN repository: "The move list must say when an action occurred,
## including phase steps (ex. in combat)" and "Show life changes regardless
## of cause, including life gain, paying life and loss of life without
## damage"). docs/mpn-move-list.md §9 and §7: each line stands under the
## step it happened in — combat's six no longer share one label, `end` and
## `cleanup` are apart — and a `life` event's cause makes a payment read as
## one, `pays 2 → W 18`; nothing is told twice, and a record without `life`
## events (MPN 0.1, 0.2) reads as before, by its states.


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


func _start(objects: Array = [], lives := [20, 20]) -> Array:
	return ["state", {"turn": 1, "active": 0, "step": "main1", "objects": objects, "stack": [],
		"players": [{"life": lives[0]}, {"life": lives[1]}]}]


func _step(step: String, extra := {}) -> Array:
	var data := {"step": step}
	data.merge(extra)
	return ["state", data]


func _lives(white: int, black: int) -> Array:
	return ["state", {"players": [{"life": white}, {"life": black}]}]


# ------------------------------------------------------------------ the steps --

const LABELS := [["untap", "untap"], ["upkeep", "upkeep"], ["draw", "draw"], ["main1", "main 1"],
	["combat_begin", "combat"], ["declare_attackers", "attack"], ["declare_blockers", "block"],
	["first_strike_damage", "strike"], ["combat_damage", "damage"], ["combat_end", "cmbt end"],
	["main2", "main 2"], ["end", "end"], ["cleanup", "cleanup"]]


func test_every_step_that_tells_something_has_its_own_label() -> void:
	var records := [["state", {"turn": 1, "active": 0, "step": "untap", "objects": [], "stack": [],
		"players": [{"life": 20}, {"life": 20}]}]]
	var expected: Array = []
	for pair in LABELS:
		records.append(_step(pair[0]))
		records.append(["comment", {"text": pair[0]}])
		expected.append([pair[1], "{%s}" % pair[0]])
	assert_eq(_lines(records), expected, "thirteen steps, thirteen labels: combat's six apart, end and cleanup apart")
	var seen := {}
	for pair in LABELS:
		assert_lt(String(pair[1]).length(), 9, "%s fits the column of nine" % pair[1])
		assert_false(seen.has(pair[1]), "%s names one step only" % pair[1])
		seen[pair[1]] = true
	var said := MpnMoveList.text(_document(records))
	assert_string_contains(said, "\n  cmbt end {combat_end}\n", "the longest label, one space, the words in their column")
	assert_string_contains(said, "\n  end      {end}\n  cleanup  {cleanup}\n")


func test_a_step_in_which_nothing_is_told_is_left_out() -> void:
	var records := [_start([_object("o1", "Grizzly Bears", "battlefield"), _object("o2", "Wall of Wood", "battlefield", 1)]),
		_step("combat_begin"), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1"]}],
		_step("declare_blockers"), ["block", {"player": "P2", "attacker": "o1", "blocker": "o2"}],
		_step("combat_damage"), _step("combat_end"), _step("main2"), _step("end"), _step("cleanup"),
		["discard", {"player": "P1", "object": "o1"}]]
	assert_eq(_lines(records), [["attack", "⚔ Grizzly Bears"], ["block", "[B] Wall of Wood blocks Grizzly Bears"],
		["cleanup", "discards Grizzly Bears"]])


func test_what_combat_did_is_told_on_its_lines_and_the_rest_under_its_own_step() -> void:
	var records := [_start([_object("o1", "White Knight", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o3", "Gray Ogre", "battlefield", 1), _object("o9", "Holy Strength", "battlefield", 0, ["enchantment"])], [20, 5]),
		_step("combat_begin"), ["comment", {"text": "before the attack"}],
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1", "o2"]}],
		_step("declare_blockers"), ["block", {"player": "P2", "attacker": "o1", "blocker": "o3"}],
		["state", {"objects": [_object("o5", "Lightning Bolt", "stack", 0, ["instant"])],
			"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]}]}],
		["cast", {"object": "o5", "player": "P1"}],
		_lives(20, 2), ["damage", {"source": "o5", "target": "P2", "amount": 3}],
		_step("first_strike_damage"), ["damage", {"source": "o1", "target": "o3", "amount": 2}],
		["state", {"removed": ["o3"], "objects": [_object("o6", "Gray Ogre", "graveyard", 1)]}],
		["leave", {"object": "o3"}], ["die", {"object": "o3", "player": "P2"}],
		_step("combat_damage", {"players": [{"life": 20}, {"life": 0}]}),
		["damage", {"source": "o2", "target": "P2", "amount": 2}],
		_step("combat_end"),
		["state", {"removed": ["o9"], "objects": [_object("o10", "Holy Strength", "graveyard", 0, ["enchantment"])]}],
		["leave", {"object": "o9"}],
		["result", {"result": "1-0"}]]
	assert_eq(_lines(records), [["combat", "{before the attack}"],
		["attack", "⚔ White Knight, Grizzly Bears"],
		["block", "[B] Gray Ogre blocks White Knight; first strike † Gray Ogre"],
		["", "Lightning Bolt → B 2"],
		["damage", "→ B 0#"],
		["cmbt end", "† Holy Strength"]],
		"the block's death on the block line; the closing life under damage; the end of combat apart")


func test_an_unknown_step_is_still_its_own_name() -> void:
	var records := [_start(), _step("beginning_of_combat"), ["comment", {"text": "x"}], _step("precombat"),
		["comment", {"text": "y"}]]
	assert_eq(_lines(records), [["beginning_of_combat", "{x}"], ["precombat", "{y}"]])


# ------------------------------------------------------------------- the lives --

func test_a_payment_reads_as_one() -> void:
	var records := [_start(), _lives(18, 20), ["life", {"player": "P1", "change": -2, "cause": "payment"}],
		["state", {"objects": [_object("o5", "Necropotence", "battlefield", 1, ["enchantment"])],
			"players": [{"life": 18}, {"life": 19}]}],
		["life", {"player": "P2", "change": -1, "cause": "payment"}],
		["state", {"stack": [{"id": "s1", "source": "o5", "name": "Necropotence", "targets": []}]}],
		["activate", {"object": "o5", "player": "P2"}]]
	assert_eq(_lines(records), [["main 1", "pays 2 → W 18"], ["", "[B] pays 1 → B 19"], ["", "[B] uses Necropotence"]],
		"the player who paid, what they paid, the life left; told once")


func test_a_gain_and_a_loss_are_told_when_they_happen() -> void:
	var records := [_start(), _lives(23, 20), ["life", {"player": "P1", "change": 3, "cause": "gain"}],
		_lives(23, 18), ["life", {"player": "P2", "change": -2, "cause": "loss"}],
		_lives(24, 18), ["life", {"player": "P1", "change": 1, "cause": "lifelink"}],
		["comment", {"text": "x"}]]
	assert_eq(_lines(records), [["main 1", "W +3 → 23"], ["", "B −2 → 18"], ["", "W +1 → 24"], ["", "{x}"]],
		"each on a line of its own, as MPN 0.2 told them by the states; an unknown cause reads by its sign")


func test_nothing_is_told_twice_and_damage_keeps_its_line() -> void:
	var records := [_start(),
		["state", {"objects": [_object("o5", "Lightning Bolt", "stack", 0, ["instant"])],
			"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]}]}],
		["cast", {"object": "o5", "player": "P1"}],
		_lives(20, 17), ["damage", {"source": "o5", "target": "P2", "amount": 3}],
		_lives(18, 17), ["life", {"player": "P1", "change": -2, "cause": "payment"}],
		_step("end"), ["comment", {"text": "x"}]]
	assert_eq(_lines(records), [["main 1", "Lightning Bolt → B 17"], ["", "pays 2 → W 18"], ["end", "{x}"]],
		"the damage on its spell, the payment on its line, and no line more")


func test_a_payment_the_state_has_not_shown_waits_for_it() -> void:
	# A writer may tell the event before the state (MPN §7): the payment has
	# no life to tell yet, and the state that follows tells the change.
	var records := [_start(), ["life", {"player": "P1", "change": -2, "cause": "payment"}], _lives(18, 20),
		["comment", {"text": "x"}]]
	assert_eq(_lines(records), [["main 1", "W −2 → 18"], ["", "{x}"]], "told once, by the state")


func test_a_payment_takes_no_card_leaving_play_and_can_end_the_game() -> void:
	var records := [_start([_object("o1", "Bog Imp", "battlefield")], [2, 20]), _lives(0, 20),
		["life", {"player": "P1", "change": -2, "cause": "payment"}],
		["state", {"removed": ["o1"], "objects": [_object("o2", "Bog Imp", "graveyard")]}],
		["leave", {"object": "o1"}], ["die", {"object": "o1"}],
		["result", {"result": "0-1"}]]
	assert_eq(_lines(records), [["main 1", "pays 2 → W 0#"], ["", "† Bog Imp"]])


## A spell's damage may name no source (its card has left the stack). While
## the spell is the entry resolving — the stack lost it from its top — the
## damage is told on the spell's own line, whatever line came since (the bug
## campaign of 2026-12-22, bmpn-2: it was told on the latest line, and these
## pinned a line of its own after a gain's line and a counters' line). With
## no entry resolving it is told on the latest line still; and when that is
## a life line of its own, a payment, a phasing or a player's counters, the
## damage's life must not be lost in it or change it: a line of its own.
func test_damage_with_no_source_never_lands_on_a_life_line() -> void:
	var bolt := [["state", {"objects": [_object("o5", "Lightning Bolt", "stack", 0, ["instant"])],
			"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]}]}],
		["cast", {"object": "o5", "player": "P1"}]]
	var gain := [_start()] + bolt + [_lives(21, 20), ["life", {"player": "P1", "change": 1, "cause": "gain"}]]
	var hit := ["damage", {"source": "", "target": "P2", "amount": 3}]
	assert_eq(_lines(gain + [["state", {"removed": ["o5"], "stack": [], "players": [{"life": 21}, {"life": 17}]}], hit]),
		[["main 1", "Lightning Bolt → B 17"], ["", "W +1 → 21"]],
		"the Bolt resolving: on its own line, over the other player's gain")
	assert_eq(_lines(gain + [["state", {"removed": ["o5"], "players": [{"life": 21}, {"life": 17}]}], hit]),
		[["main 1", "Lightning Bolt → B"], ["", "W +1 → 21"], ["", "→ B 17"]],
		"no entry resolving, after a gain's own line: the damage's life was lost in it")
	var paid := [_start()] + bolt + [_lives(20, 18), ["life", {"player": "P2", "change": -2, "cause": "payment"}],
		["state", {"removed": ["o5"], "stack": [], "players": [{"life": 20}, {"life": 15}]}], hit]
	assert_eq(_lines(paid), [["main 1", "Lightning Bolt → B"], ["", "[B] pays 2 → B 18"], ["", "→ B 15"]],
		"after a payment of the same player: the payment keeps the life it left, and the lives stay in order")
	var counted := [["state", {"turn": 1, "active": 0, "step": "main1", "objects": [], "stack": [],
		"players": [{"life": 20, "counters": {}}, {"life": 20, "counters": {}}]}]] + bolt
	var after := [{"life": 20, "counters": {}}, {"life": 17, "counters": {"poison": 1}}]
	assert_eq(_lines(counted + [["state", {"removed": ["o5"], "stack": [], "players": after}], hit]),
		[["main 1", "Lightning Bolt → B 17"], ["", "B poison 1"]],
		"the Bolt resolving: on its own line, over a player's counters")
	assert_eq(_lines(counted + [["state", {"removed": ["o5"], "players": after}], hit]),
		[["main 1", "Lightning Bolt → B"], ["", "B poison 1"], ["", "→ B 17"]],
		"no entry resolving, after a player's counters")


func test_a_record_without_life_events_reads_by_its_states() -> void:
	var records := [_start(), _lives(24, 20), ["comment", {"text": "x"}], _lives(22, 20),
		["state", {"turn": 2, "active": 1, "step": "untap"}]]
	assert_eq(_lines(records), [["main 1", "W +4 → 24"], ["", "{x}"], ["", "W −2 → 22"]], "MPN 0.1 and 0.2: as before")


# ----------------------------------------------------------------- the symbols --

func test_the_symbols_explain_every_new_symbol_and_word() -> void:
	var explained := {}
	for entry in MpnMoveList.LEGEND:
		explained[String(entry[0])] = String(entry[1])
		assert_lt(String(entry[0]).length(), 16, "%s fits the symbols' column" % entry[0])
	for symbol in ["[o12]", "pays 2 → W 18", "combat", "strike", "cmbt end"]:
		assert_true(explained.has(symbol), "%s explained" % symbol)
	# Every label that is not the step's own name is explained by a row.
	var said := "\n".join(explained.values()) + "\n" + "\n".join(explained.keys())
	for pair in LABELS:
		if String(pair[1]).replace(" ", "") != String(pair[0]):
			assert_string_contains(said, String(pair[1]), "the label %s explained" % pair[1])
	var text := MpnMoveList.text(_document([_start()]))
	assert_string_contains(text, "\n  [o12]           ")
	assert_string_contains(text, "\n  pays 2 → W 18   life paid as a cost\n")
	assert_true(text.find("Symbols") < text.find("[o12]") and text.find("[o12]") < text.find("Turn 1"),
		"the symbols before the game")
