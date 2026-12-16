extends GutTest
## THE DECK LIST'S TAGS ARE READ ONCE (smoothness campaign 2026-12-16,
## slan-7). The deck chooser at a LAN table refilled its list at every
## keystroke and looked every card of every listed deck up again for the
## red community tag (14–20 ms a key over the 332 shipped decks). The tag
## is now read once per deck row and kept while the card registry stands;
## the list looks the same.

const CARDS := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest"]
const MADE := "Zlan Test Card"
var _lobbies: Array = []


func after_each() -> void:
	CommunityCards.clear_draft()
	for lobby in _lobbies:
		if is_instance_valid(lobby):
			lobby.client.online = false
			lobby.client.forget()
	_lobbies.clear()
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)
	await get_tree().process_frame


func _lobby() -> SgLobby:
	Settings.clear_value(SgLobby.LAN_DECK_NAME)
	Settings.clear_value(SgLobby.LAN_DECK_GROUP)
	CommunityCards.set_draft({"name": MADE}, null, {})
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	_lobbies.append(lobby)
	lobby._catalog = [
		{"name": "Alpha", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"},
		{"name": "Beta", "cards": CARDS.duplicate(), "sideboard": [MADE], "group": "/b"},
		{"name": "Gamma", "cards": CARDS.duplicate(), "sideboard": [], "group": "/c"}]
	lobby.client.online = true
	lobby.client.state = {"rooms": [], "room": {"id": "r1", "name": "Kitchen table", "seat": 1,
		"names": ["Fox (Guest 1)", "Owl (Guest 2)"], "revision": 1, "ready": [false, false],
		"connected": [true, true], "game": {}, "deck_names": ["Forest practice", "Forest practice"], "deck": {},
		"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()}}
	lobby._refresh()
	lobby._open_decks()
	return lobby


func _rows(lobby: SgLobby) -> Array:
	var list := lobby._deck_picker.find_child("NetworkDeckList", true, false) as ItemList
	var out: Array = []
	for i in list.item_count:
		out.append([list.get_item_text(i), list.get_item_custom_fg_color(i) == SgLobbyStyle.COMMUNITY_RED, list.get_item_tooltip(i)])
	return out


func _type(lobby: SgLobby, text: String) -> void:
	var search := lobby._deck_picker.find_child("NetworkDeckSearch", true, false) as LineEdit
	search.text = text
	search.text_changed.emit(text)


func test_the_tag_looks_as_before() -> void:
	var lobby := _lobby()
	var rows := _rows(lobby)
	assert_eq(rows.size(), 3)
	assert_eq(rows[0], ["Alpha (8)", false, "/a"])
	assert_eq(rows[1], ["Beta (8)  · community", true, "/b\nHolds community cards: both players need the same ones."])
	assert_eq(rows[2], ["Gamma (8)", false, "/c"])
	_type(lobby, "be")
	assert_eq(_rows(lobby), [rows[1]], "a keystroke keeps it")
	_type(lobby, "")
	assert_eq(_rows(lobby), rows)


func test_a_keystroke_reads_the_kept_tag() -> void:
	var lobby := _lobby()
	assert_true(lobby._catalog[1].get("_community", false), "the first fill keeps each deck's tag")
	assert_false(lobby._catalog[0].get("_community", true))
	# A kept tag that says otherwise is what the next refill shows: the
	# cards are not looked up again.
	lobby._catalog[0]["_community"] = true
	_type(lobby, "a")
	assert_eq(_rows(lobby)[0][0], "Alpha (8)  · community")
	# A card registry built again since: read again.
	lobby._catalog[0]["_community_at"] = CardRegistry.revision - 1
	_type(lobby, "al")
	assert_eq(_rows(lobby)[0][0], "Alpha (8)")


func test_the_kept_tag_never_travels() -> void:
	var lobby := _lobby()
	assert_true(lobby._catalog[1].has("_community"), "control: kept on the row")
	var sent := SgDeckCatalog.payload(lobby._catalog[1])
	assert_false(sent.has("_community"), "the deck sent to the host is the list alone")
	assert_false(sent.has("_community_at"))
	assert_eq(SgDeckCatalog.community_cards(lobby._catalog[1]), [MADE], "the details' list is the same")
