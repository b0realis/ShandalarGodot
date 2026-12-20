extends GameTest
## WHAT A DUEL COUNTS, AND FOR WHOM (campaign 2026-12-18, oprof): the hook
## [method DuelRecordBook.duel_ended] / [method DuelRecordBook.duel_left] on
## a stand-in duel screen (the fields the duel screen has), each kind of
## duel once, never for a guest; the older recordings taken in once; Clear
## record; a damaged record file.

class FakeScreen extends Control:
	var config: DuelConfig
	var game: MtgGame
	var subgame = null
	var _try_out = null
	var _public_archive = null

class FakeTryOut extends RefCounted:
	var used := true

var _folder := ""
var _alice := ""
var _bob := ""
var _held: Array[Node] = []
var _profiles_was: Variant = null


func before_each() -> void:
	super.before_each()
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1218o_oprof_record_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.any_holder = true
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	DuelRecordBook.any_holder = false
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	for node in _held:
		if is_instance_valid(node): node.free()
	_held.clear()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## A duel screen stand-in: seat names [param names], seat 1 the computer
## at [param level] unless [param people] (hotseat).
func _screen(names: Array, people := false, level := "Wizard") -> FakeScreen:
	var screen := FakeScreen.new()
	_held.append(screen)
	screen.game = g
	var config := DuelConfig.new()
	config.player_names.assign(names)
	config.deck_names.assign(["White Knights", "Big Green"])
	if not people:
		config.pilots = [null, {"Apprentice": AiProfile.apprentice(), "Wizard": AiProfile.wizard()}[level]]
	screen.config = config
	return screen


func _total(id: String) -> Array:
	return DuelRecordBook.book_of(id)["total"]


func test_a_duel_against_the_computer_counts_for_the_player_in_seat_1() -> void:
	var screen := _screen(["Alice", "HAL 9000"])
	DuelRecordBook.duel_ended(screen, 0)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [1, 0, 0, 0])
	assert_eq(book["by"]["level"], {"Wizard": [1, 0, 0, 0]})
	assert_eq(book["by"]["kind"], {"battle": [1, 0, 0, 0]})
	assert_eq(book["by"]["deck"], {"White Knights": [1, 0, 0, 0]})
	assert_eq(book["by"]["person"], {}, "the computer is no person")
	assert_eq(String(book["last"][0]["them"]), "HAL 9000")
	assert_eq(_total(_bob), [0, 0, 0, 0])


func test_a_guest_counts_nowhere() -> void:
	var screen := _screen(["alice", "Bob"], true)    # not Alice's exact name
	DuelRecordBook.duel_ended(screen, 0)
	assert_eq(_total(_alice), [0, 0, 0, 0], "a name typed otherwise is a guest's")
	assert_eq(_total(_bob), [0, 1, 0, 0], "Bob's seat counts for Bob")
	var computer := _screen(["Player 1", "Alice"])
	DuelRecordBook.duel_ended(computer, 1)
	assert_eq(_total(_alice), [0, 0, 0, 0], "a computer's seat is nobody's, whatever its name")


func test_a_hotseat_duo_counts_for_both_from_their_own_side() -> void:
	var screen := _screen(["Alice", "Bob"], true)
	DuelRecordBook.duel_ended(screen, 1)
	var alice := DuelRecordBook.book_of(_alice)
	var bob := DuelRecordBook.book_of(_bob)
	assert_eq(alice["total"], [0, 1, 0, 0])
	assert_eq(bob["total"], [1, 0, 0, 0])
	assert_eq(alice["by"]["person"], {"Bob": [0, 1, 0, 0]}, "head to head")
	assert_eq(bob["by"]["person"], {"Alice": [1, 0, 0, 0]})
	assert_eq(alice["by"]["kind"], {"hotseat": [0, 1, 0, 0]})
	assert_eq(bob["by"]["deck"], {"Big Green": [1, 0, 0, 0]}, "each their own deck")
	assert_eq(int(bob["streak"]["now"]), 1)
	assert_eq(int(alice["streak"]["now"]), -1)


func test_each_duel_counts_once_and_a_draw_ends_a_streak() -> void:
	var screen := _screen(["Alice", "HAL 9000"])
	DuelRecordBook.duel_ended(screen, 0)
	DuelRecordBook.duel_ended(screen, 0)
	DuelRecordBook.duel_left(screen)
	assert_eq(_total(_alice), [1, 0, 0, 0], "once")
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), -1)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [1, 0, 1, 0])
	assert_eq(int(book["streak"]["now"]), 0)
	assert_eq(int(book["streak"]["best"]), 1)


func test_a_duel_left_unfinished_is_no_loss() -> void:
	var screen := _screen(["Alice", "HAL 9000"])
	g.turn_number = 3
	DuelRecordBook.duel_left(screen)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [0, 0, 0, 1])
	assert_eq(DuelRecordBook.percent(book["total"]), 0)
	assert_eq(int(book["streak"]["now"]), 0, "not a loss in a row")
	assert_eq(String(book["last"][0]["result"]), "left")
	var before := _screen(["Alice", "HAL 9000"])
	g.turn_number = 0
	DuelRecordBook.duel_left(before)
	assert_eq(_total(_alice), [0, 0, 0, 1], "a duel never begun is nothing")


func test_tests_try_outs_demos_and_sub_games_never_count() -> void:
	var test := _screen(["Alice", "HAL 9000"])
	test.config.position = DuelPosition.new()
	DuelRecordBook.duel_ended(test, 0)
	var tried := _screen(["Alice", "HAL 9000"])
	tried._try_out = FakeTryOut.new()
	DuelRecordBook.duel_ended(tried, 0)
	var sub := _screen(["Alice", "HAL 9000"])
	sub.subgame = RefCounted.new()
	DuelRecordBook.duel_ended(sub, 0)
	var demo := _screen(["Alice", "Bob"])
	demo.config.pilots = [AiProfile.wizard(), AiProfile.wizard()]
	DuelRecordBook.duel_ended(demo, 0)
	DuelRecordBook.any_holder = false
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), 0)
	assert_eq(_total(_alice), [0, 0, 0, 0], "a test, a Try out, a sub-game, an AI Demo, an unknown holder")
	assert_eq(_total(_bob), [0, 0, 0, 0])


func test_shandalar_counts_for_the_player_playing_now() -> void:
	DuelRecordBook.any_holder = false
	var world := WorldDuels.new()
	_held.append(world)
	var screen := _screen(["Mira", "Goblin Warlord"], false, "Apprentice")
	_held.erase(screen)
	world.add_child(screen)
	screen.config.deck_names.assign(["Deck 1", "Goblin Warlord"])
	DuelRecordBook.duel_ended(screen, 0)
	assert_eq(_total(_alice), [0, 0, 0, 0], "a guest's adventure")
	screen.remove_meta(DuelRecordBook.COUNTED_META)
	PlayerProfiles.set_active(_alice)
	DuelRecordBook.duel_ended(screen, 0)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["by"]["kind"], {"shandalar": [1, 0, 0, 0]})
	assert_eq(book["by"]["foe"], {"Goblin Warlord": [1, 0, 0, 0]})
	assert_eq(book["by"]["level"], {}, "the campaign's level is not the computer's table")
	assert_eq(book["by"]["deck"], {"Shandalar · Deck 1": [1, 0, 0, 0]})


func test_the_gauntlet_and_a_decided_match() -> void:
	DuelRecordBook.any_holder = false
	var gauntlet := GauntletScreen.new()
	var run := MatchScreen.new()
	_held.append(gauntlet)
	gauntlet.add_child(run)
	var screen := _screen(["Alice", "HAL 9000"])
	_held.erase(screen)
	run.add_child(screen)
	DuelRecordBook.duel_ended(screen, 0)
	assert_eq(DuelRecordBook.book_of(_alice)["by"]["kind"], {"gauntlet": [1, 0, 0, 0]})
	var held := MatchScreen.new()
	_held.append(held)
	held.state = MatchState.new()
	held.state.best_of = 3
	held.state.wins = [1, 0] as Array[int]
	var second := _screen(["Alice", "HAL 9000"])
	second.config.best_of = 3
	second.config.record_game = 2
	_held.erase(second)
	held.add_child(second)
	DuelRecordBook.duel_ended(second, 0)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["by"]["kind"], {"gauntlet": [1, 0, 0, 0], "match": [1, 0, 0, 0]})
	assert_eq(book["matches"], [1, 0, 0], "2-0: the match is won")


func test_the_duel_is_filed_under_its_recording() -> void:
	var screen := _screen(["Alice", "Bob"], true)
	var archive := MpnArchive.new()
	assert_true(archive.start(g, MpnArchive.metadata(g, "local", "", 1, ["Alice", "Bob"]), _folder))
	screen._public_archive = archive
	DuelRecordBook.duel_ended(screen, 0)
	archive.close()
	var name := archive.path.get_file()
	assert_true(DuelRecordBook.game_names(_alice).has(name))
	assert_true(DuelRecordBook.game_names(_bob).has(name), "each player's own list")


func test_older_recordings_are_taken_in_once() -> void:
	for i in 2:
		var game := MtgGame.new()
		var filler: Array = []
		for k in 20: filler.append("Forest")
		game.setup(filler, filler, "Alice", "Carol", 20, 20, 7 + i)
		game.start(0)
		var archive := MpnArchive.new()
		assert_true(archive.start(game, MpnArchive.metadata(game, "local", "", 1, ["Alice", "Carol"]), _folder))
		game.concede(1 if i == 0 else 0)
		archive.close()
		# A day apart, so "oldest first" is the order they were played.
		DirAccess.rename_absolute(archive.path, _folder.path_join("2026120%dT100000Z-%s.mpn" % [i + 1, MpnArchive.new_id()]))
	var found := DuelRecordBook.older_duels("Alice", _folder)
	assert_eq(found.size(), 2)
	assert_eq(found.map(func(row: Dictionary) -> String: return row["result"]), ["won", "lost"], "oldest first")
	assert_eq(DuelRecordBook.older_duels("Carol", _folder).map(func(row: Dictionary) -> String: return row["result"]),
		["lost", "won"], "from Carol's side")
	assert_eq(DuelRecordBook.older_duels("Nobody", _folder), [])
	assert_eq(DuelRecordBook.take_older(_alice, found), 2)
	assert_eq(DuelRecordBook.take_older(_alice, found), 0, "never twice")
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [1, 1, 0, 0])
	assert_eq(int(book["seeded"]), 2)
	assert_eq(book["by"]["kind"], {"recorded": [1, 1, 0, 0]})
	assert_eq(String(book["older"]), "asked")
	assert_eq(PlayersWindow.older_words(18, "Alice"), "18 older duels as Alice were found. Count them for Alice?")


func test_clear_record_keeps_the_games_and_delete_forgets_all() -> void:
	var screen := _screen(["Alice", "HAL 9000"])
	screen._public_archive = MpnArchive.new()
	screen._public_archive.path = _folder.path_join("x.mpn")
	DuelRecordBook.duel_ended(screen, 0)
	assert_true(DuelRecordBook.clear(_alice))
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [0, 0, 0, 0])
	assert_eq(book["last"], [])
	assert_true(DuelRecordBook.game_names(_alice).has("x.mpn"), "the list of games stays")
	PlayerProfiles.delete(_alice)
	assert_eq(DuelRecordBook.game_names(_alice), {})


func test_a_damaged_record_file_is_set_aside_never_lost() -> void:
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), 0)
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), 0)
	var file := FileAccess.open(DuelRecordBook.file, FileAccess.WRITE)
	file.store_string("garbage")
	file.close()
	assert_true(DuelRecordBook.damaged())
	assert_eq(_total(_alice), [1, 0, 0, 0], "its .bak, one duel behind")
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), 1)
	assert_eq(FileAccess.get_file_as_string(DuelRecordBook.file + ".bad"), "garbage")
	assert_eq(_total(_alice), [1, 1, 0, 0])


func test_a_full_table_merges_its_least_played() -> void:
	var book := DuelRecordBook.blank()
	for i in DuelRecordBook.TABLE_MOST + 5:
		DuelRecordBook.add(book, {"result": "won", "person": "P%03d" % i, "kind": "lan"})
	var people: Dictionary = book["by"]["person"]
	assert_true(people.size() <= DuelRecordBook.TABLE_MOST + 1)
	assert_true(people.has(DuelRecordBook.OTHERS))
	var all := 0
	for key in people: all += int(people[key][0])
	assert_eq(all, DuelRecordBook.TABLE_MOST + 5, "nothing lost")
	assert_eq((book["last"] as Array).size(), DuelRecordBook.LAST_KEPT)


## Reversed on purpose (the owner, 2026-12-20: "LAN out of profiles";
## campaign 2026-12-20, iprof): a LAN duel counts for nobody, whatever the name
## you took at the table.
func test_at_a_lan_table_your_own_seat_counts_for_nobody() -> void:
	DuelRecordBook.any_holder = false
	var lobby := SgLobby.new()
	_held.append(lobby)
	_held.append(lobby.client)    # made with the lobby, parented only in its _ready
	lobby._identity_name = "Bob"
	var view := SgDuelView.new()
	view.game = g
	lobby.add_child(view)
	DuelRecordBook.duel_ended(view, 1)
	var bob := DuelRecordBook.book_of(_bob)
	assert_eq(bob["total"], [0, 0, 0, 0], "not even for the player whose name you took")
	assert_eq(bob["by"]["kind"], {})
	assert_eq(bob["by"]["person"], {})
	assert_eq(_total(_alice), [0, 0, 0, 0], "nor for anyone else")
