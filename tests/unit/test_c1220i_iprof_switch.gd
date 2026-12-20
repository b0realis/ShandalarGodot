extends GameTest
## THE "PLAYER PROFILES" SWITCH, AND LAN OUT OF PROFILES (campaign
## 2026-12-20, iprof; the owner: "Off stays as was previously normal game
## no per player profiles", "LAN out of profiles"). [method
## PlayerProfiles.enabled] reads its Settings key, absent = Off (the owner,
## 2026-12-20: "only make off the default!"; fdef). Off, nothing
## is counted ([method DuelRecordBook.duel_ended] / [method
## DuelRecordBook.duel_left] return at once) and the files stay as they
## were; On again counts again. Off, one player's name in both seats is no
## refusal (both are guests), and the Gauntlet plays under the name typed.
## A LAN duel never counts, and the LAN host's own recording is never filed
## on a player's list of games.

class FakeScreen extends Control:
	var config: DuelConfig
	var game: MtgGame
	var subgame = null
	var _try_out = null
	var _public_archive = null
	var _thinking := false

class FakeMatch extends RefCounted:
	var public_archive: MpnArchive

const NAME_KEY := SetupScreen.REMEMBER_PREFIX + "name_0"

var _folder := ""
var _alice := ""
var _bob := ""
var _held: Array[Node] = []
var _switch_was: Variant = null
var _name_was: Variant = null


func before_each() -> void:
	super.before_each()
	_switch_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	_name_was = Settings.get_value(NAME_KEY, null) if Settings.has_value(NAME_KEY) else null
	# Off unless switched on (fdef): the tests below switch it on, as a
	# player would, and each control is On.
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_iprof_switch_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	DuelRecordBook.any_holder = true
	_alice = String(PlayerProfiles.add("Alice", "U")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	_put_back(PlayerProfiles.SETTING, _switch_was)
	_put_back(NAME_KEY, _name_was)
	DuelRecordBook.any_holder = false
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	for node in _held:
		if is_instance_valid(node): node.free()
	_held.clear()
	_remove(_folder)


func _put_back(key: String, value: Variant) -> void:
	if value == null: Settings.clear_value(key)
	else: Settings.set_value(key, value)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _screen(names: Array, game: MtgGame = null, hotseat := false) -> FakeScreen:
	var screen := FakeScreen.new()
	_held.append(screen)
	screen.game = game if game != null else g
	var config := DuelConfig.new()
	config.player_names.assign(names)
	config.deck_names.assign(["White Knights", "Big Green"])
	config.pilots = [null, null if hotseat else AiProfile.wizard()]
	screen.config = config
	return screen


func _another_game(seed_value: int) -> MtgGame:
	var game := MtgGame.new()
	var filler: Array = []
	for k in 10: filler.append("Forest")
	game.setup(filler, filler, "Alice", "x", 20, 20, seed_value)
	return game


func _total(id: String) -> Array:
	return DuelRecordBook.book_of(id)["total"]


## The file at [param path] as a fingerprint ("" when there is none).
func _bytes(path: String) -> String:
	return FileAccess.get_md5(path) if FileAccess.file_exists(path) else ""


# ------------------------------------------------------------ the switch --

func test_the_switch_is_off_unless_switched_on() -> void:
	Settings.clear_value(PlayerProfiles.SETTING)
	assert_false(PlayerProfiles.enabled(), "absent: Off, the default")
	assert_false(Settings.has_value(PlayerProfiles.SETTING), "reading writes nothing")
	Settings.set_value(PlayerProfiles.SETTING, true)
	assert_true(PlayerProfiles.enabled())
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_false(PlayerProfiles.enabled())
	Settings.set_value(PlayerProfiles.SETTING, "on")
	assert_true(PlayerProfiles.enabled(), "a hand-edited on reads as meant")
	Settings.set_value(PlayerProfiles.SETTING, "off")
	assert_false(PlayerProfiles.enabled(), "a hand-edited off reads as meant")
	Settings.set_value(PlayerProfiles.SETTING, "maybe")
	assert_false(PlayerProfiles.enabled(), "anything else is the default")


# ------------------------------------------------------- nothing counted --

func test_off_no_duel_counts_and_the_files_stay_as_they_were() -> void:
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"]), 0)
	assert_eq(_total(_alice), [1, 0, 0, 0], "control: On, a duel counts")
	var players := _bytes(PlayerProfiles.file)
	var records := _bytes(DuelRecordBook.file)
	Settings.set_value(PlayerProfiles.SETTING, false)
	var won := _screen(["Alice", "HAL 9000"], _another_game(3))
	DuelRecordBook.duel_ended(won, 0)
	assert_false(won.has_meta(DuelRecordBook.COUNTED_META), "not even marked")
	var left := _screen(["Alice", "HAL 9000"], _another_game(4))
	left.game.turn_number = 2
	DuelRecordBook.duel_left(left)
	var pair := _screen(["Alice", "Bob"], _another_game(5), true)
	DuelRecordBook.duel_ended(pair, 1)
	assert_eq(_total(_alice), [1, 0, 0, 0], "Off: nothing more for Alice")
	assert_eq(_total(_bob), [0, 0, 0, 0], "nor for Bob")
	assert_eq(_bytes(PlayerProfiles.file), players, "the players' file untouched")
	assert_eq(_bytes(DuelRecordBook.file), records, "the record file untouched")
	assert_eq(PlayerProfiles.count(), 2, "nobody deleted")
	Settings.set_value(PlayerProfiles.SETTING, true)
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"], _another_game(6)), 1)
	assert_eq(_total(_alice), [1, 1, 0, 0], "On again: counted again, the old counts kept")


# ------------------------------------------------- one player, one seat --

func test_off_a_players_name_in_both_seats_is_no_refusal() -> void:
	assert_eq(ProfileSeatButton.same_player_refusal(["Alice", "Alice"], [true, true]),
		"Alice is already in Seat 1. Each player plays one seat.", "control: On, refused")
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_eq(ProfileSeatButton.same_player_refusal(["Alice", "Alice"], [true, true]), "",
		"Off: two guests who typed the same name, as before the players")


# ------------------------------------------------------------ the Gauntlet --

## The name the Gauntlet's first seat plays under, the name typed in
## Magic Battle being [param typed].
func _gauntlet_name(typed: String) -> String:
	Settings.set_value(NAME_KEY, typed)
	var screen: GauntletScreen = load("res://game/duel/gauntlet_screen.gd").new()
	_held.append(screen)
	screen.config = DuelConfig.hotseat_default()
	screen.opponent_paths = ["res://decks/blue_skies.deck", "res://decks/mountain_artillery.deck"] as Array[String]
	screen.options.your_deck = "res://decks/big_green.deck"
	assert_true(screen._apply_options(), "control: the deck plays")
	return String(screen.config.player_names[0])


func test_off_the_gauntlet_plays_under_the_name_typed() -> void:
	PlayerProfiles.set_active(_bob)
	assert_eq(_gauntlet_name("Zed"), "Bob", "control: On, the player playing now")
	PlayerProfiles.set_active("")
	assert_eq(_gauntlet_name("Alice"), "Player 1", "control: On, a guest never plays under a player's name")
	Settings.set_value(PlayerProfiles.SETTING, false)
	PlayerProfiles.set_active(_bob)
	assert_eq(_gauntlet_name("Zed"), "Zed", "Off: the name typed, whoever was chosen")
	PlayerProfiles.set_active("")
	assert_eq(_gauntlet_name("Alice"), "Alice", "Off: any name typed, as before the players")


# ------------------------------------------------------- LAN out of profiles --

func _lobby(identity: String) -> SgLobby:
	var lobby := SgLobby.new()
	_held.append(lobby)
	_held.append(lobby.client)    # made with the lobby, parented only in its _ready
	lobby._identity_name = identity
	return lobby


func _lan_view(lobby: SgLobby, room: String, mpn: String, them: String, game: MtgGame) -> SgDuelView:
	var view := SgDuelView.new()
	view.game = game
	view._room = {"id": room, "mpn": mpn}
	game.players[1].player_name = them
	lobby.add_child(view)
	return view


func test_a_lan_duel_counts_for_nobody() -> void:
	DuelRecordBook.any_holder = false
	var lobby := _lobby("Alice")
	var won := _lan_view(lobby, "r1", "", "Bob (Guest 7)", g)
	DuelRecordBook.duel_ended(won, 0)
	assert_eq(DuelRecordBook.holder_of(won)["kind"], "", "no kind of duel a record counts")
	var left_game := _another_game(8)
	left_game.turn_number = 3
	var left := _lan_view(lobby, "r2", "0123456789abcdef", "Bob (Guest 3)", left_game)
	DuelRecordBook.duel_left(left)
	lobby.remove_child(left)
	_held.append(left)
	assert_eq(_total(_alice), [0, 0, 0, 0], "neither the duel won nor the one left")
	assert_eq(DuelRecordBook.book_of(_alice)["last"], [], "no chip")
	assert_eq(DuelRecordBook.game_names(_alice), {}, "nothing on her list of games")
	assert_false(FileAccess.file_exists(DuelRecordBook.file), "the record file not even written")
	DuelRecordBook.any_holder = true
	DuelRecordBook.duel_ended(_screen(["Alice", "HAL 9000"], _another_game(9)), 0)
	assert_eq(_total(_alice), [1, 0, 0, 0], "control: her Magic Battle duel counts")


func test_the_lan_hosts_own_recording_is_never_filed() -> void:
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
	assert_true(FileAccess.file_exists(archive.path), "control: the host recorded the duel")
	assert_false(DuelRecordBook.game_names(_alice).has(archive.path.get_file()), "not on the host's list of games")
	assert_eq(_total(_alice), [0, 0, 0, 0])
