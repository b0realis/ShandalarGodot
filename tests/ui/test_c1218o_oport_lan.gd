extends GameTest
## THE UPRIGHT TABLE AT A LAN SEAT (campaign 2026-12-18, oport): the
## networked screen ([SgDuelView]) lays itself out upright as the local
## duel does — each device for its own shape, nothing of it on the wire —
## its connection badge a finger's reach in the opponent's strip, and back
## sideways when the device turns. Through the wire with no socket, the
## fixture of `tests/ui/test_c1215_plich_lan.gd`.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")


class WireHost:
	extends SgLocalServer
	var outbox: Dictionary = {}

	func _send(id: int, message: Dictionary) -> void:
		if not outbox.has(id):
			outbox[id] = []
		outbox[id].append(message.duplicate(true))


var fx: Fixture
var server: WireHost
var room: Dictionary
var duel: SgPracticeMatch
var screen: SgDuelView
var seat := 0


func before_each() -> void:
	super.before_each()
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)
	server = WireHost.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
		server._peers[900 + sid] = {"session": sid}
	assert_eq(server._command(1, {"op": "host", "name": "Upright table", "decks": "own", "deck": {}}, 0), "")
	var room_id := String(server._sessions[1].room)
	assert_eq(server._command(2, {"op": "join", "room": room_id}, 0), "")
	room = server._rooms[room_id]
	assert_eq(server._command(1, {"op": "ready", "value": true}, int(room.revision)), "")
	assert_eq(server._command(2, {"op": "ready", "value": true}, int(room.revision)), "")
	duel = room.match
	duel.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())


func after_each() -> void:
	if server != null:
		server._peers.clear()
	await fx.restore()
	screen = null
	duel = null
	server = null
	g = null
	await get_tree().process_frame


func _peer(of_seat: int) -> int:
	return 900 + int(room.seats[of_seat])


func _deliver() -> void:
	for peer in server.outbox.keys():
		if int(peer) != _peer(seat):
			server.outbox.erase(peer)
	var messages: Array = server.outbox.get(_peer(seat), [])
	server.outbox.erase(_peer(seat))
	for message: Dictionary in messages:
		var read := SgProtocol.decode_payload(SgProtocol.encode(message).to_ascii_buffer())
		if SgViewProtocol.valid(read) and String(read.type) == "state":
			screen.present(read.room, true, false, seat == 0)


func _publish() -> void:
	room.revision += 1
	server._publish()
	server._flush_publish()
	_deliver()


func test_a_lan_seat_stands_upright_and_turns_back() -> void:
	for n in ["Forest", "Forest", "Grizzly Bears"]:
		put_battlefield(0, n)
	put_battlefield(1, "Scathe Zombies")
	give_hand(0, "Giant Growth")
	await fx.turn(Vector2i(720, 1560))
	screen = SgDuelView.new()
	fx.host(screen)
	_publish()
	await wait_process_frames(4)
	assert_true(screen._built, "control: the seat's table is built")
	assert_true(screen.upright_on(), "the LAN seat's table stands upright")
	assert_eq(get_window().content_scale_size, UprightMode.canvas_for(Vector2i(720, 1560)))
	assert_eq(fx.faults().size(), 0, "; ".join(fx.faults()))
	assert_true(screen._upright._extras.has(screen._network_badge), "the connection badge has its seat")
	var badge := Fixture.drawn(screen._network_badge)
	assert_true(Rect2(Vector2.ZERO, fx.canvas()).encloses(badge), "the badge %s on the canvas" % badge)
	assert_true(fx.reachable(screen._network_badge), "the badge takes a finger")
	assert_true(fx.reachable(screen._pass_button), "Done takes a finger")
	await fx.turn(Fixture.SIDEWAYS)
	assert_false(screen.upright_on(), "turned: sideways")
	assert_eq(screen._network_badge.get_parent(), screen._qol_reserve, "the badge back at the strip's left")
	assert_eq(screen._network_badge.position, Vector2(4, 4))
