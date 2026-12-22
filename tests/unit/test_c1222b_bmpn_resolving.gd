extends GutTest
## A CARD THAT LEAVES PLAY WHILE A STACK ENTRY RESOLVES IS MARKED ON THAT
## ENTRY'S OWN LINE (campaign 2026-12-22b, bmpn-2, the lead's decision).
## docs/mpn-move-list.md §6 marked a death on the latest line, so whenever
## anything was told between a spell's cast and its resolution — a land's
## trigger, a spell cast in answer — the death stood on that other line:
## "City of Brass deals 1; † Savannah Lions, Spirit Link → B 7" for a
## Fireball's kill, "[B] Giant Growth → Grizzly Bears †" for a Terror's.
##
## THE RULE, from the record alone (§3, §6): when a state's `stack` is the
## stack before it without its top entry, that entry is RESOLVING — until
## the stack changes again, the step or the turn changes, or a player acts
## (`land`, `cast`, `activate`, `attack`, `block`). A `leave` or a `die`
## read meanwhile marks that entry's LINE: the `cast` or `activate` line
## written by it; for an entry with none (a trigger) the `… deals` line its
## damage to a player made, else a line of its own, which gathers what the
## entry kills. Combat damage keeps its own rule, and with no entry
## resolving a death is marked as it always was. Damage that names no
## source (MPN 0.1 and 0.2: a resolving spell's) is told on the resolving
## entry's line the same way, so an older record reads right too. And a
## life told on an earlier line never jumps over a later one of the same
## player: it then has a line of its own, so lives read in order.


func _document(records: Array) -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": "White Wizard", "Player.P2": "Black Wizard", "Started": "2026-12-22T12:00:00Z"},
		"records": out, "finished": true}


func _lines(records: Array) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][0]["lines"]


func _card(id: String, card_name: String, zone := "battlefield", owner := 0, extra := {}) -> Dictionary:
	var row := {"id": id, "name": card_name, "zone": zone, "owner": owner, "controller": owner, "types": ["creature"]}
	row.merge(extra)
	return row


func _entry(id: String, entry_name: String, source: String, kind := "spell", aims: Array = []) -> Dictionary:
	var targets: Array = []
	for aim: String in aims:
		targets.append({"player": aim} if aim in ["P1", "P2"] else {"object": aim})
	return {"id": id, "name": entry_name, "source": source, "kind": kind, "controller": 0, "targets": targets}


func _start(objects: Array, step := "main1") -> Array:
	return ["state", {"turn": 1, "active": 0, "step": step, "objects": objects, "stack": [],
		"players": [{"life": 20, "counters": {}}, {"life": 20, "counters": {}}]}]


func _lives(first: int, second: int) -> Array:
	return [{"life": first, "counters": {}}, {"life": second, "counters": {}}]


## A spell put on the stack over [param under], and its `cast`.
func _cast(entry: Dictionary, under: Array, seat := "P1") -> Array:
	return [["state", {"stack": under + [entry], "objects": [_card(entry.source, entry.name, "stack", 0 if seat == "P1" else 1)]}],
		["cast", {"object": entry.source, "player": seat}]]


## The top entry leaves: [param stack] is what is left. A spell's handle goes with it.
func _resolve(stack: Array, spell := "") -> Array:
	return ["state", {"stack": stack, "removed": [spell] if spell != "" else []}]


## [param id] dies and lies in a graveyard as [param grave].
func _dies(id: String, card_name: String, grave: String, with_was := true) -> Array:
	return [["state", {"removed": [id], "objects": [_card(grave, card_name, "graveyard", 0, {"was": id} if with_was else {})]}],
		["leave", {"object": id}], ["die", {"object": id}]]


# -------------------------------------------- the case that was reported ----

## As the game records it: City of Brass tapped with Fireball on the stack.
func test_a_spell_s_kill_stays_on_the_spell_s_line_with_a_land_s_trigger_between() -> void:
	var fireball := _entry("s1", "Fireball", "o4", "spell", ["o3"])
	fireball["x"] = 1
	var city := _entry("s2", "City of Brass", "o1", "trigger")
	var records: Array = [_start([_card("o1", "City of Brass", "battlefield", 0, {"types": ["land"]}),
		_card("o2", "Spirit Link", "battlefield", 0, {"types": ["enchantment"], "attached_to": "o3"}), _card("o3", "Savannah Lions", "battlefield", 1)])]
	records.append_array(_cast(fireball, []))
	records.append(["state", {"stack": [fireball, city]}])
	records.append(["state", {"stack": [fireball], "players": _lives(19, 20)}])
	records.append(["damage", {"amount": 1, "source": "o1", "target": "P1"}])
	records.append(_resolve([], "o4"))
	records.append(["damage", {"amount": 1, "source": "o4", "target": "o3"}])
	records.append_array(_dies("o3", "Savannah Lions", "o6"))
	records.append(["state", {"removed": ["o2"], "objects": [_card("o7", "Spirit Link", "graveyard", 0, {"was": "o2"})]}])
	records.append(["leave", {"object": "o2"}])
	assert_eq(_lines(records), [["main 1", "Fireball X=1 → Savannah Lions †; † Spirit Link"], ["", "City of Brass deals 1 → W 19"]],
		"it read 'Fireball X=1 → Savannah Lions' and 'City of Brass deals 1; † Savannah Lions, Spirit Link → W 19'")


# ------------------------------------------------ a spell answered by one ----

func test_a_spell_answered_by_a_spell_keeps_its_own_kill() -> void:
	var terror := _entry("s1", "Terror", "o2", "spell", ["o1"])
	var growth := _entry("s2", "Giant Growth", "o3", "spell", ["o1"])
	var records: Array = [_start([_card("o1", "Grizzly Bears", "battlefield", 1)])]
	records.append_array(_cast(terror, []))
	records.append_array(_cast(growth, [terror], "P2"))
	records.append(_resolve([terror], "o3"))
	records.append(_resolve([], "o2"))
	records.append_array(_dies("o1", "Grizzly Bears", "o4"))
	assert_eq(_lines(records), [["main 1", "Terror → Grizzly Bears †"], ["", "[B] Giant Growth → Grizzly Bears"]],
		"the Terror killed them: it read '[B] Giant Growth → Grizzly Bears †'")


func test_two_entries_resolving_in_a_row_mark_a_line_each() -> void:
	var first := _entry("s1", "Lightning Bolt", "o3", "spell", ["o1"])
	var second := _entry("s2", "Lightning Bolt", "o4", "spell", ["o2"])
	var records: Array = [_start([_card("o1", "Gray Ogre", "battlefield", 1), _card("o2", "Grizzly Bears")])]
	records.append_array(_cast(first, []))
	records.append_array(_cast(second, [first], "P2"))
	records.append(_resolve([first], "o4"))
	records.append(["damage", {"amount": 3, "source": "o4", "target": "o2"}])
	records.append_array(_dies("o2", "Grizzly Bears", "o5"))
	records.append(_resolve([], "o3"))
	records.append(["damage", {"amount": 3, "source": "o3", "target": "o1"}])
	records.append_array(_dies("o1", "Gray Ogre", "o6"))
	assert_eq(_lines(records), [["main 1", "Lightning Bolt → Gray Ogre †"], ["", "[B] Lightning Bolt → Grizzly Bears †"]],
		"each Bolt's line has its own kill: the Ogre stood on the second Bolt's line")


# ------------------------------------------------ a triggered ability ----

func test_a_trigger_with_no_line_marks_a_line_of_its_own_and_gathers_there() -> void:
	var abyss := _entry("s1", "The Abyss", "o9", "trigger")
	var growth := _entry("s2", "Giant Growth", "o3", "spell", ["o1"])
	var records: Array = [_start([_card("o9", "The Abyss", "battlefield", 0, {"types": ["enchantment"]}),
		_card("o1", "Grizzly Bears", "battlefield", 1), _card("o2", "Gray Ogre", "battlefield", 1)], "upkeep")]
	records.append(["state", {"stack": [abyss]}])
	records.append_array(_cast(growth, [abyss], "P2"))
	records.append(_resolve([abyss], "o3"))
	records.append(_resolve([]))
	records.append_array(_dies("o1", "Grizzly Bears", "o4"))
	records.append_array(_dies("o2", "Gray Ogre", "o5"))
	assert_eq(_lines(records), [["upkeep", "[B] Giant Growth → Grizzly Bears"], ["", "† Grizzly Bears, Gray Ogre"]],
		"the trigger has no line: its kills have one of their own, together; it read '[B] Giant Growth → Grizzly Bears †; † Gray Ogre'")


func test_a_trigger_s_kill_is_marked_on_the_line_its_damage_made() -> void:
	var storm := _entry("s1", "Storm Spirit", "o9", "trigger")
	var records: Array = [_start([_card("o9", "Storm Spirit"), _card("o1", "Bog Imp", "battlefield", 1)], "upkeep")]
	records.append(["state", {"stack": [storm]}])
	records.append(["state", {"stack": [], "players": _lives(20, 19)}])
	records.append(["damage", {"amount": 1, "source": "o9", "target": "P2"}])
	records.append(["draw", {"player": "P1", "count": 2}])
	records.append(["damage", {"amount": 1, "source": "o9", "target": "o1"}])
	records.append_array(_dies("o1", "Bog Imp", "o4"))
	assert_eq(_lines(records), [["upkeep", "Storm Spirit deals 1; † Bog Imp → B 19"], ["", "draws 2"]],
		"the `… deals` line is the trigger's: it read 'Storm Spirit deals 1 → B 19' and 'draws 2; † Bog Imp'")


# ---------------------------------------------------- an older record ----

## MPN 0.2: no `was`, and a resolving spell's damage names no source.
func test_an_mpn_0_2_record_reads_the_same_by_its_stack() -> void:
	var mine := _entry("s1", "Earthquake", "o3")
	mine["x"] = 2
	var theirs := _entry("s2", "Lightning Bolt", "o4", "spell", ["P1"])
	var records: Array = [_start([_card("o1", "Grizzly Bears", "battlefield", 1), _card("o2", "Gray Ogre")])]
	records.append_array(_cast(mine, []))
	records.append_array(_cast(theirs, [mine], "P2"))
	records.append(["state", {"stack": [mine], "removed": ["o4"], "players": _lives(17, 20)}])
	records.append(["damage", {"amount": 3, "source": "", "target": "P1"}])
	records.append(["state", {"stack": [], "removed": ["o3"], "players": _lives(15, 18)}])
	records.append(["damage", {"amount": 2, "source": "", "target": "o1"}])
	records.append(["damage", {"amount": 2, "source": "", "target": "o2"}])
	records.append(["damage", {"amount": 2, "source": "", "target": "P1"}])
	records.append(["damage", {"amount": 2, "source": "", "target": "P2"}])
	records.append_array(_dies("o1", "Grizzly Bears", "o5", false))
	records.append_array(_dies("o2", "Gray Ogre", "o6", false))
	assert_eq(_lines(records), [["main 1", "Earthquake X=2; † Grizzly Bears, Gray Ogre → B 18"], ["", "[B] Lightning Bolt → W 17"], ["", "→ W 15"]],
		"deaths and the other player's life on the Earthquake's line; W's second life after the first, on a line of its own")


func test_damage_with_no_source_is_told_on_the_resolving_entry_s_line() -> void:
	var mine := _entry("s1", "Lightning Bolt", "o3", "spell", ["P2"])
	var theirs := _entry("s2", "Lightning Bolt", "o4", "spell", ["P1"])
	var records: Array = [_start([])]
	records.append_array(_cast(mine, []))
	records.append_array(_cast(theirs, [mine], "P2"))
	records.append(["state", {"stack": [mine], "removed": ["o4"], "players": _lives(17, 20)}])
	records.append(["damage", {"amount": 3, "source": "", "target": "P1"}])
	records.append(["state", {"stack": [], "removed": ["o3"], "players": _lives(17, 17)}])
	records.append(["damage", {"amount": 3, "source": "", "target": "P2"}])
	assert_eq(_lines(records), [["main 1", "Lightning Bolt → B 17"], ["", "[B] Lightning Bolt → W 17"]],
		"it read 'Lightning Bolt → B' and '[B] Lightning Bolt → W → W 17, B 17'")


# ------------------------------------------------------ lives in order ----

func test_a_life_never_jumps_over_a_later_line_of_the_same_player() -> void:
	var fireball := _entry("s1", "Fireball", "o3", "spell", ["P2"])
	fireball["x"] = 3
	var salve := _entry("s2", "Healing Salve", "o4", "spell", ["P2"])
	var records: Array = [_start([])]
	records.append_array(_cast(fireball, []))
	records.append_array(_cast(salve, [fireball], "P2"))
	records.append(["state", {"stack": [fireball], "removed": ["o4"], "players": _lives(20, 23)}])
	records.append(["life", {"player": "P2", "change": 3, "cause": "gain"}])
	records.append(["state", {"stack": [], "removed": ["o3"], "players": _lives(20, 20)}])
	records.append(["damage", {"amount": 3, "source": "o3", "target": "P2"}])
	assert_eq(_lines(records), [["main 1", "Fireball X=3 → B"], ["", "[B] Healing Salve → B"], ["", "B +3 → 23"], ["", "→ B 20"]],
		"B's lives in the order they happened: it read 'Fireball X=3 → B 20' above 'B +3 → 23'")


# ------------------------------------------------ what stays as it was ----

func test_with_no_entry_resolving_a_death_is_marked_as_before() -> void:
	var bolt := _entry("s1", "Lightning Bolt", "o3", "spell", ["P2"])
	# A player acts after the resolution: the land's line is the latest.
	var records: Array = [_start([_card("o1", "Bog Imp")])]
	records.append_array(_cast(bolt, []))
	records.append(["state", {"stack": [], "removed": ["o3"], "players": _lives(20, 17)}])
	records.append(["damage", {"amount": 3, "source": "o3", "target": "P2"}])
	records.append(["state", {"objects": [_card("o7", "Swamp", "battlefield", 0, {"types": ["land"]})]}])
	records.append(["land", {"object": "o7", "player": "P1"}])
	records.append_array(_dies("o1", "Bog Imp", "o8"))
	assert_eq(_lines(records), [["main 1", "Lightning Bolt → B 17"], ["", "Swamp; † Bog Imp"]], "after a player acted: the latest line, as before")
	# The step changes after the resolution.
	records = [_start([_card("o1", "Bog Imp")])]
	records.append_array(_cast(bolt, []))
	records.append(["state", {"stack": [], "removed": ["o3"], "players": _lives(20, 17)}])
	records.append(["damage", {"amount": 3, "source": "o3", "target": "P2"}])
	records.append(["state", {"step": "end"}])
	records.append_array(_dies("o1", "Bog Imp", "o8"))
	assert_eq(_lines(records), [["main 1", "Lightning Bolt → B 17"], ["end", "† Bog Imp"]], "in another step: a line of its own, as before")


func test_only_the_top_entry_leaving_alone_is_resolving() -> void:
	var one := _entry("s1", "Terror", "o3", "spell", ["o1"])
	var two := _entry("s2", "Unsummon", "o4", "spell", ["o1"])
	var three := _entry("s3", "Giant Growth", "o5", "spell", ["o1"])
	var base: Array = [_start([_card("o1", "Grizzly Bears", "battlefield", 1)])]
	base.append_array(_cast(one, []))
	base.append_array(_cast(two, [one], "P2"))
	base.append_array(_cast(three, [one, two]))
	# The middle entry leaves, then two at once: nobody is resolving.
	for left: Array in [[one, three], [one]]:
		var records := base.duplicate(true)
		records.append(["state", {"stack": left}])
		records.append_array(_dies("o1", "Grizzly Bears", "o6"))
		assert_eq(_lines(records), [["main 1", "Terror → Grizzly Bears"], ["", "[B] Unsummon → Grizzly Bears"], ["", "Giant Growth → Grizzly Bears †"]],
			"%d entries left: no entry is resolving, the latest line as before" % left.size())
	# The top one alone: it is.
	var records := base.duplicate(true)
	records.append(["state", {"stack": [one, two]}])
	records.append(["state", {"stack": [one, two]}])
	records.append(["state", {"stack": [one]}])
	records.append_array(_dies("o1", "Grizzly Bears", "o6"))
	assert_eq(_lines(records), [["main 1", "Terror → Grizzly Bears"], ["", "[B] Unsummon → Grizzly Bears †"], ["", "Giant Growth → Grizzly Bears"]],
		"the stack repeated changes nothing; the Unsummon resolving has the mark")


func test_combat_s_deaths_keep_their_lines() -> void:
	var growth := _entry("s1", "Giant Growth", "o5", "spell", ["o1"])
	var records: Array = [_start([_card("o1", "War Mammoth"), _card("o2", "Gray Ogre", "battlefield", 1)], "declare_attackers")]
	records.append(["attack", {"objects": ["o1"], "player": "P1"}])
	records.append(["state", {"step": "declare_blockers"}])
	records.append(["block", {"attacker": "o1", "blocker": "o2", "player": "P2"}])
	records.append_array(_cast(growth, []))
	records.append(_resolve([], "o5"))
	records.append(["state", {"step": "combat_damage"}])
	records.append(["damage", {"amount": 6, "source": "o1", "target": "o2"}])
	records.append_array(_dies("o2", "Gray Ogre", "o6"))
	assert_eq(_lines(records), [["attack", "⚔ War Mammoth"], ["block", "[B] Gray Ogre blocks War Mammoth; † Gray Ogre"], ["", "Giant Growth → War Mammoth"]],
		"control: a death of combat damage on its block line")


func test_the_document_says_the_rule() -> void:
	var page := FileAccess.get_file_as_string("res://docs/mpn-move-list.md")
	assert_string_contains(page, "**The entry resolving.**", "§3 defines it")
	assert_string_contains(page, "**An entry resolving**", "§6 marks on its line")
