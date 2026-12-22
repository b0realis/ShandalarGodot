extends GameTest
## PAST GAMES IS ONE VIEWER, AND A MATCH IS ONE ROW (campaign 2026-12-17,
## mshow; the owner's picks): the list on the left, the game-like player on
## the right; a match's games gathered under "Alice vs Bob · match 2–1",
## its row's buttons Watch match and Export match…; Watch match runs game
## after game with a card between; a match file opens as a match; Delete
## all counts the match files it removes.

const Group := preload("res://tests/unit/test_c1217m_mmatch_group.gd")

var folder := ""
var _minute := 0

func before_each() -> void:
	super.before_each()
	folder = ProjectSettings.globalize_path("user://c1217m_mshow_match_" + MpnArchive.new_id())
	DirAccess.make_dir_recursive_absolute(folder)
	_minute = 0

func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP):
		popup.queue_free()
	Group._remove(folder)
	super.after_each()

func _recording(text: String) -> String:
	_minute += 1
	var path := folder.path_join("20261217T10%02d00Z-%s.mpn" % [_minute, MpnArchive.new_id()])
	Group._put(path, text.to_utf8_buffer())
	return path

## A best of three Alice wins 2–1 (as played: game 1, game 2, game 3), and
## a lone game against Carol after it.
func _folder() -> Array[String]:
	var paths: Array[String] = []
	for game in [[1, "1-0"], [2, "0-1"], [3, "1-0"]]:
		paths.append(_recording(Group.record_text("bo3", game[0], "Alice", "Bob", game[1],
			"2026-12-17T10:0%d:00Z" % game[0], "2026-12-17T10:00:00Z")))
	paths.append(_recording(Group.record_text("lone", 1, "Alice", "Carol", "1-0", "2026-12-17T10:09:00Z", "2026-12-17T10:09:00Z")))
	return paths

func _screen() -> PastGamesScreen:
	var screen := PastGamesScreen.new()
	screen.archive_directory = folder
	screen.size = Vector2(1280, 800)
	add_child_autofree(screen)
	return screen

func _rows(screen: PastGamesScreen) -> Array:
	var out := []
	for i in screen._games.item_count: out.append(screen._games.get_item_text(i))
	return out

func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false): out += (label as Label).text + "\n"
	return out

func test_past_games_is_the_list_and_the_player() -> void:
	var paths := _folder()
	var screen := _screen()
	assert_true(screen.open_record(paths[0]))
	assert_not_null(screen._embedded)
	assert_true(screen._embedded.is_visible_in_tree(), "the game-like player on the right")
	assert_true(screen._embedded.embedded)
	assert_false(screen._embedded._history_button.visible, "no way back to a history it is part of")
	assert_true(screen._embedded._table.is_visible_in_tree())
	screen._embedded.step_to(2)
	assert_eq(screen.cursor, 2, "the screen follows its player")
	screen.seek(1)
	assert_eq(screen._embedded.cursor, 1)
	await get_tree().process_frame

func test_the_list_gathers_a_match_under_one_row() -> void:
	_folder()
	var screen := _screen()
	assert_eq(_rows(screen), ["Alice vs Carol · 12-17 10:04:00", "Alice vs Bob · match 2–1",
		PastGamesScreen.GAME_INDENT + "Game 1 · Alice won", PastGamesScreen.GAME_INDENT + "Game 2 · Bob won",
		PastGamesScreen.GAME_INDENT + "Game 3 · Alice won"])
	await get_tree().process_frame

func test_a_match_row_watches_and_exports_the_whole_match() -> void:
	var paths := _folder()
	var screen := _screen()
	screen._choose_game(1)
	assert_eq(screen.current_path, paths[0], "its first game shown")
	assert_eq(screen._title.text, "Alice  vs  Bob  ·  match 2–1")
	assert_eq(screen._watch.text, "Watch match")
	assert_eq(screen._export.text, "Export match…")
	var picks := screen._embedded._match_row.find_children("*", "Button", true, false)
	assert_eq(picks.size(), 3, "a button a game")
	assert_true((picks[0] as Button).button_pressed)
	screen._choose_game(3)
	assert_eq(screen.current_path, paths[1])
	assert_eq(screen._watch.text, "Watch duel", "a game's own row is one game")
	assert_eq(screen._export.text, "Export…")
	assert_true((screen._embedded._match_row.find_children("*", "Button", true, false)[1] as Button).button_pressed)
	(screen._embedded._match_row.find_children("*", "Button", true, false)[2] as Button).pressed.emit()
	assert_eq(screen.current_path, paths[2], "the player's game 3 is the screen's")
	await get_tree().process_frame

func test_watch_match_plays_game_after_game_with_a_card_between() -> void:
	var paths := _folder()
	var screen := _screen()
	screen._choose_game(1)
	screen.watch_duel()
	var player := screen._player
	assert_not_null(player)
	assert_eq(player.match_games.size(), 3)
	assert_eq(player.document.headers.Game, 1.0)
	player.step_to(player._count() - 2)
	player.toggle_play()
	player._tick()
	assert_eq(player.cursor, player._count() - 1)
	assert_true(player._playing, "the match plays on past its first game's end")
	player._tick()
	assert_true(player._between.visible, "the card between two games")
	assert_eq(player._between_words.text, "Game 1 to Alice · 1–0")
	player._tick()
	assert_false(player._between.visible)
	assert_eq(int(player.document.headers.Game), 2, "game 2 runs on")
	assert_true(player._playing)
	player.step_to(player._count() - 2)
	player.toggle_play()
	player._tick()
	player._tick()
	assert_eq(player._between_words.text, "Game 2 to Bob · 1–1")
	player.stop()
	player.close_player()
	assert_eq(screen.current_path, paths[1], "back on the game the player left")
	await get_tree().process_frame

func test_a_match_file_opens_as_a_match() -> void:
	var paths := _folder()
	var match_paths: Array[String] = [paths[0], paths[1], paths[2]]
	var zip := folder.path_join("Alice vs Bob.zip")
	Group._put(zip, MpnMatch.bundle_bytes(match_paths))
	var screen := _screen()
	assert_has(_rows(screen), "Match file · Alice vs Bob.zip")
	assert_true(screen.open_record(zip), "Open MPN… hands a match file here too")
	assert_false(screen._notice.text.contains("UTF-8"))
	assert_eq(screen._title.text, "Alice  vs  Bob  ·  match 2–1")
	assert_eq(screen._embedded.match_games.size(), 3)
	assert_eq(screen._watch.text, "Watch match")
	assert_eq(int(screen.document.headers.Game), 1)
	screen.watch_duel()
	assert_eq(screen._player.match_games.size(), 3)
	assert_false(screen._player.current_bytes.is_empty(), "a game out of the file exports its own bytes")
	screen._player.close_player()
	var broken := folder.path_join("broken.zip")
	Group._put(broken, "PK not really".to_utf8_buffer())
	assert_false(screen.open_record(broken))
	assert_ne(screen._notice.text, "")
	assert_eq(screen._title.text, "Alice  vs  Bob  ·  match 2–1", "the match shown stays")
	await get_tree().process_frame

func test_delete_all_counts_the_match_files() -> void:
	var paths := _folder()
	var match_paths: Array[String] = [paths[0], paths[1]]
	Group._put(folder.path_join("kept.zip"), MpnMatch.bundle_bytes(match_paths))
	var screen := _screen()
	assert_eq(PastGamesScreen.delete_all_words(4, 1), "All 4 of your recordings and your 1 match file will be removed. This cannot be undone.")
	assert_eq(PastGamesScreen.delete_all_words(1, 2), "Your one recording and your 2 match files will be removed. This cannot be undone.")
	assert_eq(PastGamesScreen.delete_all_words(0, 1), "Your 1 match file will be removed. This cannot be undone.")
	assert_eq(PastGamesScreen.delete_all_words(3, 0), "All 3 of your recordings will be removed. This cannot be undone.")
	var popup := screen.ask_delete_all()
	assert_string_contains(_texts(popup), "All 4 of your recordings and your 1 match file will be removed")
	screen.delete_all()
	assert_eq(screen._notice.text, "4 recordings and 1 match file deleted.")
	assert_eq(DirAccess.get_files_at(folder).size(), 0)
	await get_tree().process_frame

func test_delete_on_a_match_row_removes_its_games() -> void:
	var paths := _folder()
	var screen := _screen()
	screen._choose_game(1)
	var popup := screen.ask_delete()
	assert_string_contains(_texts(popup), "Its 3 recordings will be removed")
	assert_true(screen.delete_current())
	for path in paths.slice(0, 3): assert_false(FileAccess.file_exists(path))
	assert_true(FileAccess.file_exists(paths[3]), "the lone game stays")
	assert_eq(screen._notice.text, "The match was deleted.")
	await get_tree().process_frame


## NOTHING OF THE TABLE UNDER THE STRIP (the lead's review of the tour,
## 2026-12-17): inside Past Games the lower seat's land piles stood below
## the board, cut by the player's controls — the duel measured their row's
## room under the Situation Bar in screen pixels, before this smaller,
## later-laid-out table had its place. At three window sizes, with the
## Combat window open, every card drawn stands above the strip.
func test_every_card_of_the_embedded_table_stands_above_its_strip() -> void:
	var rows: Array = [_land("o1", "Forest", 0), _land("o2", "Forest", 0), _land("o3", "Forest", 0),
		_land("o4", "Plains", 0), _land("o5", "Mountain", 0), _land("o6", "Mountain", 1),
		_land("o7", "Mountain", 1), _land("o8", "Plains", 1)]
	for i in 4: rows.append(_beast("o%d" % (10 + i), ["Craw Wurm", "Grizzly Bears", "Gray Ogre", "White Knight"][i], 0))
	for i in 3: rows.append(_beast("o%d" % (20 + i), ["Two-Headed Giant of Foriys", "Hill Giant", "Benalish Hero"][i], 1))
	var state := {"turn": 1, "step": "declare_blockers", "active": 0,
		"players": [{"life": 20, "hand": 4, "library": 30, "mana": {}, "counters": {}}, {"life": 17, "hand": 4, "library": 30, "mana": {}, "counters": {}}],
		"objects": rows, "stack": [], "combat": {"attackers": ["o10", "o11", "o12", "o13"],
			"blocks": [["o20", "o11"], ["o20", "o12"], ["o21", "o10"], ["o22", "o13"]]}}
	var path := _recording(MpnCodec.header_text({"Notation": MpnCodec.VERSION, "Visibility": "public",
		"Coverage": MpnCodec.COVERAGE, "Started": "2026-12-17T10:00:00Z", "Match": "fit", "Player.P1": "Alice",
		"Player.P2": "Bob"}) + MpnCodec.record_text(1, "state", state))
	for wanted in [Vector2(1280, 800), Vector2(1024, 768), Vector2(1920, 1080)]:
		var host := Control.new()
		host.size = wanted
		add_child_autofree(host)
		var screen := PastGamesScreen.new()
		screen.archive_directory = folder
		host.add_child(screen)
		await get_tree().process_frame
		assert_eq(screen.size, wanted, "control: the window's size")
		assert_true(screen.open_record(path))
		for i in 4: await get_tree().process_frame
		var player := screen._embedded
		var strip := player._stage.get_global_rect().end.y
		assert_true(player._table._combat_window.visible, "control: the Combat window is open")
		assert_lte(player._table.get_global_rect().end.y, strip + 0.5, "the table ends above the strip at %s" % wanted)
		var cards := player._table.find_children("*", "MiniCard", true, false).filter(func(card: Node) -> bool:
			return (card as Control).is_visible_in_tree())
		assert_gt(cards.size(), 10, "control: the table is drawn")
		for card: MiniCard in cards:
			# Where it is drawn, not clipped to its half: a turned card by
			# the upright holder it turns in.
			var drawn: Control = card if is_zero_approx(card.rotation) else card.get_parent() as Control
			assert_lte(drawn.get_global_rect().end.y, strip + 0.5, "%s above the strip at %s" % [card.instance.data.card_name, wanted])
		host.queue_free()
		await get_tree().process_frame

static func _land(handle: String, title: String, owner: int) -> Dictionary:
	return {"id": handle, "name": title, "zone": "battlefield", "owner": owner, "controller": owner, "power": 0,
		"toughness": 0, "damage": 0, "tapped": false, "face_down": false, "creature": false, "counters": {}, "types": ["land"]}

static func _beast(handle: String, title: String, owner: int) -> Dictionary:
	return {"id": handle, "name": title, "zone": "battlefield", "owner": owner, "controller": owner, "power": 2,
		"toughness": 2, "damage": 0, "tapped": owner == 0, "face_down": false, "creature": true, "counters": {}, "types": ["creature"]}
