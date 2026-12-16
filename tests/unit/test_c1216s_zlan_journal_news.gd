extends GutTest
## ONLY THE JOURNAL'S NEWS GOES OUT AGAIN (smoothness campaign 2026-12-16,
## slan-3). Every LAN state carried the seat's whole journal (up to 256
## lines, a third of a late game's bytes) to a connection that held all
## but the newest. The host now sends a connection the lines it has not
## been sent at its room — the whole journal after its hello, at a new
## room or past a gap — and the client puts the news after what it holds,
## so its state reads as before. The field keeps its shape (protocol 39).

class TapHost:
	extends SgLocalServer
	var sent: Array = []
	func _send(id: int, message: Dictionary) -> void:
		sent.append([id, SgProtocol.decode_payload(SgProtocol.encode(message).to_ascii_buffer())])


var server: TapHost
var m: SgPracticeMatch
var clients: Array = []


func before_each() -> void:
	m = SgPracticeMatch.new(42)
	server = TapHost.new()
	add_child_autofree(server)
	server.set_process(false)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": sid + 6, "room": "r1", "seq": 0, "acks": {}, "nickname": "P%d" % sid,
			"disconnected_at": 0, "token_hash": "t%d" % sid}
	server._rooms["r1"] = {"id": "r1", "name": "News", "seats": [1, 2], "ready": [true, true], "revision": 1,
		"match": m, "decks": [{}, {}], "fixed": {}, "rules": SgTableRules.normalize({})}
	clients = []
	for i in 2:
		var client := SgLocalClient.new()
		add_child_autofree(client)
		clients.append(client)


func _lines(count: int) -> void:
	for i in count: m.journal._public("Line %d of the duel's journal." % i, "phase")


## One publish of the table: the states sent, by seat, as they arrive.
func _publish() -> Array:
	server._rooms.r1.revision += 1
	server.sent.clear()
	server._publish("r1", 0, false)
	server._flush_publish()
	var out: Array = [{}, {}]
	for pair in server.sent:
		if pair[1].get("type") == "state": out[int(pair[0]) - 7] = pair[1]
	return out


static func _serials(journal: Array) -> Array:
	var out: Array = []
	for entry in journal: out.append(int(entry.serial))
	return out


static func _same(journal: Array, entries: Array) -> bool:
	if journal.size() != entries.size(): return false
	for i in journal.size():
		if int(journal[i].serial) != int(entries[i].serial) or String(journal[i].text) != String(entries[i].text): return false
	return true


## The state as the client keeps it: checked, then its journal made whole.
func _receive(seat: int, message: Dictionary) -> Dictionary:
	assert_true(SgViewProtocol.valid(message), "the state passes the wire check")
	var client: SgLocalClient = clients[seat]
	client.state = client.call("_with_journal", message)
	return client.state


func test_a_connection_is_sent_only_the_lines_it_has_not_had() -> void:
	_lines(5)
	var first := _publish()
	var whole: int = m.journal.entries[0].size()
	assert_eq(first[0].room.game.journal.size(), whole, "the first state: the whole journal")
	_lines(3)
	var second := _publish()
	var news: Array = second[0].room.game.journal
	assert_eq(news.size(), 3, "then only the new lines")
	assert_eq(_serials(news), _serials(m.journal.entries[0].slice(-3)))
	assert_eq(second[1].room.game.journal.size(), 3, "for either seat")
	assert_eq(_publish()[0].room.game.journal, [], "nothing new: no lines")
	assert_eq(m.view(0).journal.size(), whole + 3, "the referee's own view keeps the whole journal")
	var cached: Dictionary = server._view_cache.r1.views[0]
	assert_eq(cached.journal.size(), whole + 3, "and so does the host's cached view")


func test_the_client_holds_the_whole_journal_as_before() -> void:
	_lines(2)
	for round in 12:
		var states := _publish()
		for seat in 2:
			var held := _receive(seat, states[seat])
			assert_true(_same(held.room.game.journal, m.journal.entries[seat]),
				"round %d seat %d: the client's journal is the host's" % [round, seat])
		# Rounds of a few lines, one quiet round, then more than the limit.
		_lines([1, 4, 0, 7, 40, 3, 0, 90, 2, 120, 1, 5][round])
	_lines(300)
	var states := _publish()
	for seat in 2:
		var held := _receive(seat, states[seat])
		assert_eq(states[seat].room.game.journal.size(), SgJournal.LIMIT, "past a gap: the whole journal again")
		assert_true(_same(held.room.game.journal, m.journal.entries[seat]))
	_lines(1)
	states = _publish()
	assert_eq(states[0].room.game.journal.size(), 1)
	var held := _receive(0, states[0])
	assert_eq(held.room.game.journal.size(), SgJournal.LIMIT, "the newest 256 are kept")
	assert_true(_same(held.room.game.journal, m.journal.entries[0]))


func test_a_hello_sends_the_whole_journal_again() -> void:
	_lines(4)
	_receive(0, _publish()[0])
	_lines(2)
	assert_eq(_publish()[0].room.game.journal.size(), 2, "control: news only")
	# The seat comes back on a new connection with its resume code.
	server.access_code = "a".repeat(64)
	server._tokens["r".repeat(64).sha256_text()] = 1
	server._peers[9] = {"session": 0, "address": "127.0.0.1"}
	server._receive(9, {"type": "hello", "v": SgProtocol.VERSION, "access": server.access_code,
		"resume": "r".repeat(64), "nickname": "P1", "build": SgCompatibility.fingerprint(), "stamp": SgCompatibility.stamp()})
	server.sent.clear()
	server._flush_publish()
	var resumed: Dictionary = {}
	for pair in server.sent:
		if int(pair[0]) == 9 and pair[1].get("type") == "state": resumed = pair[1]
	assert_false(resumed.is_empty(), "control: the resumed connection is sent its state")
	assert_eq(resumed.room.game.journal.size(), m.journal.entries[0].size(), "the whole journal after the hello")
	var held := _receive(0, resumed)
	assert_true(_same(held.room.game.journal, m.journal.entries[0]))
	server._peers.erase(9)   # a stand-in connection, no socket to close


func test_another_room_is_not_followed_on() -> void:
	_lines(6)
	_receive(0, _publish()[0])
	var client: SgLocalClient = clients[0]
	# A state of another room whose journal would seem to follow on.
	var other: Dictionary = client.state.duplicate(true)
	other.room.id = "r9"
	var next_serial := int(other.room.game.journal.back().serial) + 1
	other.room.game.journal = [{"serial": next_serial, "turn": 1, "step": 0, "pid": -1, "kind": "phase", "text": "Elsewhere."}]
	var held: Dictionary = client.call("_with_journal", other)
	assert_eq(held.room.game.journal.size(), 1, "another room's journal is its own")
	# A table with no duel yet has no journal to follow.
	var waiting := {"type": "state", "rooms": [], "room": {}}
	assert_eq(client.call("_with_journal", waiting), waiting)


func test_the_client_never_changes_a_state_it_already_holds() -> void:
	_lines(3)
	var held := _receive(0, _publish()[0])
	var journal: Array = held.room.game.journal
	var before := journal.size()
	_lines(2)
	_receive(0, _publish()[0])
	assert_eq(journal.size(), before, "the earlier state's journal is not appended to in place")
