extends GutTest
## THE LAN HOST IS TOLD WHEN ITS RECORDING STOPS (2026-12-04). A table's
## public record is written by the referee in the host's own process; a
## failure (a records folder that cannot be made, a disk that stops taking
## lines) reached only push_warning, so the host player never heard of it.
## Now SgPracticeMatch keeps and signals it, SgLocalServer passes it on with
## the table's id, and the host's lobby says it — on the bar of its own duel
## of that table, and in its notice line. Nothing new goes on the wire: the
## guests' room view is as it was, and offers no Export MPN for a record the
## host does not have.

var server: FailingServer
var a: SgLocalClient
var b: SgLocalClient
var heard: Array = []


## A host whose recording stops as it starts, as MpnArchive.start stops
## when the records folder cannot be made (said here without making the
## engine print a folder error).
class FailingServer extends SgLocalServer:
	func _create_match(decks: Array, names: Array, rules: Dictionary = {}) -> SgPracticeMatch:
		var result := super._create_match(decks, names, rules)
		result.public_archive = MpnArchive.new()
		result.public_archive.failed.connect(result._record_failed)
		result.public_archive._fail("Past Games: cannot create the recordings folder.")
		return result


func before_each() -> void:
	server = FailingServer.new()
	add_child_autofree(server)
	assert_eq(server.start_local(0), OK)
	heard = []
	server.record_failed.connect(func(room_id: String, message: String) -> void: heard.append([room_id, message]))
	a = SgLocalClient.new()
	b = SgLocalClient.new()
	add_child_autofree(a)
	add_child_autofree(b)


func after_each() -> void:
	a.forget()
	b.forget()
	server.stop()


func _until(condition: Callable) -> void:
	for i in 900:
		if condition.call(): return
		await get_tree().process_frame
	assert_true(false, "network action exceeded the frame budget")


func _act(client: SgLocalClient, action: Dictionary) -> void:
	assert_true(client.command(action))
	await _until(func() -> bool: return not client.busy())


func _start() -> String:
	assert_eq(a.connect_local(server.port, server.access_code, "One"), OK)
	assert_eq(b.connect_local(server.port, server.access_code, "Two"), OK)
	await _until(func() -> bool: return a.online and b.online)
	await _act(a, {"op": "host", "name": "Failing table", "decks": "own", "deck": {}})
	var room_id := String(a.state.room.id)
	await _act(b, {"op": "join", "room": room_id})
	await _act(a, {"op": "ready", "value": true})
	await _act(b, {"op": "ready", "value": true})
	await _until(func() -> bool: return server._rooms.has(room_id) and server._rooms[room_id].match != null)
	return room_id


func test_a_recording_that_cannot_start_is_told_with_its_table() -> void:
	var room_id: String = await _start()
	assert_eq(heard.size(), 1, "told once, as the table started")
	assert_eq(heard[0][0], room_id)
	assert_eq(heard[0][1], "Past Games: cannot create the recordings folder.")
	var match_value: SgPracticeMatch = server._rooms[room_id].match
	assert_eq(match_value.record_error, heard[0][1], "and kept on the table's referee")
	await _until(func() -> bool: return not a.state.room.get("game", {}).is_empty())
	assert_false(a.state.room.has("mpn"), "no Export MPN for a record the host lacks")
	assert_false(b.state.room.has("mpn"))


func test_a_recording_that_stops_later_is_told_too() -> void:
	var room_id: String = await _start()
	var match_value: SgPracticeMatch = server._rooms[room_id].match
	match_value.public_archive._fail("Past Games: the recording could not be written to disk.")
	assert_eq(heard.size(), 2)
	assert_eq(heard[1], [room_id, "Past Games: the recording could not be written to disk."])
	assert_eq(match_value.record_error, "Past Games: cannot create the recordings folder.",
		"the first failure is the one kept")


func test_the_host_s_lobby_says_it_and_keeps_it_for_its_own_duel() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(960, 600)
	add_child_autofree(viewport)
	var lobby := SgLobby.new()
	viewport.add_child(lobby)
	await get_tree().process_frame
	lobby._room_id = "r7"
	lobby._on_record_failed("r7", "Past Games: cannot create the recordings folder.")
	assert_eq(lobby._record_problems.get("r7"), "Past Games: cannot create the recordings folder.",
		"kept until the host's own duel view of that table can say it")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_string_contains(lobby._notice.text, "cannot create the recordings folder")
	lobby._on_record_failed("r9", "Past Games: the recording could not be written.")
	assert_false(lobby._record_problems.has("r9"), "another table's failure is only a notice")
