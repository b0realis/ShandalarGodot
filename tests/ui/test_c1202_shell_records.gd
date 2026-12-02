extends GameTest
## BUG CAMPAIGN 2026-12-02 (shell) — Past Games over Options.
##
##   2  `View past-played games` opened an imported (`import-…`) or
##      self-named recording instead of the newest game: the folder was
##      listed by name, and any name starting with a letter sorted above
##      the dated ones. The game's own recordings now come first, newest
##      first, the others after them.
##   4  Watch duel left nothing focused (a pad's D-pad and A did nothing
##      while watching), nor did coming back from it. Play has the ring
##      while watching; Watch duel has it again after.
##   5  Tab walked out of the viewer into the Options rows hidden under it
##      (Full screen first). The rows are put away while the viewer is up
##      and the ring still comes back to `View past-played games`.

const FOLDER := "user://c1202_shell_records"

var _paths: Array[String] = []


func before_each() -> void:
	super.before_each()
	_clear(FOLDER)
	DirAccess.make_dir_recursive_absolute(FOLDER)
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
	ShellMusic.stop()


func _clear(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _frames(n := 3) -> void:
	for i in n:
		await get_tree().process_frame


## Options in a viewport of its own, so the focus read is this screen's.
func _options() -> Control:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	add_child_autofree(viewport)
	var options: Control = load("res://game/options_screen.tscn").instantiate()
	viewport.add_child(options)
	await get_tree().process_frame
	return options


func _owner_name(viewport: Viewport) -> String:
	var owner := viewport.gui_get_focus_owner()
	return String(owner.name) if owner != null else "NOTHING"


# --- 2 ------------------------------------------------------------------

func test_the_games_own_recordings_come_first_newest_first() -> void:
	var folder := ProjectSettings.globalize_path(FOLDER)
	var imported := folder.path_join("import-0123456789abcdef01234567.mpn")
	var named := folder.path_join("my best game.mpn")
	for other in [imported, named]:
		assert_eq(DirAccess.copy_absolute(ProjectSettings.globalize_path(_paths[1]), other), OK)
	var listed := MpnArchive.files(FOLDER)
	assert_eq(listed.size(), 4)
	assert_eq(listed.slice(0, 2), _paths, "the dated recordings first, newest first")
	for at in listed.slice(2):
		assert_false(MpnArchive.is_recorded_name(String(at).get_file()), "then the others: %s" % at)


func test_view_past_played_games_opens_the_newest_game_not_an_imported_file() -> void:
	var imported := ProjectSettings.globalize_path(FOLDER).path_join("import-0123456789abcdef01234567.mpn")
	assert_eq(DirAccess.copy_absolute(ProjectSettings.globalize_path(_paths[1]), imported), OK)
	var options: Control = await _options()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	assert_eq(viewer.current_path.get_file(), _paths[0].get_file(), "the duel just played is open")
	assert_true(viewer._games.is_selected(0), "and it is the list's top row")
	viewer.queue_free()
	await _frames()


# --- 4 ------------------------------------------------------------------

func test_watch_duel_holds_the_ring_and_gives_it_back() -> void:
	var options: Control = await _options()
	var viewport := options.get_viewport()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	await _frames(1)
	viewer._watch.grab_focus()
	viewer.watch_duel()
	await _frames()
	var player := viewer._player
	assert_true(is_instance_valid(player), "control: the duel is watched")
	assert_eq(viewport.gui_get_focus_owner(), player._play,
		"while watching, Play holds the ring (focus on %s)" % _owner_name(viewport))
	assert_true(player._play.has_focus(true), "shown, as Watch duel's was")
	player.close_player()
	await _frames()
	assert_eq(viewport.gui_get_focus_owner(), viewer._watch,
		"back in Past Games, Watch duel has it again (focus on %s)" % _owner_name(viewport))
	viewer.queue_free()
	await _frames()


func test_a_click_on_watch_duel_gives_play_a_hidden_ring() -> void:
	var options: Control = await _options()
	var viewport := options.get_viewport()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	await _frames(1)
	viewer._watch.grab_focus(true)
	viewer.watch_duel()
	await _frames(1)
	var player := viewer._player
	assert_eq(viewport.gui_get_focus_owner(), player._play, "Play holds the ring")
	assert_false(player._play.has_focus(true), "unseen until a key or the pad moves it")
	player.close_player()
	await _frames()
	viewer.queue_free()
	await _frames()


# --- 5 ------------------------------------------------------------------

func _escapes(viewer: Control, root: Control) -> Array[String]:
	var out: Array[String] = []
	for node in root.find_children("*", "Control", true, false):
		var c := node as Control
		if c.focus_mode != Control.FOCUS_ALL or not c.is_visible_in_tree():
			continue
		for nxt in [c.find_next_valid_focus(), c.find_prev_valid_focus()]:
			if nxt != null and nxt != viewer and not viewer.is_ancestor_of(nxt):
				out.append("%s -> %s" % [c.name, (nxt as Control).name])
	return out


func test_tab_stays_in_the_viewer_and_in_watch_duel() -> void:
	var options: Control = await _options()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	await _frames(1)
	var escaped := _escapes(viewer, viewer)
	assert_eq(escaped, [] as Array[String], "Tab and Shift+Tab stay in the viewer")
	viewer.watch_duel()
	await _frames(1)
	var player := viewer._player
	escaped = _escapes(player, player)
	assert_eq(escaped, [] as Array[String], "and in the duel being watched")
	player.close_player()
	await _frames()
	viewer.queue_free()
	await _frames()


func test_the_rows_come_back_with_the_ring_on_the_button() -> void:
	var options: Control = await _options()
	var viewport := options.get_viewport()
	var button := options.find_child("ViewPastGames", true, false) as Button
	var full_screen: Control = null
	for node in options.find_children("*", "CheckButton", true, false):
		if (node as CheckButton).text == "Full screen":
			full_screen = node
	assert_not_null(full_screen, "control: the Full screen row")
	button.grab_focus()
	var viewer: PastGamesScreen = options.open_past_games(FOLDER)
	await _frames(1)
	assert_false(full_screen.is_visible_in_tree(), "the rows are put away under the viewer")
	viewer.watch_duel()
	await _frames(1)
	assert_false(full_screen.is_visible_in_tree(), "and under the duel being watched")
	viewer._player.close_player()
	await _frames()
	viewer.queue_free()
	await _frames()
	assert_true(full_screen.is_visible_in_tree(), "the rows are back with the viewer gone")
	assert_eq(viewport.gui_get_focus_owner(), button,
		"the ring is back on View past-played games (focus on %s)" % _owner_name(viewport))
