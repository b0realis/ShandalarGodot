extends GutTest
## THE COLLECTION'S DECK BUILDER SAYS ONE CARD AS ONE (the bug campaign of
## 2026-12-22, bink-6): a deck loaded with a single copy beyond the
## collection read "1 of its cards are not in your collection". Runs with
## and without the skin.

const MINE := {"Grizzly Bears": 3, "Lightning Bolt": 1, "Forest": 5, "Giant Growth": 2}

var _folder := ""
var _alice := ""
var _remembered: Variant = null
var _had_remembered := false
var _big: Variant = null
var _profiles_was: Variant = null


func before_all() -> void:
	CardRegistry.ensure_loaded()


func before_each() -> void:
	_profiles_was = Settings.get_value(PlayerProfiles.SETTING, null) if Settings.has_value(PlayerProfiles.SETTING) else null
	Settings.set_value(PlayerProfiles.SETTING, true)
	_folder = "user://c1222b_bink_collection_" + Crypto.new().generate_random_bytes(6).hex_encode()
	DirAccess.make_dir_recursive_absolute(_folder)
	PlayerProfiles.file = _folder.path_join("profiles.json")
	PlayerProfiles.read_again()
	_alice = String(PlayerProfiles.add("Alice", "G")["profile"]["id"])
	var key := SetupScreen.REMEMBER_PREFIX + "deck_0"
	_had_remembered = Settings.has_value(key)
	_remembered = Settings.get_value(key, null)
	_big = Settings.get_value(DeckBuilderScreen.BIG_CARDS_SETTING, null) \
		if Settings.has_value(DeckBuilderScreen.BIG_CARDS_SETTING) else null


func after_each() -> void:
	if _profiles_was == null: Settings.clear_value(PlayerProfiles.SETTING)
	else: Settings.set_value(PlayerProfiles.SETTING, _profiles_was)
	PlayerProfiles.file = PlayerProfiles.FILE
	PlayerProfiles.read_again()
	var key := SetupScreen.REMEMBER_PREFIX + "deck_0"
	if _had_remembered:
		Settings.set_value(key, _remembered)
	else:
		Settings.clear_value(key)
	if _big == null:
		Settings.clear_value(DeckBuilderScreen.BIG_CARDS_SETTING)
	else:
		Settings.set_value(DeckBuilderScreen.BIG_CARDS_SETTING, _big)
	_remove(_folder)
	get_viewport().gui_release_focus()
	ShellMusic.stop()
	await get_tree().process_frame


func _remove(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder): _remove(folder.path_join(name))
	for name in DirAccess.get_files_at(folder): DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## A builder on Alice's collection as [param owned] says, in the tree.
func _open(owned: Dictionary) -> CollectionBuilder:
	var builder := CollectionBuilder.make(_alice)
	assert_not_null(builder, "the mode is offered to a player")
	if builder == null:
		return null
	builder.source = func() -> Dictionary: return {"owned": owned.duplicate(), "missing": {}}
	add_child_autofree(builder)
	await get_tree().process_frame
	return builder


func _load(builder: CollectionBuilder, cards: Array) -> void:
	var loaded := DeckModel.new()
	loaded.deck_name = "Borrowed"
	for card_name in cards:
		loaded.add(card_name)
	builder._finish_load(loaded, [])


func test_one_card_beyond_the_collection_is_said_as_one() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	_load(builder, ["Lightning Bolt", "Lightning Bolt", "Grizzly Bears"])
	assert_eq(builder.beyond(), 1, "the second Bolt")
	assert_eq(builder._status_label.text,
		"Borrowed loaded: 1 of its cards is not in your collection. It stays playable.")
	assert_eq(builder.deck.total(), 3, "nothing taken out of the deck")


func test_several_are_said_as_before_and_none_is_not_said() -> void:
	var builder := await _open(MINE)
	if builder == null:
		return
	_load(builder, ["Lightning Bolt", "Lightning Bolt", "Shivan Dragon", "Grizzly Bears"])
	assert_eq(builder._status_label.text,
		"Borrowed loaded: 2 of its cards are not in your collection. It stays playable.")
	_load(builder, ["Lightning Bolt", "Grizzly Bears", "Forest", "Forest"])
	assert_eq(builder.beyond(), 0)
	assert_false(builder._status_label.text.contains("not in your collection"), "a deck within the collection")
