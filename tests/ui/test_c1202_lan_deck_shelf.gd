extends GutTest
## THE DECK SENT LAST KEEPS ITS SHELF WHEN SENT AGAIN (campaign 2026-12-02,
## lan L2). A player keeps an edited copy of a shipped deck under the same
## name, sends it at a LAN table, reopens "Choose / review deck" there and
## presses Use this deck again. The chooser reopened on the room's copy —
## the wire payload, which has no shelf — so the deck was remembered on
## shelf "" and the next table selected the shipped namesake. The reopened
## chooser now finds the table's deck on its own catalogue row.

const CARDS := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest"]
var _lobbies: Array = []


class SendSpy extends SgLobby:
	var sent: Array = []

	func _send(action: Dictionary) -> bool:
		sent.append(action.duplicate(true))
		return true


func before_each() -> void:
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)


func after_each() -> void:
	for lobby in _lobbies:
		if is_instance_valid(lobby):
			lobby.client.online = false
			lobby.client.forget()
	_lobbies.clear()
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)
	await get_tree().process_frame


## A shipped "Beta" and the player's own copy saved under the same name;
## with [param same_lists] the copy is unchanged (both shelves hold it).
func _lobby(same_lists := false) -> SendSpy:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SendSpy.new()
	viewport.add_child(lobby)
	_lobbies.append(lobby)
	lobby._catalog = [
		{"name": "Alpha", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"},
		{"name": "Beta", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"},
		{"name": "Beta", "cards": CARDS.duplicate() + ([] if same_lists else ["Island"]), "sideboard": [], "group": "/b"}]
	lobby.client.online = true
	lobby.client.state = {"rooms": [], "room": {"id": "r1", "name": "Kitchen table", "seat": 1,
		"names": ["Fox (Guest 1)", "Owl (Guest 2)"], "revision": 1, "ready": [false, false],
		"connected": [true, true], "game": {}, "deck_names": ["Forest practice", "Forest practice"], "deck": {},
		"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()}}
	lobby._refresh()
	return lobby


func _list(lobby: SgLobby) -> ItemList:
	return lobby._deck_picker.find_child("NetworkDeckList", true, false) as ItemList


## Choose catalogue row [param row], send it, and have the host take it:
## the room's deck is then the payload sent, as the referee keeps it.
func _send_row(lobby: SendSpy, row: int) -> void:
	lobby._open_decks()
	var list := _list(lobby)
	list.select(row)
	list.item_selected.emit(row)
	lobby._deck_use.pressed.emit()
	var deck: Dictionary = lobby.sent.back().duplicate(true)
	deck.erase("op")
	# Through JSON, as the wire carries it: untyped arrays, no shelf.
	lobby.client.state.room.deck = JSON.parse_string(JSON.stringify(SgDeckCatalog.payload(deck)))
	lobby._close_decks()


func test_resending_the_tables_deck_keeps_its_shelf() -> void:
	var lobby := _lobby()
	_send_row(lobby, 2)
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_GROUP, ""), "/b", "control: the edited copy's shelf")
	# Reopened to look at it; Use this deck pressed again.
	lobby._open_decks()
	assert_eq(Array(_list(lobby).get_selected_items()), [2], "the table's deck on its own row")
	assert_false(lobby._deck_use.disabled)
	lobby._deck_use.pressed.emit()
	assert_eq(lobby.sent.size(), 2)
	assert_eq(lobby.sent[1].cards, lobby.sent[0].cards, "the same deck goes again")
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_GROUP, "<none>"), "/b", "its shelf is kept")
	lobby._close_decks()
	# The next table.
	lobby.client.state.room.deck = {}
	lobby._open_decks()
	assert_eq(Array(_list(lobby).get_selected_items()), [2], "the deck played last, not its namesake")


func test_two_shelves_with_the_same_list_keep_the_one_sent() -> void:
	var lobby := _lobby(true)
	_send_row(lobby, 2)
	lobby._open_decks()
	assert_eq(Array(_list(lobby).get_selected_items()), [2], "the shelf sent last among equal lists")
	lobby._deck_use.pressed.emit()
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_GROUP, "<none>"), "/b")
	lobby._close_decks()
	_send_row(lobby, 1)
	lobby._open_decks()
	assert_eq(Array(_list(lobby).get_selected_items()), [1])
	lobby._deck_use.pressed.emit()
	assert_eq(Settings.get_value(SgLobby.LAN_DECK_GROUP, "<none>"), "/a")


func test_a_table_deck_no_row_holds_is_shown_as_before() -> void:
	var lobby := _lobby()
	_send_row(lobby, 2)
	# The file changed since it was sent: no row holds the table's list.
	lobby._catalog[2].cards = CARDS.duplicate() + ["Island", "Island"]
	lobby._open_decks()
	assert_eq(_list(lobby).get_selected_items().size(), 0, "nothing selected")
	assert_eq(lobby._deck_selected.cards, lobby.client.state.room.deck.cards, "the table's own list is reviewed")
	assert_false(lobby._deck_use.disabled)
