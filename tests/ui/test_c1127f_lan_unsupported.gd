extends GutTest
## THE LAN PAGE'S "Unsupported cards" TAB (the owner, 2026-11-29: "a tab —
## unsupported cards in LAN play — and list this card with an
## explanation"). The tab's lines come from [LanUnsupported], the list
## the cast refusal reads (tests/cards/test_c1127f_subgame_hosted.gd pins
## that half), so the page and the table cannot disagree.


func _lobby(dimensions := Vector2i(1280, 800)) -> SgLobby:
	var viewport := SubViewport.new()
	viewport.size = dimensions
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	return lobby


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func after_each() -> void:
	await get_tree().process_frame


func test_the_tab_lists_every_unsupported_card_with_its_reason() -> void:
	var lobby := _lobby()
	await get_tree().process_frame
	var tab: Button = lobby._navigation["unsupported"]
	assert_eq(tab.text, "Unsupported cards")
	assert_eq(tab.get_parent(), lobby._navigation_bar, "a tab beside the others")
	assert_false(lobby._pages.unsupported.visible, "its page waits behind the tab")
	tab.pressed.emit()
	await get_tree().process_frame
	assert_eq(lobby._page, "unsupported")
	assert_true(lobby._pages.unsupported.visible)
	assert_false(lobby._pages.home.visible)
	assert_true(tab.button_pressed, "the tab shows as chosen")
	assert_eq(lobby._title.text, "Unsupported cards")
	var list: Node = lobby._pages.unsupported.find_child("UnsupportedCards", true, false)
	assert_not_null(list)
	var shown: Array[String] = []
	for row in list.get_children():
		shown.append((row as Label).text)
	assert_eq(shown, LanUnsupported.lines(), "the list IS the refusal's list")
	assert_string_contains(_texts(lobby._pages.unsupported),
		"Shahrazad — it starts a separate sub-battle, which a network table cannot host. It cannot be cast in LAN play.")


func test_the_keyboard_and_a_pad_reach_it_and_leave_it() -> void:
	var lobby := _lobby()
	await get_tree().process_frame
	var tab: Button = lobby._navigation["unsupported"]
	assert_eq(tab.focus_mode, Control.FOCUS_ALL, "the ring can stand on the tab")
	tab.grab_focus()
	var accept := InputEventAction.new()
	accept.action = "ui_accept"
	accept.pressed = true
	lobby.get_viewport().push_input(accept)
	var release := InputEventAction.new()
	release.action = "ui_accept"
	release.pressed = false
	lobby.get_viewport().push_input(release)
	for i in 3: await get_tree().process_frame
	assert_eq(lobby._page, "unsupported", "Enter / a pad's A on the tab opens it")
	# The page's own Back, and the other tabs, lead out.
	var back: Button = null
	for button in lobby._pages.unsupported.find_children("*", "Button", true, false):
		if (button as Button).text == "Back":
			back = button
	assert_not_null(back)
	assert_eq(back.focus_mode, Control.FOCUS_ALL)
	back.pressed.emit()
	await get_tree().process_frame
	assert_eq(lobby._page, "home")


func test_six_tabs_fit_the_window_at_every_size() -> void:
	var lobby := _lobby()
	assert_eq(lobby._navigation.size(), 6)
	for dimensions in [Vector2i(1280, 800), Vector2i(960, 600), Vector2i(640, 480)]:
		(lobby.get_parent() as SubViewport).size = dimensions
		for i in 5: await get_tree().process_frame
		lobby._navigation["unsupported"].pressed.emit()
		for i in 2: await get_tree().process_frame
		var window := lobby._window.get_global_rect()
		assert_gte(window.position.x, 0.0, "the window stays on a %s screen" % str(dimensions))
		assert_lte(window.end.x, float(dimensions.x))
		var bar := lobby._navigation_bar.get_global_rect()
		for key in lobby._navigation:
			var rect: Rect2 = (lobby._navigation[key] as Button).get_global_rect()
			assert_gte(rect.position.x, bar.position.x - 0.5, "%s inside the bar" % key)
			assert_lte(rect.end.x, window.end.x + 0.5, "%s inside the window at %s" % [key, str(dimensions)])
