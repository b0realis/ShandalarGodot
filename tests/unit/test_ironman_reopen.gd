extends GutTest
## IRONMAN: WHAT A WIN STILL WAITED FOR IS ASKED AGAIN (the owner,
## 2026-12-06: "Ironman - yes reopen fix!"). A meeting's win saved with its
## cards-or-clue question or card pick still open ([method
## EncounterPane.open_now], [method Ironman.end_duel]'s `open`), and again as
## each is answered ([method Ironman.keep_result]); taken up after a crash —
## or a phone's system ending the paused game — the meeting reopens at its
## win's pages ([method IronmanDuels._finish], [method
## WorldEncounters.reopen]); a castle's wizard beaten offers his three picks
## again ([method WorldScreen.reopen_castle_win]). Before, the win stood and
## all that waited was lost: the cards drawn or the clue, the amulet, the
## reward, the picks.

const FOLDER := "user://adventure_tests_ironman_reopen"


class StubWorld:
	extends Node
	var player: AdventurePlayer
	var hud: Variant = null
	var met: Array = []
	var boards: Array = []
	var reopened: Array = []
	var castle_wins: Array = []
	var reopens := true
	var saved := 0

	func autosave() -> String:
		saved += 1
		return player.autosave()

	func _after_meeting(result: int, slot: int) -> void:
		met.append([result, slot])

	func _board_done(result: Dictionary, place: Dictionary, index: int) -> void:
		boards.append([result, place, index])

	func reopen_meeting(record: Dictionary) -> bool:
		if not reopens:
			return false
		reopened.append(record)
		return true

	func reopen_castle_win(record: Dictionary, result: Dictionary, place: Dictionary, index: int) -> bool:
		castle_wins.append([record, result, place, index])
		return true


## A plain host for a real meeting's pane: the save, the end heard.
class PaneHost:
	extends Control
	var player: AdventurePlayer
	var hud: Variant = null
	var saved := 0

	func autosave() -> String:
		saved += 1
		return player.autosave()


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


## An Ironman hero of a small world with five castles' clues to give.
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
	player.adventure_id = "Iron-Reopen-0000bb22"
	player.name = "Iron Reopen"
	player.difficulty = 3
	player.position = Vector2i(26 * 32 + 16, 40 * 32 + 16)
	player.ironman = true
	player.life_rule = AdventurePlayer.LIFE_ONE
	for card_name in ["Lightning Bolt", "Grizzly Bears", "Giant Growth"]:
		player.cards.append({"card": card_name, "decks": [0]})
	return player


## A won meeting's spoils as [method DuelSpoils.settle] leaves them with the
## clue's question open: two cards drawn to forfeit, the plaque, the words.
func _open_spoils() -> Dictionary:
	return {"result": EncounterPane.WON, "row": 1, "color": 2, "name": CreatureBook.name_of(1),
		"journal": "Defeated a test", "quest": false, "conceded": false,
		"cards": ["Serra Angel", "Shivan Dragon"] as Array[String], "rarities": [3, 3] as Array[int],
		"heights": [2, 7] as Array[int], "picks": [0, 0] as Array[int], "hint": 0,
		"plaque": {"name": "A castle", "cards": "", "clue": "(first clue)"}, "asks": true, "took": "",
		"clue": [] as Array[String], "kept": [] as Array[String], "bag_lost": [] as Array[String],
		"bag": 0, "amulet": "", "bits": 0, "title": "", "rewards": [] as Array[String], "reward_card": "",
		"reward_lost": false, "pick_any": false, "pick_duplicate": false, "picked": "",
		"teleported": false, "learned": false, "lost": [] as Array[String],
		"words": ["Ha! You think you have defeated me?"] as Array[String], "lives_start": 10,
		"lives_end": 7, "special": false, "strength": 4, "exchange": {}}


func _meeting() -> Dictionary:
	return {"slot": 2, "row": 1, "color": 2, "hero_ante": ["Lightning Bolt"] as Array[String],
		"hero_ante_at": [0] as Array[int], "special": false, "strength": 4}


func _names(player: AdventurePlayer) -> Array:
	return player.cards.map(func(c: Dictionary) -> String: return String(c["card"]))


# ---------------------------------------------------------- the record --

func test_an_open_win_reads_back_from_json_with_its_types() -> void:
	var spoils := _open_spoils()
	var through: Variant = JSON.parse_string(JSON.stringify(DuelSpoils.open_record(spoils)))
	var read := DuelSpoils.read_open(through)
	assert_false(read.is_empty())
	assert_true(read["cards"] is Array and (read["cards"] as Array).is_typed(), "names typed again")
	assert_eq(read["cards"], spoils["cards"])
	assert_eq(read["picks"], [0, 0] as Array[int], "whole numbers again")
	assert_eq(typeof(read["result"]), TYPE_INT)
	assert_true(bool(read["asks"]))
	assert_true(DuelSpoils.choice_waits(read))
	# A record not what it should be: none (the win finished as it stands).
	for bad: Variant in [null, "x", {"cards": "Serra Angel"}, {"cards": ["Serra Angel"], "rarities": []},
			{"result": "won"}, {"words": [3]}]:
		assert_eq(DuelSpoils.read_open(bad), {}, str(bad))


# ------------------------------------------------------------ the save --

func test_the_win_is_saved_with_what_waits_and_again_as_it_is_answered() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	Ironman.begin_duel(player, IronmanDuels.meeting_record(_meeting()), IronmanDuels.save_of(world))
	var spoils := _open_spoils()
	Ironman.end_duel(player, str(EncounterPane.WON), IronmanDuels.save_of(world),
		{"spoils": DuelSpoils.open_record(spoils)})
	assert_eq(player.duel_under_way, {}, "the mark gone in play")
	var saved := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_true(saved.duel_under_way.get("open") is Dictionary, "what waits is in the save")
	# Answered: written again with the answer's spoils, nothing open.
	var record := IronmanDuels.meeting_record(_meeting())
	record["outcome"] = str(EncounterPane.WON)
	Ironman.keep_result(player, record, IronmanDuels.save_of(world))
	assert_eq(player.duel_under_way, {}, "gone again in play")
	saved = AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(String(saved.duel_under_way.get("outcome")), str(EncounterPane.WON))
	assert_false(saved.duel_under_way.has("open"), "nothing waits any more")
	# Not Ironman: nothing written.
	player.ironman = false
	var before := world.saved
	Ironman.keep_result(player, record, IronmanDuels.save_of(world))
	assert_eq(world.saved, before)


# ------------------------------------------------------------ the load --

func test_the_load_reopens_the_meeting_or_finishes_it_when_nothing_waits() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	Ironman.begin_duel(player, IronmanDuels.meeting_record(_meeting()), IronmanDuels.save_of(world))
	Ironman.end_duel(player, str(EncounterPane.WON), IronmanDuels.save_of(world),
		{"spoils": DuelSpoils.open_record(_open_spoils())})
	var read := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	assert_eq(world.reopened.size(), 1, "the meeting reopened at its win")
	assert_eq(world.met, [], "not finished under it")
	assert_eq(read.duel_under_way, {}, "settled once")
	# The screen could not reopen it: the win finished as it stands.
	var again := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	world.player = again
	world.reopens = false
	assert_true(IronmanDuels.settle(world, again))
	assert_eq(world.met, [[WorldCreatures.WON, 2]])


func test_a_castle_s_wizard_beaten_offers_his_picks_again() -> void:
	var player := _player()
	var world := StubWorld.new()
	world.player = player
	add_child_autofree(world)
	var setup := {"index": 0, "castle": true, "final": false, "row": CreatureBook.castle_row(1), "color": 1,
		"rules": 0}
	Ironman.begin_duel(player, {"kind": IronmanDuels.ROOM, "setup": setup, "run": {"index": 0},
		"place": {"kind": "castle", "slot": 0}}, IronmanDuels.save_of(world))
	Ironman.end_duel(player, DungeonDuels.BEATEN, IronmanDuels.save_of(world))
	var read := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	world.player = read
	assert_true(IronmanDuels.settle(world, read))
	assert_true("black" in read.defeated_wizards, "his castle taken as the save opens")
	assert_eq(world.castle_wins.size(), 1, "his picks offered again")
	var record: Dictionary = world.castle_wins[0][0]
	assert_false(bool(record["already"]), "the picks themselves: not a wizard beaten before")
	assert_true(bool((world.castle_wins[0][1] as Dictionary)["beaten"]))
	assert_eq(world.boards, [], "out of the castle only once they are taken")


# ------------------------------------------------------------- the pane --

func test_the_pane_reopens_at_the_question_and_its_answer_is_saved() -> void:
	var player := _player()
	var host := PaneHost.new()
	host.player = player
	host.size = Vector2(1280, 800)
	add_child_autofree(host)
	var record := IronmanDuels.meeting_record(_meeting())
	record["outcome"] = str(EncounterPane.WON)
	record["open"] = JSON.parse_string(JSON.stringify({"spoils": DuelSpoils.open_record(_open_spoils())}))
	var pane := WorldEncounters.reopen(host, record) as EncounterPane
	assert_not_null(pane)
	await get_tree().process_frame
	assert_eq(pane.step, "cards", "at the win's question")
	assert_true(pane.choice_waits())
	pane.choose("cards")
	assert_true("Serra Angel" in _names(player) and "Shivan Dragon" in _names(player), "the cards taken")
	assert_eq(host.saved, 1, "the answer written at once")
	var saved := AdventurePlayer.load_from(player.save_path(AdventurePlayer.AUTOSAVE))
	assert_eq(String(saved.duel_under_way.get("outcome")), str(EncounterPane.WON))
	assert_false(saved.duel_under_way.has("open"), "nothing waits")
	assert_true("Serra Angel" in _names(saved), "the answer's cards in the save")
	# Nothing waits: no reopening.
	var answered := IronmanDuels.meeting_record(_meeting())
	answered["outcome"] = str(EncounterPane.WON)
	assert_null(WorldEncounters.reopen(host, answered))
	if is_instance_valid(pane):
		pane.queue_free()


func test_a_plain_adventure_keeps_nothing_open() -> void:
	var player := _player()
	player.ironman = false
	var host := PaneHost.new()
	host.player = player
	add_child_autofree(host)
	var pane := EncounterPane.new()
	pane.player = player
	pane.screen = host
	pane.meeting = _meeting()
	pane.spoils = _open_spoils()
	pane.result = EncounterPane.WON
	assert_false(pane.open_now().is_empty(), "what waits is known")
	pane._keep_ironman()
	assert_eq(host.saved, 0, "but not written: the meeting's start save stands, as ruling 4")
	pane.free()
