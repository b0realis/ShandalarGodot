extends GutTest
## ARCANE INK, THE HUNT OF 2026-12-20 (hink): the title starts light — the
## players and their ink name no screen, so loading the title never compiles
## the duel screen or the Deck Builder (hink-1, the hwhole-1 ruling), and the
## Players window decides its Collection button without compiling the
## collection's Deck Builder (hink-2); a deleted player's set-aside ink
## files go with them (hink-5).

## What the title must never compile, through any chain of names.
const HEAVY := ["DuelScreen", "DeckBuilderScreen", "CardPreview", "SetupScreen", "MatchScreen"]
const COLLECTION_BUILDER := "res://game/deck_builder/collection_builder.gd"

var _folder := ""
var _alice := ""
var _profiles_was: Variant = null


func before_each() -> void:
	# Player profiles is Off unless switched on (2026-12-20, fdef): On here.
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1220i_hink_title_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	DuelRecordBook.file = _folder.path_join("duel_record.json")
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	PlayerProfiles.file = PlayerProfiles.FILE
	DuelRecordBook.file = DuelRecordBook.FILE
	PlayerProfiles.read_again()
	ArcaneInk.read_again()
	_remove(_folder)


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


# ----------------------------------------------------------- hink-1 --

## Every script [param start] compiles with it, by the class names and the
## preloads of its code (comments and strings left out), as
## `{path: the path that named it}`.
static func reach(start: String) -> Dictionary:
	var classes := {}
	for entry in ProjectSettings.get_global_class_list():
		classes[String(entry["class"])] = String(entry["path"])
	var word := RegEx.create_from_string("\\b[A-Z]\\w*\\b")
	var preload_word := RegEx.create_from_string("preload\\(\\s*\"(res://[^\"]+\\.gd)\"")
	var seen := {start: ""}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var path: String = queue.pop_front()
		var text := FileAccess.get_file_as_string(path)
		var code := PackedStringArray()
		for line in text.split("\n"): code.append(_code_of(line))
		var named := {}
		for found in word.search_all("\n".join(code)):
			var name := found.get_string()
			if classes.has(name): named[classes[name]] = true
		for found in preload_word.search_all(text): named[found.get_string(1)] = true
		for next: String in named:
			if not seen.has(next) and FileAccess.file_exists(next):
				seen[next] = path
				queue.append(next)
	return seen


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


static func _chain(seen: Dictionary, path: String) -> String:
	var steps := PackedStringArray()
	var at := path
	while at != "":
		steps.append(at.get_file())
		at = String(seen.get(at, ""))
	return " <- ".join(steps)


func test_the_title_compiles_no_screen_through_the_players_and_their_ink() -> void:
	var paths := {}
	for entry in ProjectSettings.get_global_class_list(): paths[String(entry["class"])] = String(entry["path"])
	var seen := reach("res://game/main.gd")
	assert_true(seen.has("res://game/profiles/players_window.gd"), "the scan follows the title to the Players window")
	assert_true(seen.has("res://game/profiles/inkwells_window.gd"), "and on to the Inkwells")
	for heavy in HEAVY:
		var path := String(paths.get(heavy, ""))
		assert_ne(path, "", heavy)
		assert_false(seen.has(path), "the title compiles %s: %s" % [heavy, _chain(seen, path)])


func test_the_inkwells_large_card_is_the_duels_large_card() -> void:
	var consts := (InkDrawing as Script).get_script_constant_map()
	assert_true(consts.has("CARD_SIZE"), "InkDrawing keeps the large card's size of its own")
	assert_eq(consts.get("CARD_SIZE"), CardPreview.SIZE, "CardPreview's size, without naming it")
	var turn := InkDrawing.CardTurn.new("Grizzly Bears")
	add_child_autofree(turn)
	await get_tree().process_frame
	assert_eq(turn.size, CardPreview.SIZE)
	assert_true(turn.back is CardPreview, "the back is the duel's own large card")
	assert_true(turn.face is CardPreview, "and so is the face")


# ----------------------------------------------------------- hink-2 --

func test_the_players_window_decides_collection_without_the_deck_builder() -> void:
	# Meaningful in a run of this file alone; in the whole suite another
	# script has compiled the builder already.
	var cold := not ResourceLoader.has_cached(COLLECTION_BUILDER)
	var host := Control.new()
	add_child_autofree(host)
	var window := PlayersWindow.open(host)
	window.choose(_alice)
	await get_tree().process_frame
	assert_true((window.find_child("Collection", true, false) as Button).visible)
	if cold:
		assert_false(ResourceLoader.has_cached(COLLECTION_BUILDER), "the Players window compiled the Deck Builder")
	else:
		pass_test("the collection builder was compiled before this script")
	window.close()


## [method ArcaneInk.offered], or null while there is none.
static func _offered(id: String) -> Variant:
	for method in (ArcaneInk as Script).get_script_method_list():
		if String(method["name"]) == "offered": return (ArcaneInk as Script).call("offered", id)
	return null


func test_the_collection_is_offered_for_a_player_with_the_players_on() -> void:
	assert_eq(_offered(""), false, "never the guest")
	assert_eq(_offered("abcdef0123"), false, "nor an id no player has")
	assert_eq(_offered(_alice), true)
	Settings.set_value(PlayerProfiles.SETTING, false)
	assert_eq(_offered(_alice), false, "nor with the players switched off")
	Settings.set_value(PlayerProfiles.SETTING, true)
	var builder := load(COLLECTION_BUILDER) as GDScript
	for id in ["", _alice, "abcdef0123"]:
		assert_eq(builder.call("offered", id), _offered(id), "the builder asks the same: %s" % id)


# ----------------------------------------------------------- hink-5 --

func test_deleting_a_player_removes_their_set_aside_ink_too() -> void:
	ArcaneInk._give_ink(_alice, {"G": 20})
	var path := ArcaneInk.file_of(_alice)
	for tail in [".bad", ".bad2"]:
		var aside := FileAccess.open(path + tail, FileAccess.WRITE)
		aside.store_string("{not json")
		aside.close()
	assert_true(PlayerProfiles.delete(_alice))
	for tail in ["", PlayerProfiles.BACKUP_TAIL, ".bad", ".bad2"]:
		assert_false(FileAccess.file_exists(path + tail), "left behind: %s" % (path + tail).get_file())
