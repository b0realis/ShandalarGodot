extends GameTest
## PAST GAMES AND WATCH DUEL AGAINST SOMEONE ELSE'S RECORD (MPN bug pass
## 2026-12-04). A record may come from another player or the network: its
## names and lists are cut ([constant PastGamesScreen.NAME_CHARS], [constant
## PastGamesScreen.LIST_NAMES]), the table drawn to a cap, a failed open
## leaves the buttons on the recording shown, Info stays on the screen, a
## LAN download has a deadline, a web import is checked as bytes and kept
## once, and a 0.1 or 0.2 record reads the same way.

var folder := ""


func before_each() -> void:
	super.before_each()
	folder = "user://mpn-02-viewer-" + MpnArchive.new_id()
	DirAccess.make_dir_recursive_absolute(folder)


func after_each() -> void:
	for popup in get_tree().get_nodes_in_group(UiChrome.POPUP_GROUP):
		popup.queue_free()
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


## A seat as the writer's version writes one (MPN/0.3: `counters`, no `poison`).
func _seat() -> Dictionary:
	return {"life": 20, "hand": 7, "library": 53, "mana": {}, "counters": {}}


func _row(i: int, title: String, owner := 0) -> Dictionary:
	return {"id": "o%d" % i, "name": title, "zone": "battlefield", "owner": owner, "controller": owner,
		"power": 2, "toughness": 2, "damage": 0, "tapped": false, "face_down": false, "creature": true,
		"counters": {}}


func _first(objects: Array) -> Dictionary:
	return {"turn": 1, "step": "main1", "active": 0, "players": [_seat(), _seat()], "objects": objects,
		"stack": [], "combat": {"attackers": [], "blocks": []}}


## A record's text: [param headers] over the usual ones, then [param records]
## ([kind, data] pairs).
func _text(records: Array, p1 := "Red", p2 := "Green", headers := {}) -> String:
	var all := {"Notation": MpnCodec.VERSION, "Visibility": "public", "Coverage": "public-observations",
		"Started": "2026-12-04T00:00:00Z", "Match": "m", "Player.P1": p1, "Player.P2": p2}
	all.merge(headers)
	var parts := PackedStringArray([MpnCodec.header_text(all)])
	for i in records.size():
		parts.append(MpnCodec.record_text(i + 1, records[i][0], records[i][1]))
	return "".join(parts)


func _write(name: String, text: String) -> String:
	var path := folder.path_join(name)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return path


func _screen() -> PastGamesScreen:
	var screen := PastGamesScreen.new()
	screen.archive_directory = folder
	add_child_autofree(screen)
	return screen


## Two objects and both players named in 8,192 letters, a hundred attacks
## of 4,096 handles each: some 2 MB, 13 GB of labels before the cut.
func _hostile_text() -> String:
	var long := "W".repeat(8192)
	var handles: Array = []
	for i in 4096:
		handles.append("o1" if i % 2 == 0 else "o2")
	var records: Array = [["state", _first([_row(1, long), _row(2, long, 1)])]]
	for i in 100:
		records.append(["attack", {"player": "P1", "objects": handles}])
	return _text(records, long, long)


func test_names_and_lists_are_cut_the_one_way() -> void:
	assert_eq(PastGamesScreen.clip_name("x".repeat(64)), "x".repeat(64), "64 letters stay")
	assert_eq(PastGamesScreen.clip_name("x".repeat(65)), "x".repeat(63) + "…")
	var shown: Array[String] = ["a", "b"]
	assert_eq(PastGamesScreen.clip_list(shown, 2), "a, b")
	assert_eq(PastGamesScreen.clip_list(shown, 7), "a, b, … +5")
	var handles: Array = []
	for i in 4096:
		handles.append("o1")
	var state := {"objects": {"o1": _row(1, "Bear")}}
	var label := PastGamesScreen.event_label({"kind": "attack", "data": {"player": "P1", "objects": handles}},
		state, {"Player.P1": "Red"})
	assert_true(label.begins_with("Red attacks: Bear [o1], "), label)
	assert_true(label.ends_with(", … +4064"), "32 names, then the rest counted: " + label.right(40))
	# Longer names: fewer of them fit the details, the rest still counted.
	state.objects.o1.name = "N".repeat(8192)
	label = PastGamesScreen.event_label({"kind": "attack", "data": {"player": "P1", "objects": handles}},
		state, {"Player.P1": "R".repeat(8192)})
	assert_lte(label.length(), PastGamesScreen.DETAIL_CHARS)
	assert_true(label.begins_with("R".repeat(63) + "… attacks: " + "N".repeat(63) + "… [o1], "), label.left(160))
	assert_true(label.contains(", … +40"), label.right(40))


func test_a_hostile_newest_record_opens_quickly_with_cut_labels() -> void:
	var path := _write("29991231T235959Z-abcdefabcdefabcdefabcdef.mpn", _hostile_text())
	var screen := _screen()
	var began := Time.get_ticks_msec()
	assert_true(screen.open_newest(), "the newest file opens by itself, as from Options")
	var took := Time.get_ticks_msec() - began
	assert_eq(screen.current_path, path)
	assert_lt(took, 8000, "opened in %d ms" % took)
	assert_lte(screen._title.text.length(), 2 * PastGamesScreen.NAME_CHARS + 8, "the title's names are cut")
	# Past Games is the game-like player (campaign 2026-12-17): the record's
	# words are its Situation Bar's, its log's lines a row's length.
	var embedded := screen._embedded
	embedded.set_log(true)
	for line in embedded._table._duel_log.text().split("\n"):
		assert_lte(line.length(), PastGamesScreen.ROW_CHARS + 8, "a log line")
	screen.seek(50)
	var said := embedded._table._prompt_label.text
	assert_lte(said.length(), PastGamesScreen.DETAIL_CHARS)
	assert_string_contains(said, "…")
	assert_string_contains(said, "attacks: ")
	assert_true(said.contains(", … +"), "the rest of the list is counted")
	screen.watch_duel()
	var player := screen._player
	assert_not_null(player)
	assert_eq(player.cursor, 50)
	assert_lte(player._caption.tooltip_text.length(), PastGamesScreen.DETAIL_CHARS)
	assert_lte(player._table.projection.players[0].player_name.length(), PastGamesScreen.NAME_CHARS)
	player.step_to(player._count() - 1)
	assert_lte(player._caption.tooltip_text.length(), PastGamesScreen.DETAIL_CHARS)
	player.close_player()
	await get_tree().process_frame


## Past Games is the game-like player (campaign 2026-12-17): its text
## tiles, drawn to a cap, are gone; a table past the player's own cap is
## refused and said so, in Past Games as in Watch duel.
func test_a_table_too_large_to_draw_is_refused_and_said_so() -> void:
	var objects: Array = []
	for i in 600:
		objects.append(_row(i + 1, "Grizzly Bears", 0))
	objects.append(_row(601, "Gray Ogre", 1))
	var path := _write("crowd.mpn", _text([["state", _first(objects)]]))
	var screen := _screen()
	assert_true(screen.open_record(path))
	var player := screen._embedded
	assert_false(player._table.visible, "no table of 601 cards")
	assert_true(player._caption.visible)
	assert_eq(player._caption.text, MpnProjection.refusal(screen._state))
	await get_tree().process_frame


func test_a_failed_open_leaves_every_button_on_the_recording_shown() -> void:
	var good := _write("20261204T000000Z-000000000000000000000001.mpn",
		FileAccess.get_file_as_string("res://docs/mpn-examples/finished-game.mpn"))
	_write("20261204T000001Z-000000000000000000000002.mpn", "[Notation \"MPN/0.1\"]\n1 state {broken\n")
	var screen := _screen()
	assert_eq(screen._paths.size(), 2)
	assert_eq(screen._paths[1], good, "the damaged one is newest, listed first")
	# The newest cannot be opened: nothing is lit and nothing can be deleted.
	assert_false(screen.open_newest())
	assert_true(screen._games.get_selected_items().is_empty())
	assert_true(screen._delete.disabled and screen._export.disabled and screen._watch.disabled)
	screen._games.select(0)
	screen._games.item_selected.emit(0)
	assert_true(screen._games.get_selected_items().is_empty(), "a damaged row does not stay lit")
	assert_true(screen._delete.disabled)
	# The good one opened, then the damaged one clicked.
	screen._games.select(1)
	screen._games.item_selected.emit(1)
	assert_eq(screen.current_path, good)
	screen._games.select(0)
	screen._games.item_selected.emit(0)
	assert_ne(screen._notice.text, "", "the error is said")
	assert_eq(screen.current_path, good, "the recording shown is still the good one")
	assert_true(screen._games.is_selected(1), "and its row is lit again")
	assert_false(screen._games.is_selected(0))
	assert_false(screen._delete.disabled or screen._export.disabled or screen._watch.disabled or screen._moves.disabled)
	var asked := screen.ask_delete()
	assert_not_null(asked)
	var words := ""
	for label in asked.find_children("*", "Label", true, false):
		words += (label as Label).text + "\n"
	assert_string_contains(words, screen._games.get_item_text(1) + " will be removed", "Delete names the one shown")
	(asked.find_child("Cancel", true, false) as Button).pressed.emit()
	await get_tree().process_frame
	assert_true(FileAccess.file_exists(good))


func test_info_is_cut_and_stays_on_the_screen() -> void:
	var headers := {}
	for i in 200:
		headers["X.Long%03d" % i] = "y".repeat(8192)
	var path := _write("headers.mpn", _text([["state", _first([_row(1, "Grizzly Bears")])]],
		"z".repeat(8192), "Green", headers))
	var screen := _screen()
	assert_true(screen.open_record(path))
	var said := PastGamesScreen.header_words(screen.document)
	assert_lte(PastGamesScreen.info_lines(said), PastGamesScreen.INFO_LINES)
	assert_lte(said.length(), PastGamesScreen.INFO_LINES * 120)
	assert_true(said.begins_with("Notation: " + String(screen.document.get("version", MpnCodec.VERSION))), said.left(60))
	assert_string_contains(said, "… +")
	screen._show_info()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_on_screen(UiChrome.open_popup(screen), "Game information")
	UiChrome.dismiss_popup(UiChrome.open_popup(screen))
	screen.watch_duel()
	screen._player._info()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_on_screen(UiChrome.open_popup(screen._player), "Recorded duel")
	UiChrome.dismiss_popup(UiChrome.open_popup(screen._player))
	screen._player.close_player()
	await get_tree().process_frame


func test_info_names_the_records_own_version() -> void:
	var screen := _screen()
	assert_true(screen.open_record("res://docs/mpn-examples/finished-game.mpn"))
	var said := PastGamesScreen.header_words(screen.document)
	assert_true(said.begins_with("Notation: MPN/0.1\n"), "a 0.1 record says so: " + said.left(40))
	assert_string_contains(said, "Player.P1: \"Red Wizard\"")
	assert_false(said.contains("… +"), "an ordinary record's headers are all shown")
	screen._show_info()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_on_screen(UiChrome.open_popup(screen), "Game information")
	var duel := MpnPlayer.new()
	add_child_autofree(duel)
	duel.open_document(screen.document)
	duel._info()
	await get_tree().process_frame
	await get_tree().process_frame
	_assert_on_screen(UiChrome.open_popup(duel), "Recorded duel")
	UiChrome.dismiss_popup(UiChrome.open_popup(duel))
	# The longest ordinary headers, with the three 0.2 adds: all of them
	# shown, in both popups, on the smallest screen.
	var doc := MpnCodec.parse(FileAccess.get_file_as_string("res://docs/mpn-examples/mandurang-and-hydra.mpn"))
	doc.headers["X.ShandalarGodot.Mulligan"] = "1997"
	doc.headers["X.ShandalarGodot.StartingLife"] = [20, 20]
	doc.headers["X.ShandalarGodot.Ante"] = false
	duel.open_document(doc)
	duel._info()
	await get_tree().process_frame
	await get_tree().process_frame
	var popup := UiChrome.open_popup(duel)
	_assert_on_screen(popup, "Recorded duel, an ordinary record")
	assert_false(_words(popup).contains("… +"), "every header is shown")
	assert_string_contains(_words(popup), "X.ShandalarGodot.Ante: false")
	UiChrome.dismiss_popup(popup)
	screen.document = doc
	screen._show_info()
	await get_tree().process_frame
	await get_tree().process_frame
	popup = UiChrome.open_popup(screen)
	_assert_on_screen(popup, "Game information, an ordinary record")
	assert_false(_words(popup).contains("… +"), "every header is shown")


func _words(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


## On the screen, and no taller or wider than the smallest one (1280 x 800;
## a wider window only adds room at the sides).
func _assert_on_screen(popup: Control, what: String) -> void:
	assert_not_null(popup, what + " is up")
	if popup == null:
		return
	var screen := Rect2(Vector2.ZERO, popup.get_viewport_rect().size)
	for child in popup.get_children():
		if child is PanelContainer:
			var rect := (child as Control).get_global_rect()
			assert_true(screen.encloses(rect), "%s on the screen: %s in %s" % [what, rect, screen])
			assert_lte(rect.size.y, 780.0, "%s fits 800 high: %s" % [what, rect])
			assert_lte(rect.size.x, 1280.0, what)


## A `die` naming a handle already gone from the state (MPN 0.2 §4) is
## named from the record's history, in the list, the details and the player.
func test_a_handle_gone_from_the_state_is_named_from_its_history() -> void:
	var path := _write("history.mpn", _text([["state", _first([_row(3, "Grizzly Bears")])],
		["state", {"removed": ["o3"]}], ["die", {"object": "o3"}]]))
	var screen := _screen()
	assert_true(screen.open_record(path))
	screen.seek(2)
	assert_eq(screen._embedded._caption.text, "Grizzly Bears [o3] dies")
	assert_eq(screen._embedded._table._prompt_label.text, "Grizzly Bears dies")
	screen.watch_duel()
	assert_eq(screen._player._caption.text, "Grizzly Bears [o3] dies")
	screen._player.close_player()
	await get_tree().process_frame


func test_every_seek_and_step_folds_to_the_state_from_record_one() -> void:
	var doc := MpnCodec.parse(FileAccess.get_file_as_string("res://docs/mpn-examples/mandurang-and-hydra.mpn"))
	assert_eq(doc.error, "")
	var records: Array = doc.records
	var read := PastGamesScreen.fold_document(records)
	var state := {}
	var at := -1
	var last := records.size() - 1
	assert_gt(last, 300, "a long example")
	for index in [last, 0, 1, 2, 300, 299, 301, last - 1, last, 256, 255, 257, 100, last]:
		state = PastGamesScreen.fold_to(records, read.checkpoints, state, at, index)
		at = index
		assert_eq(state, MpnCodec.state_at(records, index), "record %d" % index)
	var player := MpnPlayer.new()
	add_child_autofree(player)
	player.open_document(doc)
	player.step_to(last)
	assert_eq(player._state, MpnCodec.state_at(records, last), "End")
	for index in [5, 6, 7, 300, 3]:
		player.seek(index)
		assert_eq(player._state, MpnCodec.state_at(records, index), "player at %d" % index)
	await get_tree().process_frame


## Twenty thousand patches over a 4,096-card table: each made a copy of
## the whole table when the record was opened, and End folded them all.
func test_a_long_record_over_a_large_table_opens_and_seeks_quickly() -> void:
	var objects: Array = []
	for i in 4096:
		objects.append(_row(i + 1, "Grizzly Bears", i % 2))
	var records: Array = [["state", _first(objects)]]
	for i in 20000:
		records.append(["state", {"removed": ["o999999"]}] if i % 2 == 0 else ["tap", {"player": "P1", "object": "o%d" % (i % 4096 + 1)}])
	var path := _write("long.mpn", _text(records))
	var screen := _screen()
	var began := Time.get_ticks_msec()
	assert_true(screen.open_record(path))
	var last := screen._record_count() - 1
	screen.seek(last)
	screen.seek(last / 2)
	screen.seek(last / 2 + 1)
	screen.watch_duel()
	screen._player.step_to(last)
	screen._player.step_to(1)
	var took := Time.get_ticks_msec() - began
	assert_lt(took, 6000, "opened, sought and watched in %d ms" % took)
	assert_eq(screen._player._state.objects.size(), 4096)
	assert_eq(screen._player._caption.text, MpnProjection.refusal(screen._player._state), "too many for the table, said so")
	screen._player.close_player()
	await get_tree().process_frame


func test_checkpoints_hold_a_bounded_number_of_rows() -> void:
	var first: Array = []
	var second: Array = []
	for i in 4096:
		first.append(_row(i + 1, "Grizzly Bears"))
		second.append(_row(i + 4097, "Gray Ogre", 1))
	var records: Array = [{"kind": "state", "data": _first(first)}, {"kind": "state", "data": {"objects": second}}]
	for i in 16384:
		records.append({"kind": "comment", "data": {"text": "x"}})
	records.append({"kind": "state", "data": {"removed": ["o1"], "turn": 2}})
	var read := PastGamesScreen.fold_document(records)
	var held := 0
	for mark: int in read.checkpoints:
		held += read.checkpoints[mark].objects.size()
	assert_lte(held, PastGamesScreen.CHECKPOINT_ROWS)
	assert_gt(read.checkpoints.size(), 4, "still checkpoints along the way")
	var last := PastGamesScreen.fold_to(records, read.checkpoints, {}, -1, records.size() - 1)
	assert_eq(last.objects.size(), 8191)
	assert_eq(int(last.turn), 2)
	assert_false(last.objects.has("o1"))
	assert_eq(read.names.get("o1"), "Grizzly Bears", "the history keeps the name")


func test_the_whole_download_has_a_deadline() -> void:
	var download := MpnDownload.new()
	var errors: Array = []
	download.failed.connect(func(message: String) -> void: errors.append(message))
	download.start("r1")
	assert_false(download.next(0).is_empty(), "the first chunk is asked for")
	var chunk := PackedByteArray()
	chunk.resize(MpnDownload.CHUNK)
	chunk.fill(65)
	download.receive({"type": "mpn", "record": "abc", "offset": 0, "total": MpnDownload.CHUNK * 2,
		"data": Marshalls.raw_to_base64(chunk), "error": ""})
	assert_true(download.active)
	assert_eq(errors, [])
	# The clock is the caller's: no real waiting.
	download.next(MpnDownload.WHOLE_MS - 1)
	assert_true(download.active, "still in time")
	download.next(MpnDownload.WHOLE_MS)
	assert_false(download.active, "stopped at the deadline")
	assert_eq(errors.size(), 1)
	assert_string_contains(String(errors[0]), "10 minutes")
	# A new download starts its own clock.
	download.start("r1")
	assert_false(download.next(MpnDownload.WHOLE_MS * 3).is_empty())
	assert_true(download.active)


func test_a_record_brought_in_is_checked_as_bytes_and_kept_once() -> void:
	var host := Control.new()
	add_child_autofree(host)
	var bytes := FileAccess.get_file_as_bytes("res://docs/mpn-examples/finished-game.mpn")
	var opened: Array = []
	var first := MpnFiles.import_bytes(host, bytes, func(path: String) -> void: opened.append(path), folder)
	assert_ne(first, "")
	assert_eq(FileAccess.get_file_as_bytes(first), bytes, "kept as it came")
	var again := MpnFiles.import_bytes(host, bytes, func(path: String) -> void: opened.append(path), folder)
	assert_eq(again, first, "the same record is not kept twice")
	assert_eq(opened, [first, first])
	assert_eq(MpnArchive.files(folder).size(), 1)
	var damaged := bytes.duplicate()
	damaged[bytes.get_string_from_utf8().find("Red Wizard")] = 0x80
	assert_eq(MpnFiles.import_bytes(host, damaged, func(path: String) -> void: opened.append(path), folder), "",
		"a damaged byte refuses it")
	assert_eq(MpnArchive.files(folder).size(), 1, "and nothing is stored")
	assert_eq(opened.size(), 2)
	assert_not_null(UiChrome.open_popup(host), "the refusal is said")
	await get_tree().process_frame
