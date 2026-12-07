extends GutTest
## IRONMAN: A DUEL ALREADY DECIDED KEEPS ITS RESULT (bug campaign 2026-12-07,
## ironman 4; the owner's rule). As a held duel ends, its report is written
## into the save's mark as `decided` ([method Ironman.decide]) while the End of
## Duel window is still up; a game that ends there — a crash, a kill — is
## taken up with the result applied then, the place's own way ([method
## IronmanDuels.settle]), once. Before, it was settled as LOST. And a riddle
## under Ironman is marked as a duel is (ironman 3).

const FOLDER := "user://adventure_tests_c1207_ironman_decided"


class StubWorld:
	extends Node
	var player: AdventurePlayer
	var hud := StubHud.new()
	var met: Array = []
	var boards: Array = []
	var reopened: Array = []
	var castle_wins: Array = []
	var saved := 0

	func autosave() -> String:
		saved += 1
		return player.autosave()

	func _after_meeting(result: int, slot: int) -> void:
		met.append([result, slot])

	func _board_done(result: Dictionary, place: Dictionary, index: int) -> void:
		boards.append([result, place, index])

	func reopen_meeting(record: Dictionary) -> bool:
		reopened.append(record)
		return true

	func reopen_castle_win(record: Dictionary, result: Dictionary, place: Dictionary, index: int) -> bool:
		castle_wins.append([record, result, place, index])
		return true


class StubHud:
	extends RefCounted
	var said: Array[String] = []

	func say(words: String) -> void:
		said.append(words)


func before_each() -> void:
	AdventurePlayer.saves_folder = FOLDER
	# The Hall's register is the tests' own, never the profile's (an Ironman
	# save writes its count there).
	HallOfFame.file = FOLDER + "/hall_of_fame.json"
	Ironman.duel_held = false
	_clear()


func after_each() -> void:
	AdventurePlayer.finish_saves()
	_clear()
	DirAccess.remove_absolute(FOLDER)
	AdventurePlayer.saves_folder = AdventurePlayer.SAVES_FOLDER
	HallOfFame.file = HallOfFame.FILE
	AdventurePlayer.forget_saves()
	Ironman.duel_held = false


func _clear() -> void:
	var dir := DirAccess.open(FOLDER)
	if dir == null:
		return
	for file_name in dir.get_files():
		dir.remove(file_name)


## An Ironman hero of a small world; three cards to stake.
func _player() -> AdventurePlayer:
	var world := ShandalarWorld.new()
	world.page.resize(ShandalarWorld.PAGE_WIDTH * ShandalarWorld.PAGE_HEIGHT)
	for y in ShandalarWorld.TILES:
		for x in ShandalarWorld.TILES:
			world.page[y * ShandalarWorld.PAGE_WIDTH + x] = 6
	for i in 3:
		world.sites.append({"x": 20 + i * 3, "y": 20, "type": ShandalarWorld.TOWN, "trade": 0,
			"status": TownStatus.LINKED})
	for i in 5:
		world.encounters.append({"x": 10 + i * 8, "y": 40, "color": i + 1, "clues": 0, "cards": []})
	world.lair_respawn = [0, 0, 0, 0, 0, 0, 0, 0] as Array[int]
	var player := AdventurePlayer.new()
	player.world = world
	player.adventure_id = "Iron-Decided-0000cc33"
	player.name = "Iron Decided"
	player.difficulty = 3
	player.position = Vector2i(26 * 32 + 16, 40 * 32 + 16)
	player.ironman = true
	player.life_rule = AdventurePlayer.LIFE_ONE
	for card_name in ["Lightning Bolt", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


func _world(player: AdventurePlayer) -> StubWorld:
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	return world


## A finished duel's report as a duel makes one, [param winner] its winner
## (0 the hero): no pile known, as a report made by hand.
func _report(winner: int) -> DuelReport:
	var out := DuelReport.new()
	out.finished = true
	out.winner = winner
	out.result = DuelReport.result_for(winner)
	out.lives_start = [20, 20] as Array[int]
	out.lives_end = [12, 0] as Array[int]
	if winner != 0:
		out.lives_end = [0, 15] as Array[int]
	out.hero_life = out.lives_end[0]
	out.turns = 9
	return out


func _names(player: AdventurePlayer) -> Array:
	return player.cards.map(func(c: Dictionary) -> String: return String(c["card"]))


func _meeting(row := 1) -> Dictionary:
	return {"slot": 2, "row": row, "color": 2, "hero_ante": ["Lightning Bolt"] as Array[String],
		"hero_ante_at": [0] as Array[int], "special": false, "strength": 4}


## The duel begun and decided — the save as a crash on the End of Duel
## window leaves it — read back.
func _decided(player: AdventurePlayer, world: StubWorld, record: Dictionary, report: DuelReport) -> AdventurePlayer:
	Ironman.begin_duel(player, record, IronmanDuels.save_of(world))
	assert_true(Ironman.decide(player, IronmanDuels.report_record(report), IronmanDuels.save_of(world)))
	var read := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	world.player = read
	return read


# ---------------------------------------------------------- the report --

func test_a_decided_report_reads_back_from_json_with_its_types() -> void:
	var report := _report(0)
	report.ante = [["Lightning Bolt"] as Array[String], ["Serra Angel"] as Array[String]]
	report.ante_ids = [[3] as Array[int], [41] as Array[int]]
	report.stakes = [[3] as Array[int], [41] as Array[int]]
	report.dealt = [["Lightning Bolt", "Forest"] as Array[String], ["Serra Angel"] as Array[String]]
	report.poison = [0, 2] as Array[int]
	report.owner_changes.append({"id": 7, "card": "Bronze Tablet", "from": 1, "to": 0})
	var through: Variant = JSON.parse_string(JSON.stringify(IronmanDuels.report_record(report)))
	var read := IronmanDuels.report_from(through)
	assert_not_null(read)
	assert_true(read.finished)
	assert_eq(read.winner, 0)
	assert_eq(read.result, DuelReport.WIN)
	assert_eq(read.lives_end, [12, 0] as Array[int])
	assert_eq(read.hero_life, 12)
	assert_eq(read.poison, [0, 2] as Array[int])
	assert_eq(read.ante, report.ante)
	assert_eq(read.ante_ids, report.ante_ids)
	assert_eq(typeof((read.ante_ids[1] as Array)[0]), TYPE_INT, "ids whole numbers again")
	assert_eq(read.stakes, report.stakes)
	assert_eq(read.dealt, report.dealt)
	assert_eq(read.owner_changes, [{"id": 7, "card": "Bronze Tablet", "from": 1, "to": 0}])
	assert_eq(typeof(read.owner_changes[0]["to"]), TYPE_INT)
	assert_eq(read.turns, 9)
	# A record not what it should be: none (the plain loss).
	var good: Dictionary = through
	for bad: Variant in [null, "x", [], {"finished": false}, _with(good, "winner", "0"), _with(good, "winner", 5),
			_with(good, "lives_end", [1]), _with(good, "ante", [["a"]]), _with(good, "stakes", [["x"], []]),
			_with(good, "owner_changes", [{"id": 1}]), _with(good, "dealt", [[3], []]),
			_with(good, "ante_ids", "none")]:
		assert_null(IronmanDuels.report_from(bad), str(bad))


func _with(record: Dictionary, key: String, value: Variant) -> Dictionary:
	var out := record.duplicate(true)
	out[key] = value
	return out


# ------------------------------------------------------------ the mark --

func test_the_report_is_kept_once_and_goes_as_the_result_is_applied() -> void:
	var player := _player()
	var world := _world(player)
	var kept := IronmanDuels.report_record(_report(0))
	assert_false(Ironman.decide(player, kept, IronmanDuels.save_of(world)), "no duel marked: nothing (the final battle)")
	Ironman.begin_duel(player, IronmanDuels.meeting_record(_meeting()), IronmanDuels.save_of(world))
	assert_true(Ironman.decide(player, kept, IronmanDuels.save_of(world)))
	assert_eq(world.saved, 2, "written at once")
	assert_false(Ironman.decide(player, kept, IronmanDuels.save_of(world)), "once")
	var saved := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_true(saved.duel_under_way.get("decided") is Dictionary)
	assert_eq(_names(saved), _names(player), "nothing of the result in the save")
	# The holder applies it as the window closes: the report goes.
	Ironman.end_duel(player, str(WorldCreatures.WON), IronmanDuels.save_of(world))
	saved = AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(String(saved.duel_under_way.get("outcome")), str(WorldCreatures.WON))
	assert_false(saved.duel_under_way.has("decided"), "never applied again")
	# Not Ironman: nothing.
	player.ironman = false
	player.duel_under_way = {"kind": IronmanDuels.MEETING}
	assert_false(Ironman.decide(player, kept, IronmanDuels.save_of(world)))


# ------------------------------------------------------------ the load --

func test_a_meeting_won_and_decided_is_won_on_load_once() -> void:
	var player := _player()
	var world := _world(player)
	var read := _decided(player, world, IronmanDuels.meeting_record(_meeting()), _report(0))
	assert_true(IronmanDuels.settle(world, read))
	assert_true("Lightning Bolt" in _names(read), "the stake kept: no loss")
	assert_eq(read.duel_record()["won"], 1, "the win counted")
	assert_eq(read.duel_record()["lost"], 0)
	assert_eq(world.reopened.size() + world.met.size(), 1, "finished once: its question asked again, or ended")
	if not world.met.is_empty():
		assert_eq(world.met[0], [WorldCreatures.WON, 2])
	else:
		assert_eq(String(world.reopened[0].get("outcome")), str(WorldCreatures.WON))
	assert_eq(world.hud.said, [Ironman.DUEL_KEPT] as Array[String])
	assert_eq(read.duel_under_way, {}, "the mark gone")
	assert_false(IronmanDuels.settle(world, read), "nothing left to apply")


func test_a_meeting_lost_and_decided_loses_its_stake_once() -> void:
	var player := _player()
	var world := _world(player)
	var read := _decided(player, world, IronmanDuels.meeting_record(_meeting()), _report(1))
	assert_true(IronmanDuels.settle(world, read))
	assert_false("Lightning Bolt" in _names(read), "the stake lost")
	assert_eq(read.duel_record()["lost"], 1, "one loss")
	assert_eq(world.met, [[WorldCreatures.LOST, 2]])


func test_a_castle_s_wizard_beaten_and_decided_is_beaten_on_load() -> void:
	var player := _player()
	var world := _world(player)
	var setup := {"index": 0, "castle": true, "final": true, "row": CreatureBook.castle_row(1), "color": 1,
		"rules": 0, "hero_ante": ["Lightning Bolt"] as Array[String], "hero_ante_at": [0] as Array[int]}
	var read := _decided(player, world, {"kind": IronmanDuels.ROOM, "setup": setup, "run": {"index": 0},
		"place": {"kind": "castle", "slot": 0}}, _report(0))
	assert_true(IronmanDuels.settle(world, read))
	assert_true("black" in read.defeated_wizards, "his castle taken")
	assert_eq(world.castle_wins.size(), 1, "his picks offered")
	assert_true("Lightning Bolt" in _names(read), "the stake kept")


func test_a_room_lost_and_decided_takes_the_stake_and_the_hero_out() -> void:
	var player := _player()
	var world := _world(player)
	var setup := {"index": 6, "castle": false, "final": false, "row": 1, "color": 2, "rules": 0,
		"hero_ante": ["Lightning Bolt"] as Array[String], "hero_ante_at": [0] as Array[int]}
	var read := _decided(player, world, {"kind": IronmanDuels.ROOM, "setup": setup, "run": {"index": 6},
		"place": {"kind": "dungeon", "slot": 6}}, _report(1))
	assert_true(IronmanDuels.settle(world, read))
	assert_false("Lightning Bolt" in _names(read))
	assert_eq(world.boards.size(), 1, "out of the dungeon")


func test_a_lair_won_and_decided_gives_its_hoard() -> void:
	var player := _player()
	player.next_duel_life = 3
	var world := _world(player)
	var setup := {"kind": LairEvent.SULTAN, "rares": ["Serra Angel"] as Array[String], "row": 1, "color": 1,
		"arena": false, "gift": "", "words": [] as Array[String]}
	var read := _decided(player, world, {"kind": IronmanDuels.LAIR, "setup": setup}, _report(0))
	assert_true(IronmanDuels.settle(world, read))
	assert_true("Serra Angel" in _names(read), "the hoard won")
	assert_eq(read.next_duel_life, 0, "the next duel's gift spent")
	assert_gt(world.saved, 2, "the world saved after")
	assert_false(IronmanDuels.settle(world, read))


func test_a_ruled_town_won_and_decided_is_freed() -> void:
	var player := _player()
	var world := _world(player)
	var met := {"town": 0, "row": 1, "color": 2, "creature_ante": ["Serra Angel"] as Array[String],
		"hero_ante": ["Lightning Bolt"] as Array[String], "hero_ante_at": [0] as Array[int]}
	var read := _decided(player, world, {"kind": IronmanDuels.RULED, "met": met}, _report(0))
	assert_true(IronmanDuels.settle(world, read))
	assert_true("Serra Angel" in _names(read), "the prize won")
	assert_true("Lightning Bolt" in _names(read), "the stake kept")


func test_a_plugin_s_duel_decided_with_its_plugin_gone_is_kept_not_lost() -> void:
	for kind in [IronmanDuels.SITE, IronmanDuels.REGION]:
		var player := _player()
		player.next_duel_life = 3
		var world := _world(player)
		var read := _decided(player, world, {"kind": kind, "id": "no_such_plugin", "site": "inn",
			"action": "duel", "cost": 5, "quest": 0}, _report(0))
		assert_true(IronmanDuels.settle(world, read), kind)
		assert_eq(read.next_duel_life, 0, "the gifts spent")
		assert_eq(world.hud.said, [Ironman.DUEL_KEPT] as Array[String], "kept, not lost")
		assert_eq(read.duel_under_way, {})


func test_a_broken_decided_report_is_the_plain_loss() -> void:
	var player := _player()
	var world := _world(player)
	Ironman.begin_duel(player, IronmanDuels.meeting_record(_meeting()), IronmanDuels.save_of(world))
	player.duel_under_way["decided"] = {"finished": true, "winner": "won"}
	world.player = player
	assert_true(IronmanDuels.settle(world, player))
	assert_false("Lightning Bolt" in _names(player), "the plain loss")
	assert_eq(world.met, [[WorldCreatures.LOST, 2]])


# ------------------------------------------------------------ a riddle --

func test_a_riddle_left_unanswered_is_answered_wrong_and_one_answered_stands() -> void:
	var player := _player()
	var world := _world(player)
	var record := IronmanDuels.meeting_record(_meeting())
	record["riddle"] = true
	Ironman.begin_duel(player, record, IronmanDuels.save_of(world))
	var read := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	assert_false("Lightning Bolt" in _names(read), "the stake lost")
	assert_eq(world.met, [[WorldCreatures.NO_DUEL, 2]], "the creature gone, no duel")
	assert_eq(read.duel_record()["lost"], 0, "no duel lost in the record")
	assert_true(world.hud.said[0].begins_with(Ironman.RIDDLE_LOST))
	# Answered (right): the answer stands.
	var again := _player()
	var second := _world(again)
	Ironman.begin_duel(again, record, IronmanDuels.save_of(second))
	Ironman.end_duel(again, str(WorldCreatures.NO_DUEL), IronmanDuels.save_of(second))
	read = AdventurePlayer.load_from(again.save_path(AdventurePlayer.AUTOSAVE))
	second.player = read
	assert_true(IronmanDuels.settle(second, read))
	assert_true("Lightning Bolt" in _names(read), "nothing lost")
	assert_eq(second.met, [[WorldCreatures.NO_DUEL, 2]])
	assert_eq(second.hud.said, [Ironman.RIDDLE_KEPT] as Array[String])
