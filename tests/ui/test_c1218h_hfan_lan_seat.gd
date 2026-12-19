extends GameTest
## THE SLIDING ROW AT A LAN SEAT (campaign 2026-12-18, hfan): a LAN seat's
## table is a duel screen like the local one, so its fan slides the same way
## upright — and sliding is this screen's own business: a drag, the wheel
## and a tab send nothing to the table. Through the wire with no socket, as
## `tests/ui/test_c1218o_fupright_lan_handover.gd` does it.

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
var _sent: Array = []
var _kept_big_hand: Variant = null


func before_each() -> void:
	super.before_each()
	fx = Fixture.new(self)
	fx.save()
	fx.switch(true)
	Settings.set_value("hand_style", "fan")
	_kept_big_hand = Settings.get_value(FanHand.BIG_HAND_KEY, null) \
		if Settings.has_value(FanHand.BIG_HAND_KEY) else null
	Settings.clear_value(FanHand.BIG_HAND_KEY)
	_sent.clear()
	server = WireHost.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
		server._peers[900 + sid] = {"session": sid}
	assert_eq(server._command(1, {"op": "host", "name": "Sliding row", "decks": "own", "deck": {}}, 0), "")
	var room_id := String(server._sessions[1].room)
	assert_eq(server._command(2, {"op": "join", "room": room_id}, 0), "")
	room = server._rooms[room_id]
	assert_eq(server._command(1, {"op": "ready", "value": true}, int(room.revision)), "")
	assert_eq(server._command(2, {"op": "ready", "value": true}, int(room.revision)), "")
	var duel: SgPracticeMatch = room.match
	duel.game = g
	g.interactive_choices = true
	g.set_agent(0, HumanAgent.new())
	g.set_agent(1, HumanAgent.new())
	put_battlefield(0, "Grizzly Bears")
	put_battlefield(1, "Scathe Zombies")
	for i in 20:
		give_hand(0, ["Craw Wurm", "Hill Giant", "Shivan Dragon", "Giant Spider", "War Mammoth"][i % 5])


func after_each() -> void:
	if server != null:
		server._peers.clear()
	if _kept_big_hand == null:
		Settings.clear_value(FanHand.BIG_HAND_KEY)
	else:
		Settings.set_value(FanHand.BIG_HAND_KEY, _kept_big_hand)
	await fx.restore()
	server = null
	g = null
	await get_tree().process_frame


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


func _on_action(action: Dictionary) -> void:
	_sent.append(action)


func _wheel(at: Vector2, button: MouseButton) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	get_viewport().push_input(m, true)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		e.factor = 1.0
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
	await wait_process_frames(2)


func _drag(at: Vector2, dx: float) -> void:
	var steps: Array = [[at, false, 0], [at, true, -1]]
	for i in range(1, 7):
		steps.append([at + Vector2(dx * i / 6.0, 0.0), true, 0])
	steps.append([at + Vector2(dx, 0.0), false, -1])
	for s in steps:
		if int(s[2]) == 0:
			var m := InputEventMouseMotion.new()
			m.position = s[0]
			m.global_position = s[0]
			m.button_mask = MOUSE_BUTTON_MASK_LEFT if bool(s[1]) else 0
			get_viewport().push_input(m, true)
		else:
			var e := InputEventMouseButton.new()
			e.button_index = MOUSE_BUTTON_LEFT
			e.pressed = bool(s[1])
			e.button_mask = MOUSE_BUTTON_MASK_LEFT if bool(s[1]) else 0
			e.position = s[0]
			e.global_position = s[0]
			get_viewport().push_input(e, true)
		await wait_process_frames(1)
	await wait_process_frames(2)


func test_a_lan_seat_slides_its_own_row_and_sends_nothing() -> void:
	await fx.turn(Vector2i(720, 1280))
	var view := SgDuelView.new()
	fx.host(view)
	_publish_to(view)
	await wait_process_frames(4)
	assert_true(view.upright_on(), "control: the seat's table upright")
	var fan := view._hand_rows[1] as FanHand
	assert_not_null(fan, "control: the seat's own hand is the fan")
	if fan == null:
		return
	assert_eq(fan.get_child_count(), 20, "control: twenty cards")
	assert_true(fan.sliding(), "the seat's fan is one sliding row")
	view.action_requested.connect(_on_action)
	var card := fan.get_child(15) as Control
	var at := card.get_global_transform() * Vector2(26.0, 46.0)
	await _drag(at, 100.0)
	await get_tree().create_timer(FanHand.GLIDE_SECONDS + 0.2).timeout
	await wait_process_frames(2)
	var whole := roundf(100.0 / fan.slide_spacing()) * fan.slide_spacing()
	assert_almost_eq(fan.slide_back(), whole, 0.5, "a drag slides the seat's row (to a whole card)")
	await _wheel(at, MOUSE_BUTTON_WHEEL_UP)
	assert_almost_eq(fan.slide_back(), whole + fan.slide_spacing(), 0.5, "the wheel slides it")
	await fx.tap(fan.tab(1))
	await get_tree().create_timer(FanHand.GLIDE_SECONDS + 0.2).timeout
	await wait_process_frames(2)
	assert_lt(fan.slide_back(), whole, "the right tab slides it back")
	assert_eq(_sent.size(), 0, "nothing went to the table: %s" % [_sent])
	# The next state from the table (nothing drawn) leaves the row where it is.
	var back := fan.slide_back()
	_publish_to(view)
	await wait_process_frames(3)
	assert_almost_eq(fan.slide_back(), back, 0.5, "a new state from the table keeps the view")
