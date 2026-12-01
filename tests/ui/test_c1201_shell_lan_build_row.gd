extends GutTest
## THE GAME BROWSER'S ROW FOR ANOTHER BUILD OF THE SAME RELEASE (campaign
## 2026-12-01, lan L2). 0.70.18 was published at SGManalink protocol 32
## and re-published at 33 with the same number; a 33 browser listed an
## early download's host as "Another version of Shandalar" and told the
## player "you run Shandalar 0.70.18 … Both players need the same version"
## — the version both run. Such a row is another build now, and says who
## downloads the release again. A host of another release reads as before.
## No socket: the listing is put in the lobby's discovery by hand.


func _lobby() -> SgLobby:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	return lobby


func _list(lobby: SgLobby, game: String, protocol: int) -> void:
	if lobby._discovery == null:
		lobby._discovery = SgLanDiscovery.new()
		lobby.add_child(lobby._discovery)
	lobby._discovery.others.clear()
	lobby._discovery.others["192.168.0.7:17897"] = {"host": {"address": "192.168.0.7", "port": 17897,
		"name": "Amber Owl", "protocol": protocol, "game": game}, "seen": Time.get_ticks_msec()}
	lobby._show_page("browser")
	lobby._refresh()


func _labels(lobby: SgLobby) -> PackedStringArray:
	var texts := PackedStringArray()
	for label: Label in lobby._body.find_children("*", "Label", true, false): texts.append(label.text)
	return texts


func _button(lobby: SgLobby, text: String) -> Button:
	for button: Button in lobby._body.find_children("*", "Button", true, false):
		if button.text == text: return button
	return null


func after_each() -> void:
	await get_tree().process_frame


func test_an_early_download_of_this_release_is_another_build() -> void:
	var lobby := _lobby()
	for i in 3: await get_tree().process_frame
	var older := SgProtocol.VERSION - 1
	_list(lobby, SgCompatibility.game_version(), older)
	for i in 2: await get_tree().process_frame
	var texts := _labels(lobby)
	assert_true(texts.has("Another build of Shandalar"), str(texts))
	assert_false(texts.has("Another version of Shandalar"))
	assert_true(texts.has("Amber Owl"))
	var other := _button(lobby, "Other build")
	assert_not_null(other)
	if other == null:
		return
	other.pressed.emit()
	for i in 2: await get_tree().process_frame
	var game := SgCompatibility.game_version()
	assert_eq(lobby._notice.text, "This host runs an older build of Shandalar %s (SGManalink protocol %d; yours uses protocol %d). Both players need the same build: this host should download Shandalar %s again." \
		% [game, older, SgProtocol.VERSION, game])


func test_another_release_is_still_another_version() -> void:
	var lobby := _lobby()
	for i in 3: await get_tree().process_frame
	_list(lobby, "0.49.0", SgProtocol.VERSION - 1)
	for i in 2: await get_tree().process_frame
	var texts := _labels(lobby)
	assert_true(texts.has("Another version of Shandalar"), str(texts))
	assert_true(texts.has("Shandalar 0.49.0"))
	assert_not_null(_button(lobby, "Other version"))
	assert_null(_button(lobby, "Other build"))
