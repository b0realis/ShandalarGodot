extends GameTest
## THE FAN OVER THE WHOLE TABLE AT EVERY SEAT THAT HAS ONE (campaign
## 2026-12-22, ffloat). The fan is the hand of the seat at the foot of the
## screen wherever that hand is not a window: against the computer, at an
## open hotseat table (both hands shown), and at a LAN seat, whose table is a
## duel screen like the local one. A private hotseat and a table of two
## computers hold both hands in windows and have no fan. Wherever there is
## one it is seated the same way ([method FanHand.stand_over]), so dragged by
## its grip it stands over the other half there too — and moving it is that
## screen's own business: nothing goes to the table.

const Fixture := preload("res://tests/support/c1218o_oport_fixture.gd")
const Rows := preload("res://tests/ui/test_c1218h_hfan_sliding_row.gd")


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
var _kept := {}


func before_each() -> void:
	super.before_each()
	fx = Fixture.new(self)
	fx.save()
	fx.switch(false)
	for key in [FanHand.BIG_HAND_KEY, FanHand.POS_KEY, FanHand.POS_KEY_UPRIGHT]:
		_kept[key] = Settings.get_value(key, null) if Settings.has_value(key) else null
		Settings.clear_value(key)
	Settings.set_value("hand_style", "fan")
	Settings.set_value("opp_hand_stack_pos", Vector2(372.0, 4.0))
	_sent.clear()


func after_each() -> void:
	if server != null:
		server._peers.clear()
	for key in _kept:
		if _kept[key] == null:
			Settings.clear_value(key)
		else:
			Settings.set_value(key, _kept[key])
	_kept.clear()
	await fx.restore()
	server = null
	g = null
	await get_tree().process_frame


# ------------------------------------------------------------- helpers --

func _event(at: Vector2, kind: int) -> void:
	if kind == 0:
		var m := InputEventMouseMotion.new()
		m.position = at
		m.global_position = at
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(m, true)
	else:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = kind > 0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if kind > 0 else 0
		e.position = at
		e.global_position = at
		get_viewport().push_input(e, true)
	await wait_process_frames(1)


## Press the grip, drag it [param by] and let go.
func _drag_grip(fan: FanHand, by: Vector2) -> void:
	var at := Fixture.drawn(fan.grip()).get_center()
	fx.point(at)
	await _event(at, 1)
	for i in range(1, 7):
		await _event(at + by * i / 6.0, 0)
	await _event(at + by, -1)
	await wait_process_frames(3)


## The fan dragged up over the other half stands there, whole and in reach.
func _check_over_the_other_half(screen: DuelScreen, label: String) -> void:
	var fan := screen._hand_rows[1] as FanHand
	assert_not_null(fan, label + ": control: the seat's own hand is the fan")
	if fan == null:
		return
	var home := fan.content_rect()
	var theirs := Fixture.drawn(screen._half_rows[1].get_parent() as Control)
	await _drag_grip(fan, Vector2(0.0, 150.0 - home.position.y))
	var box := fan.content_rect()
	assert_almost_eq(box.position.y, 150.0, 1.0, label + ": the fan stands where the drag let it go")
	assert_true(theirs.grow(0.5).encloses(box), "%s: all of it over the other half %s: %s" % [label, theirs, box])
	assert_true(fx.reachable(fan.grip()), label + ": its grip takes the mouse")
	var reached := 0
	var cards := 0
	for c in fan.get_children():
		var card := c as Control
		if not card.visible:
			continue
		cards += 1
		fx.point(card.get_global_transform() * Vector2(26.0, 46.0))
		var under := get_viewport().gui_get_hovered_control()
		if under == card or (under != null and card.is_ancestor_of(under)):
			reached += 1
	assert_gt(cards, 0, label + ": control: cards shown")
	assert_eq(reached, cards, label + ": every card shown takes the mouse")
	assert_eq(Settings.get_value(FanHand.POS_KEY, null), box.position, label + ": the place is remembered")


# ----------------------------------------------------------------- seats --

func test_an_open_hotseat_tables_fan_stands_over_the_other_half() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open(Rows.board(5), DuelConfig.hotseat_default())
	await wait_process_frames(2)
	assert_false(fx.screen.config.private_hotseat(), "control: an open table")
	await _check_over_the_other_half(fx.screen, "open hotseat")


func test_a_private_hotseat_table_has_windows_and_no_fan() -> void:
	await fx.turn(Fixture.SIDEWAYS)
	await fx.open(Rows.board(5), DuelConfig.hotseat_default(), true)
	await wait_process_frames(2)
	assert_true(fx.screen.config.private_hotseat(), "control: a private table")
	for row in fx.screen._hand_rows:
		assert_true(row is StackHand, "both hands are windows")


func test_a_lan_seats_fan_stands_over_the_other_half_and_sends_nothing() -> void:
	server = WireHost.new()
	add_child_autofree(server)
	for sid in [1, 2]:
		server._sessions[sid] = {"peer": 900 + sid, "room": "", "seq": 0, "acks": {},
			"nickname": "", "disconnected_at": 0, "token_hash": "h%d" % sid,
			"address": "127.0.0.1", "last_command": 0}
		server._peers[900 + sid] = {"session": sid}
	assert_eq(server._command(1, {"op": "host", "name": "Fan anywhere", "decks": "own", "deck": {}}, 0), "")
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
	for name in ["Craw Wurm", "Hill Giant", "Shivan Dragon", "Giant Spider", "War Mammoth"]:
		give_hand(0, name)
	await fx.turn(Fixture.SIDEWAYS)
	var view := SgDuelView.new()
	fx.host(view)
	room.revision += 1
	server._publish()
	server._flush_publish()
	var peer := 900 + int(room.seats[0])
	var messages: Array = server.outbox.get(peer, [])
	server.outbox.clear()
	for message: Dictionary in messages:
		var read := SgProtocol.decode_payload(SgProtocol.encode(message).to_ascii_buffer())
		if SgViewProtocol.valid(read) and String(read.type) == "state":
			view.present(read.room, true, false, true)
	await wait_process_frames(4)
	assert_false(view.upright_on(), "control: the seat's table sideways")
	view.action_requested.connect(func(action: Dictionary) -> void: _sent.append(action))
	await _check_over_the_other_half(view, "LAN seat")
	assert_eq(_sent.size(), 0, "nothing went to the table: %s" % [_sent])
