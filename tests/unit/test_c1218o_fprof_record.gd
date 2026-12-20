extends GameTest
## THE RECORD BOOK'S FIXES (the bug-fix campaign of 2026-12-18, fprof):
## a duel conceded at the adventure's splash counts (hprof-1), a LAN
## opponent by the name they chose (hprof-6 / hwhole-5), the LAN host's own
## recording filed (hprof-7), a duel left and taken up again with a
## recovery code counted once (hprof-11) — the three LAN ones reversed on
## purpose since LAN duels count for nobody (the owner, 2026-12-20: "LAN
## out of profiles"; campaign 2026-12-20, iprof) — the default seat names no
## player's (hprof-4), a saved match or run linked by the player's id
## (hprof-13), and a record book that names no screen, so the title does
## not compile them (hwhole-1).

class FakeScreen extends Control:
	var config: DuelConfig
	var game: MtgGame
	var subgame = null
	var _try_out = null
	var _public_archive = null
	var _thinking := false

class FakeMatch extends RefCounted:
	var public_archive: MpnArchive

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
	_folder = "user://c1218o_fprof_record_" + Crypto.new().generate_random_bytes(6).hex_encode()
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


func _screen(names: Array) -> FakeScreen:
	var screen := FakeScreen.new()
	_held.append(screen)
	screen.game = g
	var config := DuelConfig.new()
	config.player_names.assign(names)
	config.deck_names.assign(["White Knights", "Big Green"])
	config.pilots = [null, AiProfile.wizard()]
	screen.config = config
	return screen


func _total(id: String) -> Array:
	return DuelRecordBook.book_of(id)["total"]


## A LAN view in a lobby whose name at the table is [param identity], at
## room [param room] (its record id [param mpn]); the other seat named
## [param them].
func _lan_view(lobby: SgLobby, room: String, mpn: String, them: String, game: MtgGame) -> SgDuelView:
	var view := SgDuelView.new()
	view.game = game
	view._room = {"id": room, "mpn": mpn}
	game.players[1].player_name = them
	lobby.add_child(view)
	return view


func _lobby(identity: String) -> SgLobby:
	var lobby := SgLobby.new()
	_held.append(lobby)
	_held.append(lobby.client)    # made with the lobby, parented only in its _ready
	lobby._identity_name = identity
	return lobby


# ------------------------------------------------------------- hprof-1 --

func test_a_duel_already_over_when_its_screen_leaves_counts_its_result() -> void:
	# The adventure's splash Concede ends the game in the engine and keeps
	# the screen's verdict away; the screen then leaves the tree.
	var screen := _screen(["Alice", "HAL 9000"])
	g.turn_number = 1
	g.concede(0)
	DuelRecordBook.duel_left(screen)
	assert_eq(_total(_alice), [0, 1, 0, 0], "a concession is a loss, counted as the screen goes")
	DuelRecordBook.duel_left(screen)
	assert_eq(_total(_alice), [0, 1, 0, 0], "once")


func test_a_drawn_game_over_counts_a_draw_as_its_screen_leaves() -> void:
	var screen := _screen(["Alice", "HAL 9000"])
	g.game_over = true
	g.is_draw = true
	g.winner = -1
	DuelRecordBook.duel_left(screen)
	assert_eq(_total(_alice), [0, 0, 1, 0])


func test_a_screen_whose_computer_still_thinks_counts_no_verdict() -> void:
	# duel_left before the thinking thread is joined (hprof-10): a game
	# over then may be the search's, so no verdict is read from it.
	var screen := _screen(["Alice", "HAL 9000"])
	screen._thinking = true
	g.turn_number = 2
	g.concede(1)
	DuelRecordBook.duel_left(screen)
	assert_eq(_total(_alice), [0, 0, 0, 0])


# ------------------------------------------------- hprof-6 / hwhole-5 --

func test_a_lan_opponent_by_any_name_counts_for_nobody() -> void:
	DuelRecordBook.any_holder = false
	var lobby := _lobby("Alice")
	DuelRecordBook.duel_ended(_lan_view(lobby, "r1", "", "Bob (Guest 7)", g), 0)
	var other := MtgGame.new()
	var filler: Array = []
	for k in 10: filler.append("Forest")
	other.setup(filler, filler, "Alice", "x", 20, 20, 3)
	DuelRecordBook.duel_ended(_lan_view(lobby, "r2", "", "Bob (Guest 12)", other), 1)
	var third := MtgGame.new()
	third.setup(filler, filler, "Alice", "x", 20, 20, 4)
	DuelRecordBook.duel_ended(_lan_view(lobby, "r3", "", "Guest 4", third), 0)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["by"]["person"], {}, "LAN out of profiles: nobody met at a LAN table is counted")
	assert_eq(book["total"], [0, 0, 0, 0])
	assert_eq(book["last"], [])


# ------------------------------------------------------------- hprof-7 --

func test_the_lan_hosts_own_recording_is_not_filed() -> void:
	DuelRecordBook.any_holder = false
	var lobby := _lobby("Alice")
	var server := SgLocalServer.new()
	_held.append(server)
	lobby.service = server
	var archive := MpnArchive.new()
	assert_true(archive.start(g, MpnArchive.metadata(g, "lan-host", "", 1, ["Alice", "Bob"]), _folder))
	var table_match := FakeMatch.new()
	table_match.public_archive = archive
	server._rooms["r5"] = {"id": "r5", "match": table_match}
	var view := _lan_view(lobby, "r5", archive.record_id, "Bob (Guest 2)", g)
	view._hosting = true
	DuelRecordBook.duel_ended(view, 0)
	archive.close()
	assert_false(DuelRecordBook.game_names(_alice).has(archive.path.get_file()),
		"LAN out of profiles: not on the host's list of games")


# ------------------------------------------------------------ hprof-11 --

func test_a_lan_duel_left_and_taken_up_again_counts_for_nobody() -> void:
	DuelRecordBook.any_holder = false
	var lobby := _lobby("Alice")
	g.turn_number = 3
	var first := _lan_view(lobby, "r9", "0123456789abcdef", "Bob (Guest 3)", g)
	DuelRecordBook.duel_left(first)    # as it leaves the tree, still in the lobby
	lobby.remove_child(first)
	_held.append(first)
	assert_eq(_total(_alice), [0, 0, 0, 0], "LAN out of profiles: not left unfinished as the lobby closed")
	# Back with the recovery code: a new view of the same table sees it end.
	var again := _lan_view(lobby, "r9", "0123456789abcdef", "Bob (Guest 8)", g)
	DuelRecordBook.duel_ended(again, 0)
	var book := DuelRecordBook.book_of(_alice)
	assert_eq(book["total"], [0, 0, 0, 0], "nor won")
	assert_eq((book["last"] as Array).size(), 0, "no chip")
	assert_eq((book["games"] as Array).size(), 0, "no row in the games")
	assert_eq(book["by"]["kind"], {})
	# Another duel at the same table (another record) is another duel.
	var next := MtgGame.new()
	var filler: Array = []
	for k in 10: filler.append("Forest")
	next.setup(filler, filler, "Alice", "x", 20, 20, 5)
	next.turn_number = 2
	var third := _lan_view(lobby, "r9", "fedcba9876543210", "Bob (Guest 8)", next)
	DuelRecordBook.duel_left(third)
	lobby.remove_child(third)
	_held.append(third)
	assert_eq(_total(_alice), [0, 0, 0, 0])


# ------------------------------------------------------------- hprof-4 --

func test_the_seats_own_names_are_no_players_names() -> void:
	for seat_name in ["Player 1", "Player 2", "player 2", "Guest", "Guest 7", "Guest host", "You", "Opponent"] \
			+ SetupScreen.AI_NAMES:
		assert_eq(PlayerProfiles.add(seat_name).get("error", ""),
			"%s is a seat's own name: choose another." % PlayerProfiles.clean(seat_name), seat_name)
	assert_eq(PlayerProfiles.rename(_alice, "Player 1"), "Player 1 is a seat's own name: choose another.")
	assert_eq(PlayerProfiles.by_id(_alice)["name"], "Alice")
	assert_false(PlayerProfiles.add("Player 10").has("error"), "only the seats' own names")
	assert_false(PlayerProfiles.add("Guesthouse").has("error"))


# ------------------------------------------------------------ hprof-13 --

func _saved_config(names: Array, hotseat := false) -> Dictionary:
	var config := DuelConfig.new()
	config.decks = [["Forest", "Forest"], ["Forest", "Forest"]]
	config.player_names.assign(names)
	config.pilots = [null, null if hotseat else AiProfile.wizard()]
	return MatchSaves.config_json(config)


func test_a_saved_match_follows_its_player_through_a_rename() -> void:
	var saved := _saved_config(["Alice", "HAL 9000"])
	assert_eq(saved.get("player_ids"), [_alice, ""], "the seat's player id is kept")
	assert_eq(PlayerProfiles.rename(_alice, "Alicia"), "")
	var taken := MatchSaves.config_from_json(saved)
	assert_eq(taken.player_names[0], "Alicia", "the run counts for her after the rename")
	assert_eq(taken.player_names[1], "HAL 9000")
	# The same file read once she is gone and another took her old name.
	PlayerProfiles.delete(_alice)
	var carol := String(PlayerProfiles.add("Alice")["profile"]["id"])
	var later := MatchSaves.config_from_json(saved)
	assert_true(PlayerProfiles.by_name(later.player_names[0]).is_empty(),
		"never the new player's: a guest (%s)" % later.player_names[0])
	assert_ne(carol, _alice)


func test_an_old_saved_match_still_reads_by_name() -> void:
	var saved := _saved_config(["Bob", "HAL 9000"])
	saved.erase("player_ids")
	var taken := MatchSaves.config_from_json(saved)
	assert_not_null(taken)
	assert_eq(taken.player_names[0], "Bob")
	var hotseat := _saved_config(["Guesty", "Bob"], true)
	var guest := MatchSaves.config_from_json(hotseat)
	assert_eq(guest.player_names[0], "Guesty", "a guest stays a guest")
	assert_eq(guest.player_names[1], "Bob")


# ------------------------------------------------------------ hwhole-1 --

## The classes the title must not compile through the players and their
## records ([MainScreen]'s note on the lobby).
const SCREENS := ["SgDuelView", "SgLobby", "SgLocalServer", "WorldDuels", "WorldScreen", "GauntletScreen",
	"MatchScreen", "PastGamesScreen", "MpnDuelTable", "DuelScreen", "SetupScreen", "MainScreen"]
const TITLE_SIDE := ["res://game/records/duel_record_book.gd", "res://game/records/duel_record_view.gd",
	"res://game/profiles/player_profiles.gd", "res://game/profiles/players_window.gd",
	"res://game/profiles/profile_record_screen.gd", "res://game/profiles/profile_strip.gd",
	"res://game/profiles/profile_emblem.gd", "res://game/profiles/profile_seat_button.gd"]


func test_the_players_and_their_records_name_no_screen() -> void:
	var word := RegEx.create_from_string("\\b(" + "|".join(SCREENS) + ")\\b")
	for path in TITLE_SIDE:
		var number := 0
		for line in FileAccess.get_file_as_string(path).split("\n"):
			number += 1
			var code := _code_of(line)
			var found := word.search(code)
			assert_null(found, "%s:%d names %s: %s" % [path.get_file(), number,
				found.get_string() if found != null else "", line.strip_edges()])


## [param line] without its comment and its strings' words.
static func _code_of(line: String) -> String:
	var out := ""
	var quote := ""
	for c in line:
		if quote != "":
			if c == quote: quote = ""
			continue
		if c == "#": break
		if c == "\"" or c == "'":
			quote = c
			continue
		out += c
	return out
