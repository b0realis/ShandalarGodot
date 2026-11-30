extends GameTest
## THE MANA MARK OVER A REAL LOOPBACK TABLE (SGManalink protocol 33,
## 2026-11-30). Two clients ([SgLocalClient]) on one local host
## ([SgLocalServer], 127.0.0.1, an ephemeral port — no other network): the
## guest's `mana_mark` op crosses the wire, the referee keeps it for the
## guest's seat and hands that seat's agent a copy, the guest's next view
## names it and the host's names nothing; the client refuses a malformed
## mark before sending it, and a host handed one by a hostile client drops
## that connection and plays on. A mark is a seat's preference, so a
## room that changed under it does not refuse it.

var server: SgLocalServer
var a: SgLocalClient
var b: SgLocalClient
var refusals: Array = []


func before_each() -> void:
	refusals.clear()
	server = SgLocalServer.new()
	add_child_autofree(server)
	assert_eq(server.start_local(0), OK)
	a = SgLocalClient.new()
	b = SgLocalClient.new()
	add_child_autofree(a)
	add_child_autofree(b)
	b.refused.connect(func(reason: String) -> void: refusals.append(reason))


func after_each() -> void:
	a.forget()
	b.forget()
	server.stop()
	g = null


## Waits on the clock, not on frames: a headless frame can be very short.
func _until(predicate: Callable, ms := 8000) -> bool:
	var deadline := Time.get_ticks_msec() + ms
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await get_tree().process_frame
	assert_true(false, "network operation did not finish in time")
	return false


func _act(client: SgLocalClient, action: Dictionary) -> bool:
	var accepted := client.command(action)
	assert_true(accepted, "command accepted by client: %s (%s)" % [str(action), client.command_error])
	if not accepted:
		return false
	if not await _until(func() -> bool: return not client.busy()):
		return false
	for i in 3:
		await get_tree().process_frame
	return true


## Host (a, seat 0) and guest (b, seat 1) at one table, both hands kept.
func _start_duel() -> SgPracticeMatch:
	assert_eq(a.connect_local(server.port, server.access_code), OK)
	assert_eq(b.connect_local(server.port, server.access_code), OK)
	await _until(func() -> bool: return a.online and b.online)
	await _act(a, {"op": "host", "name": "Mark table", "decks": "own", "deck": {}})
	await _act(b, {"op": "join", "room": a.state.room.id})
	await _act(a, {"op": "ready", "value": true})
	await _act(b, {"op": "ready", "value": true})
	await _until(func() -> bool: return not a.state.room.game.is_empty() \
		and not b.state.room.game.is_empty())
	var first: SgLocalClient = a if int(a.state.room.game.actor) == 0 else b
	await _act(first, {"op": "keep"})
	await _act(b if first == a else a, {"op": "keep"})
	var room: Dictionary = server._rooms.values()[0]
	return room.match


func _handle_in(client: SgLocalClient, seat: int, card_name: String) -> String:
	for face in client.state.room.game.players[seat].battlefield:
		if String(face.name) == card_name:
			return String(face.id)
	return ""


func _marks(client: SgLocalClient) -> Array:
	return Array(client.state.room.game.presentation.get("mana_marks", ["missing"]))


func test_a_guests_mark_crosses_the_wire_for_its_own_seat() -> void:
	var duel: SgPracticeMatch = await _start_duel()
	assert_not_null(duel)
	if duel == null:
		return
	g = duel.game
	var vault := put_battlefield(1, "Mana Vault")
	server._publish()
	await _until(func() -> bool: return _handle_in(b, 1, "Mana Vault") != "")
	var handle := _handle_in(b, 1, "Mana Vault")
	assert_eq(_marks(b), [], "no mark yet")
	assert_true(await _act(b, {"op": "mana_mark", "card": handle, "on": true}))
	assert_eq(refusals, [], "the referee took it")
	assert_eq(_marks(b), [handle], "the guest's view names its mark")
	await _until(func() -> bool: return _marks(a) == [])
	assert_eq(_marks(a), [], "the host's seat is shown none of it")
	assert_true((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault), "the guest's seat agent")
	assert_false((g.agents[0] as HumanAgent).wants_to_choose_mana(g, 0, vault))
	assert_true(SgViewProtocol.room(b.state.room))
	assert_true(await _act(b, {"op": "mana_mark", "card": handle, "on": false}))
	assert_eq(_marks(b), [], "cleared")
	assert_false((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))
	assert_eq(refusals, [])


func test_a_mark_is_not_refused_by_a_room_that_changed() -> void:
	var duel: SgPracticeMatch = await _start_duel()
	if duel == null:
		return
	g = duel.game
	var vault := put_battlefield(1, "Mana Vault")
	server._publish()
	await _until(func() -> bool: return _handle_in(b, 1, "Mana Vault") != "")
	var handle := _handle_in(b, 1, "Mana Vault")
	# The room moves on under the guest's last view (a bot's step, the
	# other seat's pass): any other command would be "The room changed".
	var room: Dictionary = server._rooms.values()[0]
	room.revision += 1
	assert_true(await _act(b, {"op": "mana_mark", "card": handle, "on": true}))
	assert_eq(refusals, [], "a preference, not a move made against a stale table")
	assert_true((g.agents[1] as HumanAgent).wants_to_choose_mana(g, 1, vault))


func test_a_malformed_mark_is_never_sent_and_a_hostile_one_drops_only_its_sender() -> void:
	var duel: SgPracticeMatch = await _start_duel()
	if duel == null:
		return
	g = duel.game
	put_battlefield(1, "Mana Vault")
	server._publish()
	await _until(func() -> bool: return _handle_in(b, 1, "Mana Vault") != "")
	var handle := _handle_in(b, 1, "Mana Vault")
	for bad: Dictionary in [{"op": "mana_mark", "card": handle, "on": 1},
			{"op": "mana_mark", "card": handle, "on": true, "seat": 0},
			{"op": "mana_mark", "card": 7, "on": true}]:
		assert_false(b.command(bad), str(bad))
		assert_eq(b.command_error, "This action is not supported.")
	assert_false(b.busy(), "nothing was queued")
	# A modified client sends one anyway: the host reads nothing of it and
	# lets that connection go; the table plays on.
	var hostile := {"v": SgProtocol.VERSION, "type": "command", "seq": b._seq,
		"room": String(b.state.room.id), "revision": int(b.state.room.revision),
		"action": {"op": "mana_mark", "card": [handle], "on": true}}
	assert_eq(b._socket.send_text(SgProtocol.encode(hostile)), OK)
	await _until(func() -> bool: return not b.online)
	assert_eq(duel.mana_marks, [{}, {}], "nothing was marked")
	await _until(func() -> bool: return b.online, 15000)
	assert_true(b.online, "the guest came back on its own seat")
	# The host's own seat marks through the same op — here the guest's
	# Vault, for itself: its view names it, the guest's does not.
	await _until(func() -> bool: return not a.busy() and not b.busy())
	var mine := _handle_in(a, 1, "Mana Vault")
	assert_ne(mine, "")
	assert_true(await _act(a, {"op": "mana_mark", "card": mine, "on": true}))
	assert_eq(_marks(a), [mine])
	await _until(func() -> bool: return int(b.state.room.revision) == int(a.state.room.revision))
	assert_eq(_marks(b), [])
	assert_eq(duel.mana_marks[0].size(), 1)
	assert_true(duel.mana_marks[1].is_empty())
