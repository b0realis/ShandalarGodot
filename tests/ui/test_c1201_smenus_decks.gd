extends GutTest
## SMOOTHNESS CAMPAIGN 2026-12-01 (smenus) — the deck a player just chose.
##
##   F7  A deck just saved in the Deck Builder was the last of some 350 rows
##       in Magic Battle's picker: the builder now remembers it as seat 1's,
##       as a Go! with it would have, and Magic Battle opens on it.
##   F9  Every LAN table asked for the deck afresh among every shipped and
##       saved deck: the deck sent last is selected when the chooser opens,
##       Use this deck live and holding the ring. Nothing new goes on the
##       wire: the deck sent is the same payload.

const TITLE := "C1201 Smenus Built Deck"
const SMALL_TITLE := "C1201 Smenus Small Deck"
const CARDS := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest"]

var _made: Array[String] = []
var _lobbies: Array = []


class SendSpy extends SgLobby:
	var sent: Array = []

	func _send(action: Dictionary) -> bool:
		sent.append(action.duplicate(true))
		return true


func before_each() -> void:
	SetupScreen.forget_choices()
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)


func after_each() -> void:
	for path in _made:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_made.clear()
	for lobby in _lobbies:
		if is_instance_valid(lobby):
			lobby.client.online = false
			lobby.client.forget()
	_lobbies.clear()
	SetupScreen.forget_choices()
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)
	await get_tree().process_frame


# --- F7 -----------------------------------------------------------------

func test_a_deck_written_in_the_builder_opens_magic_battle() -> void:
	CardRegistry.ensure_loaded()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DeckStore.USER_DIR))
	var builder: DeckBuilderScreen = load("res://game/deck_builder/deck_builder_screen.tscn").instantiate()
	add_child_autofree(builder)
	await get_tree().process_frame
	# Too few cards to be listed in Magic Battle: nothing is remembered.
	_made.append(DeckStore.path_for(SMALL_TITLE))
	builder.deck.deck_name = SMALL_TITLE
	for i in DeckModel.CASUAL_MIN_CARDS - 1:
		builder.deck.add("Forest")
	builder._write_deck()
	assert_true(FileAccess.file_exists(_made[0]), "control: the small deck is written")
	assert_false(Settings.has_value(SetupScreen.REMEMBER_PREFIX + "deck_0"),
		"a deck Magic Battle cannot list is not remembered")
	builder.deck.clear()
	var path := DeckStore.path_for(TITLE)
	_made.append(path)
	builder.deck.deck_name = TITLE
	for i in 20:
		builder.deck.add("Forest")
		builder.deck.add("Grizzly Bears" if i < 4 else "Llanowar Elves" if i < 8 else "Forest")
	builder._write_deck()
	assert_true(FileAccess.file_exists(path), "control: the deck is written")
	assert_eq(Settings.get_value(SetupScreen.REMEMBER_PREFIX + "deck_0", ""), path,
		"remembered as seat 1's deck")
	for key in SetupScreen.REMEMBERED_KEYS:
		if key != "deck_0":
			assert_false(Settings.has_value(SetupScreen.REMEMBER_PREFIX + key), "only the deck: " + key)
	builder.queue_free()
	var setup: SetupScreen = load("res://game/setup_screen.tscn").instantiate()
	add_child_autofree(setup)
	await get_tree().process_frame
	assert_eq(str(setup._deck_options[0].get_selected_metadata()), path, "Magic Battle opens on it")


# --- F9 -----------------------------------------------------------------

func _lobby() -> SendSpy:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SendSpy.new()
	viewport.add_child(lobby)
	_lobbies.append(lobby)
	lobby._catalog = [
		{"name": "Alpha", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"},
		{"name": "Beta", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"},
		{"name": "Beta", "cards": CARDS.duplicate(), "sideboard": [], "group": "/b"}]
	lobby.client.online = true
	lobby.client.state = {"rooms": [], "room": {"id": "r1", "name": "Kitchen table", "seat": 1,
		"names": ["Fox (Guest 1)", "Owl (Guest 2)"], "revision": 1, "ready": [false, false],
		"connected": [true, true], "game": {}, "deck_names": ["Forest practice", "Forest practice"], "deck": {},
		"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()}}
	lobby._refresh()
	return lobby


func _list(lobby: SgLobby) -> ItemList:
	return lobby._deck_picker.find_child("NetworkDeckList", true, false) as ItemList


func test_the_deck_sent_last_is_selected_at_the_next_table() -> void:
	var lobby := _lobby()
	lobby._open_decks()
	var list := _list(lobby)
	assert_eq(list.get_selected_items().size(), 0, "control: nothing remembered, nothing selected")
	assert_true(lobby._deck_use.disabled, "control: Use this deck waits for a choice")
	assert_true((lobby._deck_picker.find_child("NetworkDeckSearch", true, false) as Control).has_focus(),
		"control: the search holds the ring, as before")
	list.select(2)
	list.item_selected.emit(2)
	assert_false(lobby._deck_use.disabled)
	lobby._deck_use.pressed.emit()
	assert_eq(lobby.sent.size(), 1, "control: the deck is sent")
	var sent: Dictionary = lobby.sent[0]
	assert_eq(sent.get("name"), "Beta")
	assert_false(sent.has("group"), "the wire carries the same payload: no shelf")
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_NAME, ""), "Beta")
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_GROUP, ""), "/b")
	lobby._close_decks()
	# The next table: the chooser opens on it.
	lobby._open_decks()
	list = _list(lobby)
	assert_eq(Array(list.get_selected_items()), [2], "the deck sent last, on its own shelf, is selected")
	assert_false(lobby._deck_use.disabled, "Use this deck is live")
	assert_true(lobby._deck_use.has_focus(), "and holds the ring")
	assert_eq(lobby._deck_selected.get("name"), "Beta")


func test_a_remembered_deck_that_is_gone_selects_nothing() -> void:
	Settings.set_value(SgLobby.LAN_DECK_NAME, "Gamma")
	Settings.set_value(SgLobby.LAN_DECK_GROUP, "/a")
	var lobby := _lobby()
	lobby._open_decks()
	assert_eq(_list(lobby).get_selected_items().size(), 0)
	assert_true(lobby._deck_use.disabled)
	# Its shelf gone, the first of its name.
	Settings.set_value(SgLobby.LAN_DECK_NAME, "Beta")
	Settings.set_value(SgLobby.LAN_DECK_GROUP, "/gone")
	lobby._open_decks()
	assert_eq(Array(_list(lobby).get_selected_items()), [1])
