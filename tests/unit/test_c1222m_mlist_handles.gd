extends GutTest
## THE MOVE LIST SAYS WHICH CARD (MPN 0.3; issue 1 of the MPN repository:
## "Disintegrate X=5 → Ironroot Treefolk / [G] Giant Growth → Ironroot
## Treefolk — there are two Ironroot Treefolk on the battlefield. As a
## reader, I can't tell whether Giant Growth targeted the same creature").
## docs/mpn-move-list.md §5: a card named on a line carries its handle in
## square brackets, `Ironroot Treefolk [o12]`, exactly when its name alone
## would not say which card — another card of that name is in its zone at
## that moment and is not named in the same list; a list that names them all
## keeps `⚔ Goblin ×3`. The line a card arrived on tells its handle too when
## a later line needs it.


func _document(records: Array, p1 := "White Wizard", p2 := "Black Wizard") -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": p1, "Player.P2": p2, "Started": "2026-12-22T12:00:00Z"},
		"records": out, "finished": true}


func _object(id: String, card_name: String, zone: String, owner := 0, types := ["creature"]) -> Dictionary:
	return {"id": id, "name": card_name, "zone": zone, "owner": owner, "controller": owner, "types": types}


## The lines of turn [param index] of [param records].
func _lines(records: Array, index := 0) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][index]["lines"]


## Just the words of those lines.
func _words(records: Array, index := 0) -> Array:
	var out: Array = []
	for line in _lines(records, index):
		out.append(line[1])
	return out


## Turn 1, the White Wizard's, in main 1 with [param objects] in view.
func _start(objects: Array, lives := [20, 20]) -> Array:
	return ["state", {"turn": 1, "active": 0, "step": "main1", "objects": objects, "stack": [],
		"players": [{"life": lives[0]}, {"life": lives[1]}]}]


func _step(step: String, extra := {}) -> Array:
	var data := {"step": step}
	data.merge(extra)
	return ["state", data]


## A spell on the stack as the reference recorder writes it: the state that
## shows it, then its `cast`.
func _cast(id: String, entry: String, card_name: String, targets: Array, player := "P1", extra := {}) -> Array:
	var item := {"id": entry, "source": id, "name": card_name, "targets": targets}
	item.merge(extra)
	return [["state", {"objects": [_object(id, card_name, "stack", 0 if player == "P1" else 1, ["instant"])],
		"stack": [item]}], ["cast", {"object": id, "player": player}]]


## A card leaving play as MPN 0.2 and 0.3 write it: the state takes its
## handle away and shows it under a new one where it went, then `leave` (and
## `die`) name the handle it had in play.
func _leaves(id: String, new_id: String, card_name: String, zone := "graveyard", dies := true, was := false) -> Array:
	var row := _object(new_id, card_name, zone)
	if was:
		row["was"] = id
	var out := [["state", {"removed": [id], "objects": [row]}], ["leave", {"object": id}]]
	if dies:
		out.append(["die", {"object": id}])
	return out


# ----------------------------------------------------------- the issue's case --

func test_two_treefolk_and_a_spell_at_one_names_its_handle() -> void:
	var records := [_start([_object("o12", "Ironroot Treefolk", "battlefield", 1),
		_object("o15", "Ironroot Treefolk", "battlefield", 1)])]
	records += _cast("o20", "s1", "Disintegrate", [{"object": "o12", "amount": 1}], "P1", {"x": 5})
	records += [["state", {"objects": [_object("o21", "Giant Growth", "stack", 1, ["instant"])],
		"stack": [{"id": "s1", "source": "o20", "name": "Disintegrate", "x": 5, "targets": [{"object": "o12", "amount": 1}]},
			{"id": "s2", "source": "o21", "name": "Giant Growth", "targets": [{"object": "o12", "amount": 1}]}]}],
		["cast", {"object": "o21", "player": "P2"}]]
	assert_eq(_lines(records), [["main 1", "Disintegrate X=5 → Ironroot Treefolk [o12]"],
		["", "[B] Giant Growth → Ironroot Treefolk [o12]"]], "the issue's own lines: the same Treefolk, and it says so")


func test_one_treefolk_needs_no_handle() -> void:
	var records := [_start([_object("o12", "Ironroot Treefolk", "battlefield", 1),
		_object("o15", "Ironroot Treefolk", "graveyard", 1)])]
	records += _cast("o20", "s1", "Disintegrate", [{"object": "o12", "amount": 1}], "P1", {"x": 5})
	assert_eq(_words(records), ["Disintegrate X=5 → Ironroot Treefolk"],
		"the only one in play: its name says which (the one in a graveyard is in another zone)")


func test_the_shipped_game_tells_which_treefolk() -> void:
	var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/goblins-and-treefolk.mpn"))
	assert_eq(String(parsed.get("error", "")), "", "control: the example parses")
	var turns: Array = MpnMoveList.read_game(parsed)["turns"]
	assert_eq(turns[12]["heading"], "Turn 12 · Red Wizard", "control: turn 12")
	assert_eq((turns[12]["lines"] as Array).slice(1), [["", "Disintegrate X=5 → Ironroot Treefolk [o24]"],
		["", "[G] Giant Growth → Ironroot Treefolk [o24]"]])
	assert_eq(turns[7]["lines"][1], ["", "Ironroot Treefolk [o24]"], "the line it was cast on tells its handle in play")
	assert_eq(turns[9]["lines"][1], ["", "Ironroot Treefolk"], "the second one's handle no line tells: its cast stays plain")
	assert_eq(turns[1]["lines"][0], ["main 1", "Forest"], "a Forest no line tells apart stays a Forest")
	assert_eq(turns[11]["lines"][1], ["attack", "⚔ Ironroot Treefolk ×2 → R 8"], "both attack: counted, no handles")
	assert_eq(turns[13]["lines"][2], ["block", "Gray Ogre blocks Ironroot Treefolk [o24]; † Gray Ogre"],
		"which of the two attackers was blocked")


# ------------------------------------------------------------- counted lists --

func test_a_list_that_names_them_all_is_counted_and_some_of_them_get_handles() -> void:
	var goblins := [_object("o1", "Goblin", "battlefield"), _object("o2", "Goblin", "battlefield"),
		_object("o3", "Goblin", "battlefield"), _object("o4", "Elf", "battlefield")]
	var all := [_start(goblins), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1", "o2", "o3"]}]]
	assert_eq(_lines(all), [["attack", "⚔ Goblin ×3"]], "every Goblin there attacks")
	var some := [_start(goblins), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1", "o4", "o3"]}]]
	assert_eq(_words(some), ["⚔ Goblin [o1], Elf, Goblin [o3]"], "two of three: each with its handle")
	var twice := [_start(goblins), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o2", "o2"]}]]
	assert_eq(_words(twice), ["⚔ Goblin [o2] ×2"], "one handle twice is one card twice")
	var theirs := [_start([_object("o1", "Goblin", "battlefield"), _object("o9", "Goblin", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1"]}]]
	assert_eq(_words(theirs), ["⚔ Goblin [o1]"], "the other player's Goblin is in play too")


func test_blockers_and_the_attacker_they_block() -> void:
	var board := [_object("o1", "Knight", "battlefield"), _object("o2", "Knight", "battlefield"),
		_object("o6", "Wall", "battlefield", 1), _object("o7", "Wall", "battlefield", 1)]
	var records := [_start(board), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1", "o2"]}],
		_step("declare_blockers"), ["block", {"player": "P2", "attacker": "o2", "blocker": "o6"}],
		["block", {"player": "P2", "attacker": "o2", "blocker": "o7"}]]
	assert_eq(_lines(records), [["attack", "⚔ Knight ×2"], ["block", "[B] Wall ×2 block Knight [o2]"]],
		"both Walls block: counted; which Knight: its handle")
	var one := [_start(board), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o1"]}],
		_step("declare_blockers"), ["block", {"player": "P2", "attacker": "o1", "blocker": "o7"}]]
	assert_eq(_words(one), ["⚔ Knight [o1]", "[B] Wall [o7] blocks Knight [o1]"])


# --------------------------------------------------------- cards leaving play --

func test_which_card_left_play() -> void:
	var board := [_object("o3", "Goblin", "battlefield", 1), _object("o4", "Goblin", "battlefield", 1)]
	var hit := [_start(board)] + _cast("o8", "s1", "Lightning Bolt", [{"object": "o3"}]) + _leaves("o3", "o9", "Goblin")
	assert_eq(_words(hit), ["Lightning Bolt → Goblin [o3] †"], "the mark follows the card the words end with")
	var other := [_start(board)] + _cast("o8", "s1", "Lightning Bolt", [{"object": "o3"}]) + _leaves("o4", "o9", "Goblin")
	assert_eq(_words(other), ["Lightning Bolt → Goblin [o3]; † Goblin [o4]"],
		"the other Goblin died: never glued to a name that is not its own")
	var both := [_start(board), ["comment", {"text": "x"}]] + _leaves("o3", "o9", "Goblin") + _leaves("o4", "o10", "Goblin")
	assert_eq(_words(both), ["{x}; † Goblin ×2"], "both of them: counted")
	var three := [_start(board + [_object("o5", "Goblin", "battlefield", 1)]), ["comment", {"text": "x"}]] \
		+ _leaves("o3", "o9", "Goblin", "exile", false) + _leaves("o4", "o10", "Goblin", "exile", false)
	assert_eq(_words(three), ["{x}; ✕ Goblin [o3], Goblin [o4]"], "two of three")
	var later := [_start(board), ["comment", {"text": "x"}]] + _leaves("o3", "o9", "Goblin") \
		+ [_step("main2"), ["comment", {"text": "y"}]] + _leaves("o4", "o10", "Goblin")
	assert_eq(_words(later), ["{x}; † Goblin [o3]", "{y}; † Goblin"], "the last one is the only one by then")


func test_a_death_told_by_die_alone_and_one_told_twice() -> void:
	var board := [_object("o3", "Goblin", "battlefield", 1), _object("o4", "Goblin", "battlefield", 1)]
	var records := [_start(board), ["comment", {"text": "x"}],
		["state", {"removed": ["o3", "o4"], "objects": [_object("o9", "Goblin", "graveyard", 1), _object("o10", "Goblin", "graveyard", 1)]}],
		["die", {"object": "o3"}], ["die", {"object": "o4"}], ["leave", {"object": "o4"}], ["die", {"object": "o4"}]]
	assert_eq(_words(records), ["{x}; † Goblin ×2"], "each handle marked once, whatever tells it")


func test_where_each_card_went_by_its_was() -> void:
	# One patch moves two Bears: the first to exile, the second to a graveyard.
	# By name alone the first would take the first arrival; `was` says which.
	var records := [_start([_object("o1", "Bear", "battlefield"), _object("o2", "Bear", "battlefield")]),
		["comment", {"text": "x"}],
		["state", {"removed": ["o1", "o2"], "objects": [
			{"id": "o21", "name": "Bear", "zone": "graveyard", "owner": 0, "controller": 0, "was": "o2"},
			{"id": "o22", "name": "Bear", "zone": "exile", "owner": 0, "controller": 0, "was": "o1"}]}],
		["leave", {"object": "o1"}], ["leave", {"object": "o2"}]]
	assert_eq(_words(records), ["{x}; ✕ Bear [o1]; † Bear [o2]"], "each mark by the card's own link")


# ------------------------------------------- sources, hosts and regeneration --

func test_an_ability_s_source_a_damage_source_and_a_regeneration() -> void:
	var board := [_object("o5", "Prodigal Sorcerer", "battlefield"), _object("o7", "Prodigal Sorcerer", "battlefield"),
		_object("o8", "Dingus Egg", "battlefield", 1, ["artifact"]), _object("o9", "Dingus Egg", "battlefield", 1, ["artifact"])]
	var records := [_start(board),
		["state", {"stack": [{"id": "s1", "source": "o7", "name": "Prodigal Sorcerer", "targets": [{"player": "P2"}]}]}],
		["activate", {"object": "o7", "player": "P1"}],
		["state", {"stack": [], "players": [{"life": 20}, {"life": 19}]}],
		["damage", {"source": "o7", "target": "P2", "amount": 1}],
		["regenerate", {"object": "o5", "player": "P1"}],
		["state", {"players": [{"life": 18}, {"life": 19}]}],
		["damage", {"source": "o9", "target": "P1", "amount": 2}]]
	assert_eq(_words(records), ["uses Prodigal Sorcerer [o7] → B 19", "Prodigal Sorcerer [o5] regenerates",
		"[B] Dingus Egg [o9] deals 2 → W 18"])


func test_a_card_put_into_play_attached_tells_its_host() -> void:
	var lions := [_object("o3", "Savannah Lions", "battlefield"), _object("o4", "Savannah Lions", "battlefield")]
	var aura := _object("o9", "Holy Strength", "battlefield", 0, ["enchantment"])
	aura["attached_to"] = "o4"
	var curse := _object("o10", "Curse of Fools", "battlefield", 0, ["enchantment"])
	curse["attached_to"] = "P2"
	var records := [_start(lions), ["state", {"objects": [aura]}], ["enter", {"object": "o9", "player": "P1"}],
		["state", {"objects": [curse]}], ["enter", {"object": "o10", "player": "P1"}]]
	assert_eq(_words(records), ["+Holy Strength → Savannah Lions [o4]", "+Curse of Fools → B"],
		"an attachment to a card of two, and to a player (MPN 0.3)")


# ------------------------------------------------------------------- arrivals --

func test_a_land_keeps_its_plain_name_until_a_line_needs_its_handle() -> void:
	var forests := [_object("o1", "Forest", "battlefield", 0, ["land"]), _object("o2", "Forest", "battlefield", 0, ["land"])]
	var plain := [_start(forests), ["state", {"objects": [_object("o17", "Forest", "battlefield", 0, ["land"])]}],
		["land", {"player": "P1", "object": "o17"}]]
	assert_eq(_words(plain), ["Forest"], "three Forests, none told apart: no handle on a land played")
	var aimed := plain + [["state", {"turn": 2, "active": 1, "step": "main1"}]] \
		+ _cast("o30", "s1", "Stone Rain", [{"object": "o17"}], "P2")
	assert_eq(_words(aimed), ["Forest [o17]"], "a later line names that Forest: the line it arrived on tells its handle")
	assert_eq(_words(aimed, 1), ["Stone Rain → Forest [o17]"])


func test_a_spell_s_line_tells_the_handle_its_permanent_got() -> void:
	var records := [_start([_object("o3", "Hill Giant", "battlefield")])]
	records += _cast("o5", "s1", "Hill Giant", [])
	records += [["state", {"removed": ["o5"], "stack": [], "objects": [_object("o6", "Hill Giant", "battlefield")]}],
		["enter", {"object": "o6", "player": "P1"}],
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o6"]}]]
	assert_eq(_lines(records), [["main 1", "Hill Giant [o6]"], ["attack", "⚔ Hill Giant [o6]"]],
		"the attacker is the Giant this spell became, not the one that was there")
	# Two of one name on the stack at once, the first cast resolving while the
	# second is countered: `was` says which cast the permanent came from.
	var two := [_start([_object("o3", "Hill Giant", "battlefield")]),
		["state", {"objects": [_object("o5", "Hill Giant", "stack")], "stack": [{"id": "s1", "source": "o5", "name": "Hill Giant", "targets": []}]}],
		["cast", {"object": "o5", "player": "P1"}],
		["state", {"objects": [_object("o6", "Hill Giant", "stack")], "stack": [{"id": "s1", "source": "o5", "name": "Hill Giant", "targets": []},
			{"id": "s2", "source": "o6", "name": "Hill Giant", "targets": []}]}],
		["cast", {"object": "o6", "player": "P1"}],
		["state", {"removed": ["o5", "o6"], "stack": [], "objects": [
			{"id": "o7", "name": "Hill Giant", "zone": "battlefield", "owner": 0, "controller": 0, "was": "o5", "types": ["creature"]},
			{"id": "o8", "name": "Hill Giant", "zone": "graveyard", "owner": 0, "controller": 0, "was": "o6", "types": ["creature"]}]}],
		["enter", {"object": "o7", "player": "P1"}],
		["regenerate", {"object": "o7", "player": "P1"}]]
	assert_eq(_words(two), ["Hill Giant [o7]", "Hill Giant", "Hill Giant [o7] regenerates"],
		"the first cast became o7; without `was` the latest cast would have taken it")
	# A Giant back from a graveyard while a Giant spell waits on the stack: the
	# row says what it was, and that was no spell — its entry is told.
	var back := [_start([_object("o3", "Hill Giant", "graveyard")]),
		["state", {"objects": [_object("o5", "Hill Giant", "stack")], "stack": [{"id": "s1", "source": "o5", "name": "Hill Giant", "targets": []}]}],
		["cast", {"object": "o5", "player": "P1"}],
		["state", {"removed": ["o3"], "objects": [
			{"id": "o6", "name": "Hill Giant", "zone": "battlefield", "owner": 0, "controller": 0, "was": "o3", "types": ["creature"]}]}],
		["enter", {"object": "o6", "player": "P1"}],
		["state", {"removed": ["o5"], "stack": [], "objects": [
			{"id": "o7", "name": "Hill Giant", "zone": "battlefield", "owner": 0, "controller": 0, "was": "o5", "types": ["creature"]}]}],
		["enter", {"object": "o7", "player": "P1"}],
		["regenerate", {"object": "o6", "player": "P1"}]]
	assert_eq(_words(back), ["Hill Giant", "+Hill Giant [o6]", "Hill Giant [o6] regenerates"],
		"the one put into play is told, the spell's own entry is not")


func test_a_card_put_into_play_and_a_discard_tell_their_handles_when_needed() -> void:
	var records := [_start([_object("o3", "Serra Angel", "battlefield")]),
		["state", {"objects": [_object("o9", "Serra Angel", "battlefield")]}], ["enter", {"object": "o9", "player": "P1"}],
		["state", {"objects": [_object("o11", "Raise Dead", "graveyard", 0, ["sorcery"]), _object("o12", "Raise Dead", "graveyard", 0, ["sorcery"])]}],
		["discard", {"object": "o12", "player": "P1"}],
		["regenerate", {"object": "o9", "player": "P1"}]]
	records += _cast("o20", "s1", "Regrowth", [{"object": "o12"}])
	assert_eq(_words(records), ["+Serra Angel [o9]", "discards Raise Dead [o12]", "Serra Angel [o9] regenerates",
		"Regrowth → Raise Dead [o12]"])


# ----------------------------------------------------------- the stack's own --

func test_a_spell_aimed_at_a_spell_names_it() -> void:
	var records := [_start([])]
	records += _cast("o5", "s1", "Lightning Bolt", [{"player": "P2"}])
	records += [["state", {"objects": [_object("o6", "Counterspell", "stack", 1, ["instant"])],
		"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]},
			{"id": "s2", "source": "o6", "name": "Counterspell", "targets": [{"stack": "s1"}]}]}],
		["cast", {"object": "o6", "player": "P2"}]]
	assert_eq(_words(records), ["Lightning Bolt → B", "[B] Counterspell → Lightning Bolt"], "it was told → ?")
	var two := [_start([])]
	two += _cast("o5", "s1", "Lightning Bolt", [{"player": "P2"}])
	two += [["state", {"objects": [_object("o6", "Lightning Bolt", "stack", 1, ["instant"])],
		"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]},
			{"id": "s2", "source": "o6", "name": "Lightning Bolt", "targets": [{"player": "P1"}]}]}],
		["cast", {"object": "o6", "player": "P2"}],
		["state", {"objects": [_object("o7", "Counterspell", "stack", 0, ["instant"])],
		"stack": [{"id": "s1", "source": "o5", "name": "Lightning Bolt", "targets": [{"player": "P2"}]},
			{"id": "s2", "source": "o6", "name": "Lightning Bolt", "targets": [{"player": "P1"}]},
			{"id": "s3", "source": "o7", "name": "Counterspell", "targets": [{"stack": "s2"}]}]}],
		["cast", {"object": "o7", "player": "P1"}]]
	assert_eq(_words(two), ["Lightning Bolt → B", "[B] Lightning Bolt [s2] → W", "Counterspell → Lightning Bolt [s2]"],
		"two Bolts on the stack: the stack entry's handle, told on its cast too")


# -------------------------------------------------- a handle whose row is gone --

func test_a_handle_whose_row_is_gone_or_was_never_seen() -> void:
	var board := [_object("o3", "Goblin", "battlefield", 1), _object("o4", "Goblin", "battlefield", 1)]
	var records := [_start(board), ["state", {"removed": ["o3"]}]]
	# The spell still names the Goblin that is gone: judged by the state just
	# before the patch that took it away, when there were two.
	records += _cast("o8", "s1", "Lightning Bolt", [{"object": "o3"}, {"object": "o77"}])
	records += _cast("o9", "s2", "Shock", [{"object": "o4"}])
	records += _cast("o10", "s3", "Fork", [{"object": "o3"}, {"object": "o4"}])
	assert_eq(_words(records), ["Lightning Bolt → Goblin [o3], o77", "Shock → Goblin", "Fork → Goblin, Goblin"],
		"the one gone had a namesake when it left; a handle never seen is its own name; the one left is alone;"
		+ " and a list naming both of them names them all")


# ------------------------------------------------------- MPN 0.1, 0.2 and 0.3 --

func test_phasing_is_read_as_a_status_or_as_the_older_zone() -> void:
	for version in ["0.2", "0.3"]:
		var out := _object("o4", "Sandbar Crocodile", "phased_out" if version == "0.2" else "battlefield")
		if version == "0.3":
			out["phased_out"] = true
		var records := [_start([_object("o3", "Sandbar Crocodile", "battlefield"), out]),
			_step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o3"]}],
			["leave", {"object": "o4"}]]
		assert_eq(_words(records), ["⚔ Sandbar Crocodile [o3]"],
			"MPN %s: a phased-out namesake is still a card in play, and it has not left play" % version)


func test_the_command_zone_and_a_0_1_leave() -> void:
	var records := [_start([_object("o1", "Captain Sisay", "battlefield")]), ["comment", {"text": "x"}],
		["state", {"removed": ["o1"], "objects": [{"id": "o2", "name": "Captain Sisay", "zone": "command", "owner": 0,
			"controller": 0, "was": "o1"}]}],
		["leave", {"object": "o1"}]]
	assert_eq(_words(records), ["{x}; ⇥ Captain Sisay"], "to the command zone: no mark of its own")
	# MPN 0.1 could name the handle the card got where it went.
	var old := [_start([_object("o1", "Bear", "battlefield"), _object("o5", "Bear", "exile")])]
	old += _cast("o8", "s1", "Swords to Plowshares", [{"object": "o1"}])
	old += [["state", {"removed": ["o1"], "objects": [_object("o2", "Bear", "exile")]}], ["leave", {"object": "o2"}]]
	assert_eq(_words(old), ["Swords to Plowshares → Bear ✕"], "a 0.1 leave by the new handle still follows the name")


# ----------------------------------------------------------------- the limits --

func test_the_limits_hold_with_handles() -> void:
	var long := "N".repeat(100)
	var objects: Array = [_object("o1", long, "battlefield"), _object("o2", long, "battlefield")]
	var records := [_start(objects), _step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o2"]}]]
	assert_eq(_words(records), ["⚔ %s… [o2]" % "N".repeat(63)], "the name clipped, then its handle")
	var handle := "o" + "9".repeat(100)
	records = [_start([_object(handle, "Goblin", "battlefield"), _object("o2", "Goblin", "battlefield")]),
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": [handle]}]]
	assert_eq(_words(records), ["⚔ Goblin [o%s…]" % "9".repeat(62)], "a handle is clipped as a name is")
	# 50 Goblins, 40 of them attack: 32 entries, each with its handle.
	objects = []
	var attackers: Array = []
	for i in 50:
		objects.append(_object("o%d" % (i + 1), "Goblin", "battlefield"))
		if i < 40:
			attackers.append("o%d" % (i + 1))
	records = [_start(objects), _step("declare_attackers"), ["attack", {"player": "P1", "objects": attackers}]]
	var expected: PackedStringArray = []
	for i in 32:
		expected.append("Goblin [o%d]" % (i + 1))
	assert_eq(_words(records), ["⚔ " + ", ".join(expected) + ", … +8"])
	# A spell with 40 targets reads its first 32: the Goblins left out are not
	# in its list, so the ones written carry their handles.
	var aims: Array = []
	for i in 40:
		aims.append({"object": "o%d" % (i + 1)})
	objects.resize(40)
	records = [_start(objects)] + _cast("o90", "s1", "Pestilence", aims)
	assert_eq(_words(records), ["Pestilence → " + ", ".join(expected) + ", … +8"])


func test_a_move_list_of_handles_still_stops_at_four_million_characters() -> void:
	var objects: Array = [_object("o1", "Source", "battlefield")]
	var aims: Array = []
	for i in 32:
		objects.append(_object("o%d" % (i + 2), "T" + "x".repeat(70), "battlefield"))
		aims.append({"object": "o%d" % (i + 2)})
	objects.append(_object("o99", "T" + "x".repeat(70), "battlefield"))
	var records := [_start([]), ["state", {"objects": objects,
		"stack": [{"id": "s1", "source": "o1", "name": "Source", "targets": aims}]}]]
	for i in 2500:
		records.append(["cast" if i % 2 == 0 else "activate", {"object": "o1"}])
	var turns: Array = MpnMoveList.read_game(_document(records))["turns"]
	var lines: Array = turns[-1]["lines"]
	assert_eq(lines[-1], ["", MpnMoveList.STOPPED], "the last line says the list stops")
	assert_string_contains(lines[0][1], "… [o2], T", "control: every target written with its handle")
	var told := 0
	for line in lines:
		told += String(line[1]).length()
	assert_lt(told, MpnMoveList.TEXT_LIMIT + 200, "and no more than the limit was told")


# ------------------------------------------------------------ hostile records --

func test_a_name_that_looks_like_a_handle_cannot_pass_for_one() -> void:
	var records := [_start([_object("o24", "Treefolk [o30]", "battlefield"), _object("o30", "Treefolk", "battlefield")]),
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": ["o24"]}]]
	assert_eq(_words(records), ["⚔ Treefolk [o30] [o24]"],
		"a name ending in ] always carries its handle: the last bracket is the card's own")


func test_control_characters_in_a_handle_never_break_a_line() -> void:
	var handle := "o1\nTurn 9 · Black" + char(0x202E) + "x"
	var records := [_start([_object(handle, "Goblin", "battlefield"), _object("o2", "Goblin", "battlefield")]),
		_step("declare_attackers"), ["attack", {"player": "P1", "objects": [handle]}],
		["state", {"objects": [{"id": "o7", "name": "Bolt", "zone": "stack", "was": ["o2"], "attached_to": 7}],
			"stack": [{"id": 5, "source": "o7", "name": "Bolt", "targets": [{"stack": 3}, {"object": {"x": 1}}, 7]}]}],
		["cast", {"object": "o7"}], ["life", {"player": 3, "change": "x", "cause": ["payment"]}],
		["life", {}], ["enter", {"object": "o7"}]]
	var said := MpnMoveList.text(_document(records))
	assert_string_contains(said, "\n  attack   ⚔ Goblin [o1 Turn 9 · Blackx]\n", "a line break a space, a direction control dropped")
	assert_false(said.contains("\nTurn 9"), "no forged turn")
	assert_string_contains(said, "Bolt → ?, ?, ?", "fields of the wrong type read as missing, never as errors")
