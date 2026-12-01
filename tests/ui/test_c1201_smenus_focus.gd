extends GutTest
## SMOOTHNESS CAMPAIGN 2026-12-01 (smenus), F8 — THE RING COMES BACK.
## With a keyboard or a pad, nothing was focused after Booster Draft's Back,
## the card editor's Done, the lobby deck chooser's Back, or when the Game
## Browser was rebuilt under a focused Join (a new host listed): the arrows
## and the D-pad did nothing until Tab or the mouse. Each now gives the ring
## back to the control that opened it, or the first sensible one.

var _lobbies: Array = []


func after_each() -> void:
	for lobby in _lobbies:
		if is_instance_valid(lobby):
			lobby.client.online = false
			lobby.client.forget()
	_lobbies.clear()
	var left := get_tree().root.find_child("CardForgeLayer", true, false)
	if left != null:
		left.free()
	CommunityCards.clear_draft()
	await get_tree().process_frame


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


# --- Booster Draft ------------------------------------------------------

func test_booster_draft_takes_the_ring_and_back_gives_it_to_the_opener() -> void:
	CardRegistry.ensure_loaded()
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child_autofree(holder)
	var opener := Button.new()
	opener.text = "Card pool / Launch draft"
	holder.add_child(opener)
	opener.grab_focus()
	var setup := DraftSetup.open_on(holder)
	autofree(setup)
	await get_tree().process_frame
	var pool := setup.find_child("DraftCardPool", true, false) as Button
	assert_true(pool.has_focus(), "the setup's first button holds the ring")
	setup.close_setup()
	await _frames()
	assert_true(holder.visible, "control: the screen under it is back")
	assert_true(opener.has_focus(), "Back gives the ring to the button that opened it")


# --- the card editor ----------------------------------------------------

func test_the_card_editor_s_done_gives_the_ring_back() -> void:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	await get_tree().process_frame
	var create := options.find_child("CreateCard", true, false) as Button
	if create == null:
		pass_test("no card editor in this build")
		return
	create.grab_focus()
	create.pressed.emit()
	await get_tree().process_frame
	var editor := get_tree().root.find_child("CardForgeScreen", true, false) as CardForgeScreen
	assert_not_null(editor)
	editor.close(true)
	await _frames()
	assert_true(options.visible, "control: Options is back")
	assert_true(create.has_focus(), "Done gives the ring to the button that opened it")


# --- the lobby ------------------------------------------------------------

func _lobby() -> SgLobby:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	_lobbies.append(lobby)
	return lobby


func _room(ready := [false, false]) -> Dictionary:
	return {"id": "r1", "name": "Kitchen table", "seat": 1,
		"names": ["Fox (Guest 1)", "Owl (Guest 2)"], "revision": 1, "ready": ready,
		"connected": [true, true], "game": {}, "deck_names": ["Forest practice", "Forest practice"], "deck": {},
		"decks": "own", "fixed_deck": "", "rules": SgTableRules.standard()}


func _keyed(lobby: SgLobby, key: String) -> Control:
	for node in lobby._body.find_children("*", "Control", true, false):
		if node.has_meta(&"ring_key") and String(node.get_meta(&"ring_key")) == key:
			return node
	return null


func _focus(lobby: SgLobby) -> Control:
	return lobby.get_viewport().gui_get_focus_owner()


const CARDS := ["Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest", "Forest"]


func test_the_deck_chooser_s_back_gives_the_ring_to_its_button() -> void:
	var lobby := _lobby()
	lobby._catalog = [{"name": "Alpha", "cards": CARDS.duplicate(), "sideboard": [], "group": "/a"}]
	lobby.client.online = true
	lobby.client.state = {"rooms": [], "room": _room()}
	lobby._refresh()
	var choose := _keyed(lobby, "decks") as Button
	assert_not_null(choose, "control: the waiting room's deck button")
	choose.grab_focus()
	lobby._open_decks()
	assert_true(lobby._deck_picker.is_ancestor_of(_focus(lobby)), "control: the chooser holds the ring")
	var back: Button = null
	for node in lobby._deck_picker.find_children("*", "Button", true, false):
		if (node as Button).text == "Back":
			back = node
	back.pressed.emit()
	await _frames()
	assert_eq(_focus(lobby), _keyed(lobby, "decks"), "Back gives the ring to Choose / review deck")


func test_ready_keeps_the_ring_when_the_room_is_drawn_again() -> void:
	var lobby := _lobby()
	lobby.client.online = true
	lobby.client.state = {"rooms": [], "room": _room()}
	lobby._refresh()
	var ready := _keyed(lobby, "ready") as Button
	assert_eq(ready.text, "Ready")
	ready.grab_focus()
	lobby.client.state = {"rooms": [], "room": _room([false, true])}
	lobby._refresh()
	await _frames()
	var now := _keyed(lobby, "ready") as Button
	assert_ne(now, ready, "control: the room was drawn again")
	assert_eq(now.text, "Not ready")
	assert_eq(_focus(lobby), now, "the ring stays on the seat's Ready button")


func _advert(address: String, host_name: String) -> Dictionary:
	return {"address": address, "port": 17897, "name": host_name,
		"fingerprint": "a".repeat(64), "rooms": 1, "build": "", "stamp": SgCompatibility.stamp(),
		"access": "open", "invitation": "",
		"tables": [{"name": "Friendly duel", "decks": "own", "deck": "", "open": true,
			"rules": SgTableRules.brief(SgTableRules.standard())}]}


func test_a_join_keeps_the_ring_when_another_host_is_listed() -> void:
	var lobby := _lobby()
	lobby._show_page("browser")
	lobby._discovery = SgLanDiscovery.new()
	autofree(lobby._discovery)
	lobby._discovery.scanning = true
	var now := Time.get_ticks_msec()
	lobby._discovery.hosts["192.168.0.5:17897"] = {"host": _advert("192.168.0.5", "Amber Owl"), "seen": now}
	lobby._refresh()
	var key := "join|192.168.0.5:17897|0|Friendly duel"
	var join := _keyed(lobby, key) as Button
	assert_not_null(join, "control: the Join of Amber Owl's table")
	join.grab_focus()
	# A host that sorts first comes in: the rows are drawn again, shifted.
	lobby._discovery.hosts["192.168.0.3:17897"] = {"host": _advert("192.168.0.3", "Blue Fox"), "seen": now}
	lobby._refresh()
	await _frames()
	assert_false(is_instance_valid(join) and join.is_inside_tree(), "control: the listing was drawn again")
	assert_eq(_focus(lobby), _keyed(lobby, key), "the ring is on the same table's Join")
	# That host goes: the ring falls back on the search button, not on nothing.
	lobby._discovery.hosts.erase("192.168.0.5:17897")
	lobby._refresh()
	await _frames()
	assert_null(_keyed(lobby, key), "control: Amber Owl is gone")
	assert_eq(_focus(lobby), lobby._scan, "the ring on Find LAN games / Stop LAN search")
	lobby._discovery.scanning = false
