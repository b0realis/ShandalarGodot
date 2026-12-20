extends GutTest
## ARCANE INK — THE FILE, THE STARTER AND THE GIFTS OF TIME (campaign
## 2026-12-20, icore): each player's inks, collection and matchups in a file
## of its own beside profiles.json (written whole with a .bak; a damaged one
## set aside, never lost silently; profiles.json unchanged); a starter dealt
## once as the adventure deals its own, into the collection and the shared
## decks folder, never over a deck; the gifts of the time away, capped at
## three days, claimed once.

const DAY := 86400
const START := 1_800_000_000

var _folder := ""
var _alice := ""
var _bob := ""


func before_each() -> void:
	_folder = "user://c1220i_icore_file_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = START
	ArcaneInk.rng = RandomNumberGenerator.new()
	ArcaneInk.rng.seed = 1220
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	_bob = String(PlayerProfiles.add("Bob", "R")["profile"]["id"])


func after_each() -> void:
	ArcaneInk.now_unix = -1
	ArcaneInk.rng = null
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _sum(ink: Dictionary) -> int:
	var n := 0
	for color in ink: n += int(ink[color])
	return n


func _win(id: String, cards: Array) -> void:
	ArcaneInk.award({"id": id, "kind": "battle", "result": "won", "at": "", "cards": cards,
		"against": ["Island"], "conceded": false})


# ------------------------------------------------------------- the file --

func test_each_player_has_a_file_of_their_own_beside_profiles_json() -> void:
	assert_eq(ArcaneInk.file_of(_alice), _folder.path_join("profiles").path_join("ink_%s.json" % _alice))
	_win(_alice, ["Grizzly Bears"])
	assert_true(FileAccess.file_exists(ArcaneInk.file_of(_alice)))
	assert_false(FileAccess.file_exists(ArcaneInk.file_of(_bob)), "Bob's is his own")
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(ArcaneInk.file_of(_alice)))
	assert_true(doc is Dictionary)
	assert_eq(String(doc["format"]), ArcaneInk.FORMAT)
	assert_eq(int(doc["ink"]["G"]), 10)
	assert_false(FileAccess.get_file_as_string(ArcaneInk.file_of(_alice)).contains("Grizzly Bears"),
		"a deck is kept as its identity, never its list")
	assert_eq(ArcaneInk.file_of(""), "", "a guest has none")
	assert_eq(ArcaneInk.file_of("../x"), "", "an id is a player's id")


func test_profiles_json_is_unchanged_and_the_purse_stays_nothing() -> void:
	var before := FileAccess.get_file_as_bytes(PlayerProfiles.file)
	_win(_alice, ["Grizzly Bears"])
	ArcaneInk._give_ink(_alice, {"G": 50})
	ArcaneInk.reveal_card(_alice, "G")
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.grant_starter(_alice)
	assert_eq(FileAccess.get_file_as_bytes(PlayerProfiles.file), before)
	assert_eq(int(PlayerProfiles.by_id(_alice)["purse"]), 0)


func test_a_damaged_file_is_said_set_aside_and_never_lost() -> void:
	_win(_alice, ["Grizzly Bears"])
	var path := ArcaneInk.file_of(_alice)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("not ink at all")
	file.close()
	ArcaneInk.read_again()
	var shown := ArcaneInk.of(_alice)
	assert_true(bool(shown["damaged"]))
	assert_eq(String(shown["notice"]), ArcaneInk.DAMAGED_NOTE)
	_win(_alice, ["Llanowar Elves"])
	assert_eq(FileAccess.get_file_as_string(path + ".bad"), "not ink at all", "set aside, not lost")
	ArcaneInk.read_again()
	assert_false(bool(ArcaneInk.of(_alice)["damaged"]))
	assert_eq(String(ArcaneInk.of(_alice)["notice"]), "")


func test_a_damaged_file_reads_from_its_backup() -> void:
	_win(_alice, ["Grizzly Bears"])
	_win(_alice, ["Llanowar Elves"])
	var path := ArcaneInk.file_of(_alice)
	assert_true(FileAccess.file_exists(path + ".bak"))
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("{\"format\": \"nonsense\"")
	file.close()
	ArcaneInk.read_again()
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["G"]), 10, "the copy before the last write")
	assert_true(bool(ArcaneInk.of(_alice)["damaged"]))


func test_a_file_of_wrong_values_reads_field_by_field() -> void:
	var path := ArcaneInk.file_of(_alice)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"format": ArcaneInk.FORMAT, "version": 1,
		"ink": {"W": -5, "U": "lots", "B": 3.0, "R": 1e20, "G": 7, "X": 9},
		"collection": {"Grizzly Bears": 2, "Bad Count": -1, "Fraction": "x", "": 4},
		"matchups": "nope", "last_visit": "yesterday", "starter": 12}))
	file.close()
	ArcaneInk.read_again()
	var shown := ArcaneInk.of(_alice)
	assert_eq(shown["ink"], {"W": 0, "U": 0, "B": 3, "R": 0, "G": 7})
	assert_eq(shown["collection"], {"Grizzly Bears": 2})
	assert_false(bool(shown["damaged"]))


func test_a_big_collection_reads_once_and_stays_fast() -> void:
	var names: Array = []
	for i in 5000: names.append("Collected Card %d" % i)
	ArcaneInk._give_cards(_alice, names)
	ArcaneInk._give_ink(_alice, {"G": 600})
	ArcaneInk.read_again()
	var reads := ArcaneInk.file_reads
	var started := Time.get_ticks_msec()
	for i in 10: ArcaneInk.of(_alice)
	for i in 5: _win(_alice, ["Grizzly Bears"])
	for i in 5: ArcaneInk.open_booster(_alice, {"G": 60})
	assert_eq(ArcaneInk.file_reads - reads, 1, "read once; each change writes what it holds")
	assert_lt(Time.get_ticks_msec() - started, 4000, "thousands of cards stay quick")
	assert_eq(int(ArcaneInk.of(_alice)["unique"]) >= 5000, true)


func test_deleting_a_player_forgets_their_ink() -> void:
	_win(_alice, ["Grizzly Bears"])
	assert_true(ArcaneInk.forget(_alice))
	assert_false(FileAccess.file_exists(ArcaneInk.file_of(_alice)))
	assert_eq(_sum(ArcaneInk.of(_alice)["ink"]), 0)


# ---------------------------------------------------------- the starter --

func test_a_new_player_gets_the_adventures_starter_once() -> void:
	var granted := ArcaneInk.grant_starter(_alice)
	assert_eq(String(granted["deck_name"]), "Alice's starter")
	var cards: Array = granted["cards"]
	assert_eq(cards.size(), StarterDeck.DEALT[ArcaneInk.STARTER_LEVEL], "a Magician's first deck, 40 cards")
	assert_gte(cards.count("Forest"), 9, "the player's own color, green, leads")
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), cards.size(), "into the collection")
	var deck := ArcaneInk.decks_folder().path_join(DeckStore.file_stem("Alice's starter") + DeckStore.EXTENSION)
	assert_true(FileAccess.file_exists(deck), "and a deck in the shared decks folder")
	var list := DeckList.load_file(deck, false)
	assert_eq(list.deck_name, "Alice's starter")
	assert_eq(list.cards.size(), cards.size())
	var again := ArcaneInk.grant_starter(_alice)
	assert_eq(again, {"deck_name": "", "cards": []}, "once")
	assert_eq(int(ArcaneInk.of(_alice)["cards"]), cards.size())


func test_a_starter_never_writes_over_a_deck_of_that_name() -> void:
	var folder := ArcaneInk.decks_folder()
	DirAccess.make_dir_recursive_absolute(folder)
	var taken := folder.path_join(DeckStore.file_stem("Bob's starter") + DeckStore.EXTENSION)
	var file := FileAccess.open(taken, FileAccess.WRITE)
	file.store_string("name: Bob's starter\n1 Mountain\n")
	file.close()
	var granted := ArcaneInk.grant_starter(_bob)
	assert_eq(String(granted["deck_name"]), "Bob's starter 2")
	assert_eq(FileAccess.get_file_as_string(taken), "name: Bob's starter\n1 Mountain\n", "untouched")


func test_the_shared_decks_folder_is_the_players_own_decks() -> void:
	PlayerProfiles.file = PlayerProfiles.FILE
	assert_eq(ArcaneInk.decks_folder(), DeckStore.USER_DIR)
	PlayerProfiles.file = _folder.path_join("profiles.json")


# --------------------------------------------------- the gifts of time --

func test_the_first_visit_starts_the_clock_and_gives_nothing() -> void:
	assert_eq(ArcaneInk.welcome_back(_alice), {"days": 0, "ink": {}, "cards": []})
	ArcaneInk.now_unix = START + DAY - 1
	assert_eq(ArcaneInk.welcome_back(_alice), {"days": 0, "ink": {}, "cards": []}, "not yet a full day")


func test_each_full_day_away_gives_a_little_ink_claimed_once() -> void:
	ArcaneInk.welcome_back(_alice)
	_win(_alice, ["Grizzly Bears"])     # green is the color she plays
	ArcaneInk.now_unix = START + DAY + 3600
	var gifts := ArcaneInk.welcome_back(_alice)
	assert_eq(int(gifts["days"]), 1)
	assert_eq(gifts["ink"], {"W": ArcaneInk.GIFT_PER_DAY}, "a color she plays least")
	assert_eq(gifts["cards"], [])
	assert_eq(ArcaneInk.welcome_back(_alice), {"days": 0, "ink": {}, "cards": []}, "claimed once")
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["W"]), 3)


func test_the_gifts_are_capped_at_three_days_with_a_card() -> void:
	ArcaneInk.welcome_back(_alice)
	_win(_alice, ["Grizzly Bears"])
	ArcaneInk.now_unix = START + 10 * DAY
	var gifts := ArcaneInk.welcome_back(_alice)
	assert_eq(int(gifts["days"]), 10, "the days away, said as they were")
	assert_eq(gifts["ink"], {"W": 3, "U": 3, "B": 3}, "three days' worth, the colors she plays least")
	assert_eq((gifts["cards"] as Array).size(), 1, "and a card")
	var card := String(gifts["cards"][0])
	assert_true(ArcaneInk.eligible(card, "W"), "a card of the color she plays least")
	assert_eq(int(ArcaneInk.of(_alice)["collection"].get(card, 0)), 1)
	assert_eq(ArcaneInk.welcome_back(_alice)["ink"], {}, "nothing more owed")


func test_part_of_a_day_is_never_lost() -> void:
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.now_unix = START + 2 * DAY + DAY / 2
	assert_eq(int(ArcaneInk.welcome_back(_alice)["days"]), 2)
	ArcaneInk.now_unix += DAY / 2 + 60
	assert_eq(int(ArcaneInk.welcome_back(_alice)["days"]), 1, "the half day carried")


func test_a_clock_set_back_gives_nothing_and_breaks_nothing() -> void:
	ArcaneInk.welcome_back(_alice)
	ArcaneInk.now_unix = START - 5 * DAY
	assert_eq(ArcaneInk.welcome_back(_alice), {"days": 0, "ink": {}, "cards": []})
	ArcaneInk.now_unix = START - 4 * DAY + 10
	assert_eq(int(ArcaneInk.welcome_back(_alice)["days"]), 1, "counted from the clock as it now stands")


func test_a_guest_and_an_unknown_player_have_no_gifts_and_no_file() -> void:
	assert_eq(ArcaneInk.welcome_back(""), {"days": 0, "ink": {}, "cards": []})
	assert_eq(ArcaneInk.grant_starter(""), {"deck_name": "", "cards": []})
	assert_eq(ArcaneInk.welcome_back("abcdef123456"), {"days": 0, "ink": {}, "cards": []})
	assert_false(FileAccess.file_exists(ArcaneInk.file_of("abcdef123456")))
