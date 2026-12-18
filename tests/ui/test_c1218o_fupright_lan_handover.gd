extends GameTest
## A LAN SEAT'S UPRIGHT CANVAS ACROSS A HAND-OVER (the bug campaign of
## 2026-12-18, hupright-2 and hupright-8): the lobby's next game frees the
## old table and seats a new one in the same frame — the new table's claim
## comes before the old one's release, and the canvas must stay upright; a
## LAN duel the lobby drops with no table after it lets the canvas go
## sideways at once (the lobby has no upright layout). Through the wire with
## no socket, as `tests/ui/test_c1218o_oport_lan.gd` does it.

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
var _seen: Array[Vector2i] = []


func before_each() -> void:
	super.before_each()
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)
	_seen.clear()
	server = WireHost.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
		server._peers[900 + sid] = {"session": sid}
	assert_eq(server._command(1, {"op": "host", "name": "Upright hand-over", "decks": "own", "deck": {}}, 0), "")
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
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Scathe Zombies")


func after_each() -> void:
	if get_window().size_changed.is_connected(_on_size_changed):
		get_window().size_changed.disconnect(_on_size_changed)
	if server != null:
		server._peers.clear()
	await fx.restore()
	duel = null
	server = null
	g = null
	await get_tree().process_frame


func _on_size_changed() -> void:
	_seen.append(get_window().content_scale_size)


## The room as it stands now, delivered to [param view] (seat 0).
func _publish_to(view: SgDuelView) -> void:
	room.revision += 1
	server._publish()
	server._flush_publish()
	var peer := 900 + int(room.seats[0])
	for other in server.outbox.keys():
		if int(other) != peer:
			server.outbox.erase(other)
	var messages: Array = server.outbox.get(peer, [])
	server.outbox.erase(peer)
	for message: Dictionary in messages:
		var read := SgProtocol.decode_payload(SgProtocol.encode(message).to_ascii_buffer())
		if SgViewProtocol.valid(read) and String(read.type) == "state":
			view.present(read.room, true, false, true)


func _seat_a_table() -> SgDuelView:
	await fx.turn(Vector2i(720, 1560))
	var view := SgDuelView.new()
	fx.host(view)
	_publish_to(view)
	await wait_process_frames(4)
	return view


func test_the_lobbys_next_game_keeps_the_canvas_upright() -> void:
	var first := await _seat_a_table()
	assert_true(first._built and first.upright_on(), "control: the first table upright")
	get_window().size_changed.connect(_on_size_changed)
	# The lobby's own order (`SgLobby`): the old table freed, the new one
	# added and presented in the same frame; its arming is deferred.
	var holder := first.get_parent()
	first.queue_free()
	var second := SgDuelView.new()
	holder.add_child(second)
	second.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx.screen = second
	_publish_to(second)
	await get_tree().create_timer(UprightMode.RELEASE_WAIT + 0.15).timeout
	await get_tree().process_frame
	assert_false(is_instance_valid(first), "control: the old table has gone")
	assert_eq(_seen.count(UprightMode.LANDSCAPE), 0, "the canvas never went sideways (seen %s)" % [_seen])
	assert_true(UprightMode.is_upright_canvas(get_window()))
	assert_true(UprightMode.sensor_follows, "a phone is still told to follow the sensor")
	assert_true(second.upright_on(), "the new table stands upright")


func test_a_lan_duel_back_to_the_lobby_lets_the_canvas_go_at_once() -> void:
	var view := await _seat_a_table()
	assert_true(view.upright_on(), "control: upright")
	view.queue_free()
	await get_tree().process_frame
	assert_false(is_instance_valid(view), "control: the table has gone")
	assert_eq(get_window().content_scale_size, UprightMode.LANDSCAPE, "the lobby is drawn sideways at once")
	assert_false(UprightMode.sensor_follows, "a phone is told to hold itself sideways")
