extends GutTest
## PLAYER PROFILES OFF BY DEFAULT (campaign 2026-12-20, fdef; the owner:
## "Player profiles: a switch at the top of Options, On by default ... -
## only make off the default!"). A fresh settings file (no `player_profiles`
## key) is the game as it was before the players, even with players on file
## and one of them chosen: no Player button on the title, no player button
## beside the names in Magic Battle, and a finished duel counts nothing and
## earns no ink. Each part has its control: switched on, the same thing
## shows, counts and earns. Runs with and without the skin.

const GREEN := ["Grizzly Bears", "Grizzly Bears", "Llanowar Elves", "Giant Growth", "Forest", "Forest"]
const RED := ["Lightning Bolt", "Lightning Bolt", "Shivan Dragon", "Mountain"]

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null
var _window_was := Vector2i.ZERO
var _canvas_was := Vector2i.ZERO


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.clear_value(PlayerProfiles.SETTING)
	_window_was = get_window().size
	_canvas_was = get_window().content_scale_size
	_folder = "user://c1220d_fdef_off_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	ArcaneInk.now_unix = 1_800_000_000
	SetupScreen.forget_choices()
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	PlayerProfiles.set_active(_alice)


func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP): popup.queue_free()
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	get_window().size = _window_was
	get_window().content_scale_size = _canvas_was
	DuelRecordBook.any_holder = false
	ArcaneInk.now_unix = -1
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	DuelRecordBook.read_again()
	ArcaneInk.read_again()
	SetupScreen.forget_choices()
	MainScreen._left_by = -1
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	_remove(ProjectSettings.globalize_path(_folder))
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(count: int) -> void:
	for i in count: await get_tree().process_frame


## [param screen] (an upright-capable one) freed, and its release of the
## window let run out here, so no wait of ours ends inside a later test.
func _let_go(screen: Node) -> void:
	screen.queue_free()
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.1).timeout


func test_a_fresh_settings_file_has_the_players_off() -> void:
	assert_false(Settings.has_value(PlayerProfiles.SETTING), "a fresh file: no key")
	assert_false(PlayerProfiles.enabled(), "Off, the default")
	assert_false(Settings.has_value(PlayerProfiles.SETTING), "asking writes nothing")


func test_a_fresh_settings_file_shows_no_player_button_on_the_title() -> void:
	var title: Control = load("res://game/main.tscn").instantiate()
	add_child_autofree(title)
	await _frames(2)
	assert_null(get_tree().get_first_node_in_group(ProfileStrip.GROUP), "no Player button on the title")
	assert_eq(title.find_children("*", "ProfileStrip", true, false).size(), 0)
	await _let_go(title)
	Settings.set_value(PlayerProfiles.SETTING, true)
	var on: Control = load("res://game/main.tscn").instantiate()
	add_child_autofree(on)
	await _frames(2)
	assert_not_null(get_tree().get_first_node_in_group(ProfileStrip.GROUP), "control: switched on, the Player button")
	await _let_go(on)


func test_a_fresh_settings_file_shows_no_seat_button_in_magic_battle() -> void:
	var screen: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(screen)
	await _frames(2)
	for name in ["NameRow", "PlayerButton", "PlayerNote"]:
		assert_null(screen.find_child(name, true, false), "no %s" % name)
	assert_eq(screen.find_children("*", "ProfileSeatButton", true, false).size(), 0)
	assert_eq(screen._profile_buttons.size(), 0)
	assert_eq(screen._name_edits[0].text, "Player 1", "the player chosen on the title does not sit down")
	await _let_go(screen)
	SetupScreen.forget_choices()
	Settings.set_value(PlayerProfiles.SETTING, true)
	var on: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(on)
	await _frames(2)
	assert_eq(on._profile_buttons.size(), 2, "control: switched on, a player button by each name")
	assert_eq(on._name_edits[0].text, "Alice", "control: switched on, the player playing now sits in Seat 1")
	await _let_go(on)


## A finished Magic Battle duel, Alice (green) against the computer (red).
func _duel(seed_value: int) -> DuelScreen:
	var screen := autofree(DuelScreen.new()) as DuelScreen
	var game := MtgGame.new()
	var filler: Array = []
	for k in 10: filler.append("Forest")
	game.setup(filler, filler, "Alice", "HAL 9000", 20, 20, seed_value)
	screen.game = game
	var config := DuelConfig.new()
	config.player_names.assign(["Alice", "HAL 9000"])
	config.deck_names.assign(["Green", "Red"])
	config.decks = [GREEN.duplicate(), RED.duplicate()]
	config.pilots = [null, AiProfile.wizard()]
	screen.config = config
	return screen


func _ink_total(id: String) -> int:
	var n := 0
	var ink: Dictionary = ArcaneInk.of(id)["ink"]
	for color in ink: n += int(ink[color])
	return n


func test_a_fresh_settings_file_counts_no_duel_and_earns_no_ink() -> void:
	DuelRecordBook.any_holder = true
	var won := _duel(3)
	DuelRecordBook.duel_ended(won, 0)
	assert_false(won.has_meta(DuelRecordBook.COUNTED_META), "not counted")
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [0, 0, 0, 0], "nothing in her record")
	assert_eq(_ink_total(_alice), 0, "no ink")
	assert_eq(String(ArcaneInk.last_award(_alice)["at"]), "", "no award")
	assert_eq(won.ink_award_lines(), [], "no ink line at the End of Duel")
	assert_false(FileAccess.file_exists(DuelRecordBook.file), "the record file not even written")
	var left := _duel(4)
	left.game.turn_number = 2
	DuelRecordBook.duel_left(left)
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [0, 0, 0, 0], "nor a duel left unfinished")
	Settings.set_value(PlayerProfiles.SETTING, true)
	var on := _duel(5)
	DuelRecordBook.duel_ended(on, 0)
	assert_true(on.has_meta(DuelRecordBook.COUNTED_META), "control: switched on, counted")
	assert_eq(DuelRecordBook.book_of(_alice)["total"], [1, 0, 0, 0], "control: her win")
	assert_eq(int(ArcaneInk.of(_alice)["ink"]["G"]), 10, "control: 10 green ink")
	assert_eq(on.ink_award_lines(), ["Alice: +10 green ink"], "control: the End of Duel line")
