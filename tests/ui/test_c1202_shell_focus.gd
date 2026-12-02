extends GutTest
## BUG CAMPAIGN 2026-12-02 (shell) — the ring, and a window that holds it.
##
##   3  Enable or Disable from a title pack badge's notice freed every
##      badge, the opener too, so the notice's ring had nowhere to go back
##      to and nothing was focused. The badges are redressed in place.
##   6  `Back to draft setup` after a draft left nothing focused: the
##      session went with the focused button in it. `Launch draft` has the
##      ring again.
##  12  The portable-copy window stood bare on the Options rows: a click
##      (and the D-pad) still reached Back and the rest around it, mid-copy
##      too. A clear veil takes the clicks, the ring is fenced on the
##      window's buttons and comes back to the opener after.

const DRAFTS := "user://c1202_shell_drafts"
const PORTABLE_ROOT := "user://c1202_shell_portable"

var _saved_settings: Dictionary = {}


func before_each() -> void:
	for key in [DraftPoolConfig.SETTING, DraftPoolConfig.OPTIONS, GamePaths.KEY_DRAFTS]:
		_saved_settings[key] = Settings.get_value(key, 0) if Settings.has_value(key) else null


func after_each() -> void:
	PortableMode.available_override = -1
	PortableMode.folder_override = ""
	_wipe(ProjectSettings.globalize_path(DRAFTS))
	_wipe(ProjectSettings.globalize_path(PORTABLE_ROOT))
	for key in _saved_settings:
		if _saved_settings[key] == null: Settings.clear_value(key)
		else: Settings.set_value(key, _saved_settings[key], false)
	_saved_settings.clear()
	ShellMusic.stop()
	await _pool()


func _wipe(dir: String) -> void:
	if not dir.contains("c1202_shell_") or not DirAccess.dir_exists_absolute(dir):
		return
	for sub in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(sub))
	for name in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(name))
	DirAccess.remove_absolute(dir)


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


## The card pool's background build, waited out (bounded).
func _pool() -> void:
	var frames := 0
	while CardRegistry.is_loading() and not CardRegistry.poll() and frames < 1200:
		await get_tree().process_frame
		frames += 1


func _viewport() -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	return viewport


func _owner_name(viewport: Viewport) -> String:
	var owner := viewport.gui_get_focus_owner()
	return String(owner.get_path()) if owner != null else "NOTHING"


# --- 3 ------------------------------------------------------------------

func test_enable_and_disable_from_a_badge_keep_the_ring_on_it() -> void:
	var ids: Array[String] = [CardPacks.ID]
	CardPacks.set_enabled_many(ids, false)
	await _pool()
	var viewport := _viewport()
	var title: Control = load("res://game/main.tscn").instantiate()
	viewport.add_child(title)
	await _pool()
	await _frames(1)
	for action in ["Enable", "Disable"]:
		var badge := title.find_child("Pack1", true, false) as Button
		assert_not_null(badge, "control: the Pack 1 badge")
		if badge == null:
			return
		badge.grab_focus()
		badge.pressed.emit()
		await _frames(1)
		assert_true(is_instance_valid(title._pack_notice), "control: the notice is up")
		(title._pack_notice.find_child(action, true, false) as Button).pressed.emit()
		await _frames()
		# Asked first: a freed badge would compare equal to no focus at all.
		assert_true(is_instance_valid(badge), "%s: the badge is still there" % action)
		if not is_instance_valid(badge):
			return
		assert_eq(viewport.gui_get_focus_owner(), badge,
			"%s: the badge that opened the notice has the ring again (focus on %s)" % [action, _owner_name(viewport)])
		await _pool()
		await _frames(2)
		assert_true(is_instance_valid(badge), "%s: and the pool's rebuild keeps the badge" % action)
		if not is_instance_valid(badge):
			return
		assert_eq(viewport.gui_get_focus_owner(), badge, "%s: and the ring on it" % action)
		assert_string_contains(badge.tooltip_text, "enabled" if action == "Enable" else "disabled",
			"%s: the tooltip says the pack's state" % action)
	assert_false(CardPacks.is_enabled(CardPacks.ID), "control: the pack is off again")


func test_a_row_built_anew_gives_the_ring_to_the_same_badge() -> void:
	var viewport := _viewport()
	var badges := CardPackBadges.new()
	viewport.add_child(badges)
	await _frames(1)
	var first := badges.get_child(0) as Button if badges.get_child_count() > 0 else null
	assert_not_null(first, "control: a badge")
	if first == null:
		return
	var name := first.name
	first.grab_focus()
	# A row whose badges no longer match (a Rescan found other packs).
	first.text = "stale"
	badges.rebuild()
	var again := badges.get_node_or_null(NodePath(name)) as Button
	assert_ne(again, first, "control: the row was built anew")
	assert_eq(viewport.gui_get_focus_owner(), again, "its namesake has the ring (focus on %s)" % _owner_name(viewport))


# --- 6 ------------------------------------------------------------------

func test_back_to_draft_setup_gives_launch_draft_the_ring() -> void:
	CardRegistry.ensure_loaded()
	var viewport := _viewport()
	var holder := Control.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(holder)
	var opener := Button.new()
	opener.text = "Booster Draft"
	holder.add_child(opener)
	opener.grab_focus()
	var setup := DraftSetup.open_on(holder)
	await _frames(1)
	setup.folder.text = DRAFTS
	setup._launch()
	var session: DraftSession = null
	for child in setup.get_children():
		if child is DraftSession and not child.is_queued_for_deletion():
			session = child
	assert_not_null(session, "control: a draft session started")
	if session == null:
		return
	session.start_building()
	session.finish("done")
	await _frames(1)
	var back := session._return_button
	assert_not_null(back, "control: Back to draft setup")
	if back == null:
		return
	assert_eq(viewport.gui_get_focus_owner(), back, "control: the result's button holds the ring")
	back.pressed.emit()
	await _frames()
	assert_false(is_instance_valid(session), "control: the session has gone")
	assert_true(setup.window.visible, "control: the setup is back")
	var launch: Button = null
	for node in setup.window.find_children("*", "Button", true, false):
		if (node as Button).text == "Launch draft":
			launch = node
	assert_eq(viewport.gui_get_focus_owner(), launch,
		"Launch draft has the ring again (focus on %s)" % _owner_name(viewport))
	assert_true(launch != null and launch.has_focus(true), "shown, as the setup's opener's was")
	setup.close_setup()
	await _frames()
	assert_eq(viewport.gui_get_focus_owner(), opener, "control: Back still gives it to the opener")


# --- 12 -----------------------------------------------------------------

func _options_over(viewport: SubViewport) -> Control:
	var root := ProjectSettings.globalize_path(PORTABLE_ROOT)
	DirAccess.make_dir_recursive_absolute(root.path_join("game"))
	PortableMode.folder_override = root.path_join("game/portable")
	PortableMode.available_override = 1
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	viewport.add_child(options)
	await get_tree().process_frame
	return options


func _push_mouse(viewport: SubViewport, at: Vector2, pressed: Variant = null) -> void:
	var event: InputEventMouse
	if pressed == null:
		event = InputEventMouseMotion.new()
	else:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = bool(pressed)
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if bool(pressed) else 0
		event = click
	event.position = at
	event.global_position = at
	viewport.push_input(event, true)


func test_the_portable_window_is_modal_mid_copy() -> void:
	var viewport := _viewport()
	var options: Control = await _options_over(viewport)
	# A row of the screen's own, in the corner the window never covers.
	var row := Button.new()
	row.text = "a row under the window"
	row.position = Vector2(8, 8)
	row.size = Vector2(120, 40)
	options.add_child(row)
	var presses := [0]
	row.pressed.connect(func() -> void: presses[0] += 1)
	var opener := options.find_child("PortableButton", true, false) as Button
	assert_not_null(opener, "control: the portable row")
	if opener == null:
		return
	opener.grab_focus()
	options.ask_portable("make")
	await _frames(1)
	var window := options.find_child("PortableWindow", true, false) as Control
	assert_not_null(window, "control: the window is up")
	options._portable_copying = true      # as while the copy runs
	var at := row.get_global_rect().get_center()
	assert_false(window.get_global_rect().has_point(at), "control: the row is outside the window")
	_push_mouse(viewport, at)
	_push_mouse(viewport, at, true)
	_push_mouse(viewport, at, false)
	await _frames(2)
	assert_eq(presses[0], 0, "a click beside the window reaches nothing under it")
	# The ring stays on the window's buttons whichever way it is pushed.
	var focused := viewport.gui_get_focus_owner()
	assert_true(focused != null and window.is_ancestor_of(focused),
		"the window's button holds the ring (focus on %s)" % _owner_name(viewport))
	for button in window.find_children("*", "Button", true, false):
		var control := button as Control
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			var next := control.find_valid_focus_neighbor(side)
			assert_true(next == null or window.is_ancestor_of(next),
				"%s, side %d: the ring stays on the window" % [control.name, side])
		for next in [control.find_next_valid_focus(), control.find_prev_valid_focus()]:
			assert_true(next == null or window.is_ancestor_of(next),
				"%s: Tab stays on the window" % control.name)
	options._portable_copying = false
	options._close_portable()
	await _frames()
	assert_null(options.find_child("PortableWindow", true, false), "control: the window has gone")
	assert_null(options.find_child("PortableVeil", true, false), "and its veil with it")
	assert_eq(viewport.gui_get_focus_owner(), opener,
		"the ring is back on the button that opened it (focus on %s)" % _owner_name(viewport))
	_push_mouse(viewport, at)
	_push_mouse(viewport, at, true)
	_push_mouse(viewport, at, false)
	await _frames(1)
	assert_eq(presses[0], 1, "control: with the window gone, the row takes the click")
