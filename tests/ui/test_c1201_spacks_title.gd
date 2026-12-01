extends GutTest
## THE TITLE'S PACK NOTICE, ITS WARM SCREENS AND THE LOBBY'S RING
## (smoothness campaign 2026-12-01, fixer spacks).
##
## F1: Enable / Disable on a pack badge's notice rebuilt the card pool on
## the drawing thread — the notice stood frozen with the button held down,
## 0.35 s with ten packs, 1.25 s the first time. The pool is now rebuilt on
## a thread, as the Card Packs page has it rebuilt: the version corner says
## "loading cards…" meanwhile, and the card screens wait for it.
## F4: the first click on Options, Help and Shandalar loaded the screen on
## the spot (0.3, 0.01 and 0.6 s): the title warms them too.
## F8: closing the LAN lobby left nothing focused, and the arrows and a
## pad's D-pad did nothing: the globe that opened it takes the ring back.

var _vp: SubViewport
var _title: Control


func before_each() -> void:
	CardPacks.set_current_deck_names([])
	_vp = SubViewport.new()
	_vp.size = Vector2i(1280, 800)
	add_child_autofree(_vp)
	_title = load("res://game/main.tscn").instantiate()
	_vp.add_child(_title)
	await _pool()
	await get_tree().process_frame


func after_each() -> void:
	CardPacks.set_current_deck_names([])
	await _pool()


func _pool() -> void:
	while CardRegistry.is_loading() and not CardRegistry.poll():
		await get_tree().process_frame


func _version() -> String:
	return (_title.find_child("Version", true, false) as Label).text


## Press [param button] on the notice of pack [param id]; the press's ms.
func _press(id: String, button: String) -> float:
	_title._open_pack_notice(id)
	var b := _title._pack_notice.find_child(button, true, false) as Button
	assert_not_null(b, button)
	if b == null:
		return -1.0
	assert_false(b.disabled, button + " is live")
	var started := Time.get_ticks_usec()
	b.pressed.emit()
	return float(Time.get_ticks_usec() - started) / 1000.0


func _assert_built_behind_the_notice(press: float, what: String) -> void:
	assert_true(CardRegistry.is_loading(), what + ": the pool builds on its thread")
	assert_string_contains(_version(), "loading cards…", what)
	assert_true(_title.is_processing(), what + ": the corner asks each frame")
	# 0.35-1.25 s on the desk before; under 15 ms now.
	assert_lt(press, 100.0, "%s: the press %.1f ms" % [what, press])


func test_enable_and_disable_on_a_badges_notice_build_the_pool_behind_it() -> void:
	var id := FallenEmpiresPack.ID
	assert_true(CardPacks.has_pack(id), "the runner's Pack 2")
	var ids: Array[String] = [id]
	if CardPacks.is_enabled(id):
		CardPacks.set_enabled_many(ids, false)
		_title._refresh_version()
	var before := CardRegistry.size()
	_assert_built_behind_the_notice(_press(id, "Enable"), "Enable")
	await _pool()
	await get_tree().process_frame
	assert_true(CardPacks.is_enabled(id))
	assert_false(_version().contains("loading"), _version())
	assert_eq(CardRegistry.size(), before + FallenEmpiresPack.names().size())
	_assert_built_behind_the_notice(_press(id, "Disable"), "Disable")
	await _pool()
	await get_tree().process_frame
	assert_false(CardPacks.is_enabled(id))
	assert_false(_version().contains("loading"), _version())
	assert_eq(CardRegistry.size(), before)


func test_disable_anyway_builds_the_pool_behind_the_warning() -> void:
	var id := FallenEmpiresPack.ID
	var ids: Array[String] = [id]
	CardPacks.set_enabled_many(ids, true)
	_title._refresh_version()
	var card := String(FallenEmpiresPack.names()[0])
	var deck: Array[String] = [card]
	CardPacks.set_current_deck_names(deck)
	_press(id, "Disable")
	assert_false(CardRegistry.is_loading(), "a warning first: nothing switched yet")
	assert_true(is_instance_valid(_title._pack_warning))
	var anyway := _title._pack_warning.find_child("DisableAnyway", true, false) as Button
	var started := Time.get_ticks_usec()
	anyway.pressed.emit()
	_assert_built_behind_the_notice(float(Time.get_ticks_usec() - started) / 1000.0, "Disable anyway")
	await _pool()
	assert_false(CardPacks.is_enabled(id))


func test_a_card_screen_pressed_meanwhile_waits_for_the_pool() -> void:
	var id := FallenEmpiresPack.ID
	var ids: Array[String] = [id]
	if CardPacks.is_enabled(id):
		CardPacks.set_enabled_many(ids, false)
	_press(id, "Enable")
	assert_true(CardRegistry.is_loading())
	var help := _title.find_child("Help", true, false)
	var button: Button = help if help is Button else null
	_title._open("res://game/help/help_screen.tscn", button)
	assert_eq(_title._pending_open, "res://game/help/help_screen.tscn", "held until the pool is in")
	if button != null:
		assert_eq(button.text, MainScreen.WAITING_TEXT)
	_title._let_go()
	await _pool()
	CardPacks.set_enabled_many(ids, false)


func test_the_title_warms_options_help_and_the_embark_screen() -> void:
	for path in ["res://game/options_screen.tscn", "res://game/help/help_screen.tscn",
			"res://game/adventure/embark_screen.tscn"]:
		assert_has(MainScreen.WARM_SCREENS, path)
		assert_true(ResourceLoader.exists(path), path)


func test_closing_the_lobby_gives_the_ring_back_to_the_globe() -> void:
	var globe := _title.find_child("Manalink", true, false) as Button
	globe.grab_focus()
	globe.pressed.emit()
	await get_tree().process_frame
	var lobby: Node = _title._manalink_notice
	assert_not_null(lobby)
	lobby._close()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(lobby), "closed")
	assert_eq(_vp.gui_get_focus_owner(), globe, "the ring is back on the globe")


func test_a_lobby_opened_with_nothing_focused_still_hands_the_ring_to_the_globe() -> void:
	var globe := _title.find_child("Manalink", true, false) as Button
	var owner := _vp.gui_get_focus_owner()
	if owner != null:
		owner.release_focus()
	_title._open_manalink_notice()
	await get_tree().process_frame
	_title._manalink_notice._close()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(_vp.gui_get_focus_owner(), globe, "a mouse's way in: the globe holds the ring, unshown")


func test_the_title_closing_under_the_lobby_is_quiet() -> void:
	_title._open_manalink_notice()
	await get_tree().process_frame
	_title.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	assert_false(is_instance_valid(_title))
