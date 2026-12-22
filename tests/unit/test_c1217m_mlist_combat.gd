extends GutTest
## THE MOVE LIST TELLS EACH DEATH AND EACH BLOW WHERE IT HAPPENED (finding
## mpn-9; the owner, 2026-12-17: "a death is marked on the line that names
## the dead card, first strike gets its own line, and an unblocked attacker's
## damage is told on its attack line"). docs/mpn-move-list.md §6 and §7, as
## revised on 17 December 2026: a combat's damage is told on the combat's own
## lines — the attack line the life its attackers left, each block line who
## died in that fight, a first-strike death told apart — from the record's
## steps and damage events alone. Before, every death of a combat and its
## player damage landed on its last line. Since MPN 0.3 (2026-12-22) the
## lines stand under their own steps (attack, block, damage) and a card of
## two of one name carries its handle: the expectations here that pinned
## "combat" and a bare name of two were updated on purpose.


func _document(records: Array, p1 := "Alice", p2 := "Bob") -> Dictionary:
	var out: Array = []
	for record in records:
		out.append({"kind": record[0], "data": record[1]})
	return {"headers": {"Player.P1": p1, "Player.P2": p2, "Started": "2026-12-17T12:00:00Z"},
		"records": out, "finished": true}


func _object(id: String, card_name: String, zone: String, owner := 0, types := ["creature"]) -> Dictionary:
	return {"id": id, "name": card_name, "zone": zone, "owner": owner, "controller": owner, "types": types}


## The first turn's lines of [param records].
func _lines(records: Array, index := 0) -> Array:
	return MpnMoveList.read_game(_document(records))["turns"][index]["lines"]


## Turn 1, Alice's, in main 1 with [param objects] on the battlefield.
func _start(objects: Array, lives := [20, 20]) -> Array:
	return ["state", {"turn": 1, "active": 0, "step": "main1", "objects": objects, "stack": [],
		"players": [{"life": lives[0]}, {"life": lives[1]}]}]


func _step(step: String, extra := {}) -> Array:
	var data := {"step": step}
	data.merge(extra)
	return ["state", data]


func _damage(source: String, target: String, amount: int) -> Array:
	return ["damage", {"source": source, "target": target, "amount": amount}]


func _block(attacker: String, blocker: String, player := "") -> Array:
	var data := {"attacker": attacker, "blocker": blocker}
	if player != "":
		data["player"] = player
	return ["block", data]


## A creature dying as the reference recorder writes it (MPN 0.2): the state
## moves it to a graveyard under a new handle, then leave and die name the
## handle it had in play.
func _dies(id: String, grave: String, card_name: String, owner: int) -> Array:
	return [["state", {"removed": [id], "objects": [_object(grave, card_name, "graveyard", owner)]}],
		["leave", {"object": id}], ["die", {"object": id, "player": "P%d" % (owner + 1)}]]


## CASE 1, the g1 picture game: first strike, a Two-Headed Giant blocking two,
## a double block. Before: "Benalish Hero blocks White Knight; † Benalish
## Hero, Craw Wurm, Grizzly Bears, Gray Ogre, Two-Headed Giant of Foriys, Hill
## Giant, Llanowar Elves".
func test_each_death_on_the_line_that_names_it_and_first_strike_told_apart() -> void:
	var records := [
		_start([_object("o1", "Craw Wurm", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o3", "Gray Ogre", "battlefield"), _object("o4", "White Knight", "battlefield"),
			_object("o12", "Two-Headed Giant of Foriys", "battlefield", 1), _object("o13", "Hill Giant", "battlefield", 1),
			_object("o14", "Llanowar Elves", "battlefield", 1), _object("o15", "Benalish Hero", "battlefield", 1)]),
		_step("combat_begin"), _step("declare_attackers"),
		["attack", {"objects": ["o1", "o2", "o3", "o4"], "player": "P1"}],
		_step("declare_blockers"),
		_block("o2", "o12"), _block("o3", "o12"), _block("o1", "o13"), _block("o1", "o14"), _block("o4", "o15"),
		_step("first_strike_damage"), _damage("o4", "o15", 2)]
	records += _dies("o15", "o23", "Benalish Hero", 1)
	records += [_step("combat_damage"), _damage("o1", "o13", 3), _damage("o1", "o14", 3), _damage("o2", "o12", 2),
		_damage("o3", "o12", 2), _damage("o13", "o1", 3), _damage("o14", "o1", 1), _damage("o12", "o2", 2),
		_damage("o12", "o3", 2)]
	records += _dies("o1", "o24", "Craw Wurm", 0)
	records += _dies("o2", "o25", "Grizzly Bears", 0)
	records += _dies("o3", "o26", "Gray Ogre", 0)
	records += _dies("o12", "o27", "Two-Headed Giant of Foriys", 1)
	records += _dies("o13", "o28", "Hill Giant", 1)
	records += _dies("o14", "o29", "Llanowar Elves", 1)
	records += [_step("combat_end"), _step("main2"), ["result", {"result": "1-0"}]]
	assert_eq(_lines(records), [
		["attack", "⚔ Craw Wurm, Grizzly Bears, Gray Ogre, White Knight"],
		["block", "Two-Headed Giant of Foriys blocks Grizzly Bears †"],
		["", "Two-Headed Giant of Foriys blocks Gray Ogre †; † Two-Headed Giant of Foriys"],
		["", "Hill Giant, Llanowar Elves block Craw Wurm †; † Hill Giant, Llanowar Elves"],
		["", "Benalish Hero blocks White Knight; first strike † Benalish Hero"]],
		"each death on its own fight's line; the first-strike death told apart")
	var said := MpnMoveList.text(_document(records))
	for entry in MpnMoveList.LEGEND:
		assert_string_contains(said, "  %s%s\n" % [String(entry[0]).rpad(16), entry[1]])
	assert_false(said.contains("Symbols\n  first strike"), "plain words: the symbols table is unchanged")


## CASE 2, the shipped 0.2 example, turns 9 and 13: R's 3 came from the
## unblocked Ironroot Treefolk, not from the block. Before: "Gray Ogre ×2
## block War Mammoth †; † Gray Ogre → R 14" and "Gray Ogre blocks Ironroot
## Treefolk; † Gray Ogre → R 5".
func test_the_unblocked_attacker_s_damage_is_told_on_the_attack_line() -> void:
	var parsed := MpnCodec.parse_bytes(FileAccess.get_file_as_bytes("res://docs/mpn-examples/goblins-and-treefolk.mpn"))
	assert_eq(String(parsed.get("error", "")), "", "control: the example parses")
	var turns: Array = MpnMoveList.read_game(parsed)["turns"]
	assert_eq(turns[9]["heading"], "Turn 9 · Green Wizard", "control: turn 9")
	assert_eq((turns[9]["lines"] as Array).slice(2), [["attack", "⚔ War Mammoth, Ironroot Treefolk [o24] → R 14"],
		["block", "Gray Ogre ×2 block War Mammoth †; † Gray Ogre [o21]"]])
	assert_eq((turns[13]["lines"] as Array).slice(1), [["attack", "⚔ Ironroot Treefolk ×2 → R 5"],
		["block", "Gray Ogre blocks Ironroot Treefolk [o24]; † Gray Ogre"]])


## CASE 3, s13: False Orders moves the block; the Hill Giant, unblocked, deals
## 3. Before: "† Mons's Goblin Raiders → B 17" on a line of its own.
func test_a_moved_block_keeps_its_death_and_the_attack_its_damage() -> void:
	var records := [
		_start([_object("o1", "Hill Giant", "battlefield"), _object("o2", "Mons's Goblin Raiders", "battlefield"),
			_object("o3", "Grizzly Bears", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o3"),
		["state", {"objects": [_object("o4", "False Orders", "stack", 0, ["instant"])],
			"stack": [{"source": "o4", "name": "False Orders", "targets": [{"object": "o3"}]}]}],
		["cast", {"object": "o4", "player": "P1"}],
		["state", {"stack": [], "removed": ["o4"]}],
		_block("o2", "o3"),
		["state", {"objects": [_object("o5", "False Orders", "graveyard", 0, ["instant"])]}],
		_step("combat_damage", {"players": [{"life": 20}, {"life": 17}]}),
		_damage("o1", "P2", 3), _damage("o2", "o3", 1), _damage("o3", "o2", 2)]
	records += _dies("o2", "o6", "Mons's Goblin Raiders", 0)
	records += [_step("combat_end"), _step("main2")]
	assert_eq(_lines(records), [["attack", "⚔ Hill Giant, Mons's Goblin Raiders → B 17"],
		["block", "Grizzly Bears blocks Hill Giant"], ["", "False Orders → Grizzly Bears"],
		["", "Grizzly Bears blocks Mons's Goblin Raiders †"]])


## First strike and regular damage in one combat, and both on one line: a
## first-strike mark never follows the words, and its group comes in the
## order it was met.
func test_first_strike_deaths_are_told_apart_on_their_lines() -> void:
	var records := [
		_start([_object("o1", "White Knight", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o3", "Gray Ogre", "battlefield", 1), _object("o4", "Grizzly Bears", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o3", "P2"), _block("o2", "o4", "P2"),
		_step("first_strike_damage"), _damage("o1", "o3", 2)]
	records += _dies("o3", "o5", "Gray Ogre", 1)
	records += [_step("combat_damage"), _damage("o2", "o4", 2), _damage("o4", "o2", 2)]
	records += _dies("o2", "o6", "Grizzly Bears", 0)
	records += _dies("o4", "o7", "Grizzly Bears", 1)
	assert_eq(_lines(records), [["attack", "⚔ White Knight, Grizzly Bears [o2]"],
		["block", "[B] Gray Ogre blocks White Knight; first strike † Gray Ogre"],
		["", "[B] Grizzly Bears [o4] blocks Grizzly Bears [o2] †; † Grizzly Bears"]],
		"a tagged block (mpn-4) reads the same; each side's Bears by its handle, and both died (MPN 0.3)")
	var double := [
		_start([_object("o1", "White Knight", "battlefield"), _object("o2", "Llanowar Elves", "battlefield", 1),
			_object("o3", "Hill Giant", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o2", "P2"), _block("o1", "o3", "P2"),
		_step("first_strike_damage"), _damage("o1", "o2", 2)]
	double += _dies("o2", "o4", "Llanowar Elves", 1)
	double += [_step("combat_damage"), _damage("o3", "o1", 3)]
	double += _dies("o1", "o5", "White Knight", 0)
	assert_eq(_lines(double)[1], ["block", "[B] Llanowar Elves, Hill Giant block White Knight †; first strike † Llanowar Elves"])


## s07: a blocked trampler's damage to the player is an attacker's damage like
## any other: on its attack line; the blocker's death on the block line.
## Before: "Llanowar Elves blocks War Mammoth; † Llanowar Elves → B 18".
func test_a_blocked_trampler_s_damage_is_told_on_its_attack_line() -> void:
	var records := [
		_start([_object("o1", "War Mammoth", "battlefield"), _object("o2", "Llanowar Elves", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o2"),
		_step("combat_damage"), _damage("o1", "o2", 1),
		["state", {"players": [{"life": 20}, {"life": 18}]}], _damage("o1", "P2", 2), _damage("o2", "o1", 1)]
	records += _dies("o2", "o3", "Llanowar Elves", 1)
	assert_eq(_lines(records), [["attack", "⚔ War Mammoth → B 18"],
		["block", "Llanowar Elves blocks War Mammoth; † Llanowar Elves"]])


## Two unblocked attackers and a blocked one: the attack line tells the life
## they left; the block line its death. Before: "Gray Ogre blocks Hill Giant;
## † Gray Ogre → B 16".
func test_two_unblocked_attackers_share_their_attack_line() -> void:
	var records := [
		_start([_object("o1", "Grizzly Bears", "battlefield"), _object("o2", "Hill Giant", "battlefield"),
			_object("o3", "Gray Ogre", "battlefield", 1), _object("o5", "Gray Ogre", "battlefield")]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2", "o5"], "player": "P1"}],
		_step("declare_blockers"), _block("o2", "o3"),
		_step("combat_damage", {"players": [{"life": 20}, {"life": 18}]}), _damage("o1", "P2", 2),
		["state", {"players": [{"life": 20}, {"life": 16}]}], _damage("o5", "P2", 2),
		_damage("o2", "o3", 3), _damage("o3", "o2", 2)]
	records += _dies("o3", "o4", "Gray Ogre", 1)
	assert_eq(_lines(records), [["attack", "⚔ Grizzly Bears, Hill Giant, Gray Ogre [o5] → B 16"],
		["block", "Gray Ogre [o3] blocks Hill Giant; † Gray Ogre [o3]"]], "which Gray Ogre attacked, which blocked and died")


## s05 as the revised recorder writes it: a band's comment after the attack,
## tagged blocks, one pair per band member. Each death on its own fight's
## line; the band's comment never takes a death.
func test_a_band_blocked_through_one_member() -> void:
	var records := [
		_start([_object("o1", "Benalish Hero", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o3", "Hill Giant", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		["comment", {"text": "Benalish Hero and Grizzly Bears attack as a band."}],
		_step("declare_blockers"), _block("o1", "o3", "P2"), _block("o2", "o3", "P2"),
		_step("combat_damage"), _damage("o1", "o3", 1), _damage("o2", "o3", 2), _damage("o3", "o1", 3)]
	records += _dies("o1", "o4", "Benalish Hero", 0)
	records += _dies("o3", "o5", "Hill Giant", 1)
	assert_eq(_lines(records), [["attack", "⚔ Benalish Hero, Grizzly Bears"],
		["", "{Benalish Hero and Grizzly Bears attack as a band.}"],
		["block", "[B] Hill Giant blocks Benalish Hero †"], ["", "[B] Hill Giant blocks Grizzly Bears; † Hill Giant"]])
	var unblocked := [
		_start([_object("o1", "Benalish Hero", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o9", "Holy Strength", "battlefield", 1, ["enchantment"])]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		["comment", {"text": "Benalish Hero and Grizzly Bears attack as a band."}],
		["state", {"removed": ["o9"], "objects": [_object("o10", "Holy Strength", "graveyard", 1, ["enchantment"])]}],
		["leave", {"object": "o9"}]]
	assert_eq(_lines(unblocked)[-1], ["", "† Holy Strength"], "a comment in combat names no card: a line of its own")


## A spell's victim stays the spell's, and a pump between the blocks and the
## damage takes no combat death. Before: "[B] Lightning Bolt → White Knight
## †; † Gray Ogre".
func test_a_spell_keeps_its_death_and_a_pump_takes_none() -> void:
	var records := [
		_start([_object("o1", "Grizzly Bears", "battlefield"), _object("o2", "White Knight", "battlefield"),
			_object("o3", "Gray Ogre", "battlefield", 1)]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o3"),
		["state", {"objects": [_object("o5", "Giant Growth", "stack", 0, ["instant"])],
			"stack": [{"source": "o5", "name": "Giant Growth", "targets": [{"object": "o1"}]}]}],
		["cast", {"object": "o5", "player": "P1"}],
		["state", {"objects": [_object("o6", "Lightning Bolt", "stack", 1, ["instant"])],
			"stack": [{"source": "o6", "name": "Lightning Bolt", "targets": [{"object": "o2"}]}]}],
		["cast", {"object": "o6", "player": "P2"}],
		_damage("o6", "o2", 3)]
	records += _dies("o2", "o7", "White Knight", 0)
	records += [_step("combat_damage"), _damage("o1", "o3", 5), _damage("o3", "o1", 2)]
	records += _dies("o3", "o8", "Gray Ogre", 1)
	assert_eq(_lines(records), [["attack", "⚔ Grizzly Bears, White Knight"],
		["block", "Gray Ogre blocks Grizzly Bears; † Gray Ogre"], ["", "Giant Growth → Grizzly Bears"],
		["", "[B] Lightning Bolt → White Knight †"]])


## The 1997 regeneration window: an activation after the combat damage and
## before the deaths takes none of them; a spell after the damage keeps its
## own victim; an aura falling with a creature is told on a line of its own,
## never on a fight it was not in.
func test_plays_after_the_damage_and_cards_named_on_no_combat_line() -> void:
	var records := [
		_start([_object("o1", "Hill Giant", "battlefield"), _object("o2", "Grizzly Bears", "battlefield"),
			_object("o3", "Drudge Skeletons", "battlefield", 1), _object("o4", "Gray Ogre", "battlefield", 1),
			_object("o9", "Lure", "battlefield", 1, ["enchantment"])]),
		_step("declare_attackers"), ["attack", {"objects": ["o1", "o2"], "player": "P1"}],
		_step("declare_blockers"), _block("o1", "o3", "P2"), _block("o2", "o4", "P2"),
		_step("combat_damage"), _damage("o1", "o3", 3), _damage("o3", "o1", 1), _damage("o2", "o4", 2),
		_damage("o4", "o2", 2),
		["state", {"stack": [{"source": "o3", "name": "Drudge Skeletons", "targets": []}]}],
		["activate", {"object": "o3", "player": "P2"}],
		["state", {"stack": []}],
		["regenerate", {"object": "o3", "player": "P2"}]]
	records += _dies("o2", "o5", "Grizzly Bears", 0)
	records += _dies("o4", "o6", "Gray Ogre", 1)
	records += [["state", {"removed": ["o9"], "objects": [_object("o10", "Lure", "graveyard", 1, ["enchantment"])]}],
		["leave", {"object": "o9"}],
		["state", {"objects": [_object("o11", "Lightning Bolt", "stack", 1, ["instant"])],
			"stack": [{"source": "o11", "name": "Lightning Bolt", "targets": [{"object": "o1"}]}]}],
		["cast", {"object": "o11", "player": "P2"}], _damage("", "o1", 3)]
	records += _dies("o1", "o12", "Hill Giant", 0)
	assert_eq(_lines(records), [["attack", "⚔ Hill Giant, Grizzly Bears"],
		["block", "[B] Drudge Skeletons blocks Hill Giant"], ["", "[B] Gray Ogre blocks Grizzly Bears †; † Gray Ogre"],
		["damage", "[B] uses Drudge Skeletons"], ["", "[B] Drudge Skeletons regenerates"], ["", "† Lure"],
		["", "[B] Lightning Bolt → Hill Giant †"]])


## A player's lives read in the order they happened: a life told between the
## attack and the damage sends the combat's damage to a closing line, and the
## mate lands on the last life.
func test_a_life_told_after_the_attack_keeps_the_lives_in_order() -> void:
	var records := [
		_start([_object("o1", "Grizzly Bears", "battlefield")], [20, 5]),
		_step("declare_attackers"), ["attack", {"objects": ["o1"], "player": "P1"}],
		_step("declare_blockers"),
		["state", {"objects": [_object("o2", "Lightning Bolt", "stack", 0, ["instant"])],
			"stack": [{"source": "o2", "name": "Lightning Bolt", "targets": [{"player": "P2"}]}]}],
		["cast", {"object": "o2", "player": "P1"}],
		["state", {"players": [{"life": 20}, {"life": 2}]}], _damage("o2", "P2", 3),
		_step("combat_damage", {"players": [{"life": 20}, {"life": 0}]}), _damage("o1", "P2", 2),
		["result", {"result": "1-0"}]]
	assert_eq(_lines(records), [["attack", "⚔ Grizzly Bears"], ["block", "Lightning Bolt → B 2"], ["damage", "→ B 0#"]])
	var pumped := [
		_start([_object("o1", "Shivan Dragon", "battlefield")]),
		_step("declare_attackers"), ["attack", {"objects": ["o1"], "player": "P1"}],
		_step("declare_blockers"),
		["state", {"stack": [{"source": "o1", "name": "Shivan Dragon", "targets": []}]}],
		["activate", {"object": "o1", "player": "P1"}],
		["activate", {"object": "o1", "player": "P1"}],
		_step("combat_damage", {"players": [{"life": 20}, {"life": 13}]}), _damage("o1", "P2", 7)]
	assert_eq(_lines(pumped), [["attack", "⚔ Shivan Dragon → B 13"], ["block", "uses Shivan Dragon ×2"]],
		"pumps tell no life: the damage on the attack line")


## Outside the combat damage steps nothing changes: a death after a comment
## in main 1 still marks it, and an attacker's damage after the combat is told
## on the line that used it. Before, that damage was a "→ B 19" of its own.
func test_outside_combat_damage_today_s_rules_hold() -> void:
	var records := [
		_start([_object("o1", "Bear", "battlefield")]),
		["comment", {"text": "x"}],
		["state", {"objects": [_object("o1", "Bear", "ante")]}], ["leave", {"object": "o1"}]]
	assert_eq(_lines(records), [["main 1", "{x}; ⇥ Bear"]])
	var pinged := [
		_start([_object("o1", "Prodigal Sorcerer", "battlefield")]),
		_step("declare_attackers"), ["attack", {"objects": ["o1"], "player": "P1"}],
		_step("main2", {"stack": [{"source": "o1", "name": "Prodigal Sorcerer", "targets": [{"player": "P2"}]}]}),
		["activate", {"object": "o1", "player": "P1"}],
		["state", {"stack": [], "players": [{"life": 20}, {"life": 19}]}], _damage("o1", "P2", 1)]
	assert_eq(_lines(pinged), [["attack", "⚔ Prodigal Sorcerer"], ["main 2", "uses Prodigal Sorcerer → B 19"]])
