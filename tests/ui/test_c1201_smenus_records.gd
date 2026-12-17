extends GameTest
## SMOOTHNESS CAMPAIGN 2026-12-01 (smenus) — Options and Past Games.
##
##   F4  Options scanned every adventure plugin as it opened (75 ms after
##       the title, up to a second in a fresh start) only to fill a line the
##       "?" window alone says: the line is counted when the "?" asks.
##   F5  Escape on the Past Games viewer over Options went to the title,
##       Options and the viewer together: a key reaches every node's
##       _unhandled_input before any _unhandled_key_input, and Options took
##       it first. Escape and a pad's B now peel the viewer's own layers —
##       the move list, a popup, Watch duel — then the viewer, never Options.
##   F6  View past-played games opened a file box first: it opens the viewer
##       at once with the newest recording open and selected; the viewer's
##       Open MPN… keeps the file box. The ring comes back to the button.

const FOLDER := "user://c1201_smenus_records"
const EMPTY := "user://c1201_smenus_records_empty"

var _paths: Array[String] = []


## The screen under the viewer, standing in for Options: it takes the
## Escape the viewer lets through, as Options' `_unhandled_input` does —
## and counts it instead of leaving for the title.
class EscapeCatcher extends Control:
	var caught := 0

	func _unhandled_input(event: InputEvent) -> void:
		if event.is_action_pressed("ui_cancel", false, true):
			caught += 1
			get_viewport().set_input_as_handled()


func before_each() -> void:
	super.before_each()
	_clear(FOLDER)
	_clear(EMPTY)
	DirAccess.make_dir_recursive_absolute(FOLDER)
	DirAccess.make_dir_recursive_absolute(EMPTY)
	var archives: Array[MpnArchive] = []
	for i in 2:
		var archive := MpnArchive.new()
		assert_true(archive.start(g, MpnArchive.metadata(g, "test"), FOLDER))
		archives.append(archive)
	g.concede(1)
	for archive in archives:
		archive.close()
	_paths = MpnArchive.files(FOLDER)
	assert_eq(_paths.size(), 2)


func after_each() -> void:
	_clear(FOLDER)
	_clear(EMPTY)


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _options() -> Control:
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	add_child_autofree(options)
	return options


func _frames(n := 2) -> void:
	for i in n:
		await get_tree().process_frame


func _cancel(viewport: Viewport, pad: bool) -> void:
	for pressed in [true, false]:
		var event: InputEvent
		if pad:
			var button := InputEventJoypadButton.new()
			button.button_index = JOY_BUTTON_B
			button.pressed = pressed
			event = button
		else:
			var key := InputEventKey.new()
			key.keycode = KEY_ESCAPE
			key.physical_keycode = KEY_ESCAPE
			key.pressed = pressed
			event = key
		viewport.push_input(event)


func _under_a_catcher() -> Array:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var under := EscapeCatcher.new()
	under.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	viewport.add_child(under)
	var viewer := PastGamesScreen.new()
	viewer.overlay = true
	viewer.archive_directory = FOLDER
	under.add_child(viewer)
	assert_true(viewer.open_newest())
	return [viewport, under, viewer]


# --- F4 -----------------------------------------------------------------

func test_options_opens_without_scanning_the_plugins_and_the_question_mark_counts_them() -> void:
	AdventurePlugins._scanned = false
	var before := AdventurePlugins.revision
	var options := _options()
	await get_tree().process_frame
	assert_eq(AdventurePlugins.revision, before, "opening Options scans no plugin folder")
	var line := options.find_child("AdventurePluginsFolder", true, false) as Label
	assert_not_null(line)
	assert_eq(line.text, "", "the line waits for the window that says it")
	var window: Control = options.show_skin_places()
	assert_eq(AdventurePlugins.revision, before + 1, "the \"?\" counts them, with one scan")
	var shown := GamePaths.shown(GamePaths.expanded_adventure_folder())
	assert_eq(line.text, options.adventure_plugins_line(shown, AdventurePlugins.all().size()))
	var said := "\n".join(window.find_children("*", "Label", true, false).map(
		func(l: Label) -> String: return l.text))
	assert_string_contains(said, "Adventure plugins folder: ")
	(window.find_child("OK", true, false) as Button).pressed.emit()
	options.show_skin_places()
	assert_eq(AdventurePlugins.revision, before + 1, "a second \"?\" scans nothing again")


# --- F5 -----------------------------------------------------------------

func test_escape_peels_the_viewer_and_never_reaches_the_screen_under_it() -> void:
	for pad in [false, true]:
		var made := _under_a_catcher()
		var viewport: SubViewport = made[0]
		var under: EscapeCatcher = made[1]
		var viewer: PastGamesScreen = made[2]
		viewer.show_move_list()
		assert_true(is_instance_valid(viewer._move_list), "control: the move list is up")
		_cancel(viewport, pad)
		assert_false(is_instance_valid(viewer._move_list) and not viewer._move_list.is_queued_for_deletion(),
			"pad %s: the move list closes" % pad)
		assert_false(viewer.is_queued_for_deletion(), "pad %s: the viewer stays" % pad)
		viewer._show_info()
		assert_not_null(UiChrome.open_popup(viewer), "control: Info is up")
		_cancel(viewport, pad)
		assert_null(UiChrome.open_popup(viewer), "pad %s: the popup closes first" % pad)
		assert_false(viewer.is_queued_for_deletion())
		_cancel(viewport, pad)
		assert_true(viewer.is_queued_for_deletion(), "pad %s: then the viewer closes" % pad)
		assert_eq(under.caught, 0, "pad %s: the screen under it never read the Escape" % pad)
		await _frames()
		_cancel(viewport, pad)
		assert_eq(under.caught, 1, "control: with the viewer gone, Escape is the screen's again")


func test_escape_on_watch_duel_closes_the_player_only() -> void:
	for pad in [false, true]:
		var made := _under_a_catcher()
		var viewport: SubViewport = made[0]
		var under: EscapeCatcher = made[1]
		var viewer: PastGamesScreen = made[2]
		viewer.watch_duel()
		var player := viewer._player
		assert_true(is_instance_valid(player), "control: the duel is watched")
		assert_false(viewer.visible, "control: over the viewer")
		await get_tree().process_frame
		_cancel(viewport, pad)
		assert_true(not is_instance_valid(player) or player.is_queued_for_deletion(),
			"pad %s: Escape closes the player" % pad)
		assert_true(viewer.visible, "pad %s: the viewer is back" % pad)
		assert_eq(under.caught, 0, "pad %s: the screen under it never read the Escape" % pad)
		await _frames()


# --- F6 -----------------------------------------------------------------

func test_the_button_opens_the_viewer_not_a_file_box() -> void:
	var options := _options()
	await get_tree().process_frame
	var button := options.find_child("ViewPastGames", true, false) as Button
	button.pressed.emit()
	var viewer: PastGamesScreen = null
	for child in options.get_children():
		assert_false(child is FileDialog, "no file box first")
		if child is PastGamesScreen:
			viewer = child
	assert_not_null(viewer, "the viewer opens at once")
	if viewer != null:
		assert_true(viewer.overlay, "over Options")
		viewer.queue_free()
	await _frames()


func test_the_newest_recording_is_open_and_selected_and_the_ring_comes_back() -> void:
	var options := _options()
	await get_tree().process_frame
	var button := options.find_child("ViewPastGames", true, false) as Button
	button.grab_focus()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	assert_eq(viewer.current_path, _paths[0], "the list's top row, the newest, is open")
	assert_true(viewer._games.is_selected(0), "and selected in the list")
	assert_true(viewer._embedded._play.has_focus(), "the ring on Play (the player's, campaign 2026-12-17)")
	# Open MPN… keeps the file box for a file kept elsewhere.
	viewer._open_picker()
	var picker: FileDialog = null
	for child in viewer.get_children():
		if child is FileDialog:
			picker = child
	assert_not_null(picker, "Open MPN… still opens the file box")
	if picker != null:
		picker.canceled.emit()
	var back: Button = null
	for node in viewer.find_children("*", "Button", true, false):
		if (node as Button).text == "Back":
			back = node
	back.pressed.emit()
	await _frames(3)
	assert_false(is_instance_valid(viewer), "control: the viewer is gone")
	assert_true(button.has_focus(), "the ring is back on View past-played games")


func test_with_no_recordings_the_ring_is_on_open_mpn() -> void:
	var options := _options()
	await get_tree().process_frame
	(options.find_child("ViewPastGames", true, false) as Button).grab_focus()
	var viewer: PastGamesScreen = options.open_past_games(EMPTY)
	assert_eq(viewer.current_path, "", "nothing to open")
	assert_true(viewer._open_file.has_focus(), "the ring on Open MPN…, not on a button under the viewer")
	viewer.queue_free()
	await _frames()
